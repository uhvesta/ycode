#import <Cocoa/Cocoa.h>
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>
#include <mach/mach.h>
static double mb(void) { task_vm_info_data_t i; mach_msg_type_number_t n = TASK_VM_INFO_COUNT; task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&i, &n); return i.phys_footprint / 1e6; }
static id<MTLDevice> dev; static id<MTLCommandQueue> q; static CAMetalLayer *l; static NSWindow *w, *w2;
static void spin(double s) { NSDate *e = [NSDate dateWithTimeIntervalSinceNow:s]; while (e.timeIntervalSinceNow > 0) @autoreleasepool {
    NSEvent *ev = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:e inMode:NSDefaultRunLoopMode dequeue:YES]; if (ev) [NSApp sendEvent:ev]; } }
static void draw(int n, double gap) { for (int i = 0; i < n; i++) { @autoreleasepool {
    id<CAMetalDrawable> d = [l nextDrawable]; MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor renderPassDescriptor];
    p.colorAttachments[0].texture = d.texture; p.colorAttachments[0].loadAction = MTLLoadActionClear; p.colorAttachments[0].storeAction = MTLStoreActionStore;
    p.colorAttachments[0].clearColor = MTLClearColorMake((i % 7) / 7.0, 0.2, 0.3, 1);
    id<MTLCommandBuffer> c = [q commandBuffer]; [[c renderCommandEncoderWithDescriptor:p] endEncoding]; [c presentDrawable:d]; [c commit]; } spin(gap); } }
static void resize(void) { CGSize s = l.drawableSize; l.drawableSize = CGSizeMake(s.width - 1, s.height); l.drawableSize = s; }
static void watch(const char *what) { printf("%-34s", what); for (int i = 0; i < 5; i++) { printf(" %6.1f", mb()); fflush(stdout); spin(0.4); } printf("\n"); }
static void busy(void) { printf("%-34s", "  + full load"); draw(12, 0.03); printf(" %6.1f\n", mb()); }
int main(void) { @autoreleasepool {
    [NSApplication sharedApplication]; [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular]; [NSApp finishLaunching];
    dev = MTLCreateSystemDefaultDevice(); q = [dev newCommandQueue];
    w = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 1728, 1080) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    NSView *v = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 1728, 1080)]; l = [CAMetalLayer layer]; l.device = dev; l.pixelFormat = MTLPixelFormatBGRA8Unorm_sRGB; l.framebufferOnly = YES; l.contentsScale = 2; l.drawableSize = CGSizeMake(3456, 2160); l.maximumDrawableCount = 3;
    v.layer = l; v.wantsLayer = YES; w.contentView = v; [w makeKeyAndOrderFront:nil]; [NSApp activateIgnoringOtherApps:YES]; spin(1);
    printf("scale %g start %.1f\n", w.backingScaleFactor, mb());
    draw(1, .5); printf("one frame %.1f\n", mb()); busy(); watch("nothing");
    busy(); [CATransaction begin]; [CATransaction setDisableActions:YES]; resize(); [CATransaction commit]; watch("resize in a transaction (today)");
    l.opacity = 0.9999; [CATransaction flush]; watch("  then opacity"); l.opacity = 1; [CATransaction flush]; watch("  and back");
    busy(); [CATransaction begin]; resize(); l.opacity = 0.9999; [CATransaction commit]; watch("resize with opacity at once"); l.opacity = 1; [CATransaction flush]; watch("  and back");
    busy(); resize(); [CATransaction flush]; watch("resize and flush");
    l.maximumDrawableCount = 2; watch("  then two frames"); draw(1, .3); watch("  then one drawn");
    busy(); watch("two frames, nothing"); resize(); [CATransaction flush]; watch("two frames, resize"); draw(1, .3); watch("  then one drawn"); draw(1, .3); watch("  then another drawn");
    l.maximumDrawableCount = 3; busy(); resize(); w.contentView.needsDisplay = YES; [w displayIfNeeded]; watch("resize, display window");
    [w setAlphaValue:0.9999]; watch("  then window alpha"); [w setAlphaValue:1];
    busy(); w2 = [[NSWindow alloc] initWithContentRect:NSMakeRect(1000, 500, 60, 60) styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO]; w2.level = NSFloatingWindowLevel; [w2 orderFront:nil];
    resize(); [CATransaction flush]; printf("%-34s", "resize, another window moving"); for (int i = 0; i < 12; i++) { w2.backgroundColor = i % 2 ? NSColor.redColor : NSColor.blueColor; [w2 display]; [CATransaction flush]; spin(.15); if (i % 2) printf(" %6.1f", mb()); } printf("\n"); [w2 orderOut:nil];
    busy(); id<CAMetalDrawable> d = nil; resize(); [CATransaction flush]; [l removeAllAnimations]; [l setNeedsDisplay]; [CATransaction flush]; watch("resize, setNeedsDisplay"); (void)d;
    } return 0; }
