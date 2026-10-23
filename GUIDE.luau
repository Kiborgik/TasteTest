--[[
  GUIDE — agent-readable usage guide that ships inside the place.

  Studio's built-in Assistant (and any other in-Studio AI) can only see
  instances, not repository files, so this module carries the working
  knowledge from SKILL.md to wherever the framework is installed. Tell the
  assistant: "Read ReplicatedStorage.TasteTest.GUIDE and follow it."

  Keep this file in sync with SKILL.md when the recipe changes (see
  CONTRIBUTING.md). Full reference docs: https://github.com/Kiborgik/TasteTest
]]

return [=[
TasteTest usage guide for AI assistants working inside Roblox Studio.

WRITING A SPEC

A spec is a ModuleScript whose Name ends in ".spec", placed next to the
module it tests. It returns one function that registers tests:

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

Rules:
- The name must end in ".spec" and the module must return a function,
  otherwise the runner never picks it up.
- Register tests only inside the returned function, and hooks (beforeEach,
  afterEach, beforeAll, afterAll) only inside describe. Calling it,
  describe or a hook while a test is running raises.
- Tests run in declaration order, nested describe blocks included.
- Make tests deterministic: pass time and randomness into the code under
  test as parameters (a now argument, a randomFn argument) instead of
  calling os.time or math.random inside it.
- Test the public API of the module, not its internals.

RUNNING

From the command bar (or any Script):

    local TasteTest = require(game.ReplicatedStorage.TasteTest.Start)
    local v = TasteTest.runAll(game.ReplicatedStorage.MyModules)
    print(v.ok, v.passed, v.failed, v.skipped)
    for _, f in v.failures do print(f.path, f.error) end

runAll discovers every descendant ModuleScript named *.spec under the root
you pass. The verdict table: ok, focused, passed, failed, skipped,
totalTests, durationSec, failures ({kind, path, file, error}; the first
line of error names the spec line that failed), beforeAllErrors,
afterAllErrors, warnings (registration problems), capturedWarnings,
expectedWarnings, unexpectedWarnings, warningsClean (the warning gate).

A run is clean only when ok is true AND warnings is empty AND
unexpectedWarnings is empty AND focused is false. Pass strictWarnings =
true in the second argument of runAll to make unexpected warnings fail the
run, with expectedWarnings = { "substring", ... } as the allowlist. Pass
forbidOnly = true to fail a run that contains .only, and
filter = function(path) ... end to run a subset by describe > it path.

MATCHERS

    expect(x).toBe(y)                  strict ==
    expect(x).toEqual(y)               deep equality, metatables ignored;
                                       failures name the differing path
    expect(x).toMatchObject(subset)    partial deep equality
    expect(x).toBeCloseTo(y, digits)   floats, whole decimal digits, default 10
    expect(x).toBeTruthy() / .toBeFalsy()
    expect(x).toBeNil() / .toBeDefined()   the failure shows the value
    expect(inst).toHaveAttribute(name, value)   omit value to check presence
    expect(x).toBeGreaterThan(n) / GreaterThanOrEqual / LessThan / LessThanOrEqual
    expect(list).toContain(item)       arrays only, never strings
    expect(fn).toThrow(pattern)        pattern is a Lua pattern, escape dots
    expect(spy).toHaveBeenCalled() / Times(n) / With(...)
    expect(x).never.<matcher>(...)     flips any matcher; wrong use still fails
    expect.soft(x).<matcher>(...)      records and continues; test fails at end
    expect.assertions(n) / expect.hasAssertions()   callbacks must assert
    onTestFinished(fn)                 per-test cleanup, runs even on failure
    it.failing(name, fn)               known bug: passes while the body fails

it.each({...})("name $1", fn) registers one test per row. it.skip, it.only
and it.failing work on it and on it.each(rows). Test names must be strings.

TasteTest.addMatcher(name, fn) adds a custom matcher. To replace a built-in
one, pass { override = true } as the third argument.

TasteTest.spy() returns two things that share one call record: a callable
table and a plain function.

TasteTest.spyOn(module, "fn", impl?) swaps a module function for a spy
during the running test and puts the original back when the test ends.

TasteTest.strictTable builds fixture factories that raise an error on
unknown keys.

MISTAKES THAT COST THE MOST TIME

- Dot calls, never colon calls: expect(x).toBe(y), not expect(x):toBe(y).
- spy() returns TWO values; code checking type(x) == "function" needs the
  second one, the spy matchers need the first.
- spy.calls entries are table.pack results with an n field, so
  expect(spy.calls[1]).toEqual({"a", 1}) fails; index positionally or use
  toHaveBeenCalledWith.
- toContain does not search strings; assert on error text with
  toThrow("pattern").
- A test or hook that yields (WaitForChild, task.wait, remotes) is subject
  to a 5s timeout; raise it per test: it(name, fn, { timeout = 30 }). A
  loop that never yields still hangs the run.
- Patch and restore in one place: replace a module function with
  TasteTest.spyOn, which restores it when the test finishes. For anything
  else you patch, register the restore with
  TasteTest.onTestFinished(function() ... end) right after patching; an
  inline restore at the end of the body never runs when an assertion fails
  first.
- An expect inside a signal handler, task.spawn or a coroutine fails the
  running test but does not stop its own thread. Wait for the signal inside
  the test body, and add expect.hasAssertions() so a callback that never
  fires fails the test.
- Never commit it.only or describe.only; it silently skips everything else.
- Never call runAll from inside a test; it is not reentrant.
]=]
