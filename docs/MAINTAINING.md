# For maintainers
## Every week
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
4. Update `progress/status.json` and `docs/COMPAT.md` with what was seen, then `tools/progress.py --measure --issues`.
5. Commit, `tools/promote.sh`, push.

## Keeping it small
- Once a month: fixes that are not about us go to Darling, so that our patches shrink. `wc -l patches/*.patch` is the number to watch.
- Move to a newer Darling at least every three months: change the commits in `patches/versions`, fix what no longer applies, run the whole release list.
- Copies of other projects go in `patches/vendor/`, unchanged. Changes to them go in the part's own patch.
- Remove tools nobody used and issues nobody can reproduce.

## Growing
A regular with several good changes in an area gets that area in `.github/CODEOWNERS`. When the first person besides the owner can push,
protect `main`: pull requests only, one approval, the checks `policy`, `manager`, `tools`, `patches` and `shaders` required.
