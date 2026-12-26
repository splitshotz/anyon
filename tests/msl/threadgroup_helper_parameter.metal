// Godot 4 compute shaders
#include <metal_stdlib>
using namespace metal;
template<typename T, size_t N> struct Arr { T elements[N ? N : 1]; threadgroup T& operator[](size_t i) threadgroup { return elements[i]; } };
static void put(threadgroup Arr<uint, 4>& a, uint i) { a[i & 3] = i; }
kernel void k(device uint *o [[buffer(0)]], uint i [[thread_index_in_threadgroup]]) { threadgroup Arr<uint, 4> a; put(a, i); threadgroup_barrier(mem_flags::mem_threadgroup); o[i] = a[i & 3]; }
