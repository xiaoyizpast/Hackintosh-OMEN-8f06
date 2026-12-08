#include <IOKit/IOService.h>
#include <IOKit/IOLib.h>
#include <IOKit/acpi/IOACPIPlatformDevice.h>
#include <i386/proc_reg.h>
#include <sys/sysctl.h>
#include <sys/errno.h>
#include <architecture/i386/pio.h>
#include <string.h>
#include <stdio.h>
#include <mach/kmod.h>

extern "C" void mp_rendezvous_no_intrs(void (*action_func)(void *), void *arg);

#define EC_DATA 0x62
#define EC_STS  0x66
#define IBF     0x02
#define OBF     0x01

/* HP OMEN 8F06 EC power limit registers (verified from DSDT GM29 + Windows stop-HPOmenCap test) */
#define EC_REG_OSPL    0x37  /* long-term PL1 / STAPM reference (W) */
#define EC_REG_OSPT    0x38  /* immediate CPU package power limit (W) */
#define EC_REG_OFPT    0x39  /* fast PPT register (W) */
#define EC_REG_HPCM    0x95  /* thermal profile: 0x30=balanced, 0x31=performance */

#define ECPL_MIN_W     15u
#define ECPL_MAX_W     85u
#define ECPL_DEFAULT_W 55u
#define ECPL_UNLIMITED 0xFEu

/* AMD CPPC MSRs (Zen 3+/4/5, PPR Family 1Ah) */
#define MSR_AMD_CPPC_CAP1   0xC00102B0u
#define MSR_AMD_CPPC_ENABLE 0xC00102B1u
#define MSR_AMD_CPPC_REQ    0xC00102B3u

static IOLock *gEcLock = nullptr;
static bool gManual = false;
static char gBuf[160];
static char gSet[32];

static int ec_wait(int mask, int want, int loops) {
    for (int i = 0; i < loops; i++) {
        if ((inb(EC_STS) & mask) == want) return 0;
        IODelay(15);
    }
    return -1;
}

static int ec_drain(void) {
    for (int i = 0; i < 8000; i++) {
        if ((inb(EC_STS) & OBF) == 0) return 0;
        (void)inb(EC_DATA);
        IODelay(15);
    }
    return -1;
}

static int ec_cmd(UInt8 cmd) {
    if (ec_drain()) return -1;
    if (ec_wait(IBF, 0, 8000)) return -2;
    outb(EC_STS, cmd);          /* command goes to 0x66 */
    return 0;
}

static int ec_data(UInt8 d) {
    if (ec_wait(IBF, 0, 8000)) return -3;
    outb(EC_DATA, d);           /* address/value goes to 0x62 */
    return 0;
}

static int ec_read_raw(UInt8 addr, UInt8 *val) {
    if (ec_cmd(0x80)) return -4;
    if (ec_data(addr)) return -5;
    if (ec_wait(OBF, OBF, 8000)) return -6;
    *val = inb(EC_DATA);
    return 0;
}

static int ec_write_raw(UInt8 addr, UInt8 val) {
    if (ec_cmd(0x81)) return -4;
    if (ec_data(addr)) return -5;
    if (ec_data(val)) return -6;
    return 0;
}

static int ec_read(UInt8 addr, UInt8 *val) {
    if (gEcLock) IOLockLock(gEcLock);
    int rc = ec_read_raw(addr, val);
    if (gEcLock) IOLockUnlock(gEcLock);
    return rc;
}

static int ec_write(UInt8 addr, UInt8 val) {
    if (gEcLock) IOLockLock(gEcLock);
    int rc = ec_write_raw(addr, val);
    if (gEcLock) IOLockUnlock(gEcLock);
    return rc;
}

