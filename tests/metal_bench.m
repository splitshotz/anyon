// Headless Metal measurements of what games depend on. The native twin is tests/vk_bench.c (same work, same output).
//   tools/macbuild.sh tests/metal_bench.m -framework Metal && tools/run.sh ~/.local/share/anyon/tests/metal_bench
// One line per test: name, median, unit, [lowest .. highest] of RUNS runs.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <mach/mach_time.h>
#include <stdlib.h>
#include <unistd.h>
#include "../engine/src/external/metal/test/guest/pipeline_cache_compute_metallib.h"
#include "../engine/src/external/metal/test/guest/pipeline_cache_render_metallib.h"
#define RUNS 9
#define DRAWS 20000
static double now(void) { static mach_timebase_info_data_t t; if (!t.denom) mach_timebase_info(&t); return mach_absolute_time() * 1e-9 * t.numer / t.denom; }
static int cmp(const void *a, const void *b) { double x = *(double *)a, y = *(double *)b; return x < y ? -1 : x > y; }
static void report(const char *name, const char *unit, double *v, int n) { qsort(v, n, sizeof *v, cmp); printf("%-34s %12.3f %-9s [%.3f .. %.3f]\n", name, v[n / 2], unit, v[0], v[n - 1]); }
static id<MTLDevice> D; static id<MTLCommandQueue> Q;
static void finish(id<MTLCommandBuffer> c) { [c commit]; [c waitUntilCompleted]; if (c.status != MTLCommandBufferStatusCompleted) { printf("COMMAND BUFFER FAILED: %s\n", [[c.error description] UTF8String]); exit(3); } }

static NSString *drawSrc = @"#include <metal_stdlib>\nusing namespace metal;\n"
"struct U { float4 color; float2 offset; float2 pad; }; struct V { float4 p [[position]]; float2 uv; float4 c; };\n"
"vertex V vs(uint i [[vertex_id]], constant U &u [[buffer(0)]], const device float2 *pos [[buffer(1)]]) { V o; float2 q = pos[i]; o.p = float4(q * 0.01 + u.offset, 0.5, 1); o.uv = q; o.c = u.color; return o; }\n"
"fragment float4 fs(V v [[stage_in]], texture2d<float> t [[texture(0)]], sampler s [[sampler(0)]]) { return t.sample(s, v.uv) * v.c; }\n";
static NSString *compSrc = @"#include <metal_stdlib>\nusing namespace metal;\n"
"kernel void alu(device float4 *o [[buffer(0)]], uint i [[thread_position_in_grid]]) { float4 a = float4(i, i + 1, i + 2, i + 3) * 1e-6; for (int k = 0; k < 2048; k++) a = fma(a, a, float4(0.1234)); o[i] = a; }\n"
"kernel void triad(device float4 *o [[buffer(0)]], const device float4 *a [[buffer(1)]], const device float4 *b [[buffer(2)]], uint i [[thread_position_in_grid]]) { o[i] = a[i] + b[i] * 3.0; }\n";
// a mid-sized lighting shader; NONCE makes the text, and so the compiled code, one nobody has cached
static NSString *materialSrc(double nonce) { return [NSString stringWithFormat:@"#include <metal_stdlib>\nusing namespace metal;\nconstant float NONCE = %.9f;\n"
"struct L { float4 pos; float4 color; }; struct F { float4 eye; L lights[8]; }; struct V { float4 p [[position]]; float3 w; float3 n; float2 uv; };\n"
"static float ggx(float nh, float r) { float a = r * r; a *= a; float d = nh * nh * (a - 1) + 1; return a / (3.14159265 * d * d); }\n"
"static float smith(float nv, float nl, float r) { float k = (r + 1) * (r + 1) / 8; return nv / (nv * (1 - k) + k) * nl / (nl * (1 - k) + k); }\n"
"static float3 fresnel(float c, float3 f0) { return f0 + (1 - f0) * pow(saturate(1 - c), 5.0); }\n"
"vertex V mv(uint i [[vertex_id]], constant F &f [[buffer(0)]]) { V o; float2 q = float2((i << 1) & 2, i & 2); o.p = float4(q * 2 - 1, 0, 1); o.w = float3(q, 0) + f.eye.xyz; o.n = float3(0, 0, 1); o.uv = q; return o; }\n"
"fragment float4 mf(V v [[stage_in]], constant F &f [[buffer(0)]], texture2d<float> base [[texture(0)]], texture2d<float> nmap [[texture(1)]], texture2d<float> mr [[texture(2)]], sampler s [[sampler(0)]]) {\n"
"  float3 alb = pow(base.sample(s, v.uv).rgb, 2.2); float2 m = mr.sample(s, v.uv).gb; float3 n = normalize(v.n + nmap.sample(s, v.uv).xyz * 2 - 1);\n"
"  float3 e = normalize(f.eye.xyz - v.w); float3 f0 = mix(float3(0.04), alb, m.y); float3 sum = alb * 0.03 * NONCE;\n"
"  for (int i = 0; i < 8; i++) { float3 d = f.lights[i].pos.xyz - v.w; float at = 1 / max(dot(d, d), 1e-4); float3 l = normalize(d), h = normalize(l + e); float nl = saturate(dot(n, l)), nv = saturate(dot(n, e)) + 1e-4;\n"
"    float3 fr = fresnel(saturate(dot(h, e)), f0); float3 sp = fr * ggx(saturate(dot(n, h)), m.x) * smith(nv, nl, m.x) / (4 * nv * nl + 1e-4); sum += ((1 - fr) * (1 - m.y) * alb / 3.14159265 + sp) * f.lights[i].color.rgb * at * nl; }\n"
"  sum = sum / (sum + 1); return float4(pow(sum, 1 / 2.2), 1); }\n", nonce]; }

