// SPIRV-Cross undefined values: Factorio, osu!
#include <metal_stdlib>
using namespace metal;
constant float4 z = {};
kernel void k(device float4 *o [[buffer(0)]]) { o[0] = z; }