/* Read twice until consistent (filters occasional 0x90 dirty byte during EC polling) */
static int ec_read_stable(UInt8 addr, UInt8 *val) {
    UInt8 a = 0, b = 0;
    int lastRc = -1;
    for (int tries = 0; tries < 4; tries++) {
        int r1 = ec_read(addr, &a);
        if (r1 != 0) { lastRc = r1; IODelay(2000); continue; }
        IODelay(1500);
        int r2 = ec_read(addr, &b);
        if (r2 != 0) { lastRc = r2; IODelay(2000); continue; }
        *val = b;
        lastRc = 0;
        if (a == b) return 0;
        IODelay(3000);
    }
    return lastRc;
}

static int ec_write_verify(UInt8 addr, UInt8 val, UInt8 *rb) {
    int rc = -1;
    for (int tries = 0; tries < 2; tries++) {
        rc = ec_write(addr, val);
        if (rc != 0) { IODelay(5000); continue; }
        IODelay(15000);
        UInt8 v = 0;
        if (ec_read_stable(addr, &v) == 0) {
            if (rb) *rb = v;
            if (v == val) return 0;
        }
    }
    return rc;
}

static void trim_tail(char *s) {
    size_t n = strlen(s);
    while (n > 0 && (s[n - 1] == '\n' || s[n - 1] == '\r' || s[n - 1] == ' ' || s[n - 1] == '\t')) {
        s[--n] = '\0';
    }
}

/* ---------------- AMD CPPC (MSR 0xC00102B0 / B1 / B3) ---------------- */

static inline void raw_cpuid(UInt32 leaf, UInt32 subleaf,
                             UInt32 *eax, UInt32 *ebx, UInt32 *ecx, UInt32 *edx)
{
    __asm__ volatile("cpuid"
                     : "=a"(*eax), "=b"(*ebx), "=c"(*ecx), "=d"(*edx)
                     : "a"(leaf), "c"(subleaf));
}

static bool amd_cppc_supported(void)
{
    UInt32 a = 0, b = 0, c = 0, d = 0;
    raw_cpuid(0u, 0u, &a, &b, &c, &d);
    /* "AuthenticAMD" */
    if (b != 0x68747541u || d != 0x69746E65u || c != 0x444D4163u) return false;
    raw_cpuid(0x80000000u, 0u, &a, &b, &c, &d);
    if (a < 0x80000008u) return false;
    raw_cpuid(0x80000008u, 0u, &a, &b, &c, &d);
    return (b & (1u << 27)) != 0; /* X86_FEATURE_CPPC */
}

/* Linear fit calibrated on Ryzen 9 9955HX (45..155 -> perf * 28.65 MHz, <0.5% err) */
static UInt32 cppc_est_mhz(UInt32 perf, UInt32 lowest)
{
    if (perf <= lowest) return 608u;
    return (perf * 2865u + 50u) / 100u;
}

struct CppcWriteCtx {
    UInt64 reqVal;
    bool   ensureEnable;
};

static void cppc_apply_on_core(void *arg)
{
    const CppcWriteCtx *ctx = (const CppcWriteCtx *)arg;
    if (ctx->ensureEnable && ((rdmsr64(MSR_AMD_CPPC_ENABLE) & 1ULL) == 0)) {
        wrmsr64(MSR_AMD_CPPC_ENABLE, 1ULL);
    }
    wrmsr64(MSR_AMD_CPPC_REQ, ctx->reqVal);
}

static char gCppcBuf[192];
static char gCppcRes[160] = "format: eco|office|balanced|full|reset|max=N|mhz=M|min=N|epp=N|min:max:epp";

