// Pointer casts in thread and threadgroup address spaces (type reinterpretation and byte-offset indexing)
#include <metal_stdlib>
using namespace metal;

static void write_row(thread void *dst, uint row, uint pitch, uint value) {
    thread uint *p = (thread uint *)((thread uchar *)dst + row * pitch);
    p[0] = value;
}

kernel void k(device uint *out [[buffer(0)]], threadgroup uint *tg [[threadgroup(0)]], uint i [[thread_index_in_threadgroup]]) {
    thread float x = 1.0f;
    uint bits = *reinterpret_cast<thread uint *>(&x);
    *(thread uint *)(&x) = bits + 1u;
    threadgroup float *tf = (threadgroup float *)tg;
    tf[i] = x;
    uint buf[4] = { 0, 0, 0, 0 };
    write_row(buf, 1u, 4u, tg[i]);
    out[i] = buf[1] ^ ((thread uint *)(&x))[0];
}
