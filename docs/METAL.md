# Metal: what runs, how fast, what is missing
Measured 25 December 2026 on this PC: RTX 4060, driver 620.85.02, i7-14700F, engine `engines/dev` as of that evening (metal submodule c00f531 to 65a96a2).
**Since then** the ten constructs of `tests/msl/` all compile, and Blender, Jumpy, YARG, Thrive, Factorio and RetroArch reach their screens; [AnyonDB](../anyondb/README.md) has the present state. The table below is that of 25 December.
"Drew" means a screenshot was looked at. The engine was being changed during the runs.

## 1. Real programs
Downloaded from official sites, 4.3 GB, kept in `~/.local/share/anyon/metalapps`; installed in the test home. All have an x86_64 slice and Metal code (checked in the binaries).
The apps report the GPU as an AMD RX 6900 XT (the manager's default on NVIDIA). Most ran for 40 to 60 s and were not played.

| Program | How it uses Metal | Result |
|---|---|---|
| osu! lazer 2026.1223 | Veldrid | **Drew correctly**: first-run screen, all 32 libraries compiled. The very first start was still black after 50 s; later starts draw within 45 s |
| Taisei 1.4.6 | SDL3 GPU, SPIRV-Cross | **Drew correctly**: story scene, 23 libraries, no failure. Gameplay not tried |
| Ruffle nightly | wgpu | **Drew correctly**: its own window (logs "graphics API metal"). No Flash file played |
| GravityMark 1.89 | own engine, compute-heavy | Splash and UI draw. 349 shaders compile. Stops: draw commands written by a shader (task 29) |
| Factorio demo 2.1.23 | own Metal backend, SPIRV-Cross | Stops at start: `Arr<T,N>({...})` in `compress-rygDXT-frag.metal`. The 18 other traced libraries compile |
| GZDoom 4.14.2 + Freedoom | MoltenVK 1.2.6 | Black: MoltenVK's command shaders fail (`typedef enum : uint32_t {`), and it presents with them |
| Thrive 2.0 (Godot 4) | MoltenVK | Exits: 88 of 162 traced libraries fail: `void*` in an argument buffer (51), `Arr<T,N>({...})` (30), `threadgroup` reference passed to a helper (5), others 2 |
| YARG 0.15 (Unity 6, URP) | Unity | Black. Two faults seen, and which one keeps it black is not proven: `libbass` needs `_AudioConverterFillBuffer`, absent from AudioToolbox, which throws exceptions while loading; and URP output structs with `[[color(function constant)]]` are refused (102 of 120 libraries) |
| Daggerfall Unity 1.1.1 (Unity 2019) | Unity | Does not start: `_locale_charset` is missing from `/usr/lib/libiconv.2.dylib`, needed by Unity's Mono (`libmonobdwgc-2.0`). **Probably stops other Unity games that ship this Mono** |
| Veloren nightly | wgpu | Panics: entry point parameter `device T const&` where `T` is an array |
| Jumpy 0.12.2 (Bevy) | wgpu 0.16 | Panics: `template<typename T> operator T() &&` |
| RetroArch 1.22.2 | own Metal driver, or MoltenVK | Vulkan: same MoltenVK failures. Metal: audio throws (`-[CoreAudio3 initWithRate:latency:]` reads element 0 of an empty array); with audio off, aborts on missing `AppIntents.DisplayRepresentation` metadata |
| Blender 4.5.18 | own Metal backend | SIGBUS before `main`: an initialiser in `liboslexec.dylib` writes to the first byte of a loaded image (the registry of `llvm::RegisterRegAlloc`, a weak symbol). Looks like a loader binding fault; not proven |
| Dolphin 2612, PCSX2 2.9, DuckStation, Cemu 2.6 | Metal or MoltenVK when a game runs | Their Qt/wx windows draw. **Their Metal renderers were not tested**: they need a game, or a BIOS we may not download |

No free Unreal Engine game with an Intel Mac build was found: itch.io refuses scripted requests (403) and the rest need a store login. Unreal is untested.

Not Metal, but found on the way: an app whose id is long (Thrive, any Unity game without its own id) cannot start, because the prefix path plus `/.darlingserver.sock` passes the
107 byte socket limit. The user's own home path is 9 characters shorter than the test home's, so it bites there too, only later. The manager should use a short folder name.

### Shader compiler (mslc) by the numbers
- Shader sources found inside the programs: 239 of 261 compile. All 131 from the two Unity games do; URP shaders are compiled only at run time, so they are not in that count.
- `tests/msl/`: ten small shaders, one per construct that stopped a real program. **All ten fail** with the current source. Run `tests/msl/run.sh <mslc>`. They were reduced from shipped shaders but not checked with Apple's compiler.
- `tools/mtltrace.sh <app id> <folder>` runs an app hidden and saves every shader it compiles and each error. Traces are in `~/.local/share/anyon/metalcorpus` (other people's shaders: do not publish).

## 2. Speed against native Vulkan
`tests/metal_bench.m` (headless, a few seconds) and `tests/vk_bench.c` do the same work. Median of three alternating pairs, 9 samples each (350 for latency), with the lowest and highest sample.
Other load: load average 13, falling, from a build that had just ended; two compiler processes during the first pair, none later. The desktop was running. An earlier run during a full build gave 0.28 against 9.9 Mdraw/s (36x).

| Test | Metal on Anyon | Native Vulkan | Native is faster by |
|---|---|---|---|
| Draws, nothing changes (recording) | 0.85 M/s (0.72-0.94) | 86 M/s (75-93) | 102x |
| **Draws, new offset and texture each** (recording) | **0.70 M/s** (0.58-0.74) | 32 M/s (26-36) | **46x** |
| the same, until the GPU is done | 0.67 M/s (0.57-0.72) | 22 M/s (19-24) | 33x |
| Draws, setBytes and texture each (recording) | 0.56 M/s (0.45-0.67) | 30 M/s (13-35) | 53x |
| Command buffer round trip | 36 us (18-670) | 28 us (19-1580) | 1.3x |
| the same with a completion handler | 49 us (27-657) | - | - |
| Compute arithmetic | 14.3 TFLOP/s | 14.9 | 1.04x |
| Compute memory, Private buffers | 240 GB/s | 243 | 1.01x |
| Compute memory, Shared buffers | 17.7 GB/s | 16.5 | equal: both cross PCIe |
| `replaceRegion`, 64 MB | 2.7 GB/s (2.1-3.0) | 9.3 (7.0-9.9) | 3.4x |
| `replaceRegion`, 64x64 | 1.7 us | 2.9 us | not comparable: ours returns before the GPU copy |
| Blit, buffer to texture | 11.3 GB/s | 11.9 | 1.05x |
| Blit, texture to texture | 110 GB/s | 114 | 1.04x |
| Library from source (mid-sized lighting shader) | 2.9 ms | - | - |
| Creating its pipeline | 0.06 ms | 15.5 ms (12-22) | see below |
| **First draw with it** | **16.6 ms** (12.5-90) | 0.2 ms | **83x** |
| Second draw with it | 0.27 ms | 0.07 ms | 3.8x |

The GPU itself runs at native speed. The losses are CPU work per draw and compiling at the wrong moment.

**One draw costs 1.4 us.** 5,000 draws, an ordinary heavy scene, take 7 ms of the 16.7 ms a 60 fps frame has. Sampling the recording thread (taken during a build, so shares are approximate):
malloc and free 29%, Indium's own code 29%, the NVIDIA driver 19%, libc 13%; Objective-C messaging under 1%.
- Every draw allocates and writes two new descriptor sets, even when nothing changed (`command-encoder.private.hpp:505`, called from `render-command-encoder.cpp:743`).
- `descriptorCounts()` (`:439`) builds a `std::map` for every draw to learn something fixed per pipeline: 11% on its own.
- Hazard tracking adds each resource to a hash set on every draw: 11%.
- `FunctionResources`, with all its vectors, is copied whenever a binding changes: 6%.
- The pipeline and topology are set again for every draw (`:919`).

**Pipelines are compiled at the first draw, not when created** (`render-pipeline.cpp:411` says so). A game that builds its pipelines on a loading screen, or asynchronously, still stutters when each is first used.
This was a deliberate choice, to avoid compiling three topology versions; compiling only the triangle version at creation keeps most of that saving and moves the cost to where the game expects it.

**Caches.** Pipelines and translated metallibs are kept on disk and work across starts: first draw 12.6 ms, then 1.4 and 1.2 ms; metallib 6.0 ms, then 0.5 and 0.2 ms.
**MSL source is not cached**: the same text costs 2.9 ms every time, in the same process or the next. Unity, SDL and MoltenVK games compile hundreds.

**Shared buffers live in system memory** (`memory-type.private.hpp:44`). We report unified memory (`MTLDevice.mm:390`), so engines put static meshes in Shared buffers, and the GPU reads them over PCIe
at 18 instead of 240 GB/s. The card offers a device-local, CPU-visible type covering its whole 8 GB. Intel Macs with AMD cards report no unified memory; games would then upload to Private,
but the code comment says those paths are incomplete.

## 3. Feature gaps
**What to aim for.** An Intel game expects an AMD Mac: Mac2, Common1 to Common3, Metal3, argument buffers tier 2, BC textures, no Apple family. The newest AMD cards (RX 6000) also have mesh shaders and ray tracing.
Never claim Apple families to an x86_64 game: it would choose tile shading. Metal 4 needs Apple silicon, so Intel games do not use it. (Family facts are from Apple's published feature tables as I know them; not looked up again.)
All card features below were read from the driver. Paths are in `engine/src/external/metal`; "DD" is `src/Metal/MTLDevice.mm`. Effort is my estimate.

| Feature | Today | Vulkan on this card | Effort | Value |
|---|---|---|---|---|
| Families Mac2, Common3 | Reported, `private-include/Metal/MTLDeviceInfo.h:123` | - | - | - |
| Family Metal3 | Not reported (same place) | Everything it needs | Small, after tier 2 | High: engines gate features on it |
| Argument buffers tier 2, bindless | **Since 26 December tier 2 is reported** where Vulkan has the descriptor indexing it needs, also for MSL source; tested on one NVIDIA card. Before: tier 1 reported, DD:791. Metallib shaders already read a global resource heap (`air.cpp:8000`, `resource-heap.cpp`); MSL source shaders do not, and encoders take only textures, samplers and pointers (DD:1532) | descriptor indexing (1M), `EXT_descriptor_buffer`, `EXT_mutable_descriptor_type` | Medium: mslc side | **Highest**: Unreal, recent Unity, MoltenVK |
| Indirect command buffers | CPU-encoded ones are replayed on the CPU, `MTLIndirectCommandBufferExecution.mm`; shaders cannot encode them | `EXT_device_generated_commands` | Large | Medium: GPU-driven games |
| Mesh shaders | Refused, DD:889 | `EXT_mesh_shader` | Large: both compilers | Medium to high for newest games |
| Ray tracing | Refused, DD:700; descriptors only | `KHR_ray_query`, `KHR_acceleration_structure` | Very large | Medium: always optional in games |
| Function pointers | Reported off, DD:680; visible function tables partly work for metallibs (`function-table.cpp`) | No direct match; switch over a table | Medium | Low to medium |
| Dynamic libraries | Refused, DD:670, `MTLDeviceExtras.mm:29` | Link SPIR-V when making the pipeline | Medium | Low |
| Function stitching | Refused, DD:1465 | Same | Medium | Low |
| Sparse textures | Refused, `heap.cpp:99`; DD:710 | Full sparse binding, 2D, 3D, aliased | Medium | Low: Metal has them on Apple GPUs |
| Heaps | Work, Shared and Private | - | - | - |
| Residency sets | Accepted, bookkeeping only (`MTLResidencySet.mm`); enough on Vulkan | - | - | - |
| MetalFX | "Not supported", `src/MetalFX/MetalFX.mm:43` and on | Own compute shader (FSR 1 and 2 are open source); DLSS is not | Small for spatial, medium for temporal | Medium; a frame-rate win |
| Tile shading, imageblocks | Refused, `MTLDeviceExtras.mm:243` | Partly, `KHR_dynamic_rendering_local_read` | Large | None for Intel; needed for Apple-silicon games |
| Programmable blending | Works (input attachments; guest test `framebuffer_fetch.m`). In order between draws, not between overlapping triangles of one draw | `EXT_rasterization_order_attachment_access`, which NVIDIA lacks | - | Low |
| Stencil values from shaders | Work. NVIDIA has no `EXT_shader_stencil_export`, so there one draw becomes nine, one that clears and one per bit (`spirv-stencil-export.cpp`); overlapping triangles of one draw mix their bits, and shaders that also write memory are refused | - | - | - |
| Atomic operations on textures | Work, on `R32Uint`, `R32Sint` and `RG32Uint` (guest test `msl_texture_atomic.m`) | - | - | - |
| Raster order groups | Reported off, DD:660 | `EXT_fragment_shader_interlock` | Small | Low |
| Barycentrics | Off, DD:548; the note that Vulkan has none is out of date | `KHR_fragment_shader_barycentric` | Small | Medium |
| Min/max samplers | Refused, DD:1260 | core `samplerFilterMinmax` | Small | Medium: occlusion culling |
| Variable rasterization rate | Off, DD:542 | `KHR_fragment_shading_rate` (not the same model) | Medium | Low |
| Metal 4 API | Descriptor classes; queues refused, `MTLDeviceExtras.mm:206` | Fits Vulkan well | Large | None for Intel, high later |

## 4. What to do first
1. **The ten shader constructs in `tests/msl/`.** *Done.* They alone stop GravityMark, Factorio, GZDoom, Thrive, Veloren and Jumpy, and every MoltenVK program tried. Some may hit a further problem afterwards.
2. **Two missing functions outside Metal**: `_locale_charset` (libiconv) and `_AudioConverterFillBuffer` (AudioToolbox). The first stops Daggerfall Unity; the second breaks loading in YARG, which also needs the `[[color]]` fix from item 1.
3. **Compile the triangle pipeline when it is created** (*done*: the first draw with a new pipeline went from 14 ms to 0.3 ms on an RTX 4060,
   and creating it takes the 14 ms instead), and cache compiled MSL source on disk.
4. **Cheaper draws**: write descriptor sets only when bindings change, work out pool sizes once per pipeline, avoid allocation per draw. Best target for the "70% of native" goal; I have not measured how much it would gain.
5. **Argument buffers tier 2 for MSL source** (*done*), **then report Metal3**. Next to it: static Shared buffers in the card's own memory.