static int cppc_read SYSCTL_HANDLER_ARGS
{
    if (!amd_cppc_supported()) {
        snprintf(gCppcBuf, sizeof(gCppcBuf), "unsupported");
        return sysctl_handle_string(oidp, gCppcBuf, sizeof(gCppcBuf), req);
    }
    UInt64 cap = rdmsr64(MSR_AMD_CPPC_CAP1);
    UInt64 en  = rdmsr64(MSR_AMD_CPPC_ENABLE) & 1ULL;
    UInt64 cur = rdmsr64(MSR_AMD_CPPC_REQ);

    UInt32 lowest  = (UInt32)(cap & 0xFFu);
    UInt32 low_nl  = (UInt32)((cap >> 8) & 0xFFu);
    UInt32 nominal = (UInt32)((cap >> 16) & 0xFFu);
    UInt32 highest = (UInt32)((cap >> 24) & 0xFFu);

    UInt32 curMax = (UInt32)(cur & 0xFFu);
    UInt32 curMin = (UInt32)((cur >> 8) & 0xFFu);
    UInt32 curDes = (UInt32)((cur >> 16) & 0xFFu);
    UInt32 curEpp = (UInt32)((cur >> 24) & 0xFFu);

    snprintf(gCppcBuf, sizeof(gCppcBuf),
             "en=%u lowest=%u low_nl=%u nominal=%u highest=%u min=%u max=%u des=%u epp=%u est_max_mhz=%u",
             (unsigned)en, lowest, low_nl, nominal, highest,
             curMin, curMax, curDes, curEpp,
             curMax ? cppc_est_mhz(curMax, lowest) : 0u);
    return sysctl_handle_string(oidp, gCppcBuf, sizeof(gCppcBuf), req);
}

static int cppc_set SYSCTL_HANDLER_ARGS
{
    if (req->newptr == 0) {
        return sysctl_handle_string(oidp, gCppcRes, sizeof(gCppcRes), req);
    }
    char in[64];
    memset(in, 0, sizeof(in));
    int err = sysctl_handle_string(oidp, in, sizeof(in), req);
    if (err) return err;
    trim_tail(in);

    if (!amd_cppc_supported()) {
        snprintf(gCppcRes, sizeof(gCppcRes), "unsupported");
        return ENOTSUP;
    }

    UInt64 cap = rdmsr64(MSR_AMD_CPPC_CAP1);
    UInt32 lowest  = (UInt32)(cap & 0xFFu);
    UInt32 nominal = (UInt32)((cap >> 16) & 0xFFu);
    UInt32 highest = (UInt32)((cap >> 24) & 0xFFu);
    if (lowest == 0 || highest == 0 || lowest > highest) {
        snprintf(gCppcRes, sizeof(gCppcRes), "invalid cap1=0x%llx", (unsigned long long)cap);
        return ENODEV;
    }

    UInt64 cur = rdmsr64(MSR_AMD_CPPC_REQ);
    UInt32 newMax = (UInt32)(cur & 0xFFu);
    UInt32 newMin = (UInt32)((cur >> 8) & 0xFFu);
    UInt32 newEpp = (UInt32)((cur >> 24) & 0xFFu);
    if (newMax < lowest || newMax > highest) newMax = highest;
    if (newMin < lowest || newMin > newMax)  newMin = lowest;

    unsigned int a = 0, b = 0, c = 0;
    char extra = 0;
    if (strcmp(in, "reset") == 0 || strcmp(in, "full") == 0) {
        newMin = lowest; newMax = highest; newEpp = 0u;
    } else if (strcmp(in, "eco") == 0) {
        newMin = lowest; newMax = nominal; newEpp = 255u;
    } else if (strcmp(in, "office") == 0) {
        newMin = lowest; newMax = 115u; newEpp = 192u;
    } else if (strcmp(in, "balanced") == 0) {
        newMin = lowest; newMax = 135u; newEpp = 128u;
    } else if (sscanf(in, "%u:%u:%u", &a, &b, &c) == 3) {
        newMin = a; newMax = b; newEpp = c;
    } else if (strncmp(in, "max=", 4) == 0 && sscanf(in + 4, "%u", &a) == 1) {
        newMax = a;
    } else if (strncmp(in, "min=", 4) == 0 && sscanf(in + 4, "%u", &a) == 1) {
        newMin = a;
    } else if (strncmp(in, "epp=", 4) == 0 && sscanf(in + 4, "%u", &a) == 1) {
        newEpp = a;
    } else if (strncmp(in, "mhz=", 4) == 0 && sscanf(in + 4, "%u", &a) == 1) {
        if (a <= 900u) {
            newMax = lowest;
        } else {
            if (a > 7000u) a = 7000u;
            newMax = (a * 100u + 1432u) / 2865u;
        }
    } else if (sscanf(in, "%u%c", &a, &extra) == 1) {
        newMax = a;
    } else {
        snprintf(gCppcRes, sizeof(gCppcRes), "bad arg: %s", in);
        return EINVAL;
    }

    if (newMax < lowest)  newMax = lowest;
    if (newMax > highest) newMax = highest;
    if (newMin < lowest)  newMin = lowest;
    if (newMin > newMax)  newMin = newMax;
    if (newEpp > 255u)    newEpp = 255u;

    CppcWriteCtx ctx;
    /* Bits [63:32] MBZ; DesPerf [23:16] = 0 (hardware autonomous) */
    ctx.reqVal = ((UInt64)newEpp << 24)
               | ((UInt64)newMin << 8)
               | ((UInt64)newMax);
    ctx.ensureEnable = true;

    mp_rendezvous_no_intrs(cppc_apply_on_core, &ctx);

    UInt64 rb = rdmsr64(MSR_AMD_CPPC_REQ);
    snprintf(gCppcRes, sizeof(gCppcRes),
             "ok min=%u max=%u epp=%u est_max_mhz=%u rb=0x%08llx",
             newMin, newMax, newEpp, cppc_est_mhz(newMax, lowest),
             (unsigned long long)(rb & 0xFFFFFFFFULL));
    return 0;
}

