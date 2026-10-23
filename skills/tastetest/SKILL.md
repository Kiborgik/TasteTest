---
name: tastetest
description: Write and run unit tests for Roblox Luau code with the TasteTest framework (describe/it/expect, spies, strict-table fixtures, yield-safe timeouts, runs in Studio and in Lune CI). Use this whenever the user asks to add tests, write a spec, run a test suite, or debug a failing test in any project that contains a TasteTest folder (usually ReplicatedStorage.TasteTest), even if they just say "test this module" without naming a framework.
compatibility: Roblox Studio or Lune 0.10+; Luau projects only.
---

# Testing with TasteTest

TasteTest is a zero-dependency Jest-style test framework for Luau. It lives as a single folder (usually `ReplicatedStorage.TasteTest`) and works without Rojo, Wally, or any other toolchain. This file covers the recipe for writing and running specs; the `references/` folder next to it has the full API when you need details beyond the recipe. Inside a place, the `GUIDE` ModuleScript carries a condensed copy for assistants that can only see instances.

## Writing a spec

A spec is a ModuleScript named `<Thing>.spec` that returns one function. Place it next to the module it tests.

```lua
-- MyThing.spec (ModuleScript, sibling of MyThing)
return function()
    local TasteTest = require(game.ReplicatedStorage.TasteTest.Start)
    local describe, it, expect = TasteTest.describe, TasteTest.it, TasteTest.expect
    local MyThing = require(script.Parent.MyThing)

    describe("MyThing.doStuff", function()
        it("returns 1 for empty input", function()
            expect(MyThing.doStuff({})).toBe(1)
        end)
        it("rejects nil", function()
            expect(function() MyThing.doStuff(nil) end).toThrow()
        end)
    end)
end
```

Rules that matter:

- The module name must end in `.spec`, and the module must return a function. The runner discovers specs by walking descendants of the root you pass to `runAll`; a wrong name means the spec silently never runs.
- Register tests only inside the returned function, and hooks (`beforeEach` etc.) only inside a `describe`. Top-level hooks raise an error by design, because the registration tree is shared across spec files. Calling `it`, `describe` or a hook while a test is running raises too: registration is closed once the run starts.
- Tests run in the order they are declared, nested `describe` blocks included.
- Make tests deterministic. Inject time and randomness as parameters of the code under test (a `now` argument, a `randomFn` argument) instead of calling `os.time` or `math.random` inside it. This is the single biggest factor in whether the suite stays trustworthy.
- Test through the public API of the module. Prefer asserting on return values and observable state over internals.

## Running

Inside Roblox (Studio command bar, a runner script, or MCP `execute_luau`):

```lua
local TasteTest = require(game.ReplicatedStorage.TasteTest.Start)
local verdict = TasteTest.runAll(game.ReplicatedStorage.MyModules)
print(verdict.ok, verdict.passed, verdict.failed)
```

Outside Roblox (Lune, CI), pass specs explicitly plus a scheduler, and turn the verdict into an exit code:

```lua
local process = require("@lune/process")
local task = require("@lune/task")
local TasteTest = require("./TasteTest/Start")
local verdict = TasteTest.runAll({
    { name = "MyThing.spec", load = function() return require("./MyThing.spec") end },
}, { wait = task.wait })
if not verdict.ok then process.exit(1) end
```

With the `load` form, a spec that errors while loading shows up as a failed entry instead of crashing your entry script. `{ name, fn = require(...) }` still works for specs that load cleanly.

On disk a spec is a file named `MyThing.spec.luau`. In Lune, a spec requires by path, `require("./TasteTest/Start")` and `require("./MyThing")`, instead of `game.ReplicatedStorage...` and `script.Parent`. Roblox understands the same relative string requires (it resolves them from `script.Parent`), so use them in a spec that has to run in both places.

## Reading the verdict

`runAll` returns a verdict table.

