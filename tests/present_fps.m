// present_fps [seconds] [width height]: how many frames a second reach the screen from a CAMetalLayer, with and without
// vsync, from the main thread and from a render thread, with frame time percentiles and the CPU time a frame costs.
#import <AppKit/AppKit.h>
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#import <QuartzCore/CABase.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/resource.h>
static int cmp(const void *a, const void *b) { double x = *(double *) a, y = *(double *) b; return x < y ? -1 : x > y; }
static double cpu(void) { struct rusage u; getrusage(RUSAGE_SELF, &u); return u.ru_utime.tv_sec + u.ru_stime.tv_sec + (u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1e6; }
static double t[200000];
static void run(CAMetalLayer *layer, id<MTLCommandQueue> queue, double seconds, const char *name, void (^pump)(void)) {
    int n = 0, nil_ = 0; double start = CACurrentMediaTime(), last = start, c0 = cpu();
    while (last - start < seconds && n < 200000) @autoreleasepool {
        pump();
        id<CAMetalDrawable> d = [layer nextDrawable];
        if (!d) { nil_++; last = CACurrentMediaTime(); continue; }
        MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor renderPassDescriptor];
        p.colorAttachments[0].texture = d.texture; p.colorAttachments[0].loadAction = MTLLoadActionClear;
        p.colorAttachments[0].storeAction = MTLStoreActionStore; p.colorAttachments[0].clearColor = MTLClearColorMake(n % 60 / 60.0, .5, .9, 1);
        id<MTLCommandBuffer> b = [queue commandBuffer]; [[b renderCommandEncoderWithDescriptor: p] endEncoding];
        [b presentDrawable: d]; [b commit];
        double now = CACurrentMediaTime(); t[n++] = now - last; last = now;
    }
    double c = cpu() - c0; qsort(t, n, sizeof *t, cmp);
    printf("%-26s %7.0f fps  median %6.2f ms  99%% %6.2f ms  worst %6.2f ms  cpu/frame %.3f ms  refused %d\n", name, n / (last - start), t[n / 2] * 1e3, t[n * 99 / 100] * 1e3, t[n - 1] * 1e3, c / n * 1e3, nil_);
    fflush(stdout);
}
int main(int argc, char **argv) {
    @autoreleasepool {
        double s = argc > 1 ? atof(argv[1]) : 2; int w = argc > 3 ? atoi(argv[2]) : 1280, h = argc > 3 ? atoi(argv[3]) : 720;
        id<MTLDevice> device = MTLCreateSystemDefaultDevice(); [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect: NSMakeRect(0, 0, w, h) styleMask: NSWindowStyleMaskBorderless backing: NSBackingStoreBuffered defer: NO];
        NSView *view = [[NSView alloc] initWithFrame: NSMakeRect(0, 0, w, h)]; CAMetalLayer *layer = [CAMetalLayer layer];
        layer.device = device; layer.pixelFormat = MTLPixelFormatBGRA8Unorm; layer.drawableSize = CGSizeMake(w, h);
        [view setLayer: layer]; [view setWantsLayer: YES]; [window setContentView: view]; [window makeKeyAndOrderFront: nil];
        void (^pump)(void) = ^{ NSEvent *e; while ((e = [NSApp nextEventMatchingMask: NSEventMaskAny untilDate: [NSDate distantPast] inMode: NSDefaultRunLoopMode dequeue: YES])) [NSApp sendEvent: e]; };
        [[NSRunLoop currentRunLoop] runUntilDate: [NSDate dateWithTimeIntervalSinceNow: .5]];
        id<MTLCommandQueue> queue = [device newCommandQueue];
        printf("layer presents through a swapchain: %s\n", [layer respondsToSelector: @selector(presentsThroughSwapchain)] ? ([(id) layer performSelector: @selector(presentsThroughSwapchain)] ? "yes" : "no") : "unknown");
        for (int sync = 1; sync >= 0; sync--) {
            layer.displaySyncEnabled = sync; [[NSRunLoop currentRunLoop] runUntilDate: [NSDate dateWithTimeIntervalSinceNow: .2]];
            run(layer, queue, s, sync ? "main thread, vsync" : "main thread, no vsync", pump);
            __block BOOL done = NO; const char *n = sync ? "render thread, vsync" : "render thread, no vsync";
            [NSThread detachNewThreadWithBlock: ^{ run(layer, queue, s, n, ^{}); done = YES; }];
            while (!done) [[NSRunLoop currentRunLoop] runUntilDate: [NSDate dateWithTimeIntervalSinceNow: .01]];
        }
        id<CAMetalDrawable> d = [layer nextDrawable]; printf("drawable class %s\n", d ? object_getClassName(d) : "nil");
    }
    return 0;
}
