# Contributing
Anyon aims to do for Mac apps what Proton does for Windows games. Help is welcome from people and from people who use AI tools.
The rules below exist so that many can work at once and the engine stays something one person can still understand.
A check on every pull request enforces the ones a script can judge; a maintainer judges the rest.

## In short
1. Choose an area in the [overviews](../../issues?q=is%3Aopen+label%3Aoverview); each lists its steps and its tasks. Take a task marked [`ready`](../../issues?q=is%3Aopen+label%3Aready+no%3Aassignee): comment `/claim`.
2. Fix the cause, in the right layer, with a test that fails without the fix.
3. Open one small pull request for it and show what you ran.

Read [docs/GOAL.md](docs/GOAL.md) (what matters most), the roadmap in the [README](README.md#roadmap) and
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) (what belongs where) first.

## Tasks
- Everything starts with a task, except a fix of up to 40 lines outside the engine.
- No task for your idea? Open one. It is `needs-design` until its plan and its "Done when" are agreed, then `ready`.
  Code written before that may be turned down, however good it is.
- At most two tasks and two open pull requests per person. Say how it goes within 14 days, or the task is free again. `/release` gives it back.
- Tasks that move a roadmap step come first. Reports that an app fails are useful without any code.
- A dead end is a result: write it in the task, and in [docs/KNOWN-ISSUES.md](docs/KNOWN-ISSUES.md) if others would walk into it.

## Using AI
**Code made with AI must come from a frontier model that is fit for deep systems work: Claude Opus 5.6, GPT-Astra 6.3, Gemini Neon, or better.**
- This holds for every model that designs, writes or changes code, sub-agents and editor completions too. Smaller models may search and
  read for you. Smaller versions of an allowed model (mini, flash and the like) do not count as it.
- Newer versions of the same line are fine. Another model that is at least as capable: ask in the task before you start; a maintainer
  decides and adds it to [.github/ai-models.json](.github/ai-models.json).
- Name the models in the pull request form, not in commit messages.
- We cannot see which model you used. We can see the result: whoever names a wrong model, or cannot explain their change, does not get another review.
- You answer for every line. Answer a reviewer's questions yourself instead of pasting a tool's reply.
- Point your tool at [AGENTS.md](AGENTS.md); most read it by themselves.

## What makes a change good
- **The cause, not the app.** No checks for an app's name or identifier in the engine. If an app needs a setting, it goes in the manager.
- **The documented behaviour.** Link to Apple's public documentation, or say that it was observed, and how. Mark guesses with `GUESS:`.
- **Honest gaps.** A function that cannot do its work returns the documented error. It never claims success.
- **Clean room.** Nothing from Apple's binaries, disassembly, leaked source or files of macOS, and no bypassing of copy protection.
  Read [docs/CLEAN-ROOM.md](docs/CLEAN-ROOM.md) before your first change; it also says who should not work on a part.
  Ask before you use code from another project; its licence must fit.
- **Small.** One thing per pull request, at most 800 added lines besides tests and documents. No drive-by clean-ups or reformatting.
- **No second way.** Search for what exists and extend it. A new dependency, setting, background process or abstraction needs a reason in the task.
- **Less is better.** Remove what your change makes useless. Comments say why, not what.
- **Measured.** "Works" means a passing test, a picture or a number. For speed: before and after, same machine, more than one run. Say what you did not check.

## Engine changes
The engine is [Darling](https://github.com/darlinghq/darling) and its parts plus our patches. You edit normal source in `engine/`, and each change travels
as a small folder of its own in `patches/queue/`, so two people's work does not collide.
```
tools/engine.sh get mslc              # one part (names: patches/versions), seconds; without a name: everything, several GB
cd engine/src/external/metal/deps/mslc && ...edit, test, git commit
tools/engine.sh export 0123-bindless  # writes patches/queue/0123-bindless/: 0123 is the task, with zeros
git pull && tools/engine.sh sync      # later: bring engine/ up to date; refuses to drop work you have not exported
```
Commit the queue folder. Leave the other files in `patches/` alone: maintainers fold the queue into them.
The engine's own [rules for contributors](https://github.com/darlinghq/darling/blob/master/AGENTS.md) hold too.

What you can build today:

| Part | Needs | Tests |
|---|---|---|
| Manager, `src/` | Rust | `cargo test` |
| Window, `ui/` | Qt 6.8 or newer with Shader Tools, Python 3 | `cmake -S ui -B ui/build -DBUILD_TESTING=ON && cmake --build ui/build && ctest --test-dir ui/build --no-tests=error --output-on-failure` |
| Shader compiler, `mslc` | CMake, a C++ compiler, SPIRV-Tools | `ctest`, `tests/msl/run.sh` |
| The rest of the engine | `tools/setup.sh` gets the compiler, libraries and source and configures the build: 45 GB of disk, best with 16 GB of memory and 8 cores or more. Written for Arch and its relatives; elsewhere use the `Containerfile` | `tools/ctest.sh <test>`, [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) |

## Before you open a pull request
Fill in [the form](.github/PULL_REQUEST_TEMPLATE.md) as a file and run the same check as GitHub does:
```
tools/contrib.py check --body my-form.md
```
Then a maintainer reviews it: right layer, real cause, test, no leftovers. Two rounds without getting closer means the plan is wrong: back to the task.
Changes are merged as one commit with a subject such as `X11 clipboard: notice every copy`.

## Licence
You give your work under GPL-3.0-or-later, and engine changes under the licence of the project they change. Security problems: [SECURITY.md](SECURITY.md).
