// color_constant: a fragment output whose [[color(c)]] index is computed from a function constant (Unity 6) reaches the
// attachment the constant says, for two values of it, and a function that cannot be translated leaves the others usable.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <stdio.h>
static NSString *source = @"#include <metal_stdlib>\nusing namespace metal;\n"
    "constant uint m [[function_constant(1)]]; constant const uint c0 = (m >> 0) & 0xF; constant const uint c1 = (m >> 4) & 0xF;\n"
    "struct O { float4 a [[color(c0)]]; float4 b [[color(c1)]]; };\n"
    "vertex float4 v(uint i [[vertex_id]]) { return float4(i == 1 ? 3 : -1, i == 2 ? 3 : -1, 0, 1); }\n"
    "fragment O f() { return { float4(1, 0, 0, 1), float4(0, 1, 0, 1) }; }\n"
    "static uint refused(thread uint *p) { thread auto *q = p; return *q; }\n"
    "kernel void unsupported(device uint *o [[buffer(0)]]) { uint x = 1; o[0] = refused(&x); }\n";
int main(void) {
    @autoreleasepool {
        id<MTLDevice> d = MTLCreateSystemDefaultDevice(); NSError *e = nil; int bad = 0;
        id<MTLLibrary> l = [d newLibraryWithSource: source options: nil error: &e];
        if (!l) { printf("FAIL: library: %s\n", e.description.UTF8String); return 1; }
        id<MTLFunction> plain = [l newFunctionWithName: @"f"];
        if (![plain.functionConstantsDictionary objectForKey: @"m"]) { printf("FAIL: the constant is not listed\n"); bad = 1; }
        for (unsigned t = 0; t < 2; t++) {
            unsigned mask = t ? 0x02 : 0x20;   // a goes to 0 and b to 2, then the reverse
            MTLFunctionConstantValues *v = [MTLFunctionConstantValues new]; [v setConstantValue: &mask type: MTLDataTypeUInt atIndex: 1];
            id<MTLFunction> f = [l newFunctionWithName: @"f" constantValues: v error: &e];
            if (!f) { printf("FAIL: function: %s\n", e.description.UTF8String); return 1; }
            MTLRenderPipelineDescriptor *p = [MTLRenderPipelineDescriptor new]; p.vertexFunction = [l newFunctionWithName: @"v"]; p.fragmentFunction = f;
            MTLRenderPassDescriptor *r = [MTLRenderPassDescriptor renderPassDescriptor]; id<MTLTexture> x[3];
            for (int i = 0; i < 3; i++) {
                MTLTextureDescriptor *q = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat: MTLPixelFormatRGBA8Unorm width: 8 height: 8 mipmapped: NO];
                q.usage = MTLTextureUsageRenderTarget; q.storageMode = MTLStorageModeManaged; x[i] = [d newTextureWithDescriptor: q];
                p.colorAttachments[i].pixelFormat = q.pixelFormat; r.colorAttachments[i].texture = x[i]; r.colorAttachments[i].loadAction = MTLLoadActionClear;
                r.colorAttachments[i].clearColor = MTLClearColorMake(0, 0, 1, 1); if (i == 1) p.colorAttachments[i].writeMask = MTLColorWriteMaskNone;
            }
            id<MTLRenderPipelineState> s = [d newRenderPipelineStateWithDescriptor: p error: &e];
            if (!s) { printf("FAIL: pipeline: %s\n", e.description.UTF8String); return 1; }
            id<MTLCommandBuffer> c = [[d newCommandQueue] commandBuffer]; id<MTLRenderCommandEncoder> n = [c renderCommandEncoderWithDescriptor: r];
            [n setRenderPipelineState: s]; [n drawPrimitives: MTLPrimitiveTypeTriangle vertexStart: 0 vertexCount: 3]; [n endEncoding];
            id<MTLBlitCommandEncoder> b = [c blitCommandEncoder]; for (int i = 0; i < 3; i++) [b synchronizeResource: x[i]]; [b endEncoding]; [c commit]; [c waitUntilCompleted];
            unsigned want[3] = { t ? 0xff00ff00 : 0xff0000ff, 0xffff0000, t ? 0xff0000ff : 0xff00ff00 };
            for (int i = 0; i < 3; i++) { unsigned got = 0; [x[i] getBytes: &got bytesPerRow: 32 fromRegion: MTLRegionMake2D(4, 4, 1, 1) mipmapLevel: 0];
                if (got != want[i]) { printf("mask %#x attachment %d: %08x, wanted %08x\n", mask, i, got, want[i]); bad = 1; } }
        }
        if (![l.functionNames containsObject: @"unsupported"] || [l newFunctionWithName: @"unsupported"]) { printf("FAIL: the unsupported function\n"); bad = 1; }
        printf(bad ? "FAIL\n" : "PASS\n"); return bad;
    }
}