/* ---------------- Pure EC Power Limit (0x37 OSPL / 0x38 OSPT) ---------------- */

static char gEcplBuf[128];
static char gEcplRes[128] = "format: 15-85 | ospl:ospt | default | unlimited";

static UInt8 clamp_ecpl(unsigned int v)
{
    if (v == ECPL_UNLIMITED) return (UInt8)ECPL_UNLIMITED;
    if (v < ECPL_MIN_W) v = ECPL_MIN_W;
    if (v > ECPL_MAX_W) v = ECPL_MAX_W;
    return (UInt8)v;
}

static int ecpl_read SYSCTL_HANDLER_ARGS
{
    UInt8 ospl = 0, ospt = 0, ofpt = 0, hpcm = 0;
    int e = 0;
    e |= ec_read_stable(EC_REG_OSPL, &ospl);
    e |= ec_read_stable(EC_REG_OSPT, &ospt);
    e |= ec_read_stable(EC_REG_OFPT, &ofpt);
    e |= ec_read_stable(EC_REG_HPCM, &hpcm);
    snprintf(gEcplBuf, sizeof(gEcplBuf),
             "ospl=%u ospt=%u ofpt=%u hpcm=0x%02x err=%d",
             ospl, ospt, ofpt, hpcm, e);
    return sysctl_handle_string(oidp, gEcplBuf, sizeof(gEcplBuf), req);
}

static int ecpl_set SYSCTL_HANDLER_ARGS
{
    if (req->newptr == 0) {
        return sysctl_handle_string(oidp, gEcplRes, sizeof(gEcplRes), req);
    }
    char in[64];
    memset(in, 0, sizeof(in));
    int err = sysctl_handle_string(oidp, in, sizeof(in), req);
    if (err) return err;
    trim_tail(in);

    UInt8 ospl = 0, ospt = 0;
    unsigned int a = 0, b = 0;
    char extra = 0;
    if (strcmp(in, "default") == 0 || strcmp(in, "reset") == 0) {
        ospl = (UInt8)ECPL_DEFAULT_W;
        ospt = (UInt8)ECPL_DEFAULT_W;
    } else if (strcmp(in, "unlimited") == 0 || strcmp(in, "auto") == 0) {
        ospl = (UInt8)ECPL_UNLIMITED;
        ospt = (UInt8)ECPL_UNLIMITED;
    } else if (sscanf(in, "%u:%u%c", &a, &b, &extra) == 2) {
        ospl = clamp_ecpl(a);
        ospt = clamp_ecpl(b);
    } else if (sscanf(in, "%u%c", &a, &extra) == 1) {
        ospl = clamp_ecpl(a);
        ospt = ospl;
    } else {
        snprintf(gEcplRes, sizeof(gEcplRes), "bad arg: %s", in);
        return EINVAL;
    }

    UInt8 rb37 = 0, rb38 = 0;
    int r1 = ec_write_verify(EC_REG_OSPL, ospl, &rb37);
    int r2 = ec_write_verify(EC_REG_OSPT, ospt, &rb38);
    snprintf(gEcplRes, sizeof(gEcplRes),
             "write ospl=%u ospt=%u rc=%d/%d rb=%u/%u",
             ospl, ospt, r1, r2, rb37, rb38);
    return (r1 == 0 && r2 == 0) ? 0 : EIO;
}

