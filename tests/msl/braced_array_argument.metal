// SPIRV-Cross constant tables: Factorio, Godot, MoltenVK
#include <metal_stdlib>
using namespace metal;
template<typename T, size_t N> struct Arr { T elements[N ? N : 1]; constexpr thread const T& operator[](size_t i) const thread { return elements[i]; } constexpr constant const T& operator[](size_t i) const constant { return elements[i]; } };
constant Arr<uint4, 2> t = Arr<uint4, 2>({ uint4(0u), uint4(1u, 2u, 3u, 4u) });
kernel void k(device uint4 *o [[buffer(0)]], uint i [[thread_position_in_grid]]) { o[i] = t[i & 1]; }
