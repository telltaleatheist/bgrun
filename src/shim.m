// bgrun shim: injected with DYLD_INSERT_LIBRARIES into a test run. Test-only.
// Keeps the program's window in the background (never frontmost, never key, never fullscreen)
// and counts or blocks audio output.
#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#import <AudioToolbox/AudioToolbox.h>
#import <CoreAudio/CoreAudio.h>
#import <objc/runtime.h>
#include <stdio.h>
#include <stdlib.h>

static int g_allow_sound;
static int g_w = 960, g_h = 600;
static FILE *g_log;
static int g_audio_calls, g_audio_blocked;

static void blog(const char *what) {
    if (!g_log) return;
    fprintf(g_log, "shim: %s\n", what);
    fflush(g_log);
}

static void swap(Class c, SEL s, IMP imp) {
    Method m = class_getInstanceMethod(c, s);
    if (!m) return;
    method_setImplementation(m, imp);
}

// Replacement: do nothing, log it.

static void blocked_activate(id self, SEL _c) { blog("blocked activate"); }
static void blocked_activate1(id self, SEL _c, BOOL b) { blog("blocked activateIgnoringOtherApps:"); }
static void blocked_activate_opts(id self, SEL _c, NSUInteger o) { blog("blocked activateWithOptions:"); }
static BOOL blocked_activate_opts_bool(id self, SEL _c, NSUInteger o) { blog("blocked activateWithOptions:"); return NO; }
static void blocked_void_id(id self, SEL _c, id x) { blog("blocked toggleFullScreen:/presentation"); }
static void blocked_pres(id self, SEL _c, NSUInteger o) { blog("blocked setPresentationOptions:"); }
static void blocked_front_regardless(id self, SEL _c) { blog("orderFrontRegardless -> orderFront"); [(NSWindow *)self orderFront:nil]; }
static void blocked_make_key(id self, SEL _c) { blog("blocked makeKeyWindow"); }
static void make_key_and_front(id self, SEL _c, id sender) { blog("makeKeyAndOrderFront -> orderFront"); [(NSWindow *)self orderFront:nil]; }
static BOOL no_key(id self, SEL _c) { return NO; }

static NSApplicationActivationPolicy (*orig_setpol)(id, SEL, NSApplicationActivationPolicy);
static BOOL setpol(id self, SEL _c, NSApplicationActivationPolicy p) {
    blog("setActivationPolicy -> accessory");
    return ((BOOL (*)(id, SEL, NSApplicationActivationPolicy))orig_setpol)(self, _c, NSApplicationActivationPolicyAccessory);
}

static void (*orig_setmask)(id, SEL, NSWindowStyleMask);
static void setmask(id self, SEL _c, NSWindowStyleMask m) {
    if (m & NSWindowStyleMaskFullScreen) blog("stripped fullscreen style bit");
    orig_setmask(self, _c, m & ~NSWindowStyleMaskFullScreen);
}

static void (*orig_setlevel)(id, SEL, NSInteger);
static void setlevel(id self, SEL _c, NSInteger l) {
    if (l != NSNormalWindowLevel) blog("window level forced to normal");
    orig_setlevel(self, _c, NSNormalWindowLevel);
}

static id (*orig_init)(id, SEL, NSRect, NSWindowStyleMask, NSBackingStoreType, BOOL);
static id window_init(id self, SEL _c, NSRect r, NSWindowStyleMask m, NSBackingStoreType b, BOOL d) {
    Class k = object_getClass(self);
    class_replaceMethod(k, @selector(canBecomeKeyWindow), (IMP)no_key, "c@:");
    class_replaceMethod(k, @selector(canBecomeMainWindow), (IMP)no_key, "c@:");
    blog("window made unable to become key or main");
    return orig_init(self, _c, r, m, b, d);
}

