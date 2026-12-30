# Checks

Write them as `expect(value).toBe(5)`. A failed check names the line in the spec and shows what it got.

## All checks

| Check | Passes when |
|---|---|
| `toBe(x)` | `==`. For tables that means the very same table |
| `toEqual(x)` | The contents are the same, all the way down. Metatables are ignored. A failure names the first difference: `at a.b: expected 2, got 1` |
| `toMatchObject(part)` | Every field in `part` matches. Extra fields are fine |
| `toBeCloseTo(n, digits?)` | The numbers match to that many decimal places, 10 if not given |
| `toBeNil()`, `toBeDefined()` | It is or isn't `nil`. Both show the value |
| `toBeTruthy()`, `toBeFalsy()` | Only `false` and `nil` are falsy |
| `toBeGreaterThan(n)`, `toBeGreaterThanOrEqual(n)`, `toBeLessThan(n)`, `toBeLessThanOrEqual(n)` | Numbers only |
| `toContain(item)` | A list has an equal item |
| `toHaveAttribute(name, value?)` | The attribute is set, or equals `value` |
| `toThrow(pattern?)` | The function errors, and the message matches the Lua pattern. This is also how you say that a check should fail. A failed check that a `pcall` inside the function caught still counts |
| `toHaveBeenCalled()`, `toHaveBeenCalledTimes(n)`, `toHaveBeenCalledWith(...)` | On the table from `spy()` or `spyOn()` |
| `toMatchSnapshot(name?)` | The value is the same as the saved copy |
| `toRunWithin(ms, { runs = 50 })` | The middle run is fast enough. If it is too slow while the PC is busy, the test ends as "couldn't measure". `now = clock.now` uses the test clock |
| `toNotGrow({ times = 100, memoryKb = 64, objects = 10 })` | Repeating the function doesn't keep adding script memory, or objects in the game |

`toFollowUiRules`, `toReach` and `toBeSeenFrom` are in [players.md](players.md).

## Flexible values

Use these inside `toEqual`, `toMatchObject`, `toContain` and `toHaveBeenCalledWith`: `expect.anything()`, `expect.any(type)`, `expect.closeTo(n, digits?)` with 2 digits if not given, `expect.stringMatching(pattern)`, `expect.arrayContaining(list)`, `expect.objectContaining(fields)`.

## Changing how a check works

| Write | Effect |
|---|---|
| `expect(x).never.toBe(5)` | The opposite. Using a check the wrong way still fails |
| `expect.soft(x)` | Notes the failure and goes on. The test fails at the end |
| `expect.named("refund", x)` | Gives the check a name for the report and for known bugs |
| `expect.eventually(name, read, { within = 2 })` | Reads again until it passes. It gives up after 5 seconds if you give no limit |
| `expect.always(name, read, { during = 0.35 })` | Must stay true the whole time |
| `expect.assertions(n)` | Exactly `n` checks must run, for checks inside callbacks |

`eventually` and `always` take `clock = clock` to use the test clock instead of real time.

## Snapshots

A new snapshot passes and comes back in the result. Save it with `TasteTest.studio.saveSnapshots(root)` after the run. A changed snapshot fails. Run with `updateSnapshots = true` only when the change is wanted, and name it in your report.

## Your own checks

```lua
TasteTest.addMatcher("toBeEven", function(actual)
    if type(actual) ~= "number" then return false, "expected a number", true end
    return actual % 2 == 0, ("expected %d to be even"):format(actual)
end)
```

It returns: passed or not, a message (or a function that builds it), and `true` if it was used the wrong way. Add it at the top of the spec's function. Replacing a built-in one needs `{ override = true }`. `TasteTest.matcherUtils` has `equals`, `diff`, `format` and `formatError`.

## One test per row

```lua
it.each({ { 1, 1, 2 }, { 2, 3, 5 } })("$1 + $2 = $3", function(a, b, sum)
    expect(a + b).toBe(sum)
end)

it.each({ { case = "empty", input = "" } })("$case", function(row)
    expect(clean(row.input)).toBe("")
end)
```

Rows are either lists or tables with names, not both. `describe.each` works the same way. `.skip`, `.only` and `.failing` work on rows too. A `$name` without a value adds a warning to the result.

## Options for one test

The third argument: `it(name, fn, { timeout = 30 })`.

| Option | Meaning |
|---|---|
| `timeout` | Seconds. 5 if not given |
| `id` | A fixed ID, so a new name keeps the history. Rows get `id[1]`, `id[2]`. Two tests with the same full name need one, or the run fails |
| `checks = false` | The test has no check on purpose |
| `leftovers = true` | Timers, connections or parts may stay |
| `expectedErrors = { "text" }` | Errors in background threads that are part of the test |

- `it.skip` and `describe.skip` leave tests out. The report names them.
- `it.only` and `describe.only` run nothing else. Remove them before you finish. `forbidOnly = true` fails such a run.
- `it.failing(name, fn, { check = "refund" })` is a known bug. Exactly the check named `refund` has to fail. A broken setup, another failure or a pass turns it red.
