// surface_coherency [frames]: the GPU fills an IOSurface with a new colour each frame, the CPU locks it and counts pixels that
// do not have that colour. With a second argument the CPU does not wait for the GPU itself; the lock has to. Prints the wrong pixels, the runs they come in, and exits 1 when there are any.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <IOSurface/IOSurface.h>
#include <stdio.h>
#include <stdlib.h>
int main(int argc, char **argv) {
    @autoreleasepool {
        enum { W = 1200, H = 800 };
        int frames = argc > 1 ? atoi(argv[1]) : 300;
        int wait = argc <= 2; // a second argument: only wait until scheduled, so the lock has to wait for the GPU
        id<MTLDevice> device = MTLCreateSystemDefaultDevice(); if (!device) return 77;
        id<MTLCommandQueue> queue = [device newCommandQueue];
        IOSurfaceRef s[3]; id<MTLTexture> t[3];
        MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat: MTLPixelFormatBGRA8Unorm width: W height: H mipmapped: NO];
        d.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
        for (int i = 0; i < 3; i++) {
            s[i] = IOSurfaceCreate((CFDictionaryRef) @{ (id) kIOSurfaceWidth: @(W), (id) kIOSurfaceHeight: @(H), (id) kIOSurfaceBytesPerElement: @4, (id) kIOSurfacePixelFormat: @((unsigned) 'BGRA') });
            t[i] = [device newTextureWithDescriptor: d iosurface: s[i] plane: 0];
            if (!t[i]) { printf("no texture for the surface\n"); return 1; }
        }
        long wrong = 0, runs = 0, badFrames = 0; int shown = 0;
        for (int f = 0; f < frames; f++) @autoreleasepool {
            int i = f % 3; unsigned v = (f * 37 + 11) & 255;
            MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor renderPassDescriptor];
            p.colorAttachments[0].texture = t[i]; p.colorAttachments[0].loadAction = MTLLoadActionClear; p.colorAttachments[0].storeAction = MTLStoreActionStore;
            p.colorAttachments[0].clearColor = MTLClearColorMake(v / 255.0, v / 255.0, v / 255.0, 1);
            id<MTLCommandBuffer> b = [queue commandBuffer]; [[b renderCommandEncoderWithDescriptor: p] endEncoding]; [b commit]; if (wait) [b waitUntilCompleted]; else [b waitUntilScheduled];
            unsigned want = 0xff000000u | v << 16 | v << 8 | v; long before = wrong;
            IOSurfaceLock(s[i], kIOSurfaceLockReadOnly, NULL);
            const char *base = IOSurfaceGetBaseAddress(s[i]); size_t row = IOSurfaceGetBytesPerRow(s[i]);
            for (int y = 0; y < H; y++) { const unsigned *px = (const unsigned *) (base + y * row); int run = 0;
                for (int x = 0; x <= W; x++) {
                    if (x < W && px[x] != want) { run++; wrong++; }
                    else if (run) { runs++; if (shown++ < 4) printf("frame %d: %d wrong pixels at x %d y %d (address %% 64 = %d): %08x, not %08x\n", f, run, x - run, y, (int) ((size_t) (px + x - run) % 64), px[x - run], want); run = 0; }
                } }
            IOSurfaceUnlock(s[i], kIOSurfaceLockReadOnly, NULL);
            badFrames += wrong != before;
        }
        printf("%s: %ld wrong pixels in %ld runs, %ld of %d frames\n", wrong ? "FAIL" : "PASS", wrong, runs, badFrames, frames);
        return wrong != 0;
    }
}
