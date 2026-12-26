// Tile/imageblock parameter with explicit and implicit layout tags
#include <metal_stdlib>
using namespace metal;

struct Target {
	half4 color [[color(0)]];
};

static void copy_implicit(imageblock<Target, imageblock_layout_implicit> block, ushort2 tid) {
	Target v = block.read(tid);
	block.write(v, tid);
}

static void copy_explicit(metal::imageblock<Target, metal::imageblock_layout_explicit> block, ushort2 tid) {
	Target v = block.read(tid);
	block.write(v, tid);
}

static void copy_default(imageblock<Target> block, ushort2 tid) {
	Target v = block.read(tid);
	block.write(v, tid);
}

kernel void k(device uint *o [[buffer(0)]], uint i [[thread_position_in_grid]]) {
	o[i] = i;
}
