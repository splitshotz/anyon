# Anyon: Mac apps and games on Linux

Open-source project. Started 25 December 2026. Like Proton, but for macOS software.

## Decisions
1. Third-party apps and games only.
2. Fast, real-time Metal translation and **modern** apps and games are the top priority. Aim to make nearly everything run.
3. Target: normal desktop Linux PCs (x86-64).
4. We keep our own open-source fork of Darling. Anyon is to it what Proton is to Wine: not a competitor. What is of use to everybody goes back ([list](UPSTREAM.md)).
5. Name: Anyon.

Long-term yardstick: Proton, where about 90% of Windows games launch and roughly 83% are rated Gold or better (October 2025 figures).

## Design
| Layer | What it is |
|---|---|
| App | Library, one-click install, settings, compatibility rating |
| Manager | One isolated environment per app, updates, undo |
| App profiles | What the person chose for an app, such as its arguments. Never fixes: an app must work without one |
| Pinned runtime | Exact library versions (LLVM 21, FFmpeg 8), shipped with Anyon |
| Engine | Fork of Darling: Metal to Vulkan, Apple-silicon translator (Dynarmic) |

## Phases (each ends with a pass/fail test)
1. **Foundation**: engine built from our own source, pinned runtime, manager, first window.
   *Done when* a drag-in install of LÖVE and Transmission runs with no terminal on Ubuntu, Fedora, Arch and SteamOS.
2. **Modern apps open**: Electron first, then missing functions ranked by how many apps need them, then SwiftUI.
   *Done when* 50 of the 100 most popular apps with an Intel version open and pass a scripted check.
3. **Metal** (alongside phase 2): newer GPU families, Metal 3 and 4, mesh shaders, ray tracing, MetalFX, saved shader caches.
   *Done when* a Metal game reaches at least 70% of the frame rate of its Linux or Proton version on the same PC.
4. **Apple-silicon-only apps and games**: ship the translator, translate ahead of time, cache the result.
   *Done when* the CPU tests run at 2x native or better and one Apple-silicon-only game is playable.
5. **Daily use**: Wayland, sharp scaling, clipboard, drag and drop, file dialogs, sound, icons.
6. **Professional audio and demanding games.**

## Rules
- Never bundle or download software that belongs to macOS, or copy files out of macOS.
- Clean-room only: no disassembly of Apple code, no leaked source.
- Never bypass copy protection.
- No workarounds for single apps, neither in the engine nor in profiles.
- Progress is measured on apps that were not used while developing: a fresh set of popular apps, each counted by its first start.
- Record what was tested, on what, and what was not.
