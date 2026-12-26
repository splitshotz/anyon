// Prints the Metal device and what it claims to support, then compiles and runs one compute shader.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
int main(void) { @autoreleasepool {
  setvbuf(stdout, 0, _IONBF, 0);
  id<MTLDevice> d = MTLCreateSystemDefaultDevice();
  if (!d) { printf("NO METAL DEVICE\n"); return 1; }
  printf("device: %s\n", [[d name] UTF8String]);
  struct { long v; const char *n; } f[] = {{1001,"Apple1"},{1002,"Apple2"},{1003,"Apple3"},{1004,"Apple4"},{1005,"Apple5"},{1006,"Apple6"},{1007,"Apple7"},{1008,"Apple8"},{1009,"Apple9"},{2001,"Mac1"},{2002,"Mac2"},{3001,"Common1"},{3002,"Common2"},{3003,"Common3"},{5001,"Metal3"},{5002,"Metal4"}};
  for (int i = 0; i < 16; i++) printf("%s=%d ", f[i].n, [d supportsFamily:(MTLGPUFamily)f[i].v]);
  printf("\n");
  for (NSString *s in @[@"supportsRaytracing", @"supportsFunctionPointers", @"supportsDynamicLibraries", @"supportsBCTextureCompression", @"supports32BitMSAA"]) {
    SEL q = NSSelectorFromString(s); BOOL ok = [(id)d respondsToSelector:q];
    printf("%s=%d ", [s UTF8String], ok ? ((BOOL (*)(id, SEL))[(id)d methodForSelector:q])(d, q) : -1); }
  printf("\n");
  NSError *e = nil;
  id<MTLLibrary> l = [d newLibraryWithSource:@"#include <metal_stdlib>\nusing namespace metal; kernel void k(device uint*b[[buffer(0)]],uint i[[thread_position_in_grid]]){b[i]=i*3u+1u;}" options:nil error:&e];
  if (!l) { printf("LIBRARY FAILED: %s\n", [[e localizedDescription] UTF8String]); return 2; }
  id<MTLComputePipelineState> p = [d newComputePipelineStateWithFunction:[l newFunctionWithName:@"k"] error:&e];
  if (!p) { printf("PIPELINE FAILED: %s\n", [[e localizedDescription] UTF8String]); return 3; }
  id<MTLBuffer> b = [d newBufferWithLength:16384 options:0]; id<MTLCommandBuffer> c = [[d newCommandQueue] commandBuffer]; id<MTLComputeCommandEncoder> en = [c computeCommandEncoder];
  [en setComputePipelineState:p]; [en setBuffer:b offset:0 atIndex:0]; [en dispatchThreads:MTLSizeMake(4096,1,1) threadsPerThreadgroup:MTLSizeMake(64,1,1)]; [en endEncoding]; [c commit]; [c waitUntilCompleted];
  unsigned *v = [b contents]; int bad = 0; for (unsigned i = 0; i < 4096; i++) bad += v[i] != i*3+1;
  printf("compute: %d of 4096 wrong\n", bad); return bad != 0; } }