/* ---------------- Legacy whitelisted raw EC write ---------------- */

static char gWrite[32];
static char gWriteResult[64];

static int ecwrite SYSCTL_HANDLER_ARGS
{
    int err = sysctl_handle_string(oidp, gWrite, sizeof(gWrite), req);
    if (err) return err;
    if (req->newptr == 0) return 0;

    unsigned int addr = 0, val = 0;
    if (sscanf(gWrite, "%x:%x", &addr, &val) != 2) {
        snprintf(gWriteResult, sizeof(gWriteResult), "format: AA:VV (hex)");
        return 0;
    }
    /* 白名单：模式 0x95，功耗墙 0x37(OSPL)/0x38(OSPT)/0x39(OFPT)，风扇目标 0x34/0x35，手动位 0x62（0x30 实为电池 BTPL，保留兼容） */
    int allowed = (addr == 0x95 || addr == 0x30 || addr == 0x96 ||
                   addr == 0x34 || addr == 0x35 || addr == 0x62 ||
                   addr == 0x37 || addr == 0x38 || addr == 0x39);
    if (!allowed || val > 0xFF) {
        snprintf(gWriteResult, sizeof(gWriteResult), "denied %02X:%02X", addr, val);
        return 0;
    }
    int rc = ec_write((UInt8)addr, (UInt8)val);
    UInt8 rb = 0; ec_read_stable((UInt8)addr, &rb);
    snprintf(gWriteResult, sizeof(gWriteResult), "write %02X=%02X rc=%d readback=%02X",
             addr, val, rc, rb);
    return 0;
}

static IOACPIPlatformDevice *gWMI = nullptr;
static char gPl[32];
static char gPlRes[128];

static IOACPIPlatformDevice *getWMI(void)
{
    if (gWMI) return gWMI;
    OSDictionary *m = IOService::serviceMatching("IOACPIPlatformDevice");
    if (!m) return nullptr;
    m->setObject("IONameMatch", OSString::withCString("WMID"));
    IOService *svc = IOService::copyMatchingService(m);
    m->release();
    if (svc) gWMI = OSDynamicCast(IOACPIPlatformDevice, svc);
    return gWMI;
}

static int wmipl SYSCTL_HANDLER_ARGS
{
    int err = sysctl_handle_string(oidp, gPl, sizeof(gPl), req);
    if (err) return err;
    if (req->newptr == 0) {
        snprintf(gPlRes, sizeof(gPlRes), "write 40-130 (W)");
        return 0;
    }
    int v = 0;
    if (sscanf(gPl, "%d", &v) != 1 || v < 40 || v > 130) {
        snprintf(gPlRes, sizeof(gPlRes), "range 40-130");
        return 0;
    }
    IOACPIPlatformDevice *wmi = getWMI();
    if (!wmi) {
        snprintf(gPlRes, sizeof(gPlRes), "WMID not found");
        return 0;
    }
    UInt8 buf[0x14] = {
        'S','E','C','U',
        0x08, 0x00, 0x02, 0x00,      /* 0x00020008 */
        0x29, 0x00, 0x00, 0x00,      /* commandType 0x29 */
        0x04, 0x00, 0x00, 0x00,      /* data size 4 */
        (UInt8)v, (UInt8)v, 0xFF, 0xFF /* OSPT, OSPL, PL4, TPP */
    };
    OSData *data = OSData::withBytes(buf, sizeof(buf));
    OSNumber *n0 = OSNumber::withNumber((UInt32)0, 32);
    OSNumber *n2 = OSNumber::withNumber((UInt32)2, 32);
    OSObject *params[3] = { n0, n2, data };
    OSObject *result = nullptr;
    IOReturn r = wmi->evaluateObject("WMAA", &result, params, 3);
    snprintf(gPlRes, sizeof(gPlRes), "WMAA(%dW) rc=0x%x result=%s",
             v, r, result ? "yes" : "none");
    if (result) result->release();
    if (data) data->release();
    if (n0) n0->release();
    if (n2) n2->release();
    return 0;
}

