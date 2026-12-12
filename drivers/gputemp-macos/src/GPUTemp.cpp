/* GPUTemp —— Blackwell（GB206）GPU 温度驱动
 *
 * 背景：
 *   NVAccel 3.1 只在 BAR0+0x20460 按 (raw>>8)&0x1FF 读温度，GB206 上该偏移
 *   返回 0xBADFxxxx，驱动拒绝发布，所以系统里没有 GPU 温度。
 *   GB202/GB206 的正确温度寄存器在 THERM 块 0xAD0A90..0xAD0AA4（6 个 DWORD）：
 *     低 16 位 = 温度 × 256；有效时高 16 位 = 0x4000；范围 0..130 °C。
 *     S1..S4 = 各 die 传感器，S5 = S1..S4 最大值，S6 = edge（标准显示用）。
 *
 * 本驱动做两件事：
 *   1) 每秒读 6 个寄存器，解码后发布到 IORegistry（TempS1..6 / Temperature）；
 *   2) 通过 VirtualSMC 插件接口发布 TG0D（S6，die）、TG0P（S1..S4 最大，proximity）
 *      以及小写变体 TG0d/TG0p，供 iStat / 系统传感器面板读取。
 *
 * 只读，不写任何 GPU 寄存器；不碰 NVAccel 的匹配类别。
 */
#include <IOKit/IOService.h>
#include <IOKit/IOLib.h>
#include <IOKit/IODeviceMemory.h>
#include <IOKit/IOMemoryDescriptor.h>
#include <IOKit/IOTimerEventSource.h>
#include <IOKit/IOWorkLoop.h>
#include <IOKit/pci/IOPCIDevice.h>

#include <VirtualSMCSDK/kern_vsmcapi.hpp>

#define LOG(fmt, ...) IOLog("GPUTemp: " fmt "\n", ##__VA_ARGS__)

static const UInt32 kTempReg[6] = {
    0xAD0A90, 0xAD0A94, 0xAD0A98, 0xAD0A9C, 0xAD0AA0, 0xAD0AA4
};
static const UInt32 kTempRegEnd = 0xAD0AA8;   /* 最后一个寄存器 + 4 */
static const UInt32 kTempMaxCenti = 130 * 100; /* 有效上限 130.00 °C */
static const UInt32 kTickMs = 1000;

class GPUTemp;

/* 单个 SMC 键的取值器。0 = TG0P（S1..S4 最大），1 = TG0D（S6，回退 S5）。 */
class GPUTempValue : public VirtualSMCValue {
public:
    GPUTempValue(int aSelector) : selector(aSelector) {}
    SMC_RESULT readAccess() override;
private:
    int selector;
};

/* 文件级，避免 kext 卸载后 VirtualSMC 里留下悬空 this */
static GPUTemp *gDriver = nullptr;
static VirtualSMCAPI::Plugin gPlugin {
    "GPUTemp",
    0x00010000, /* 1.0.0 */
    VirtualSMCAPI::Version
};

class GPUTemp : public IOService {
    OSDeclareDefaultStructors(GPUTemp)
public:
    virtual bool init(OSDictionary *dictionary = nullptr) override;
    virtual void free() override;
    virtual IOService *probe(IOService *provider, SInt32 *score) override;
    virtual bool start(IOService *provider) override;
    virtual void stop(IOService *provider) override;

    /* 给 GPUTempValue 用；可能从 SMC 读取上下文（原子/simple lock）调用 */
    UInt32 temperatureCenti(int selector) const;
    static bool vsmcHandler(void *target, void *refCon, IOService *vsmc, IONotifier *notifier);

private:
    bool ensureMapped();
    void tick();
    void timerFired(OSObject *owner, IOTimerEventSource *sender);
    void publishIfChanged();
    void registerSmcKeys();

    IOPCIDevice *pci = nullptr;
    IOMemoryMap *barMap = nullptr;
    IOWorkLoop *workLoop = nullptr;
    IOTimerEventSource *timer = nullptr;
    IONotifier *vsmcNotifier = nullptr;

    /* 每个传感器的缓存值（0.01 °C），由 tick 写入、readAccess 读取；
       32 位对齐读写，x86_64 上天然原子。 */
    volatile UInt32 centi[6] {};
    volatile UInt32 validMask = 0;
    volatile UInt32 headerMask = 0;
    volatile UInt32 rangeMask = 0;
    UInt32 lastValidMask = 0xFFFFFFFF;
    UInt32 lastCenti[6] {};

    bool smcRegistered = false;
    bool fallbackLogged = false;
    bool mapFailLogged = false;
};

OSDefineMetaClassAndStructors(GPUTemp, IOService)

