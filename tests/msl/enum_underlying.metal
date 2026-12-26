// Every MoltenVK program (its command shaders)
#include <metal_stdlib>
using namespace metal;
typedef enum : uint { A = 131, B = 132 } F; constant F f [[function_constant(0)]];
kernel void k(device uint *o [[buffer(0)]]) { o[0] = f == A ? 1u : uint(B); }