static int cpufreq SYSCTL_HANDLER_ARGS
{
    /* APERF/MPERF 比值 × 标称频率，估算当前核心频率 */
    UInt64 m0 = rdmsr64(0xE7);
    UInt64 a0 = rdmsr64(0xE8);
    IODelay(50000);
    UInt64 m1 = rdmsr64(0xE7);
    UInt64 a1 = rdmsr64(0xE8);
    double ratio = (m1 > m0) ? (double)(a1 - a0) / (double)(m1 - m0) : 0.0;
    double mhz = ratio * 2500.0;
    static char out[48];
    snprintf(out, sizeof(out), "%u", (unsigned)(mhz + 0.5));
    return sysctl_handle_string(oidp, out, sizeof(out), req);
}

static int cpupower SYSCTL_HANDLER_ARGS
{
    /* AMD RAPL: 0xC0010299 单位, 0xC001029B 封装能量 */
    UInt32 lo = 0, hi = 0;
    rdmsr(0xC0010299, lo, hi);
    UInt32 unit = (lo >> 8) & 0x1F;
    UInt64 e0 = rdmsr64(0xC001029B);
    IODelay(100000);
    UInt64 e1 = rdmsr64(0xC001029B);
    double joules = (double)(e1 - e0) / (double)(1u << unit);
    double watts = joules / 0.1;
    static char out[48];
    unsigned mw = (unsigned)(watts * 1000.0 + 0.5);
    snprintf(out, sizeof(out), "%u.%03u", mw / 1000, mw % 1000);
    return sysctl_handle_string(oidp, out, sizeof(out), req);
}

static char gDump[1200];

static void dump_range(int base, char *out, size_t outsz)
{
    size_t pos = 0;
    for (int row = 0; row < 8; row++) {
        int addr = base + row * 16;
        pos += snprintf(out + pos, outsz - pos, "%02X:", addr);
        for (int c = 0; c < 16; c++) {
            UInt8 v = 0xFF;
            ec_read((UInt8)(addr + c), &v);
            pos += snprintf(out + pos, outsz - pos, " %02X", v);
        }
        pos += snprintf(out + pos, outsz - pos, "\n");
    }
}

static int ecdump0 SYSCTL_HANDLER_ARGS
{
    dump_range(0x00, gDump, sizeof(gDump));
    return sysctl_handle_string(oidp, gDump, sizeof(gDump), req);
}

static int ecdump1 SYSCTL_HANDLER_ARGS
{
    dump_range(0x80, gDump, sizeof(gDump));
    return sysctl_handle_string(oidp, gDump, sizeof(gDump), req);
}

