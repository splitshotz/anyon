// Tellusim's shader translator writes a whole shader as a struct whose resources are members, some of them references
#include <metal_stdlib>
using namespace metal;
struct Params { uint count, offset; };
struct Main {
	constant Params &params;
	threadgroup uint &first;
	device uint *data;
	uint at(uint i) { return data[i + params.offset]; }
	Main(constant Params &params, threadgroup uint &first, device uint *data, uint i) : params(params), first(first), data(data) {
		if (i == 0) { first = at(0); }
		threadgroup_barrier(mem_flags::mem_threadgroup);
		if (i < params.count) { data[i] = at(i) - first; }
	}
};
kernel void k(constant Params &params [[buffer(0)]], device uint *data [[buffer(1)]], uint i [[thread_index_in_threadgroup]]) {
	threadgroup uint first = {};
	Main main(params, first, data, i);
}
// and textures, arrays of them and pointers to threadgroup memory
struct Encoder {
	thread const array<texture2d<float>, 3> images;
	thread texture2d<float, access::write> target;
	threadgroup float4 *shared;
	uint2 at;
	void load(uint i) { shared[i] = images[i % 3].read(at); }
	Encoder(thread const array<texture2d<float>, 3> images, thread texture2d<float, access::write> target, threadgroup float4 *shared, uint2 at, uint i)
		: images(images), target(target), shared(shared), at(at) {
		load(i);
		threadgroup_barrier(mem_flags::mem_threadgroup);
		target.write(shared[(i + 1) % 64], at);
	}
};
kernel void encode(const array<texture2d<float>, 3> images [[texture(0)]], texture2d<float, access::write> target [[texture(3)]],
		uint2 at [[thread_position_in_grid]], uint i [[thread_index_in_threadgroup]]) {
	threadgroup float4 shared[64];
	Encoder main(images, target, shared, at, i);
}