static NSRect clamp(NSWindow *w, NSRect r) {
    NSScreen *s = w.screen ?: NSScreen.mainScreen;
    if (s && r.size.width >= s.frame.size.width - 1 && r.size.height >= s.frame.size.height - 1) {
        blog("fullscreen-size frame clamped");
        r.size = NSMakeSize(g_w, g_h);
        r.origin = NSMakePoint(s.frame.origin.x + 60, s.frame.origin.y + 60);
    }
    return r;
}
static void (*orig_setframe)(id, SEL, NSRect, BOOL);
static void setframe(id self, SEL _c, NSRect r, BOOL d) { orig_setframe(self, _c, clamp(self, r), d); }
static void (*orig_setframe_anim)(id, SEL, NSRect, BOOL, BOOL);
static void setframe_anim(id self, SEL _c, NSRect r, BOOL d, BOOL a) { orig_setframe_anim(self, _c, clamp(self, r), d, NO); }

static void count_audio(const char *w) {
    g_audio_calls++;
    if (!g_allow_sound) g_audio_blocked++;
    if (g_log) { fprintf(g_log, "audio: %s called (%s)\n", w, g_allow_sound ? "allowed" : "blocked"); fflush(g_log); }
}

// DYLD interposing for audio start and display capture.
static OSStatus my_AudioOutputUnitStart(AudioUnit u) { count_audio("AudioOutputUnitStart"); return g_allow_sound ? AudioOutputUnitStart(u) : 0; }
static OSStatus my_AudioDeviceStart(AudioObjectID d, AudioDeviceIOProc p) { count_audio("AudioDeviceStart"); return g_allow_sound ? AudioDeviceStart(d, p) : 0; }
static OSStatus my_AudioDeviceStartAtTime(AudioObjectID d, AudioDeviceIOProc p, AudioTimeStamp *t, UInt32 f) { count_audio("AudioDeviceStartAtTime"); return g_allow_sound ? AudioDeviceStartAtTime(d, p, t, f) : 0; }
static OSStatus my_AudioQueueStart(AudioQueueRef q, const AudioTimeStamp *t) { count_audio("AudioQueueStart"); return g_allow_sound ? AudioQueueStart(q, t) : 0; }
static CGError my_CGDisplayCapture(CGDirectDisplayID d) { blog("blocked CGDisplayCapture"); return kCGErrorSuccess; }
static CGError my_CGCaptureAllDisplays(void) { blog("blocked CGCaptureAllDisplays"); return kCGErrorSuccess; }
static CGError my_CGDisplayRelease(CGDirectDisplayID d) { return kCGErrorSuccess; }
static CGError my_CGReleaseAllDisplays(void) { return kCGErrorSuccess; }
static CGError my_CGDisplaySwitchToMode(CGDirectDisplayID d, CFDictionaryRef m) { blog("blocked CGDisplaySwitchToMode"); return kCGErrorSuccess; }
static CGError my_CGDisplaySetDisplayMode(CGDirectDisplayID d, CGDisplayModeRef m, CFDictionaryRef o) { blog("blocked CGDisplaySetDisplayMode"); return kCGErrorSuccess; }
static CGError my_CGSetDisplayTransferByTable(CGDirectDisplayID d, uint32_t n, const CGGammaValue *r, const CGGammaValue *g, const CGGammaValue *b) { blog("blocked CGSetDisplayTransferByTable"); return kCGErrorSuccess; }

#define INTERPOSE(rep, orig) \
    __attribute__((used)) static struct { const void *r; const void *o; } _ip_##rep \
    __attribute__((section("__DATA,__interpose"))) = { (const void *)(unsigned long)&rep, (const void *)(unsigned long)&orig }