static id<MTLLibrary> lib(NSString *s) { NSError *e = nil; id<MTLLibrary> l = [D newLibraryWithSource:s options:nil error:&e]; if (!l) { printf("LIBRARY FAILED: %s\n", [[e localizedDescription] UTF8String]); exit(2); } return l; }
static id<MTLRenderPipelineState> rpipe(id<MTLLibrary> l, NSString *v, NSString *f, MTLPixelFormat depth) {
  MTLRenderPipelineDescriptor *d = [[MTLRenderPipelineDescriptor new] autorelease]; d.vertexFunction = [[l newFunctionWithName:v] autorelease]; d.fragmentFunction = [[l newFunctionWithName:f] autorelease];
  d.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm; d.depthAttachmentPixelFormat = depth; NSError *e = nil;
  id<MTLRenderPipelineState> p = [D newRenderPipelineStateWithDescriptor:d error:&e]; if (!p) { printf("PIPELINE FAILED: %s\n", [[e localizedDescription] UTF8String]); exit(2); } return p; }
static id<MTLComputePipelineState> cpipe(id<MTLLibrary> l, NSString *n) { NSError *e = nil; id<MTLComputePipelineState> p = [D newComputePipelineStateWithFunction:[[l newFunctionWithName:n] autorelease] error:&e]; if (!p) { printf("PIPELINE FAILED: %s\n", [[e localizedDescription] UTF8String]); exit(2); } return p; }
static id<MTLTexture> tex(int w, MTLStorageMode m, MTLTextureUsage u) { MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:w height:w mipmapped:NO]; d.storageMode = m; d.usage = u; return [D newTextureWithDescriptor:d]; }

