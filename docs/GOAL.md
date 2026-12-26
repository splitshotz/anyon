# Goal
A Proton for macOS software: modern graphical Mac apps and games run on a normal desktop Linux PC, through an extremely
simple, low-friction interface, with near-universal compatibility, full graphics acceleration and the speed of a real Mac.

Priorities, in order:
1. Real-time Metal translation and performance.
2. MODERN apps and games work; aim for nearly everything, as Proton does for Steam.
3. Third-party apps and games only.
4. Our own open-source fork.
5. Seamless: an app feels like any other Linux program, and people can forget it was made for a Mac.

What seamless means
- Shortcuts, window buttons, full screen, file dialogs, links, notifications, tray, clipboard and drag and drop work as the desktop's own do.
- The app follows the desktop: dark or light, scale, fonts, language, default browser, the person's real folders.
- Nothing asks for something only a Mac has (move to Applications, System Settings, permissions that have no meaning here).
- No Mac menu bar where it has nothing to offer, above all over games. Starting an app shows the app, never Anyon.

Rules for everyone working here
- "Works" means seen working: a screenshot, a passing test or a measurement. Say what was not checked.
- Anyon is a universal translator: an app nobody here has ever tried should work. No code, setting or list may depend on which app
  is running. Apps are how gaps are found; what gets fixed is the macOS behaviour behind them.
- Every engine fix gets a test that fails without it and that does not need the app.
- Prefer the gap that stops the most apps over the last problem of one app.
- Clean room: public documentation, open source and black-box behaviour only. No Apple binaries disassembled, no leaked source,
  no bypassing copy protection.
- No sudo or system changes. Test apps run on hidden displays, silent, with a minimal environment.
- How changes are made: ../CONTRIBUTING.md. Where they belong: ARCHITECTURE.md.
- Build only with tools/build.sh, run apps only with tools/shot.sh, tools/checkall.sh or tools/run.sh: they hold the engine lock.
- Editing a widely included header rebuilds ~13,700 files: avoid it, or batch it.
- Commit only your own files, by name, on branch `anyon` of the submodule you changed.
- While others are mid-edit a full build can fail on their files. Build just your parts: `tools/build.sh Metal QuartzCore AppKit ...` builds those targets and installs.
