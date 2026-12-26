# What belongs where
```
ui/        the window: a thin face on the manager
src/       the manager: installs apps, one environment ("prefix") for each, menu entries, starts and stops them
------------------------------------------------------------------ everything below runs or serves Mac code
AppKit, CoreGraphics, QuartzCore (cocotron) | other frameworks | Metal -> indium -> Vulkan, mslc: shaders -> SPIR-V
dyld, libSystem, xnu's user side            the Mac program's own process
darlingserver                               one per prefix: Mach ports, processes, signals
Linux                                       X11 or Wayland, Vulkan, D-Bus, PipeWire
```
Fix a problem in the lowest layer that is wrong, and nowhere else. A layer may use those below it, never one above.

| Area | Source (in `engine/` unless noted) | Does | Must not | Tests |
|---|---|---|---|---|
| Manager | `src/` of this repository | Finds, installs and starts apps; settings for one app | Know how macOS works inside | `cargo test` |
| Window | `ui/` of this repository | Shows what the manager says | Hold logic of its own | offscreen with a stand-in for `anyon` ([commands](../CONTRIBUTING.md#engine-changes)) |
| Start | `src/startup` | Makes the prefix, passes on a known set of variables | Pass on the whole environment | `tests/` |
| System calls | `src/external/xnu`, `darlingserver`, `dyld` | Mac processes on Linux; paths, `/Volumes/SystemRoot` | Know about frameworks or apps | `src/external/xnu/darling/tests` |
| Windows and controls | `src/external/cocotron` | AppKit, drawing, layers; `*.backend` is the only place that knows X11 or Wayland | Call X11 or Wayland outside a backend | `src/external/cocotron/tests`, `tools/ctest.sh` |
| Desktop | portals and tray in cocotron, `src/usernoted` | File dialogs, links, notifications, tray, theme | Require one certain desktop | `tests/desktop/run.sh` here |
| Metal | `src/external/metal` (API), `deps/indium` (Vulkan), `deps/mslc` (shaders) | Metal's documented behaviour on any Vulkan driver | Treat one game or one maker's driver specially without a measured reason | `ctest` in mslc, `tests/msl`, `tools/corpus.sh` |
| Other frameworks | `src/frameworks`, `src/CoreAudio` | Apple's public interfaces | Claim success for what is missing | `tests/src` |

## Decisions that hold everywhere
- One prefix per app. An app can be removed without a trace and cannot break another.
- Engines are whole folders, swapped at once: `dev` is what you build, `stable` what people's apps use. `tools/promote.sh` moves one to the other.
- The desktop's own way comes first: its dialogs, theme, shortcuts. It draws the title bar and the window buttons, never we; on a desktop without
  title bars there are none. An app that draws its own header gets a menu button where macOS has the window buttons.
- Files of the host have the same name inside an app as outside (`/home/...`).
- Adding fields to a public Objective-C class changes its size for apps built against it. Side storage: `NS_EXTRA`, or an associated object.
- Changing a widely included header rebuilds about 13,700 files. Avoid it.

To change one of these, open a task and settle it there first; then change this file in the same pull request.
