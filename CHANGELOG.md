# Changelog

## Unreleased

### Fixed

- A `describe.only` that throws while it registers its tests now cancels its own focus, so the rest of the run still runs. Before, the focus stayed on and every other test was skipped.
- When the wait function passed to `runAll` throws, the test fails with `scheduler failed` instead of the error escaping the run. Its cleanups still run, the test context is cleared, and log capture still disconnects.

### Internal and docs

- `Tests/Suite.luau` reports a focused run as a problem, so CI and the Studio meta-suite fail when a `.only` limits the suite.
- The release model carries the `LICENSE` text as a `LICENSE` ModuleScript, so the notice travels with every copy.
- The build's round-trip check and `Tools/VerifyRelease.luau` share `Tools/PackageTree.luau`, which also rejects anything placed under a ModuleScript.

## 0.3.0 (2026-10-23)

This release changes some behavior that existing suites can notice. Read "Changed" before you upgrade.

### New

- `expect(x).toBeNil()` and `expect(x).toBeDefined()`. When they fail, the message shows the actual value instead of just `false == true`.
- `expect(thing).toHaveAttribute(name)` and `toHaveAttribute(name, value)` check an attribute on anything that has `GetAttribute`. The failure message names the attribute and the value it found.
- `TasteTest.spyOn(module, "fn")` swaps a module function for a spy during one test, so you can check how it was called. The original comes back when the test ends, even if the test fails. A third argument replaces what the function does.
- `expect.assertions(n)` fails a test unless exactly `n` checks ran, and `expect.hasAssertions()` fails it if none ran. Use them when your checks sit inside callbacks that might never fire.
- `expect.soft(x)` records a failed check and lets the test carry on, so one run shows every wrong field instead of stopping at the first one.
- `onTestFinished(fn)` lets a test add its own cleanup. It runs after `afterEach`, even when the test failed.
- `it.failing(name, fn)` marks a test for a known bug. It passes while the bug is still there and fails once the bug is fixed, which reminds you to turn it back into a normal test.
- New `runAll` options: `forbidOnly` fails the run if an `.only` was left in, `filter` runs only the tests whose names match, and `passWithNoTests` allows a run with no tests.
- The verdict says whether the run was focused (`verdict.focused`), and every failure says what kind it is (`kind`), for example a test, a hook or a spec that did not load.
- A spec can be listed as `{ name = ..., load = fn }`, so it is only loaded when it runs. When a Roblox spec fails to `require`, the failure includes the original error after `caused by:`.
- `TasteTest.matcherUtils` gives custom matchers the same comparison and formatting helpers the built-in matchers use.

### Changed

- `verdict.ok` is false when a `beforeAll` or `afterAll` hook threw, or when the run had no tests. Set `passWithNoTests = true` to allow an empty run.
- Tests and nested `describe` blocks run in the order you wrote them.
- A block whose tests are all left out (by `.only`, `.skip` or a filter) no longer runs its `beforeAll` and `afterAll`.
- A spec that fails to load, or a `describe` that throws while it registers its tests, counts as a failure even in a focused run or inside a skipped block. A `describe` that throws also cancels any `.only` it added.
- Using a matcher the wrong way now fails under `.never` too, instead of quietly passing. Custom matchers can report wrong use by returning a third value. Number matchers refuse an expected value that is not a number, and `toBeCloseTo` refuses a digit count that is not a whole number.
- `toEqual`, `toContain`, `toHaveBeenCalledWith` and `toMatchObject` read tables directly and ignore metatables, so `__index`, `__eq` or a strict fixture's guard cannot change the result.
- In `it.each` and `describe.each`, a row that starts with nil, like `{ nil, "x" }`, passes its values in order instead of being read as named values.
- An unknown matcher name raises an error, and `addMatcher` will not replace a built-in matcher unless you pass `{ override = true }`.
- Failure messages are only built when a check fails.

### Fixed

- A failed `expect` inside a signal handler, `task.spawn` or a coroutine now fails the test. Before, it only printed an error. Passing checks there still count for `expect.assertions`.
- Each `afterEach` runs on its own with its own timeout, so a cleanup that errors, hangs or yields no longer stops the cleanups after it.
- `beforeAll` and `afterAll` have a timeout too. A hook that never finishes fails its block instead of freezing the whole run.
- `it.failing` only flips the result of the test and its `beforeEach` hooks. A failing `afterEach` or `onTestFinished`, or a failed soft check inside one, still fails the test. A cleanup added by another cleanup now runs.
- A failure points at the line in your spec that made the check, not at a line inside TasteTest.
- `toEqual` handles tables that contain themselves. NaN equals NaN only for plain numbers, so two vectors with NaN in them are compared normally and different vectors never count as equal.
- `toThrow` reads a thrown table's message through its `__tostring`, also when the metatable is locked with `__metatable`. A table without `__tostring` is shown as a short list of its fields. `.never.toThrow` and `.never.toMatchObject` messages now include the value.
- `spyOn` on a function that the target gets through `__index` (a class method, for example) removes the temporary field when the test ends, so the object uses the shared method again.
- `$name` placeholders in `each` test names can contain underscores. A test name that is not a string, or a hook that is not a function, fails straight away. Adding tests or hooks while a test is running raises an error instead of being ignored.

### Internal and docs