static int ecfan_read SYSCTL_HANDLER_ARGS
{
    UInt8 f1l=0, f1h=0, f2l=0, f2h=0, cpu=0, ctrl=0, s1=0, s2=0, t2=0, gpu=0;
    int e = 0;
    e |= ec_read(0xB0, &f1l);
    e |= ec_read(0xB1, &f1h);
    e |= ec_read(0xB2, &f2l);
    e |= ec_read(0xB3, &f2h);
    e |= ec_read(0x57, &cpu);
    e |= ec_read(0x62, &ctrl);
    e |= ec_read(0x34, &s1);
    e |= ec_read(0x35, &s2);
    e |= ec_read(0x47, &t2);
    e |= ec_read(0xB7, &gpu);
    UInt32 f1 = (UInt32)f1l | ((UInt32)f1h << 8);
    UInt32 f2 = (UInt32)f2l | ((UInt32)f2h << 8);
    if (gManual && f1 == 0) {
        ec_write(0x62, ctrl & ~1);
        gManual = false;
    }
    snprintf(gBuf, sizeof(gBuf),
             "fan1=%u fan2=%u cpu=%u gpu=%u t2=%u ctrl=0x%02x srp1=%u srp2=%u manual=%d err=%d",
             (unsigned)f1, (unsigned)f2, cpu, gpu, t2, ctrl, s1, s2, gManual ? 1 : 0, e);
    return sysctl_handle_string(oidp, gBuf, sizeof(gBuf), req);
}

static int ecfan_set SYSCTL_HANDLER_ARGS
{
    int err = sysctl_handle_string(oidp, gSet, sizeof(gSet), req);
    if (err) return err;
    if (req->newptr == 0) return 0;

    UInt8 ctrl = 0;
    ec_read(0x62, &ctrl);

    if (strcmp(gSet, "auto") == 0) {
        ec_write(0x62, 0x00);
        ec_write(0x34, 0xFF);
        ec_write(0x35, 0xFF);
        gManual = false;
        return 0;
    }
    int pct = 0;
    if (sscanf(gSet, "%d", &pct) != 1) return EINVAL;
    if (pct < 30) pct = 30;
    if (pct > 100) pct = 100;
    UInt8 krpm = (UInt8)((pct * 55) / 100);
    if (krpm < 16) krpm = 16;
    /* hard ceiling: never ask the EC for more than 5000 RPM (55 = 5500) */
    if (krpm > 50) krpm = 50;

    /* 只在尚未进入手动模式时才切换，避免反复写 0x62 把 EC 状态切乱 */
    if ((ctrl & 0x01) == 0) {
        ec_write(0x62, 0x00);
        IODelay(20000);
        ec_write(0x62, 0x0E);
        IODelay(50000);
    }
    ec_write(0x34, krpm);
    ec_write(0x35, krpm);
    IODelay(20000);
    ec_write(0x34, krpm);
    ec_write(0x35, krpm);
    gManual = true;
    return 0;
}

SYSCTL_PROC(_kern, OID_AUTO, ecfan, CTLTYPE_STRING | CTLFLAG_RD | CTLFLAG_ANYBODY,
            0, 0, ecfan_read, "A", "EC fan read");
SYSCTL_PROC(_kern, OID_AUTO, wmipl, CTLTYPE_STRING | CTLFLAG_RW | CTLFLAG_ANYBODY,
            0, 0, wmipl, "A", "HP WMI PL1/PL2 set (disabled, deadlocks on macOS)");
SYSCTL_PROC(_kern, OID_AUTO, ecwrite, CTLTYPE_STRING | CTLFLAG_RW | CTLFLAG_ANYBODY,
            0, 0, ecwrite, "A", "EC write AA:VV (whitelisted)");
SYSCTL_PROC(_kern, OID_AUTO, cpupower, CTLTYPE_STRING | CTLFLAG_RD | CTLFLAG_ANYBODY,
            0, 0, cpupower, "A", "CPU package power W");
SYSCTL_PROC(_kern, OID_AUTO, cpufreq, CTLTYPE_STRING | CTLFLAG_RD | CTLFLAG_ANYBODY,
            0, 0, cpufreq, "A", "CPU frequency MHz");
SYSCTL_PROC(_kern, OID_AUTO, cppc, CTLTYPE_STRING | CTLFLAG_RD | CTLFLAG_ANYBODY,
            0, 0, cppc_read, "A", "AMD CPPC status (MSR 0xC00102B0/B1/B3)");
SYSCTL_PROC(_kern, OID_AUTO, cppc_set, CTLTYPE_STRING | CTLFLAG_RW | CTLFLAG_ANYBODY,
            0, 0, cppc_set, "A", "AMD CPPC set (all cores)");
