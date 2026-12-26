// MoltenVK argument buffer padding: Godot, RetroArch
#include <metal_stdlib>
using namespace metal;
struct D { constant void *pad [[id(0)]]; constant float4 *a [[id(1)]]; };
kernel void k(constant D &d [[buffer(0)]], device float4 *o [[buffer(1)]]) { o[0] = *d.a; }