static id<MTLTexture> target;
// mode 0: only draw calls; 1: a new uniform offset and texture for every draw; 2: 1 with setVertexBytes instead of the offset
static void draws(int mode, const char *name) {
  id<MTLRenderPipelineState> p = rpipe(lib(drawSrc), @"vs", @"fs", 0); id<MTLTexture> t[8]; unsigned *px = malloc(64 * 64 * 4);
  for (int i = 0; i < 8; i++) { for (int k = 0; k < 4096; k++) px[k] = 0xff000000u | (i * 0x1f1f1fu); t[i] = tex(64, MTLStorageModeManaged, MTLTextureUsageShaderRead); [t[i] replaceRegion:MTLRegionMake2D(0, 0, 64, 64) mipmapLevel:0 withBytes:px bytesPerRow:256]; }
  id<MTLSamplerState> s = [D newSamplerStateWithDescriptor:[[MTLSamplerDescriptor new] autorelease]]; id<MTLBuffer> u = [D newBufferWithLength:DRAWS * 256 options:0]; float q[6] = {0, 0, 1, 0, 0, 1}; id<MTLBuffer> v = [D newBufferWithBytes:q length:24 options:0];
  for (int i = 0; i < DRAWS; i++) { float *f = (float *)((char *)u.contents + i * 256); f[0] = f[1] = f[2] = f[3] = 1; f[4] = (i % 199) / 100.0f - 1; f[5] = (i / 199 % 199) / 100.0f - 1; }
  double enc[RUNS + 2], tot[RUNS + 2];
  for (int r = 0; r < RUNS + 2; r++) @autoreleasepool {
    MTLRenderPassDescriptor *d = [MTLRenderPassDescriptor renderPassDescriptor]; d.colorAttachments[0].texture = target; d.colorAttachments[0].loadAction = MTLLoadActionClear; d.colorAttachments[0].storeAction = MTLStoreActionStore;
    double a = now(); id<MTLCommandBuffer> c = [Q commandBuffer]; id<MTLRenderCommandEncoder> e = [c renderCommandEncoderWithDescriptor:d];
    [e setRenderPipelineState:p]; [e setVertexBuffer:u offset:0 atIndex:0]; [e setVertexBuffer:v offset:0 atIndex:1]; [e setFragmentTexture:t[0] atIndex:0]; [e setFragmentSamplerState:s atIndex:0];
    for (int i = 0; i < DRAWS; i++) { if (mode == 1) [e setVertexBufferOffset:i * 256 atIndex:0]; if (mode == 2) [e setVertexBytes:(char *)u.contents + i * 256 length:32 atIndex:0]; if (mode) [e setFragmentTexture:t[i & 7] atIndex:0]; [e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3]; }
    [e endEncoding]; double b = now(); finish(c); enc[r] = DRAWS / (b - a) / 1e6; tot[r] = DRAWS / (now() - a) / 1e6; }
  char n[80]; sprintf(n, "%s, encode", name); report(n, "Mdraw/s", enc + 2, RUNS); sprintf(n, "%s, to done", name); report(n, "Mdraw/s", tot + 2, RUNS);
}
static void latency(void) {
  id<MTLBuffer> b = [D newBufferWithLength:4096 options:0]; double v[400], w[400];
  for (int i = 0; i < 400; i++) @autoreleasepool { double a = now(); id<MTLCommandBuffer> c = [Q commandBuffer]; id<MTLBlitCommandEncoder> e = [c blitCommandEncoder]; [e fillBuffer:b range:NSMakeRange(0, 16) value:i]; [e endEncoding]; finish(c); v[i] = (now() - a) * 1e6; }
  report("command buffer round trip", "us", v + 50, 350);
  dispatch_semaphore_t s = dispatch_semaphore_create(0);
  for (int i = 0; i < 400; i++) @autoreleasepool { double a = now(); id<MTLCommandBuffer> c = [Q commandBuffer]; id<MTLBlitCommandEncoder> e = [c blitCommandEncoder]; [e fillBuffer:b range:NSMakeRange(0, 16) value:i]; [e endEncoding]; [c addCompletedHandler:^(id<MTLCommandBuffer> x) { dispatch_semaphore_signal(s); }]; [c commit]; dispatch_semaphore_wait(s, DISPATCH_TIME_FOREVER); w[i] = (now() - a) * 1e6; }
  report("round trip, completion handler", "us", w + 50, 350);
}
static void compute(void) {
  id<MTLLibrary> l = lib(compSrc); id<MTLComputePipelineState> alu = cpipe(l, @"alu"), tri = cpipe(l, @"triad"); double v[RUNS + 2]; const size_t n = 1 << 20, B = 256 << 20;
  id<MTLBuffer> o = [D newBufferWithLength:n * 16 options:MTLResourceStorageModePrivate];
  for (int r = 0; r < RUNS + 2; r++) @autoreleasepool { double a = now(); id<MTLCommandBuffer> c = [Q commandBuffer]; id<MTLComputeCommandEncoder> e = [c computeCommandEncoder]; [e setComputePipelineState:alu]; [e setBuffer:o offset:0 atIndex:0];
    for (int k = 0; k < 8; k++) [e dispatchThreads:MTLSizeMake(n, 1, 1) threadsPerThreadgroup:MTLSizeMake(64, 1, 1)]; [e endEncoding]; finish(c); v[r] = 8.0 * n * 2048 * 8 / (now() - a) / 1e12; }
  report("compute arithmetic", "TFLOP/s", v + 2, RUNS); [o release];
  for (int shared = 0; shared < 2; shared++) { id<MTLBuffer> x[3]; for (int i = 0; i < 3; i++) x[i] = [D newBufferWithLength:B options:shared ? MTLResourceStorageModeShared : MTLResourceStorageModePrivate];
    for (int r = 0; r < RUNS + 2; r++) @autoreleasepool { double a = now(); id<MTLCommandBuffer> c = [Q commandBuffer]; id<MTLComputeCommandEncoder> e = [c computeCommandEncoder]; [e setComputePipelineState:tri]; for (int i = 0; i < 3; i++) [e setBuffer:x[i] offset:0 atIndex:i];
      [e dispatchThreads:MTLSizeMake(B / 16, 1, 1) threadsPerThreadgroup:MTLSizeMake(64, 1, 1)]; [e endEncoding]; finish(c); v[r] = 3.0 * B / (now() - a) / 1e9; }
    report(shared ? "compute memory, Shared buffers" : "compute memory, Private buffers", "GB/s", v + 2, RUNS); for (int i = 0; i < 3; i++) [x[i] release]; }
}
static void transfer(void) {
  const int W = 4096; const size_t B = (size_t)W * W * 4; double v[RUNS + 2]; char *px = malloc(B); memset(px, 7, B);
  id<MTLTexture> m = tex(W, MTLStorageModeManaged, MTLTextureUsageShaderRead), a1 = tex(W, MTLStorageModePrivate, MTLTextureUsageShaderRead), a2 = tex(W, MTLStorageModePrivate, MTLTextureUsageShaderRead); id<MTLBuffer> b = [D newBufferWithBytes:px length:B options:0]; MTLSize sz = MTLSizeMake(W, W, 1); MTLOrigin z = MTLOriginMake(0, 0, 0);
  for (int r = 0; r < RUNS + 2; r++) { double a = now(); [m replaceRegion:MTLRegionMake2D(0, 0, W, W) mipmapLevel:0 withBytes:px bytesPerRow:W * 4]; v[r] = B / (now() - a) / 1e9; }
  report("texture replaceRegion 64 MB", "GB/s", v + 2, RUNS);
  for (int r = 0; r < RUNS + 2; r++) { double a = now(); for (int i = 0; i < 256; i++) [m replaceRegion:MTLRegionMake2D((i & 15) * 64, (i >> 4) * 64, 64, 64) mipmapLevel:0 withBytes:px bytesPerRow:256]; v[r] = (now() - a) / 256 * 1e6; }
  report("texture replaceRegion 64x64", "us each", v + 2, RUNS);
  for (int r = 0; r < RUNS + 2; r++) @autoreleasepool { double a = now(); id<MTLCommandBuffer> c = [Q commandBuffer]; id<MTLBlitCommandEncoder> e = [c blitCommandEncoder]; [e copyFromBuffer:b sourceOffset:0 sourceBytesPerRow:W * 4 sourceBytesPerImage:B sourceSize:sz toTexture:a1 destinationSlice:0 destinationLevel:0 destinationOrigin:z]; [e endEncoding]; finish(c); v[r] = B / (now() - a) / 1e9; }
  report("blit Shared buffer to texture", "GB/s", v + 2, RUNS);
  for (int r = 0; r < RUNS + 2; r++) @autoreleasepool { double a = now(); id<MTLCommandBuffer> c = [Q commandBuffer]; id<MTLBlitCommandEncoder> e = [c blitCommandEncoder]; for (int k = 0; k < 16; k++) { BOOL f = k & 1; [e copyFromTexture:f ? a2 : a1 sourceSlice:0 sourceLevel:0 sourceOrigin:z sourceSize:sz toTexture:f ? a1 : a2 destinationSlice:0 destinationLevel:0 destinationOrigin:z]; } [e endEncoding]; finish(c); v[r] = 16.0 * B / (now() - a) / 1e9; }
  report("blit texture to texture", "GB/s", v + 2, RUNS);
}
// one small triangle with pipeline p, waited for: the first one shows any compiling that was put off until the draw
static double firstDraw(id<MTLRenderPipelineState> p) { @autoreleasepool {
  static id<MTLBuffer> f; static id<MTLTexture> t; static id<MTLSamplerState> s; if (!f) { f = [D newBufferWithLength:4096 options:0]; t = tex(64, MTLStorageModePrivate, MTLTextureUsageShaderRead); s = [D newSamplerStateWithDescriptor:[[MTLSamplerDescriptor new] autorelease]]; }
  MTLRenderPassDescriptor *d = [MTLRenderPassDescriptor renderPassDescriptor]; d.colorAttachments[0].texture = target; d.colorAttachments[0].loadAction = MTLLoadActionClear; d.colorAttachments[0].storeAction = MTLStoreActionStore;
  double a = now(); id<MTLCommandBuffer> c = [Q commandBuffer]; id<MTLRenderCommandEncoder> e = [c renderCommandEncoderWithDescriptor:d]; [e setRenderPipelineState:p]; [e setVertexBuffer:f offset:0 atIndex:0]; [e setFragmentBuffer:f offset:0 atIndex:0]; for (int i = 0; i < 3; i++) [e setFragmentTexture:t atIndex:i]; [e setFragmentSamplerState:s atIndex:0];
  [e setScissorRect:(MTLScissorRect){0, 0, 8, 8}]; [e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3]; [e endEncoding]; finish(c); return (now() - a) * 1e3; } }
