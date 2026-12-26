// GravityMark (Tellusim)
#include <metal_stdlib>
using namespace metal;
kernel void k(device uint *o [[buffer(0)]], uint i [[thread_index_in_threadgroup]]) { threadgroup uint a[4] = {}; a[i & 3] = i; threadgroup_barrier(mem_flags::mem_threadgroup); o[i] = a[i & 3]; }
