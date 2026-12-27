# For maintainers
## Every week
- App reports: `tools/anyondb.py add <issue>`, look at the line it wrote, commit. A fault that several apps share is a task.
- Tasks: turn reports into tasks, settle plans, mark them `ready` only with a "Done when" that a test or picture can settle. Free those without news for 14 days.
  Keep some `ready` tasks for people without the full engine (`mslc`, manager).
- Order: broken main, then what blocks many (such as a setup that fails on some PC), then the roadmap, then the rest.

## Review
Read in this order and stop at the first no. Is it the task? Is the cause shown? Right layer? Does the test fail without it? Could it be smaller?
Would someone else understand it in a year? Run what you merge: GitHub cannot build the engine, so apply engine changes with `tools/engine.sh sync` and test them yourself.

Labels only maintainers set: `ready`, `large-approved`, `no-test-needed`, `model-approved` (a model that is not on the list, seen as at least as capable;
add it to `.github/ai-models.json` if it will come again). Models improve: look at the list when a new generation comes out, and raise the versions.

Merge with "squash". Do not merge your own large change without a second pair of eyes once there is a second maintainer.

## Release
1. `tools/engine.sh sync`, then `tools/build.sh`.
2. `tools/release-check.sh` and look at its picture; `ctest` of mslc, `tests/msl/run.sh`. Every line must pass: read the output whole, not only its end.
3. `tools/engine.sh save` folds the queue in; `tools/engine.sh check` must say "same" for every part.
4. Update `progress/status.json` and `anyondb/apps.json` with what was seen, then `tools/progress.py --measure --issues`.
5. Commit, `tools/promote.sh`, push.

## Keeping it small
- Once a month: fixes from the list in [UPSTREAM.md](UPSTREAM.md) go to Darling, so that our patches shrink. `wc -l patches/*.patch` is the number to watch.
- Copies of other projects go in `patches/vendor/`, unchanged. Changes to them go in the part's own patch.
- Remove tools nobody used and issues nobody can reproduce.

## Taking over Darling's changes
Every week or two; Darling moves fast, and waiting makes it harder. In the engine folder of a maintainer, with everything saved:
1. `tools/engine.sh adopt`. It takes Darling's newest commit and the versions of its parts that Darling has recorded for it, because those were tried together,
   and merges them with our changes. `patches/versions` and the patches are written only when all of it is merged.
2. Where both sides changed the same lines it stops and names the files. If Darling now does the same thing, take theirs and drop ours. Commit there and run it again.
3. Look through [UPSTREAM.md](UPSTREAM.md): what Darling now has leaves the list.
4. Build, then `tools/lostsyms.py <stable engine> <dev engine>`: a merge drops functions without any error. Bring back what is public.
   If Darling wrote its own version of something we have, compare the initializers and options as well, and build our tests against it.
5. The whole release list above, with a look at every picture: in December 2026 one app had lost its text and icons and still "passed".
   If something got worse and cannot be fixed soon, go back: `refs/anyon/before-adopt` in each part is where it was.

**Before every push of major work**, look at what Darling has done since: new commits in it and in its parts, and whether they fix or touch the same things
(`git merge-tree --write-tree HEAD <their commit>` in a part shows conflicts without changing anything). Take it over first if the overlap is small; otherwise push
and take it over as the next step. A line of docs/UPSTREAM.md that Darling has fixed itself is removed, and its version is kept unless ours passes a test that theirs fails.

Needed before that? A single fix can be taken over with `git cherry-pick -x` in its part; the next `adopt` sees that both have it.

This is how Proton and Wine do it, looked up in Valve's repositories in December 2026: Proton's Wine is a branch on a fixed release of Wine (`proton_10.0` on Wine 10.0),
a new major version starts again from a newer release, and in between Valve picks single fixes from newer Wine (about half of the last 400 commits of `proton_11.0`).
Fixes that suit everybody go to Wine, which let Proton's own patches shrink from 380 to 214 when it moved from Wine 3.16 to 4.2
([CodeWeavers](https://www.codeweavers.com/about/blogs/aeikum/2019/3/27/how-proton-helped-improve-wine-42)). What we do differently: Darling has no releases to wait for, so we follow its main
branch; and Proton carries workarounds for single games, which we do not.

## Growing
A regular with several good changes in an area gets that area in `.github/CODEOWNERS`. When the first person besides the owner can push,
protect `main`: pull requests only, one approval, the checks `policy`, `manager`, `tools`, `patches` and `shaders` required.