static void pipelines(void) {
  double s1[RUNS], p1[RUNS], s2[RUNS], p2[RUNS], d1[RUNS], d2[RUNS]; double seed = (double)arc4random() / 4294967296.0;
  for (int r = 0; r < RUNS; r++) @autoreleasepool { NSString *t = materialSrc(seed + r); double a = now(); id<MTLLibrary> l = lib(t); double b = now(); id<MTLRenderPipelineState> p = rpipe(l, @"mv", @"mf", 0); double c = now(); d1[r] = firstDraw(p); d2[r] = firstDraw(p); double c2 = now(); id<MTLLibrary> l2 = lib(t); double d = now(); rpipe(l2, @"mv", @"mf", 0); double e = now(); s1[r] = (b - a) * 1e3; p1[r] = (c - b) * 1e3; s2[r] = (d - c2) * 1e3; p2[r] = (e - d) * 1e3; }
  report("library from source, new text", "ms", s1, RUNS); report("pipeline of it", "ms", p1, RUNS); report("first draw with it", "ms", d1, RUNS); report("second draw with it", "ms", d2, RUNS); report("library from source, same text", "ms", s2, RUNS); report("pipeline of it, again", "ms", p2, RUNS);
  // fixed text and metallibs: whether these are fast depends on what an earlier process stored (see docs/METAL.md)
  double x[1]; double a = now(); id<MTLLibrary> l = lib(materialSrc(0.5)); x[0] = (now() - a) * 1e3; report("fixed source, library", "ms", x, 1); a = now(); id<MTLRenderPipelineState> fp = rpipe(l, @"mv", @"mf", 0); x[0] = (now() - a) * 1e3; report("fixed source, pipeline", "ms", x, 1); x[0] = firstDraw(fp); report("fixed source, first draw", "ms", x, 1);
  for (int k = 0; k < 2; k++) { a = now(); dispatch_data_t d = dispatch_data_create(k ? pipeline_cache_compute_metallib : pipeline_cache_render_metallib, k ? sizeof pipeline_cache_compute_metallib : sizeof pipeline_cache_render_metallib, 0, 0); NSError *e = nil; id<MTLLibrary> m = [D newLibraryWithData:d error:&e]; if (!m) { printf("METALLIB FAILED: %s\n", [[e localizedDescription] UTF8String]); return; }
    x[0] = (now() - a) * 1e3; report(k ? "metallib compute, library" : "metallib render, library", "ms", x, 1); a = now(); if (k) cpipe(m, @"add_arrays"); else rpipe(m, @"vertex_project", @"fragment_light", MTLPixelFormatDepth32Float); x[0] = (now() - a) * 1e3; report(k ? "metallib compute, pipeline" : "metallib render, pipeline", "ms", x, 1); }
}
int main(int argc, char **argv) { @autoreleasepool {
  setvbuf(stdout, 0, _IONBF, 0); double t = now(); D = MTLCreateSystemDefaultDevice(); if (!D) { printf("NO METAL DEVICE\n"); return 1; } Q = [D newCommandQueue]; printf("device: %s, first queue after %.0f ms\n", [[D name] UTF8String], (now() - t) * 1e3);
  const char *only = argc > 1 ? argv[1] : ""; target = tex(1024, MTLStorageModePrivate, MTLTextureUsageRenderTarget);
  if (!*only || !strcmp(only, "draw")) { draws(0, "draws, nothing changes"); draws(1, "draws, offset+texture"); draws(2, "draws, setBytes+texture"); }
  if (!*only || !strcmp(only, "latency")) latency();
  if (!*only || !strcmp(only, "compute")) compute();
  if (!*only || !strcmp(only, "transfer")) transfer();
  if (!*only || !strcmp(only, "pipeline")) pipelines();
  printf("total %.1f s\n", now() - t); } return 0; }
