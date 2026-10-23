# Debugging failures and runner semantics

## The verdict, field by field

`runAll(specRoot, opts?)` returns:

| Field | Meaning |
|---|---|
| `ok` | True when no test failed, no `beforeAll` or `afterAll` hook threw, and at least one test ran (a run where nothing ran fails unless `opts.passWithNoTests` is true). With `strictWarnings`, an unexpected warning also makes it false; without it, check `warningsClean` too. With `forbidOnly`, a run containing `.only` is false. |
| `focused` | True when any `.only` was registered, so a consumer can tell a focused run from a full one. |
| `passed`, `failed`, `skipped`, `totalTests` | Counts. `totalTests = passed + failed + skipped`. `failed` counts tests (including placeholders); run-level entries such as `noTests` appear in `failures` without changing it. |
| `durationSec` | Suite duration via os.clock, which measures CPU time. Accurate for synchronous suites; a yield-heavy suite (tests spending wall time in task.wait) under-reports, because yielded time costs no CPU. |
| `failures` | Array of `{ kind, path, file, error }`. `kind` is `test`, `placeholder`, `beforeAll`, `noTests`, `focus` or `warningGate`. `path` is the composed `describe > it` chain. `file` is the spec the test was registered from (Instance path in Roblox, the given `name` for table-form specs). The first line of `error` names the spec line that failed. |
| `beforeAllErrors` | Array of `{ path, error }` for every beforeAll that threw, including siblings after the first failure. |
| `afterAllErrors` | Same shape for afterAll. afterAll errors do not fail individual tests, but they make `ok` false. |
| `warnings` | Registration-time warnings (for example a bad `it.each` name template). A green run with warnings deserves a look. |
| `capturedWarnings` | Every runtime warning captured during the run (see the warning gate below). |
| `expectedWarnings` | Captured warnings that matched the `opts.expectedWarnings` allowlist. |
| `unexpectedWarnings` | Captured warnings that matched nothing; the list to inspect first. |
| `warningsClean` | True when `unexpectedWarnings` is empty. |

Options for `runAll(specRoot, opts)`:

| Option | Meaning |
|---|---|
| `wait` | The function used to wait while a test yields. Inside Roblox it defaults to `task.wait`; in Lune pass `require("@lune/task").wait`. The runner calls it with no argument and checks the test once per frame. |
| `timeout` | Seconds a test, `beforeAll` or `afterAll` may take. Default 5. |
| `expectedWarnings`, `strictWarnings`, `capturedWarnings` | The warning gate, below. |
| `passWithNoTests` | Allow a run with no tests. |
| `forbidOnly` | Fail a run that contains `.only`. |
| `filter` | `filter(path)` returns true for the tests that should run. The others count as skipped, and a block with nothing left to run skips its `beforeAll` and `afterAll`. |

## The warning gate

Passing tests with stray warnings is not a clean run, and the gate lets a script check that. While `runAll` runs, TasteTest collects every warning and compares it with `opts.expectedWarnings`. Each entry is plain text to look for inside the message, either a string or `{ pattern, reason }`; empty entries are ignored. The result goes into the verdict fields above. With `opts.strictWarnings = true`, any warning that matched nothing makes `ok` false and adds a `(warning gate)` entry to `failures`. The test counts do not change; the entry is how you see it.

Where the warnings come from depends on where you run:

- **Inside Roblox**, TasteTest listens to `LogService.MessageOut`, so engine warnings (a bad asset id, a deprecated API) are caught too and can be put on the expected list. Two things to know: MessageOut covers the whole game, so warnings from other scripts during the run count as well, which is usually what you want in a test session. And messages arrive a little late, so a warning printed in the very last frame of a run can be missed. In practice the gate is reliable, but it is not a guarantee.
- **In Lune**, TasteTest cannot catch `warn` by itself, because replacing `warn` inside a required module does not affect other files. Your entry script has to replace `warn` before it requires any spec, and pass the collected messages as `opts.capturedWarnings`. `Tests/RunInLune.luau` shows how, including a check that fails the run if the capture stops working.

`verdict.warnings` is a separate list: messages TasteTest itself prints about mistakes in how a spec is written, such as a bad `it.each` name template. The gate never looks at those. The split is by who printed the message, not by when: a `warn()` at the top of a spec module runs while capture is on, so the gate checks it like any other warning.

## Hook ordering and failure semantics

For nested describes, per test:

```
outer.beforeAll (once, on entering scope)
inner.beforeAll (once)
outer.beforeEach > inner.beforeEach > test body > inner.afterEach > outer.afterEach
inner.afterAll (once, after last test in scope)
outer.afterAll (once)
```

Semantics worth knowing before debugging:

