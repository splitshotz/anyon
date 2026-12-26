// surface_cpu_to_gpu [frames]: the CPU fills an IOSurface under a lock, the GPU copies it, and the copy is compared: once
// through a Metal texture and once through an OpenGL one. Prints the wrong pixels of each; exits 1 when there are any.
#define GL_GLEXT_PROTOTYPES 1
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <IOSurface/IOSurface.h>
#import <OpenGL/OpenGL.h>
#import <OpenGL/CGLIOSurface.h>
#import <OpenGL/gl.h>
#import <OpenGL/glext.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
enum { W = 1200, H = 800 };
static unsigned pixel(int f, int x, int y) { return 0xff000000u | ((unsigned) (f * 2654435761u + y * 40503u + x / 16) & 0xffffff); }
static void fill(IOSurfaceRef s, int f) {
    static unsigned line[W]; IOSurfaceLock(s, 0, NULL); char *b = IOSurfaceGetBaseAddress(s); size_t row = IOSurfaceGetBytesPerRow(s);
    for (int y = 0; y < H; y++) { for (int x = 0; x < W; x++) line[x] = pixel(f, x, y); memcpy(b + y * row, line, sizeof line); }
    IOSurfaceUnlock(s, 0, NULL);
}
static long wrong(const unsigned *p, int f, const char *what) {
    static int shown; long n = 0;
    for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) if (p[y * W + x] != pixel(f, x, y)) { if (!n && shown++ < 4) printf("%s frame %d: first wrong pixel x %d y %d\n", what, f, x, y); n++; }
    return n;
}
int main(int argc, char **argv) {
    @autoreleasepool {
        int frames = argc > 1 ? atoi(argv[1]) : 150; long bad[3] = {0}, badFrames[3] = {0}; int rebind = argc <= 2; // a second argument: the texture stays bound
        NSDictionary *props = @{ (id) kIOSurfaceWidth: @(W), (id) kIOSurfaceHeight: @(H), (id) kIOSurfaceBytesPerElement: @4, (id) kIOSurfacePixelFormat: @((unsigned) 'BGRA') };
        IOSurfaceRef a = IOSurfaceCreate((CFDictionaryRef) props), b = IOSurfaceCreate((CFDictionaryRef) props);
        id<MTLDevice> device = MTLCreateSystemDefaultDevice();
        if (device) {
            id<MTLCommandQueue> queue = [device newCommandQueue];
            MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat: MTLPixelFormatBGRA8Unorm width: W height: H mipmapped: NO];
            d.usage = MTLTextureUsageShaderRead; id<MTLTexture> t = [device newTextureWithDescriptor: d iosurface: a plane: 0];
            id<MTLBuffer> out = [device newBufferWithLength: W * H * 4 options: MTLResourceStorageModeShared];
            for (int f = 0; f < frames; f++) @autoreleasepool {
                fill(a, f); id<MTLCommandBuffer> c = [queue commandBuffer]; id<MTLBlitCommandEncoder> e = [c blitCommandEncoder];
                [e copyFromTexture: t sourceSlice: 0 sourceLevel: 0 sourceOrigin: MTLOriginMake(0, 0, 0) sourceSize: MTLSizeMake(W, H, 1) toBuffer: out destinationOffset: 0 destinationBytesPerRow: W * 4 destinationBytesPerImage: W * H * 4];
                [e endEncoding]; [c commit]; [c waitUntilCompleted]; long n = wrong(out.contents, f, "Metal"); bad[0] += n; badFrames[0] += n != 0;
            }
        } else printf("no Metal device\n");
        CGLPixelFormatAttribute attributes[] = { kCGLPFAAccelerated, 0 }; CGLPixelFormatObj format; GLint count; CGLContextObj gl = NULL;
        CGLChoosePixelFormat(attributes, &format, &count); if (format) CGLCreateContext(format, NULL, &gl);
        if (gl) {
            CGLSetCurrentContext(gl); printf("OpenGL renderer: %s\n", glGetString(GL_RENDERER)); GLuint tex, fbo; unsigned *out = malloc(W * H * 4);
            glGenTextures(1, &tex); glBindTexture(GL_TEXTURE_2D, tex); glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
            fill(b, 9999); CGLError error = CGLTexImageIOSurface2D(gl, GL_TEXTURE_2D, GL_RGBA8, W, H, GL_BGRA, GL_UNSIGNED_INT_8_8_8_8_REV, b, 0);
            if (error) printf("CGLTexImageIOSurface2D: %d\n", error);
            glGenFramebuffersEXT(1, &fbo); glBindFramebufferEXT(GL_FRAMEBUFFER_EXT, fbo); glFramebufferTexture2DEXT(GL_FRAMEBUFFER_EXT, GL_COLOR_ATTACHMENT0_EXT, GL_TEXTURE_2D, tex, 0);
            for (int f = 0; f < frames; f++) {
                fill(b, f); glBindTexture(GL_TEXTURE_2D, tex);
                glReadPixels(0, 0, W, H, GL_BGRA, GL_UNSIGNED_INT_8_8_8_8_REV, out); long n = wrong(out, f, "OpenGL"); bad[1] += n; badFrames[1] += n != 0;
            }
            // The same drawn as a texture, twice a frame, as a compositor does: the GPU's texture cache holds the last contents.
            GLuint target, drawn; glGenTextures(1, &target); glBindTexture(GL_TEXTURE_2D, target); glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
            glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, W, H, 0, GL_BGRA, GL_UNSIGNED_INT_8_8_8_8_REV, NULL);
            glGenFramebuffers(1, &drawn); glBindFramebuffer(GL_FRAMEBUFFER, drawn); glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, target, 0);
            glViewport(0, 0, W, H); glEnable(GL_TEXTURE_2D); glTexEnvi(GL_TEXTURE_ENV, GL_TEXTURE_ENV_MODE, GL_REPLACE); glBindTexture(GL_TEXTURE_2D, tex); glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
            for (int f = 0; f < frames; f++) {
                fill(b, f); if (rebind) { glBindTexture(GL_TEXTURE_2D, 0); glBindTexture(GL_TEXTURE_2D, tex); }
                for (int k = 0; k < 2; k++) { glBegin(GL_QUADS); glTexCoord2f(0, 0); glVertex2f(-1, -1); glTexCoord2f(1, 0); glVertex2f(1, -1); glTexCoord2f(1, 1); glVertex2f(1, 1); glTexCoord2f(0, 1); glVertex2f(-1, 1); glEnd(); }
                glReadPixels(0, 0, W, H, GL_BGRA, GL_UNSIGNED_INT_8_8_8_8_REV, out); long n = wrong(out, f, "OpenGL drawing"); bad[2] += n; badFrames[2] += n != 0;
            }
        } else printf("no OpenGL context\n");
        for (int i = 0; i < 3; i++) printf("%s %s: %ld wrong pixels, %ld of %d frames\n", bad[i] ? "FAIL" : "PASS", (const char *[]) { "Metal", "OpenGL copy", "OpenGL drawing" }[i], bad[i], badFrames[i], frames);
        return bad[0] || bad[1] || bad[2];
    }
}