- `verdict.ok` is true when no test failed, no `beforeAll` or `afterAll` threw, and at least one test ran.
- The counts are `verdict.passed`, `verdict.failed`, `verdict.skipped` and `verdict.totalTests`.
- Each entry in `verdict.failures` has `kind` (`test`, `placeholder`, `beforeAll`, `noTests`, `focus` or `warningGate`), `path` (the `describe > it` chain), `file`, and `error`. The first line of `error` points at the spec line that made the check. A `toEqual` error names where the tables first differ, for example `at a.b.c: expected 2, got 1`.
- Before you call a run clean, also check `verdict.beforeAllErrors`, `verdict.afterAllErrors`, `verdict.warnings` and `verdict.focused`. Passing tests with warnings, or a run where a `.only` skipped everything else, is not clean.
- Pass `forbidOnly = true` to fail any run that contains `.only`, and `filter = function(path) ... end` to run some tests without editing the specs.

The warning gate turns warnings into failures: pass `strictWarnings = true` and a list of `expectedWarnings` (plain text to match), and any other warning fails the run with a `(warning gate)` entry. Inside Roblox, warnings are collected for you. In Lune, the entry script has to replace `warn` with a function that collects the messages and pass that list as `opts.capturedWarnings`; copy the way `Tests/RunInLune.luau` does it. More in [references/debugging.md](references/debugging.md).

## Mistakes that cost the most time

- **Spy call form.** `TasteTest.spy()` returns TWO values: a callable table (has `.calls`) and a plain function. Code that checks `type(x) == "function"` needs the second value. The spy matchers (`toHaveBeenCalledWith` and friends) need the first.
- **Recorded calls are table.pack results.** `spy.calls[1]` is `{ n = 2, "a", 1 }`, not `{ "a", 1 }`. Assert with `spy.calls[1][1]` indexing or use `toHaveBeenCalledWith`.
- **Dot calls, not colon calls.** Everything is a plain function: `expect(x).toBe(y)`, never `expect(x):toBe(y)`.
- **Patch and restore in one place.** Replace a module function with `TasteTest.spyOn(module, "fn", impl?)`: it records calls and restores the original when the test finishes, pass or fail. For anything else a test patches (a constant, a global, an attribute), register the restore with `TasteTest.onTestFinished(function() ... end)` right after patching; an inline restore at the end of the body never runs when an assertion fails first.
- **Say what you mean about nil and attributes.** `toBeNil()` / `toBeDefined()` and `toHaveAttribute(name, value)` show the value on failure; `expect(x ~= nil).toBe(true)` only says `false == true`. Expectations inside callbacks need `expect.hasAssertions()` (or `expect.assertions(n)`) so a callback that never fires fails the test.
- **Assertions on other threads.** An `expect` inside a signal handler, `task.spawn` or a coroutine still fails the test that is running, but it does not stop that thread; its failure is recorded and reported when the test ends. Fire the signal and wait for it inside the test body so the assertion runs before the test finishes; an assertion that fires after its test has ended is charged to whichever test is running then.
- **`toContain` works on arrays only**, not on strings. To assert about an error message, use `toThrow(pattern)` (a Lua string pattern, so escape dots: `"a%.b"`).
- **A test or hook that yields** (WaitForChild, task.wait, awaiting a remote) is subject to the timeout (default 5s; `beforeAll`/`afterAll` use the suite default). Raise it per test with `it(name, fn, { timeout = 30 })`. A yielding test that times out reports "timed out after Ns". A loop that never yields cannot be interrupted and still hangs the suite.
- **`runAll` is not reentrant.** Never call `runAll` inside a running test.
- **A committed `.only`** silently skips every other test. Runners that guard a project should pass `forbidOnly = true`.
- **Spec require failures in Roblox** surface as "Requested module experienced an error while loading"; TasteTest appends the module's own error from the output when it can find it, under `caused by:`.

## References

Read these when the task goes beyond the recipe above:

- [references/matchers.md](references/matchers.md) — every matcher with exact semantics, `never` negation, custom matchers via `addMatcher`, parameterized tests with `it.each` / `describe.each`.
- [references/spies-and-fixtures.md](references/spies-and-fixtures.md) — the spy API and its matchers, strict-table fixture factories that catch typos at construction time.
- [references/debugging.md](references/debugging.md) — hook ordering, beforeAll failure semantics, timeout internals, yield rules, and how to read every field of the verdict.