INTERPOSE(my_AudioOutputUnitStart, AudioOutputUnitStart);
INTERPOSE(my_AudioDeviceStart, AudioDeviceStart);
INTERPOSE(my_AudioDeviceStartAtTime, AudioDeviceStartAtTime);
INTERPOSE(my_AudioQueueStart, AudioQueueStart);
INTERPOSE(my_CGDisplayCapture, CGDisplayCapture);
INTERPOSE(my_CGCaptureAllDisplays, CGCaptureAllDisplays);
INTERPOSE(my_CGDisplayRelease, CGDisplayRelease);
INTERPOSE(my_CGReleaseAllDisplays, CGReleaseAllDisplays);
INTERPOSE(my_CGDisplaySwitchToMode, CGDisplaySwitchToMode);
INTERPOSE(my_CGDisplaySetDisplayMode, CGDisplaySetDisplayMode);
INTERPOSE(my_CGSetDisplayTransferByTable, CGSetDisplayTransferByTable);

static void my_exit(int c) { if (g_log) { fprintf(g_log, "exit: %d\n", c); fflush(g_log); } exit(c); }
INTERPOSE(my_exit, exit);

__attribute__((destructor)) static void bye(void) {
    if (g_log) { fprintf(g_log, "audio: summary calls=%d blocked=%d\n", g_audio_calls, g_audio_blocked); fclose(g_log); g_log = NULL; }
}

__attribute__((constructor)) static void init(void) {
    const char *lp = getenv("BGRUN_LOG");
    if (lp) g_log = fopen(lp, "a");
    g_allow_sound = getenv("BGRUN_ALLOW_SOUND") != NULL;
    const char *sz = getenv("BGRUN_SIZE");
    if (sz) sscanf(sz, "%dx%d", &g_w, &g_h);
    if (!g_allow_sound) setenv("SDL_AUDIO_DRIVER", "dummy", 1);
    setenv("SDL_VIDEO_MAC_FULLSCREEN_SPACES", "0", 1);
    setenv("SDL_HINT_WINDOW_ACTIVATE_WHEN_SHOWN", "0", 1);
    setenv("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0", 1);

    Class app = [NSApplication class];
    Method m;
    if (!getenv("BGRUN_BREAK_ACTIVATION")) {  // test seam: leaves activation alone so run_checks can prove it catches a focus steal
        swap(app, @selector(activateIgnoringOtherApps:), (IMP)blocked_activate1);
        swap(app, @selector(activate), (IMP)blocked_activate);
        swap(app, @selector(activateWithOptions:), (IMP)blocked_activate_opts);
        swap(app, @selector(setPresentationOptions:), (IMP)blocked_pres);
        m = class_getInstanceMethod(app, @selector(setActivationPolicy:));
        orig_setpol = (void *)method_getImplementation(m);
        method_setImplementation(m, (IMP)setpol);
        swap([NSRunningApplication class], @selector(activateWithOptions:), (IMP)blocked_activate_opts_bool);
    }

    Class win = [NSWindow class];
    swap(win, @selector(makeKeyAndOrderFront:), (IMP)make_key_and_front);
    swap(win, @selector(makeKeyWindow), (IMP)blocked_make_key);
    swap(win, @selector(orderFrontRegardless), (IMP)blocked_front_regardless);
    swap(win, @selector(toggleFullScreen:), (IMP)blocked_void_id);
    swap(win, @selector(enterFullScreenMode:withOptions:), (IMP)blocked_void_id);
    m = class_getInstanceMethod(win, @selector(setStyleMask:)); orig_setmask = (void *)method_getImplementation(m); method_setImplementation(m, (IMP)setmask);
    m = class_getInstanceMethod(win, @selector(setLevel:)); orig_setlevel = (void *)method_getImplementation(m); method_setImplementation(m, (IMP)setlevel);
    m = class_getInstanceMethod(win, @selector(setFrame:display:)); orig_setframe = (void *)method_getImplementation(m); method_setImplementation(m, (IMP)setframe);
    m = class_getInstanceMethod(win, @selector(setFrame:display:animate:)); orig_setframe_anim = (void *)method_getImplementation(m); method_setImplementation(m, (IMP)setframe_anim);
    m = class_getInstanceMethod(win, @selector(initWithContentRect:styleMask:backing:defer:)); orig_init = (void *)method_getImplementation(m); method_setImplementation(m, (IMP)window_init);
    blog("shim loaded");
}
