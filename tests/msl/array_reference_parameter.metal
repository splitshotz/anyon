// wgpu/naga runtime-sized arrays: Veloren
#include <metal_stdlib>
using namespace metal;
typedef uint T[1];
kernel void k(device T const& s [[buffer(0)]], device uint *o [[buffer(1)]], uint i [[thread_position_in_grid]]) { o[i] = s[i]; }
