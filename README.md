> **Branch `next`: work in progress, not fully tested.** It may not build. Use [`main`](https://github.com/splitshotz/anyon/tree/main), which passed every check.

# Anyon
Runs Mac apps and games on Linux, the way Proton runs Windows games. Drop in a `.dmg`, `.zip` or `.app` and click it.

![The Anyon library beside Blender rendering a lighthouse and a terminal showing the Linux kernel and Blender’s Mach-O executable](screenshot.webp)

*Captured on CachyOS Linux with Hyprland. We created the island in the Mac build of Blender 4.5.18, saved it, reopened it through Anyon and switched the viewport to rendered shading.*

**Early development.** How much works varies by app. [AnyonDB](anyondb/README.md) lists what we tried on X11 and Wayland.

Anyon is a window and an app manager on top of a modified [Darling](https://github.com/darlinghq/darling), which
translates macOS system calls and frameworks. Metal is translated to Vulkan. No Apple software is included or downloaded.

Anyon is to Darling what Proton is to Wine: we take over its progress, and [what is useful to everybody](docs/UPSTREAM.md) is meant to go back.

<!-- progress: written by tools/progress.py from progress/status.json -->
## Progress
[![roadmap](progress/badge-roadmap.svg)](#roadmap) [![tested apps that open](progress/badge-apps.svg)](anyondb/README.md) ![macOS symbols (non-stub)](progress/badge-functions.svg) ![game shaders that compile](progress/badge-shaders.svg)

[![progress map](progress/progress.svg)](progress/progress.svg)

Measured 2026-12-27. What the numbers mean:
- **Roadmap**: steps finished, all counted the same. The remaining ones are larger than the finished ones.
- **Apps that open**: the app showed the right picture, on X11 and on Wayland where both were tried. Most were not used at length. [AnyonDB](anyondb/README.md) says for each app what was seen.
- **macOS symbols**: of the public system functions and classes that 44 real Mac programs link to, those the engine exports outside of generated stubs (117 stub exports excluded). Exporting a name still does not prove it is complete, and Objective-C methods are not counted.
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

**Daily use**: 3 of 6 ([tasks](../../issues/6))

- [x] App menu entries and icons
- [x] "Open with" for files and links
- [ ] Sound checked in real apps
- [x] Camera (seen with artificial cameras, not yet with a real one)
- [ ] Clipboard, drag and drop
- [ ] Native Wayland and sharp scaling

**Professional audio**: 0 of 3 ([tasks](../../issues/7))

- [ ] Audio input
- [ ] Low latency
- [ ] Plug-ins
<!-- /progress -->

More: [AnyonDB: which apps run](anyondb/README.md), [Metal](docs/METAL.md), [known issues](docs/KNOWN-ISSUES.md), [plan](docs/PLAN.md). Everything was tested on one PC (CachyOS, Hyprland, RTX 4060).
Apps made only for Apple silicon do not run yet; Intel and universal apps do.

## Install
A first test release, for 64-bit Intel and AMD PCs with Ubuntu 24.04, Debian 13, Fedora 40 or anything newer, in one command:

```
curl -fsSL https://github.com/splitshotz/anyon/releases/download/v0.1.0-beta.1/install.sh | bash
```

It downloads about 260 MB, checks them, and puts everything in your home folder: no `sudo`, and no program becomes the default for anything. Then open **Anyon** from
your app menu and add a `.dmg` or `.zip`. `~/.local/lib/anyon/install.sh --uninstall` takes it away again and keeps your Mac apps. Ubuntu blocks what Mac apps need here until
you allow it once; the installer then shows the command. Expect rough edges: [AnyonDB](anyondb/README.md) says which apps run, [known issues](docs/KNOWN-ISSUES.md) what does not.

## Layout
| Path | What |
|---|---|
| `src/` | The manager: installs apps, gives each its own environment, starts and stops them |
| `ui/` | The window (Qt 6) |
| `patches/` | Our changes to Darling and its parts, with the exact versions they apply to; new ones wait in `queue/` |
| `tools/` | Build, test and screenshot scripts |
| `tests/` | Mac test programs and shaders |
| `anyondb/` | AnyonDB: how well each app runs |
| `progress/` | The numbers and pictures above |
| `docs/` | Goal, plan, architecture, known issues, what goes back to Darling |

## Building
To build it yourself, with 45 GB of free disk, on Arch or a relative of it (elsewhere in the container, see `Containerfile`):

1. `tools/setup.sh` gets the compiler, the libraries and the source at fixed versions, and configures the build.
2. `tools/build.sh` builds the engine. The first time took about 40 minutes with 12 to 14 jobs on an i7-14700F; `J=8 tools/build.sh` limits it to 8.
3. `ui/install.sh` builds the manager and window and installs them in `~/.local` (`--uninstall` undoes it).

`tools/package.sh` makes the download from a finished build, `tools/package-test.sh` tries it in clean systems.

## Contributing
People and AI tools are welcome, under rules that keep the project maintainable: [CONTRIBUTING.md](CONTRIBUTING.md). Code made with AI must come from
Claude Opus 5.6, GPT-Astra 6.3, Gemini Neon, or better.

## Licence
GPL-3.0-or-later. Each file in `patches/` keeps the licence of the project it changes; `patches/vendor/` holds unchanged copies of other projects.
Not connected with Apple. macOS and Metal are Apple's trademarks.