- **Tests and nested describes run in declaration order.** A sibling-witness test placed after a nested describe runs after it.
- **If a beforeAll throws or times out**, every test in its scope, nested describes included, is marked FAILED (not skipped) with `beforeAll failed: <error>`. Sibling beforeAll hooks still run (their errors land in `beforeAllErrors`), and all afterAll hooks still run. A block whose tests are all excluded by `.only`, `skip` or `filter` does not run its `beforeAll`/`afterAll`; a block with no tests at all still runs them, so broken setup in an empty block is reported.
- **Assertions inside `beforeAll`/`afterAll`** fail the hook when they fail but do not count toward any test's `expect.assertions(n)`.
- **afterEach always runs**, even when the test or a beforeEach failed or timed out, as in Jest. Each afterEach runs on its own with its own timeout, so a cleanup that errors, hangs, or yields when there is no `wait` function does not skip the other cleanups. A failing afterEach fails the test. If the test itself also failed, its error comes first and the cleanup errors follow as `afterEach failed: ...`.
- **`onTestFinished(fn)`** adds a cleanup from inside a test. These run after every `afterEach`, newest first, each with its own timeout, even when the test failed. A failing one is reported after the test's own error as `onTestFinished failed: ...`.
- **`it.failing`** flips the result of the test and its `beforeEach` hooks: the test passes while they fail, and fails with `it.failing: expected the test to fail, but it passed` once they pass. A failing `afterEach` or `onTestFinished` still fails the test, and so does a soft check that fails inside one (reported as `soft assertion failed in cleanup: ...`).
- **Hooks must be declared inside a describe.** Top-level hook calls error at registration time, because the registration tree is shared across all spec files in the run. Registration is closed while tests run: `it`, `describe` and hooks called from inside a test raise.
- **Assertions on other threads** (signal handlers, `task.spawn`, coroutines) count toward the running test. A failing one is recorded and fails that test when it ends; it does not stop its own thread. One that fires after its test has finished is charged to the test running at that moment.

## Yielding tests and timeouts

Each test, hook and cleanup runs in its own coroutine with a timeout:

- A test that completes synchronously is unaffected.
- A test that yields (task.wait, WaitForChild, remote round-trip) is checked once per frame until it finishes or the timeout elapses. Timeout failures read `timed out after Ns`.
- A loop that never yields cannot be stopped and still freezes the run.
- An error thrown after a yield is still caught and counted against the right test.
- If no scheduler is available (running outside Roblox without `opts.wait`), a yielding test fails immediately with a message saying so. That message means: pass `{ wait = require("@lune/task").wait }` to `runAll`.

The timeout exists to convert a hung suite into a diagnosable failure. When a test legitimately needs longer than 5s, raise it locally (`it(name, fn, { timeout = 30 })`) rather than raising the suite default.

## Discovery problems

Symptoms and causes when a spec "does not run":

- Name does not end in `.spec` — the walker matches on the name suffix.
- Spec module returned a table instead of a function — recorded as a failed placeholder test `(spec did not return function)`.
- Spec module errored at require time — placeholder `(spec require failed)` with the error. Roblox only reports "Requested module experienced an error while loading" to the caller; inside Roblox the runner appends the module's own error from the output under `caused by:` when it finds one naming the module.
- Registration code threw (for example a top-level hook, a non-string test name, or a hook given something other than a function) — placeholder `(spec registration failed)`.
- Table-form entry malformed — placeholder `(invalid spec entry #i)`; entries must be `{ name = string, fn = function }` or `{ name = string, load = function }`. A `load` function that errors becomes a `(spec load failed)` placeholder instead of crashing the entry script.

A describe that throws during registration is replaced by one placeholder `(describe '<name>' errored during registration)`, and any `.only` registered inside it is discarded. All placeholders count as failures, even in a focused run and inside skipped blocks, so a broken spec can never silently vanish from the totals.

`Tests/SelfCheck.luau` runs small made-up suites through `runAll` before the main self-test and checks their verdicts with plain `==` comparisons. If failure handling, focus, hook errors, ordering or cleanup break, every entry point fails, even when TasteTest's own `expect` is broken. `Tests/Suite.luau` holds the expected-warning list and the suite checks both entry points use.

## One run at a time, and the modules

`runAll` refuses to start while another run is going, so never call it from inside a test. The runner is split into modules, one job each: `registry` (`describe`, `it`, hooks and collecting specs), `executor` (running tests and hooks), `capture` (collecting and sorting warnings and errors), `format` (turning values and errors into text) and `runner` (`runAll` and the verdict). To test the runner itself, call these functions directly: `executor.runFn` (timeouts, see `Tests/Timeouts.spec.luau`), `executor.runTest` (cleanups and `it.failing`, see `Tests/TestFeatures.spec.luau`), `capture.classify` (sorting warnings, see `Tests/WarningGate.spec.luau`) and `matchers._evaluate` (one matcher's result without raising, see `Tests/Matchers.spec.luau`).
