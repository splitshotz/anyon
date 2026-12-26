# Anyon
Runs Mac apps and games on Linux, the way Proton runs Windows games. Drop in a `.dmg`, `.zip` or `.app` and click it.

![Some examples of macOS software running on Linux through Anyon](screenshot.webp)
**Early development.** Several apps and games start and draw, but none has been used or played at length.

Anyon is a window and an app manager on top of a modified [Darling](https://github.com/darlinghq/darling), which
translates macOS system calls and frameworks. Metal is translated to Vulkan. No Apple software is included or downloaded.

<!-- progress: written by tools/progress.py from progress/status.json -->
## Progress
[![roadmap](progress/badge-roadmap.svg)](#roadmap) [![tested apps that draw](progress/badge-apps.svg)](#tested-apps) ![macOS functions provided](progress/badge-functions.svg) ![game shaders that compile](progress/badge-shaders.svg)

[![progress map](progress/progress.svg)](progress/progress.svg)

Measured 2026-12-26. What the numbers mean:
- **Roadmap**: steps finished, all counted the same. The remaining ones are larger than the finished ones.
- **Apps that draw**: the app opened and showed the right picture. It was not used at length.
- **macOS functions**: of the public system functions and classes that 44 real Mac programs link to, those the engine has. Having one does not prove it is complete, and Objective-C methods are not counted.
- **Game shaders**: of 638 Metal shaders recorded from real programs, those our compiler accepts whole. A few are fragments that no compiler would accept.

### Roadmap

**Foundation**: 3 of 6 ([tasks](../../issues/1))

- [x] Engine built from our own source
- [x] Manager: install, isolate, start and stop apps
- [x] Window: drop in an app and click it
- [ ] Checked on a real desktop, X11 and Wayland
- [ ] Runs on Ubuntu, Fedora, Arch and SteamOS
- [ ] First release to download

**Modern apps**: 2 of 6 ([tasks](../../issues/2))

- [x] Electron apps open
- [x] Electron apps draw on the GPU
- [ ] SwiftUI apps open
- [ ] Web views (WebKit, JavaScriptCore)
- [ ] Chromium's sandbox works
- [ ] 50 of the 100 most popular Intel apps open

**Feels native**: 12 of 14 ([tasks](../../issues/3))

- [x] Follows the dark or light theme
- [x] Ctrl+C and Ctrl+V as in any Linux program
- [x] Linux-style window buttons and menu bar
- [x] Apps find themselves installed in /Applications
- [x] Theme changes while an app is open
- [x] Links and notifications go to the desktop
- [x] Closing the last window quits the app
- [x] The desktop's own file dialogs
- [x] Shortcuts in menus are written as on the keyboard
- [x] Tray icons
- [x] Title bar and window buttons drawn by the desktop
- [x] Liquid Glass drawn with its blur and refraction
- [ ] Liquid Glass shapes that merge and move
- [ ] No Mac-only permission prompts

**Metal games**: 4 of 11 ([tasks](../../issues/4))

- [x] Metal draws through Vulkan
- [x] 95% of shaders recorded from real programs compile
- [x] A commercial Metal game reaches its menu
- [ ] A Metal game played through a level
- [x] Unity games reach their menu
- [ ] Unreal games reach their menu
- [ ] No stutter on first use of an effect
- [ ] Bindless resources and the Metal 3 family
- [ ] MetalFX upscaling
- [ ] Mesh shaders and ray tracing
- [ ] 70% of the frame rate of the Linux or Proton version

**Apple silicon apps**: 0 of 3 ([tasks](../../issues/5))

- [ ] Translator for Apple silicon code shipped
- [ ] Translated code kept between starts
- [ ] One Apple-silicon-only game playable

**Daily use**: 2 of 5 ([tasks](../../issues/6))

- [x] App menu entries and icons
- [x] "Open with" for files and links
- [ ] Sound checked in real apps
- [ ] Clipboard, drag and drop
- [ ] Native Wayland and sharp scaling

**Professional audio**: 0 of 3 ([tasks](../../issues/7))

- [ ] Audio input
- [ ] Low latency
- [ ] Plug-ins

### Tested apps
| App | State | Notes |
|---|---|---|
| LÖVE | Draws |  |
| Obsidian | Draws | Chromium sandbox off |
| VS Code | Draws | Chromium sandbox off |
| Zed | Draws |  |
| Godot | Draws |  |
| Transmission | Draws |  |
| Rectangle | Partly | starts into the tray, moving windows not tried |
| Audacity | Draws | up to its plugin dialog |
| osu! lazer | Draws | first-run screen |
| Taisei | Draws | story scene |
| Ruffle | Draws | no Flash file tried |
| Factorio demo | Draws | first three objectives of the tutorial played |
| Dolphin | Draws | its window, no game tried |
| PCSX2 | Draws | its window, no game tried |
| DuckStation | Draws | its window, no game tried |
| Cemu | Draws | its window, no game tried |
| Thrive | Draws | main menu and new game setup, then stays at loading shaders |
| GZDoom | Partly | start screen draws |
| YARG (Unity 6) | Draws | main menu |
| GravityMark | Partly | finds its files and starts; a shader with reference members stops the benchmark |
| Stats | Partly | gauges in the tray, network speeds missing |
| IINA | Draws | plays video with sound, opens files |
| Veloren | Not yet | crashes at start |
| Jumpy | Draws | main menu, no game played |
| Daggerfall Unity | Draws | 3D scene and setup screen, no game files tried |
| RetroArch | Draws | its menu, no game tried |
| Blender | Partly | opens, basic modelling works, shading wrong, Material Preview crashes |
| Firefox | Draws | welcome page |
| Telegram | Draws | welcome page |
| KeePassXC | Draws | first-start question |
| LocalSend | Draws | no transfer tried |
| Inkscape | Draws | opens files, drawing works |
| Sublime Text | Draws | opens, edits and saves files |
| iTerm2 | Draws | runs commands |
<!-- /progress -->

More: [app compatibility](docs/COMPAT.md), [Metal](docs/METAL.md), [known issues](docs/KNOWN-ISSUES.md), [plan](docs/PLAN.md). Everything was tested on one PC (CachyOS, Hyprland, RTX 4060).
Apps made only for Apple silicon do not run yet; Intel and universal apps do.

## Layout
| Path | What |
|---|---|
| `src/` | The manager: installs apps, gives each its own environment, starts and stops them |
| `ui/` | The window (Qt 6) |
| `patches/` | Our changes to Darling and its parts, with the exact versions they apply to; new ones wait in `queue/` |
| `tools/` | Build, test and screenshot scripts |
| `tests/` | Mac test programs and shaders |
| `progress/` | The numbers and pictures above |
| `docs/` | Goal, plan, architecture, compatibility, known issues |

## Building
There is no release to download yet. To build it, with 45 GB of free disk, on Arch or a relative of it (elsewhere in the container, see `Containerfile`):

1. `tools/setup.sh` gets the compiler, the libraries and the source at fixed versions, and configures the build.
2. `tools/build.sh` builds the engine. The first time took about 40 minutes with 12 to 14 jobs on an i7-14700F; `J=8 tools/build.sh` limits it to 8.
3. `ui/install.sh` builds the manager and window and installs them in `~/.local` (`--uninstall` undoes it).

## Contributing
People and AI tools are welcome, under rules that keep the project maintainable: [CONTRIBUTING.md](CONTRIBUTING.md). Code made with AI must come from
Claude Opus 5.6, GPT-Astra 6.3, Gemini Neon, or better.

## Licence
GPL-3.0-or-later. Each file in `patches/` keeps the licence of the project it changes; `patches/vendor/` holds unchanged copies of other projects.
Not connected with Apple. macOS and Metal are Apple's trademarks.