SYSCTL_PROC(_kern, OID_AUTO, ecpl, CTLTYPE_STRING | CTLFLAG_RD | CTLFLAG_ANYBODY,
            0, 0, ecpl_read, "A", "EC CPU power limit read (0x37 OSPL / 0x38 OSPT)");
SYSCTL_PROC(_kern, OID_AUTO, ecpl_set, CTLTYPE_STRING | CTLFLAG_RW | CTLFLAG_ANYBODY,
            0, 0, ecpl_set, "A", "EC CPU power limit set (15-85W / default / unlimited)");
SYSCTL_PROC(_kern, OID_AUTO, ecdump0, CTLTYPE_STRING | CTLFLAG_RD | CTLFLAG_ANYBODY,
            0, 0, ecdump0, "A", "EC dump 0x00-0x7F");
SYSCTL_PROC(_kern, OID_AUTO, ecdump1, CTLTYPE_STRING | CTLFLAG_RD | CTLFLAG_ANYBODY,
            0, 0, ecdump1, "A", "EC dump 0x80-0xFF");
SYSCTL_PROC(_kern, OID_AUTO, ecfan_set, CTLTYPE_STRING | CTLFLAG_RW | CTLFLAG_ANYBODY,
            0, 0, ecfan_set, "A", "EC fan set");

class ECFanPMIO : public IOService {
    OSDeclareDefaultStructors(ECFanPMIO)
public:
    virtual bool start(IOService *provider) override;
    virtual void stop(IOService *provider) override;
};

OSDefineMetaClassAndStructors(ECFanPMIO, IOService)

bool ECFanPMIO::start(IOService *provider)
{
    if (!IOService::start(provider)) return false;
    gEcLock = IOLockAlloc();
    if (!gEcLock) return false;
    sysctl_register_oid(&sysctl__kern_cpupower);
    sysctl_register_oid(&sysctl__kern_cpufreq);
    sysctl_register_oid(&sysctl__kern_cppc);
    sysctl_register_oid(&sysctl__kern_cppc_set);
    sysctl_register_oid(&sysctl__kern_ecpl);
    sysctl_register_oid(&sysctl__kern_ecpl_set);
    sysctl_register_oid(&sysctl__kern_ecfan);
    sysctl_register_oid(&sysctl__kern_ecfan_set);
    sysctl_register_oid(&sysctl__kern_ecwrite);
    sysctl_register_oid(&sysctl__kern_ecdump0);
    sysctl_register_oid(&sysctl__kern_ecdump1);
    registerService();
    return true;
}

void ECFanPMIO::stop(IOService *provider)
{
    sysctl_unregister_oid(&sysctl__kern_ecwrite);
    sysctl_unregister_oid(&sysctl__kern_ecdump1);
    sysctl_unregister_oid(&sysctl__kern_ecdump0);
    sysctl_unregister_oid(&sysctl__kern_ecfan_set);
    sysctl_unregister_oid(&sysctl__kern_ecpl_set);
    sysctl_unregister_oid(&sysctl__kern_ecpl);
    sysctl_unregister_oid(&sysctl__kern_cppc_set);
    sysctl_unregister_oid(&sysctl__kern_cppc);
    sysctl_unregister_oid(&sysctl__kern_cpupower);
    sysctl_unregister_oid(&sysctl__kern_cpufreq);
    sysctl_unregister_oid(&sysctl__kern_ecfan);
    if (gEcLock) {
        IOLockFree(gEcLock);
        gEcLock = nullptr;
    }
    IOService::stop(provider);
}

extern "C" {
static kern_return_t ecfan_kmod_start(kmod_info_t *ki, void *d) { return KERN_SUCCESS; }
static kern_return_t ecfan_kmod_stop(kmod_info_t *ki, void *d) { return KERN_SUCCESS; }
KMOD_EXPLICIT_DECL(ecfanpmio, "0.2", ecfan_kmod_start, ecfan_kmod_stop);
}