- The runner is split into smaller modules: `registry`, `executor`, `capture`, `format` and `runner`. `Tests/Suite.luau` holds the checks both test entry points share.
- `Tests/SelfCheck.luau` checks TasteTest's own results with plain comparisons before the main self-test, so a broken `expect` cannot hide a broken runner. `Tests/RunInLune.luau` prints hook errors and fails on any self-check failure.
- The release build uses a fixed list of modules. `Tools/VerifyRelease.luau` expects exactly one `TasteTest` folder and rejects extra objects or duplicate modules.
- The agent skill moved to `skills/tastetest/`, so that folder can be copied on its own. The README, the reference pages and `GUIDE.luau` describe everything above.

## 0.2.1 (2026-06-11)

- `GUIDE.luau` ships inside the place as a ModuleScript. Studio's built-in Assistant only sees what is in the place, not files on disk, so you can tell it "Read ReplicatedStorage.TasteTest.GUIDE and follow it" and it writes correct specs. The guide is a short version of the agent skill, and CONTRIBUTING explains how to keep the two in step.
- Building on Windows now produces exactly the same model file as building in CI. `Tools/VerifyRelease.luau` compares a downloaded release with a local build, module by module.

## 0.2.0 (2026-06-10)

- Releases: `Tools/BuildRbxm.luau` builds `TasteTest.rbxm` (the framework and its own tests) and checks that the file reads back exactly. Pushing a version tag runs the tests, builds the model and attaches it to a GitHub release. The README has a CI badge, a way to install in Studio from the release file, and an example of real failure output.
- CONTRIBUTING.md explains what belongs in TasteTest (no setup, runs in both Roblox and Lune, and a list of features it will not add), how to set up Lune, the test-first rule, how to test through seams, and pull request conventions. The README now opens with the two ideas behind TasteTest: no setup, and easy for AI agents to use.
- Fixes before the first release: `it.each` rows with nil gaps (`{ "a", nil, "c" }`) keep every value in place. An `it.each` template can take options per test (`it.each(rows)(name, fn, { timeout = s })`). A broken Lua pattern passed to `toThrow` reports itself instead of hiding the test's real failure. The runner can no longer get stuck after an error during `runAll` setup. Matcher messages use plain ASCII. The docs now say that `toEqual` ignores metatables, `durationSec` is CPU time, and a warning printed in the very last frame may be missed.
- Warning gate: warnings printed during a run are collected and sorted using `opts.expectedWarnings`, a list of text snippets you expect to see, each with an optional reason. The verdict reports `capturedWarnings`, `expectedWarnings`, `unexpectedWarnings` and `warningsClean`. With `opts.strictWarnings = true`, any unexpected warning fails the run. In Roblox this works by itself, engine warnings included. In Lune, the entry script catches `warn` and passes the list in `opts.capturedWarnings`; `Tests/RunInLune.luau` shows how, and fails CI if the capture stops working.
- `afterEach` always runs, even when the test or a `beforeEach` failed or timed out, as in Jest. Each hook is protected on its own, so one failing cleanup does not skip the others, and a cleanup error fails the test without hiding the test's own error.
- Docs for people and agents: SKILL.md (a guide in the Agent Skills format, tested by having a fresh agent follow it), reference pages for matchers, spies and fixtures, and debugging, an AGENTS.md pointer, and a reworked README that compares TasteTest with Jest Lua, TestEZ and busted, including when Jest Lua is the better choice. README fixes: spy call records are `table.pack` results with an `n` field, and `toContain` works on arrays only.
- Tests can yield safely: each test runs in its own coroutine with a timeout, so a test that never finishes fails with "timed out after Ns" instead of freezing the run. Set it per test with `it(name, fn, { timeout = seconds })` or for the whole run with `runAll(root, { timeout = seconds })` (5 seconds by default). Outside Roblox, pass a wait function with `runAll(root, { wait = ... })`; in Lune that is `require("@lune/task").wait`. Inside Roblox, `task.wait` is used automatically.
- New spy matchers: `toHaveBeenCalled()`, `toHaveBeenCalledTimes(n)` and `toHaveBeenCalledWith(...)`. Arguments are compared deeply and in position, nil included, so `spy("a", nil, "c")` only matches `toHaveBeenCalledWith("a", nil, "c")`.
- `toEqual` failures say where the first difference is, for example `at a.b.c: expected 2, got 1`, `at b: missing, expected 2` or `at z: unexpected key, got 9`, instead of printing both tables. `toMatchObject` uses the same format.
- `runAll` also accepts a plain list of `{ name = string, fn = function }` specs, so TasteTest runs outside Roblox (in Lune and CI). Passing a Roblox folder works as before.
- Internal `require` calls use string paths (`require("./matchers")`), which work the same in Roblox and Lune.
- `tick()` is replaced with `os.clock()`. Apart from finding specs in a Roblox folder, TasteTest uses no Roblox-only APIs.
- `Tests/RunInLune.luau` runs TasteTest's own tests in Lune, and a GitHub Actions workflow runs them on every push.

## 0.1.0 (2026-06-10)

- First public version: `describe` and `it` with `skip`, `only` and `each`; hooks; `expect` with 12 matchers, `.never` and custom matchers; spies; strict table fixtures; and a runner that refuses to start a second run while one is still going.
