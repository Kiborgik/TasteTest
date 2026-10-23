# Contributing to TasteTest

## What kind of changes fit

TasteTest is meant to stay a single folder that works when copied into `ReplicatedStorage`, with the same core running in Roblox Studio and under Lune. Before starting work, check your idea against these constraints:

- The framework has to keep working with nothing else installed. Changes that depend on Rojo, Wally, a build step, or a companion plugin will not be merged.
- Core code runs in both runtimes. Roblox-only APIs are acceptable behind a runtime guard (`Capture.install` in `capture.luau` shows the pattern), as long as the behavior in the other runtime is documented.
- Each module has one job: `registry` (`describe`, `it`, hooks and collecting specs), `executor` (running tests and hooks), `capture` (collecting and sorting output), `matchers`, `format`, `context`, `spyOn` and `runner` (`runAll` and the verdict). A new top-level module must be added to the module list in `Tools/BuildRbxm.luau`; the build refuses to run when that list and the files do not match.
- The public API (`Start.luau` exports, `runAll` opts, verdict fields, matcher behavior) stays backward compatible. Additive changes are fine; behavioral changes need a strong reason and a CHANGELOG entry describing exactly what changed.

Snapshot testing, module mocking, fake timers, and parallel execution are out of scope. The README explains the reasoning, and Jest Lua already covers those needs.

## Development setup

1. Clone the repository.
2. Install [Lune](https://github.com/lune-org/lune); it is a single binary.
3. Run `lune run Tests/RunInLune.luau` from the repo root. A passing run exits 0 and reports no unexpected warnings.

To test inside Roblox Studio as well, copy the folder into `ReplicatedStorage` of any place and run:

```lua
local TasteTest = require(game.ReplicatedStorage.TasteTest.Start)
print(game:GetService("HttpService"):JSONEncode(TasteTest.runAll(game.ReplicatedStorage.TasteTest.Tests)))
```

CI runs the Lune suite on every push and pull request. If a change affects Studio-only behavior (Instance discovery, LogService capture), verify it manually in Studio and describe what you did in the pull request.

## Tests

Behavior changes need specs in `Tests/`; a new spec file also gets an entry in the list inside `Tests/RunInLune.luau`, and the Lune run fails when a `Tests/*.spec.luau` file is missing from that list. For bug fixes, include a regression test and confirm it fails on the old code before fixing.

Only one `runAll` can run at a time, so the runner is tested in two ways. Small behaviors are tested by calling the module functions directly (`executor.runFn`, `executor.runTest`, `capture.classify`, `matchers._evaluate`). `Tests/Timeouts.spec.luau`, `Tests/TestFeatures.spec.luau`, `Tests/WarningGate.spec.luau` and `Tests/Matchers.spec.luau` show how, including how to fake the wait function so timeout tests run without really waiting. Whole-run behavior (focus, hook failures, ordering, registration errors) goes into `Tests/SelfCheck.luau`, which runs small made-up suites through `runAll` and checks the verdict fields.

The suite runs with the strict warning gate enabled. If a change legitimately emits a warning, add it to the allowlist in `Tests/Suite.luau` together with a reason rather than loosening the gate; both the Lune entry and Studio runners read it.

Tests must be deterministic: nothing timing-dependent, no raw `math.random`, no reliance on `pairs` ordering. Pass time and random functions in as parameters.

## Code and docs style

Plain Luau, four-space indent, LF line endings (enforced through `.gitattributes`). Write comments only where they capture a constraint the code itself cannot show. Keep user-facing error messages in ASCII, and include the name of the matcher or function that produced them.

When public behavior changes, update `README.md`, the matching page under `skills/tastetest/references/`, `skills/tastetest/SKILL.md` if the recipe changed, and the Unreleased section of `CHANGELOG.md`. `GUIDE.luau` is a short copy of the skill that lives inside the place for Studio assistants, so a change to one usually needs the same change in the other. The skill folder must stand on its own (its folder name matches the skill's `name`, and it only links to files inside it), so it can be copied into any agent's skills folder. Code examples in the docs should work when pasted as they are.

Write docs in plain English: short sentences, one change per changelog bullet, and say what a change means for the person using TasteTest.

## Pull requests and releases

Keep a pull request to one logical change, and split refactors from fixes. In the description, state what changed, why, and how it was verified (Lune output, Studio notes, or both). Commit messages are short imperative sentences without attribution trailers.

Versions follow semver. Before 1.0, a release that changes existing behavior bumps the minor version (0.2 to 0.3); a release with only fixes bumps the patch version. Contributors add their changes under an Unreleased heading in `CHANGELOG.md`; maintainers do the release:

1. Rename the Unreleased heading to the new version and date, for example `## 0.3.0 (2026-10-23)`.
2. Commit, then create and push the tag: `git tag v0.3.0` and `git push origin v0.3.0`.
3. The release workflow runs the tests in Lune, builds `TasteTest.rbxm` with `Tools/BuildRbxm.luau`, and attaches it to a new GitHub release.
4. Optionally, download the release file and compare it with a local build using `Tools/VerifyRelease.luau`.
