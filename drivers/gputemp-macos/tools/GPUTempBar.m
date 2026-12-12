// GPUTempBar —— 菜单栏显示 GPU 温度（读 GPUTemp 发布的 SMC 键 TG0D / TG0P）
#import <Cocoa/Cocoa.h>
#import <IOKit/IOKitLib.h>

typedef struct {
    unsigned key; unsigned char pad1[24]; unsigned dataSize; unsigned dataType;
    unsigned char dataAttributes; unsigned char pad2[3]; char result; char status;
    char data8; unsigned char pad3[1]; unsigned data32; unsigned char bytes[32];
} keydata_t;
enum { kSMCHandleYPCEvent = 2, kSMCGetKeyInfo = 9, kSMCReadKey = 5 };

static io_connect_t gConn = 0;

static int smcOpen(void) {
    io_service_t svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!svc) return 0;
    kern_return_t kr = IOServiceOpen(svc, mach_task_self(), 0, &gConn);
    IOObjectRelease(svc);
    return kr == KERN_SUCCESS;
}

static double smcTemp(const char *k) {
    if (strlen(k) != 4 || !gConn) return -1;
    unsigned key = ((unsigned char)k[0] << 24) | ((unsigned char)k[1] << 16) |
                   ((unsigned char)k[2] << 8) | (unsigned char)k[3];
    keydata_t in, out; size_t sz;
    memset(&in, 0, sizeof(in)); memset(&out, 0, sizeof(out));
    in.key = key; in.data8 = kSMCGetKeyInfo; sz = sizeof(out);
    if (IOConnectCallStructMethod(gConn, kSMCHandleYPCEvent, &in, sizeof(in), &out, &sz) != KERN_SUCCESS || out.result != 0)
        return -1;
    unsigned size = out.dataSize, type = out.dataType;
    keydata_t rd; memset(&rd, 0, sizeof(rd)); memset(&out, 0, sizeof(out));
    rd.key = key; rd.dataSize = size; rd.data8 = kSMCReadKey; sz = sizeof(out);
    if (IOConnectCallStructMethod(gConn, kSMCHandleYPCEvent, &rd, sizeof(rd), &out, &sz) != KERN_SUCCESS || out.result != 0)
        return -1;
    if (type == 0x73703738 && size >= 2) {           /* sp78 */
        int whole = (signed char)out.bytes[0];
        return whole + out.bytes[1] / 256.0;
    }
    return -1;
}

@interface AppDelegate : NSObject <NSApplicationDelegate>
@property (strong) NSStatusItem *item;
@property (strong) NSTimer *timer;
@end

@implementation AppDelegate
- (void)applicationDidFinishLaunching:(NSNotification *)n {
    if (!smcOpen()) { NSLog(@"找不到 AppleSMC"); }
    self.item = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
    self.item.button.font = [NSFont monospacedDigitSystemFontOfSize:11 weight:NSFontWeightRegular];
    NSMenu *menu = [[NSMenu alloc] init];
    [menu addItemWithTitle:@"GPUTempBar" action:nil keyEquivalent:@""];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItemWithTitle:@"退出" action:@selector(quit) keyEquivalent:@"q"].target = self;
    self.item.menu = menu;
    [self tick];
    self.timer = [NSTimer scheduledTimerWithTimeInterval:2.0 target:self selector:@selector(tick) userInfo:nil repeats:YES];
}

- (void)tick {
    double edge = smcTemp("TG0D"), hot = smcTemp("TG0P");
    if (edge < 0 && hot < 0) {
        self.item.button.title = @"GPU --";
        return;
    }
    if (edge < 0) edge = hot;
    if (hot < 0) hot = edge;
    self.item.button.title = [NSString stringWithFormat:@"%.0f/%.0f°", edge, hot];
    self.item.button.toolTip = [NSString stringWithFormat:@"GPU edge %.1f °C  /  hotspot %.1f °C", edge, hot];
}

- (void)quit { [NSApp terminate:nil]; }
@end

int main(void) {
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
        AppDelegate *d = [[AppDelegate alloc] init];
        app.delegate = d;
        [app run];
    }
    return 0;
}
