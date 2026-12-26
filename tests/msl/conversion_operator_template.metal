// wgpu/naga 0.12-0.19: Bevy games such as Jumpy
#include <metal_stdlib>
using namespace metal;
struct Def { template<typename T> operator T() && { return T {}; } };
kernel void k(device float4 *o [[buffer(0)]]) { float4 v = Def(); o[0] = v; }
