// caps.m — Continuity Camera capability shim (macOS, hackintosh / non-T2 Macs)
//
// Problem
//   On Macs where VCHardwareSettingsMac reports the remote-camera capability bits as 0,
//   AVConference cannot build a rule collection for the remote camera and
//   -[AVCMediaStreamNegotiatorSettingsRemoteCamera initWithOptions:deviceRole:error:]
//   returns nil with "no _videoRuleCollections is created".
//   The Continuity Camera then never starts its video stream (iPhone shows the green
//   indicator but no frames arrive; after ~10 s the caller gets
//   `start stream failed ... Code=-536870186`).
//
// Fix
//   Swizzle the five capability getters to YES. The system then builds its own
//   VCVideoRuleCollectionsRemoteCameraMac; no rule table is forged.
//   Must be installed synchronously in the constructor (before AVConference
//   queries the settings), not on a delay.
//
// Build
//   clang -dynamiclib -fobjc-arc -framework Foundation -o caps.dylib caps.m
//
// Load
//   DYLD_INSERT_LIBRARIES=caps.dylib for ContinuityCaptureAgent (negotiation/provider)
//   and avconferenced (FaceTime capture). See install.sh.

#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <dlfcn.h>

static BOOL yesIMP(id self, SEL _cmd) { (void)self; (void)_cmd; return YES; }

static void installCaps(void) {
    dlopen("/System/Library/PrivateFrameworks/AVConference.framework/AVConference", RTLD_NOW);
    dlopen("/System/Library/PrivateFrameworks/CMContinuityCaptureCore.framework/CMContinuityCaptureCore", RTLD_NOW);

    Class hc = NSClassFromString(@"VCHardwareSettingsMac");
    if (!hc) return;

    const char *sels[] = {
        "isRemoteCameraSenderSupported",
        "canDoHEVC",
        "canDoHiDefEncoding",
        "isGVAEncoderAvailable",
        "supports1080pEncoding",
    };
    for (int i = 0; i < 5; i++) {
        SEL s = NSSelectorFromString([NSString stringWithUTF8String:sels[i]]);
        Method m = class_getInstanceMethod(hc, s);
        if (m) method_setImplementation(m, (IMP)yesIMP);
    }
}

__attribute__((constructor)) static void capsCtor(void) {
    installCaps();  // synchronous: must run before AVConference negotiates
}
