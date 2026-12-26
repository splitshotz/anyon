// Unity 6 (URP)
#include <metal_stdlib>
using namespace metal;
constant uint m [[function_constant(1)]]; constant const uint c0 = (m >> 0) & 0xF;
struct O { float4 t [[color(c0)]]; }; fragment O f() { O o; o.t = float4(1); return o; }
