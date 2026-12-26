// surface_two_process [frames]: one process draws into a shared IOSurface, another locks it as soon as the drawing is scheduled and
// counts pixels that are not the final colour. A lock has to wait for the GPU work of every process, as on macOS.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <IOSurface/IOSurface.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <spawn.h>
#include <unistd.h>
#include <sys/wait.h>
extern char **environ;
enum { W = 1200, H = 800, PASSES = 60 };
static int reader(IOSurfaceID surfaceID) {
    IOSurfaceRef s = IOSurfaceLookup(surfaceID); if (!s) { fprintf(stderr, "no surface %u\n", surfaceID); return 1; }
    unsigned want; long wrong = 0, bad = 0, n = 0;
    while (read(0, &want, 4) == 4) {
        IOSurfaceLock(s, kIOSurfaceLockReadOnly, NULL); long before = wrong;
        const char *base = IOSurfaceGetBaseAddress(s); size_t row = IOSurfaceGetBytesPerRow(s);
        for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) wrong += ((const unsigned *) (base + y * row))[x] != want;
        IOSurfaceUnlock(s, kIOSurfaceLockReadOnly, NULL); n++; bad += wrong != before;
        write(1, "k", 1);
    }
    fprintf(stderr, "%s: %ld wrong pixels, %ld of %ld frames\n", wrong || !n ? "FAIL" : "PASS", wrong, bad, n);
    return wrong || !n;
}
int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc > 2 && !strcmp(argv[1], "read")) return reader(atoi(argv[2]));
        int frames = argc > 1 ? atoi(argv[1]) : 100;
        id<MTLDevice> device = MTLCreateSystemDefaultDevice(); if (!device) return 77;
        id<MTLCommandQueue> queue = [device newCommandQueue];
        IOSurfaceRef s = IOSurfaceCreate((CFDictionaryRef) @{ (id) kIOSurfaceWidth: @(W), (id) kIOSurfaceHeight: @(H), (id) kIOSurfaceBytesPerElement: @4, (id) kIOSurfacePixelFormat: @((unsigned) 'BGRA'), (id) kIOSurfaceIsGlobal: @YES });
        MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat: MTLPixelFormatBGRA8Unorm width: W height: H mipmapped: NO];
        d.usage = MTLTextureUsageRenderTarget;
        id<MTLTexture> t = [device newTextureWithDescriptor: d iosurface: s plane: 0]; if (!t) { printf("no texture\n"); return 1; }
        int to[2], from[2]; pipe(to); pipe(from); char id_[16]; snprintf(id_, 16, "%u", IOSurfaceGetID(s));
        posix_spawn_file_actions_t a; posix_spawn_file_actions_init(&a);
        posix_spawn_file_actions_adddup2(&a, to[0], 0); posix_spawn_file_actions_adddup2(&a, from[1], 1);
        posix_spawn_file_actions_addclose(&a, to[1]); posix_spawn_file_actions_addclose(&a, from[0]);
        char *args[] = { argv[0], "read", id_, NULL }; pid_t child; if (posix_spawn(&child, argv[0], &a, NULL, args, environ)) { printf("no child\n"); return 1; }
        close(to[0]); close(from[1]);
        for (int f = 0; f < frames; f++) @autoreleasepool {
            unsigned v = (f * 37 + 11) & 255; id<MTLCommandBuffer> b = [queue commandBuffer];
            for (int k = 0; k <= PASSES; k++) {
                double c = k == PASSES ? v / 255.0 : ((v + 100 + k) & 255) / 255.0;
                MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor renderPassDescriptor];
                p.colorAttachments[0].texture = t; p.colorAttachments[0].loadAction = MTLLoadActionClear; p.colorAttachments[0].storeAction = MTLStoreActionStore;
                p.colorAttachments[0].clearColor = MTLClearColorMake(c, c, c, 1); [[b renderCommandEncoderWithDescriptor: p] endEncoding];
            }
            [b commit]; [b waitUntilScheduled];
            unsigned want = 0xff000000u | v << 16 | v << 8 | v; char k; write(to[1], &want, 4); if (read(from[0], &k, 1) != 1) break;
            [b waitUntilCompleted];
        }
        close(to[1]); int status = 1; waitpid(child, &status, 0); return WIFEXITED(status) ? WEXITSTATUS(status) : 1;
    }
}