SMC_RESULT GPUTempValue::readAccess()
{
    double value = gDriver ? (gDriver->temperatureCenti(selector) / 100.0) : 0.0;
    uint16_t encoded = VirtualSMCAPI::encodeSp(SmcKeyTypeSp78, value);
    memcpy(data, &encoded, sizeof(encoded));
    size = sizeof(encoded);
    return SmcSuccess;
}

bool GPUTemp::init(OSDictionary *dictionary)
{
    return IOService::init(dictionary);
}

void GPUTemp::free()
{
    if (timer) { timer->release(); timer = nullptr; }
    if (workLoop) { workLoop->release(); workLoop = nullptr; }
    if (barMap) { barMap->release(); barMap = nullptr; }
    IOService::free();
}

IOService *GPUTemp::probe(IOService *provider, SInt32 *score)
{
    if (!IOService::probe(provider, score)) return nullptr;

    IOPCIDevice *device = OSDynamicCast(IOPCIDevice, provider);
    if (!device) return nullptr;
    if (device->configRead16(kIOPCIConfigVendorID) != 0x10DE) return nullptr;
    if (device->configRead16(kIOPCIConfigDeviceID) != 0x2D18) return nullptr;

    if (score) *score = 5000;
    return this;
}

bool GPUTemp::ensureMapped()
{
    if (barMap) return true;
    if (!pci) return false;

    IODeviceMemory *mem = pci->getDeviceMemoryWithIndex(0);
    if (!mem) { setProperty("Error", "no BAR0 memory"); return false; }
    if (mem->getLength() < kTempRegEnd) {
        LOG("BAR0 too small: %u < 0x%x", (unsigned)mem->getLength(), kTempRegEnd);
        setProperty("Error", "BAR0 too small");
        return false;
    }

    barMap = mem->map(kIOMapAnywhere);
    if (!barMap) { setProperty("Error", "BAR0 map failed"); return false; }

    setProperty("BarLen", (unsigned long long)mem->getLength(), 32);
    setProperty("BarPhys", (unsigned long long)mem->getPhysicalAddress(), 64);
    setProperty("Error", "none");
    return true;
}

bool GPUTemp::start(IOService *provider)
{
    if (!IOService::start(provider)) return false;

    pci = OSDynamicCast(IOPCIDevice, provider);
    if (!pci) { LOG("provider is not IOPCIDevice"); return false; }

    /* 非致命：GPU 可能还没上电，tick 里每秒重试映射 */
    ensureMapped();
    setProperty("Version", "1.0.0");

    workLoop = IOWorkLoop::workLoop();
    if (!workLoop) { LOG("no workloop"); return false; }

    timer = IOTimerEventSource::timerEventSource(this,
        OSMemberFunctionCast(IOTimerEventSource::Action, this, &GPUTemp::timerFired));
    if (!timer) { LOG("no timer"); return false; }
    if (workLoop->addEventSource(timer) != kIOReturnSuccess) { LOG("addEventSource failed"); return false; }

    gDriver = this;
    registerSmcKeys();
    vsmcNotifier = VirtualSMCAPI::registerHandler(GPUTemp::vsmcHandler, this);
    if (!vsmcNotifier) LOG("VirtualSMC registerHandler failed (SMC keys unavailable)");

    tick();
    timer->setTimeoutMS(kTickMs);
    registerService();
    LOG("started, BAR0 %s", barMap ? "mapped" : "not available yet");
    return true;
}

void GPUTemp::stop(IOService *provider)
{
    gDriver = nullptr;
    if (timer) {
        timer->cancelTimeout();
        if (workLoop) workLoop->removeEventSource(timer);
        timer->release();
        timer = nullptr;
    }
    if (vsmcNotifier) { vsmcNotifier->release(); vsmcNotifier = nullptr; }
    IOService::stop(provider);
}

void GPUTemp::registerSmcKeys()
{
    static const SMC_KEY dieKeys[2] = {
        SMC_MAKE_IDENTIFIER('T', 'G', '0', 'D'),
        SMC_MAKE_IDENTIFIER('T', 'G', '0', 'd')
    };
    static const SMC_KEY proximityKeys[2] = {
        SMC_MAKE_IDENTIFIER('T', 'G', '0', 'P'),
        SMC_MAKE_IDENTIFIER('T', 'G', '0', 'p')
    };

    bool ok = true;
    for (unsigned i = 0; i < 2; i++) {
        ok &= VirtualSMCAPI::addKey(dieKeys[i], gPlugin.data,
            VirtualSMCAPI::valueWithSp(0, SmcKeyTypeSp78, new GPUTempValue(1)));
        ok &= VirtualSMCAPI::addKey(proximityKeys[i], gPlugin.data,
            VirtualSMCAPI::valueWithSp(0, SmcKeyTypeSp78, new GPUTempValue(0)));
    }
    smcRegistered = ok;
    if (!ok) LOG("one or more SMC keys could not be registered");
    else LOG("SMC keys registered: TG0D/TG0P/TG0d/TG0p");
}

