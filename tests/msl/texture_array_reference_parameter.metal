// Godot 4 compute shaders
#include <metal_stdlib>
using namespace metal;
static float4 s(constant array<texture3d<float>, 8>& t, uint i) { return t[i].read(uint3(0)); }
struct D { array<texture3d<float>, 8> t [[id(0)]]; };
kernel void k(device float4 *o [[buffer(0)]], constant D& d [[buffer(1)]], uint i [[thread_position_in_grid]]) { o[i] = s(d.t, i & 7); }
