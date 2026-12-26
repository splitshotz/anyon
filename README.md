# Anyon
Runs Mac apps and games on Linux, the way Proton runs Windows games. Drop in a `.dmg`, `.zip` or `.app` and click it.

**Early development.** Several apps start and draw, but none has been used at length, and no big Metal game runs yet.

Anyon is a window and an app manager on top of a modified [Darling](https://github.com/darlinghq/darling), which
translates macOS system calls and frameworks. Metal is translated to Vulkan. No Apple software is included or downloaded.

## What works
Tested on one PC: CachyOS, Hyprland, RTX 4060. "Draws" means it opened and showed the right picture, nothing more.

| Draws | Does not work yet |
|---|---|
| LÖVE, Obsidian, VS Code, Zed, Godot, Transmission, Rectangle, Audacity (up to its plugin dialog) | Stats (no window), IINA (needs JavaScriptCore) |
| osu! lazer, Taisei, Ruffle | Factorio demo, GZDoom, Veloren, GravityMark, Unity games |

- Apps made only for Apple silicon do not run. Intel and universal apps do.
- VS Code and Obsidian were only tested with Chromium's own sandbox off.
- Details: [METAL.md](METAL.md), [KNOWN-ISSUES.md](KNOWN-ISSUES.md). Plan: [PLAN.md](PLAN.md).

## Layout
| Path | What |
|---|---|
| `src/` | The manager: installs apps, gives each its own environment, starts and stops them |
| `ui/` | The window (Qt 6) |
| `patches/` | Our changes to Darling and its parts, with the exact versions they apply to |
| `tools/` | Build, test and screenshot scripts |
| `tests/` | Mac test programs and shaders |

## Building
There is no release or one-step build yet. `tools/engine.sh get` downloads Darling (several GB) and applies the patches;
`tools/build.sh` builds the engine from a configured `build/`; `ui/install.sh` builds the manager and window and installs them
in `~/.local` (`--uninstall` undoes it). The full path from an empty machine has not been tested.

## Licence
GPL-3.0-or-later. Each file in `patches/` keeps the licence of the project it changes.
Not connected with Apple. macOS, Metal and Logic Pro are Apple's trademarks.