bool GPUTemp::vsmcHandler(void *target, void *, IOService *vsmc, IONotifier *)
{
    if (!target || !vsmc) return false;
    IOReturn ret = vsmc->callPlatformFunction(VirtualSMCAPI::SubmitPlugin, true,
        target, &gPlugin, nullptr, nullptr);
    if (ret == kIOReturnSuccess) {
        LOG("VirtualSMC plugin submitted");
        return true;
    }
    LOG("VirtualSMC submit failed: 0x%x", ret);
    return false;
}

UInt32 GPUTemp::temperatureCenti(int selector) const
{
    UInt32 vm = validMask;
    if (selector == 1) {
        if (vm & (1u << 5)) return centi[5];   /* S6 edge */
        if (vm & (1u << 4)) return centi[4];   /* S5 aggregate */
        return 0;
    }
    UInt32 best = 0;
    for (unsigned i = 0; i < 4; i++)
        if ((vm & (1u << i)) && centi[i] > best) best = centi[i];
    return best;
}

void GPUTemp::tick()
{
    if (!ensureMapped()) {
        if (!mapFailLogged) { LOG("BAR0 not available yet; will retry"); mapFailLogged = true; }
        return;
    }
    mapFailLogged = false;
    volatile UInt8 *base = (volatile UInt8 *)barMap->getVirtualAddress();
    if (!base) return;

    UInt32 vm = 0, hm = 0, rm = 0;
    UInt32 raw[6] {};
    for (unsigned i = 0; i < 6; i++) {
        UInt32 value = *(volatile UInt32 *)(base + kTempReg[i]);
        raw[i] = value;
        UInt32 low = value & 0xFFFF;
        UInt32 high = value >> 16;
        bool headerOk = (high == 0x4000);
        bool rangeOk = (low <= 130 * 256);
        if (headerOk) hm |= (1u << i);
        if (rangeOk) rm |= (1u << i);
        if (headerOk && rangeOk) {
            vm |= (1u << i);
            centi[i] = low * 25 / 64;   /* low / 256 * 100 */
        } else {
            centi[i] = 0;
        }
        IODelay(5);
    }

    /* 兼容：如果整组都没有 0x4000 头但数值落在合理范围，也按 Q8.8 接受。
       先发布 headerMask/rangeMask，便于第一次重启后判断真实格式。 */
    if (hm == 0 && rm != 0) {
        for (unsigned i = 0; i < 6; i++) {
            UInt32 low = raw[i] & 0xFFFF;
            if ((rm & (1u << i)) && low >= 1 * 256) {
                vm |= (1u << i);
                centi[i] = low * 25 / 64;
            }
        }
        if (vm && !fallbackLogged) {
            LOG("no 0x4000 header; falling back to range-only decode (mask 0x%x)", vm);
            fallbackLogged = true;
        }
    }

    validMask = vm;
    headerMask = hm;
    rangeMask = rm;

    setProperty("ValidMask", (unsigned long long)vm, 32);
    setProperty("HeaderMask", (unsigned long long)hm, 32);
    setProperty("RangeMask", (unsigned long long)rm, 32);

    publishIfChanged();
}

void GPUTemp::publishIfChanged()
{
    UInt32 vm = validMask;
    bool changed = (vm != lastValidMask);
    for (unsigned i = 0; i < 6; i++) {
        if (centi[i] != lastCenti[i]) changed = true;
        lastCenti[i] = centi[i];
    }
    lastValidMask = vm;

    /* 无论有没有变化，registry 里的 6 个值都要有；变化时刷新 */
    if (!changed) return;

    static const char *names[6] = { "TempS1", "TempS2", "TempS3", "TempS4", "TempS5", "TempS6" };
    char rawName[8];
    for (unsigned i = 0; i < 6; i++)
        setProperty(names[i], (unsigned long long)centi[i], 32);

    /* 原始值单独发布（可能为 0xFFFFFFFF，按 32 位无符号写） */
    volatile UInt8 *base = barMap ? (volatile UInt8 *)barMap->getVirtualAddress() : nullptr;
    if (base) {
        for (unsigned i = 0; i < 6; i++) {
            UInt32 value = *(volatile UInt32 *)(base + kTempReg[i]);
            snprintf(rawName, sizeof(rawName), "RawS%u", i + 1);
            setProperty(rawName, (unsigned long long)value, 32);
        }
    }

    setProperty("Temperature", (unsigned long long)temperatureCenti(1), 32);
    setProperty("TempMax", (unsigned long long)temperatureCenti(0), 32);
}

void GPUTemp::timerFired(OSObject *, IOTimerEventSource *sender)
{
    if (gDriver == this) {
        tick();
        sender->setTimeoutMS(kTickMs);
    }
}
