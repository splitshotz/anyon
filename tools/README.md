# Tools
Each file says in its first lines how it is used. Scripts that start Mac programs do so on a hidden display, away from your session.

## Every day
| | |
|---|---|
| `setup.sh` | [--source-only]: everything for building the engine on a new PC, pinned in `setup.lock`; `setup.packages` and `setup.modules` are what the system must have |
| `package.sh` | [version]: the download that runs without a compiler, from the finished build: engine, manager, window, their libraries (pinned in `package.lock`), licences and `package-install.sh`; `package.py` looks into the files |
| `package-test.sh` | <system folder>...: installs, uses, updates and removes that download in clean systems |
| `build.sh` | [targets]: rebuild what changed and install it as engines/dev, with the private runtime libraries wired in |
| `engine.sh` | get, export, sync, check, save: the engine's source and `patches/` (CONTRIBUTING.md, "Engine changes") |
| `contrib.py` | check --body <form>: does a pull request follow CONTRIBUTING.md? Run it before opening one |
| `ctest.sh` | <file.c\|m>...: build small Mac tests with the frameworks their "// CFLAGS:" line names (or $FW) and run each on a hidden display |
| `checkall.sh` | [seconds]: start every installed test app on a hidden display, five at a time, and say what each one shows |
| `release-check.sh` | [folder]: everything the development engine must pass before promote.sh, with pictures of 22 apps |
| `play.sh` | <folder for pictures> <app id> <step>...: start an app on a hidden display, click, type, take pictures, end it |
| `shot.sh` | <seconds> <out.png> <command...>: run a command on a hidden gamescope display, then save the composited picture |
| `kwinshot.py` | <seconds> <out.png> <command...>: like shot.sh, on a hidden KDE desktop, which gives windows title bars |
| `run.sh` | <mac program> [args]: run it in the shared test prefix with a minimal environment |

## Tests and programs for them
| | |
|---|---|
| `macbuild.sh` | file.{c,m} [extra ld flags]: cross-build a small Mac program -> ~/.local/share/anyon/tests/<name> |
| `swifttest.sh` | <file.swift> [extra ld64 args]: build one Mac Swift program against the build's modules, run it with run.sh in a hidden display |
| `swiftui.sh` | [name...]: every SwiftUI program of `overlays/tests/swiftui_gui_*.swift`, six at a time on hidden displays (half a minute) |
| `hid.sh` | <command...>: run a command on a hidden gamescope display (no window appears) and return its output and status |
| `guitest.sh` | <test name>...: run built Mac test programs (tools/macbuild.sh) that need a display, on a hidden one |
| `overlay.sh` | <name> <framework>...: a copy of the dev engine with these parts from the build tree, to try a change without a full build |
| `xclose.py` | ask every shown window of the X display $DISPLAY to close, the way a desktop's own close button does (WM_DELETE_WINDOW). |
| `getapps.py` | Download current Mac apps (Intel variant) by Homebrew cask name, checking their published sha256. |
| `hfslinks.py` | <image.dmg> <folder 7z unpacked it to>: fill in the hard links of an HFS+ disk image. |

## Many apps at once
| | |
|---|---|
| `batch.sh` | <seconds> <app[:arg]>...: shot.sh for several installed test apps, five at a time, with the first load error of each |
| `games.sh` | <folder for pictures> <app id>...: start apps from the test home, three at a time, and say what stopped each one |
| `firstrun.sh` | <seconds> <folder> <app>...: install downloaded apps and start each for the first time, as a person would, with no arguments or settings |
| `hyprshot.sh` | <seconds> <out.png> <command...>: like `shot.sh`, as a native Wayland client of a hidden Hyprland |
| `waylandrun.sh` | <mac program>: `run.sh` for the `*-wayland.sh` tests, which bring a compositor of their own |
| `runapps.py` | Launch each app in its own prefix on a hidden gamescope display; record windows, first error and a screenshot. |

## Finding what is missing or wrong
| | |
|---|---|
| `missing.py` | [app...]: Apple symbols and libraries each test app imports that the engine does not provide. |
| `lostsyms.py` | <old engine> <new engine>: what the old one exports and the new one no longer does, for after a take-over |
| `missing_sel.py` | [apps]: Objective-C methods that apps call but neither they nor any engine library implement. |
| `macho_syms.py` | Imports and exports of a Mach-O file, read the way dyld reads them |
| `crash.sh` | <app> [args]: run a test app off-screen with core dumps on, then print the crashing thread. |
| `segv.py` | <app> [args]: run a test app and print where it crashed, with names |
| `sample.py` | <part of the Mac program's path> <report file> <seconds> <command...>: a sampling profiler that needs no privileges. |
| `viewtree.sh` | <folder> <app id>: start an app on a hidden display and print its windows, views and layers (tools/viewtree.m) |
| `xtree.py` | print the windows of the X display $DISPLAY as a tree, with position in the parent, size and whether each is mapped. |
| `gpuinfo.py` | <port> [seconds]: ask a running Chromium/Electron app (started with --remote-debugging-port) which GPU path it uses |
| `shim.py` | <app> <framework install path> <file.c>: experiment only: replace a framework in one test prefix |

## Metal
| | |
|---|---|
| `corpus.sh` | <mslc> [folder]: compile every shader recorded from real programs; how many work, and what stops the others |
| `apilist.py` | <folder>: the names of everything public in the frameworks of macOS, from the index of Apple's documentation. The lists stay out of the repository |
| `apicheck.m` | <list> <result>: asks the system it runs on, the engine or a Mac, which of those names it has. A name that is there need not work |
| `hollow.py` | `[part ...] \| --all dir ... \| --stubs [engine]`: lists empty/constant/unused-arg functions or compiled stub functions and stub-only ObjC classes in an engine |
| `mtltrace.sh` | <app id> <out dir> [seconds] [args]: run an app on a hidden display and record every Metal shader it compiles |

## Releases
| | |
|---|---|
| `promote.sh` | make the current development engine the one the user's apps use. Run tools/checkall.sh first. |
| `progress.py` | [--measure] [--issues]: draw progress/*.svg and the progress part of README.md; --issues also updates the overview issue of each area on GitHub. |

## Used by the others
| | |
|---|---|
| `env.sh` | source me: build environment for the engine (everything private to ~/.local/share/anyon) |
| `testenv.sh` | Keeps test programs away from the user's session and files |
| `testbus.conf` | A message bus for tests that starts no services |
| `viewtree.m` | The library `viewtree.sh` loads into an app |
| `b.sh` | build.sh -k 0 with a short summary of what failed |
