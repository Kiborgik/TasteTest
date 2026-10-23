# Matchers

Every matcher is called dot-style on the result of `expect(actual)`. A failed matcher raises an error located at the spec line that asserted, with a message that includes what was expected and what was received; the runner records it under the test's `describe > it` path. Looking up a name that is not a registered matcher raises `unknown matcher '<name>'`.

## Equality

| Matcher | Semantics |
|---|---|
| `toBe(expected)` | Strict `==`. Tables compare by identity, not contents. |
| `toEqual(expected)` | Deep equality: compares tables key by key, all the way down, reading the keys and values directly. Metatables are ignored, so a strictTable fixture equals a plain table with the same fields, and an `__index`, an `__eq` or a strict fixture's guard cannot change the result. Tables that contain themselves are fine. A NaN number equals a NaN number; vectors with NaN in them are compared with the engine's `==`. The failure message says where the tables first differ: `at a.b.c: expected 2, got 1`, `at b: missing, expected 2`, `at z: unexpected key, got 9`, or `at top level: ...` when the values are not tables. |
| `toMatchObject(subset)` | Partial deep equality over raw keys. Extra fields in `actual` are fine; every field in `subset` must match. Both `actual` and `subset` must be tables. Same path-style failure messages. |
| `toBeCloseTo(expected, numDigits?)` | Float comparison: passes when the difference is below `0.5 * 10^-numDigits`. `numDigits` is a whole number of decimal places and defaults to 10; a tolerance such as `0.001` is not a digit count and is rejected. Use for any arithmetic result. |

## Truthiness and comparison

| Matcher | Semantics |
|---|---|
| `toBeTruthy()` / `toBeFalsy()` | Lua truthiness: only `false` and `nil` are falsy. `0` and `""` are truthy. |
| `toBeNil()` / `toBeDefined()` | `actual == nil` / `actual ~= nil`. `false` is defined. The failure message shows the value, unlike `expect(x ~= nil).toBe(true)`. |
| `toBeGreaterThan(n)` / `toBeGreaterThanOrEqual(n)` | Numbers only. If `actual` or `n` is not a number, the matcher was used the wrong way and the check fails (see Negation). |
| `toBeLessThan(n)` / `toBeLessThanOrEqual(n)` | Numeric, same rule. |

## Containers and errors

| Matcher | Semantics |
|---|---|
| `toContain(item)` | Array membership via deep equality over `ipairs`. Tables only; it does NOT do string substring matching. |
| `toHaveAttribute(name, value?)` | `actual` must expose `GetAttribute` (a Roblox Instance, or a fake table with that method). Without `value` it passes when the attribute is set; with `value` (an explicit `nil` included) it compares with `==`. The message names the attribute and the value found. A `name` that is not a string, or an object without `GetAttribute`, is wrong use and fails the check. |
| `toThrow(pattern?)` | `actual` must be a function. Calls it via pcall and passes when it errors. With `pattern`, the error message must match the Lua string pattern, so escape magic characters: `toThrow("a%.b")`. A table error is matched through its `__tostring` (a protected `__metatable` included), or a short dump of its fields when it has none. Under `never`, the failure message carries the error that was thrown. To assert on a failure message, this is the tool (not `toContain`). |

## Spy matchers

See `spies-and-fixtures.md` for the spy API itself.

| Matcher | Semantics |
|---|---|
| `toHaveBeenCalled()` | At least one recorded call. |
| `toHaveBeenCalledTimes(n)` | Exactly `n` recorded calls. |
| `toHaveBeenCalledWith(...)` | Some single recorded call whose full argument list deep-equals the given arguments. Nil-aware by position: a call `spy("a", nil, "c")` matches only `toHaveBeenCalledWith("a", nil, "c")`. |

All three require the spy TABLE (the first return of `TasteTest.spy()`, or the return of `TasteTest.spyOn`), not the plain function form.

## Negation

`expect(x).never.<matcher>(...)` flips any matcher, custom ones included: `expect(spy).never.toHaveBeenCalled()`. It only flips a real pass or fail. Using a matcher the wrong way fails with and without `never`, so `never` cannot turn a mistake into a pass. Wrong use means: something other than a function for `toThrow`, a broken pattern, something other than a spy for the spy matchers, a non-number on either side of a number matcher, a non-table for `toContain` or `toMatchObject`, or a `numDigits` that is not a whole number. `never` cannot be used twice in a row.

## Soft assertions and assertion counts

- `expect.soft(x).<matcher>(...)` records a failure instead of stopping the test, so one run shows every wrong field of a record; the test fails at the end and lists all of them. Wrong use of a matcher still stops the test. Use soft checks only when they do not depend on each other.
- `expect.assertions(n)` fails the test unless exactly `n` checks ran. Checks in the test's own `beforeEach`, `afterEach` and cleanups count; checks in `beforeAll` and `afterAll` do not. `expect.hasAssertions()` fails the test when no check ran. Use them when your checks sit in callbacks or listeners that might never fire. Checks in those callbacks count even when they run on another thread, and a failing one fails the test that is running.
- All three work only inside a test and throw elsewhere.

## Custom matchers

```lua
TasteTest.addMatcher("toBeEven", function(actual)
    if type(actual) ~= "number" then return false, "expected a number" end
    if actual % 2 ~= 0 then return false, string.format("expected %d to be even", actual) end
    return true, "is even"
end)
```

A matcher gets `(actual, ...args)` and returns three things: `ok`, a message, and optionally `true` to say it was used the wrong way.

- The message is shown when the check fails, with a `NOT:` prefix when it passes under `never`. It can be a string or a function that builds the string, so an expensive message is only built when it is shown. With no message, the matcher's name is reported.
- Return `true` as the third value for wrong use (for example the wrong type of value); the check then fails under `never` too.
- Register matchers at the top of the spec's returned function, not inside a test. They stay registered for as long as the module is loaded.
- A built-in name is refused unless you pass `{ override = true }` as the third argument to `addMatcher`, and the name `never` is reserved.

`TasteTest.matcherUtils` gives custom matchers the helpers the built-ins use: `equals(a, b)` (raw deep equality), `diff(actual, expected)` (the first-difference description, or nil), `format(value)` and `formatError(err)`.

## Parameterized tests

```lua
-- Array rows: positional access, $1 $2 $3 in the name template
it.each({
    { 1, 1, 2 },
    { 2, 3, 5 },
})("$1 + $2 = $3", function(a, b, sum)
    expect(a + b).toBe(sum)
end)

-- Dict rows: $key access, the whole row is passed as one argument
it.each({
    { case = "happy", input = "x" },
    { case = "edge",  input = "" },
})("scenario: $case", function(row)
    expect(transform(row.input)).toBeTruthy()
end)
```

- A row with any number key is read as a list, so `{ nil, "x" }` and `{ [2] = "x" }` both call the test with `(nil, "x")`, and gaps in the middle keep their place. A nil at the end of a row cannot be written in a table literal.
- Names in dict rows can use letters, digits and underscores (`$player_id`).
- `describe.each(rows)(nameFmt, fn)` works the same way for groups.
- `.skip`, `.only` and `.failing` apply to every row: `it.each(rows).skip(...)`, `.only(...)`, `.failing(...)`, and `describe.each(rows).skip(...)` / `.only(...)`.
- A `$name` that has no value in some row is replaced with an empty string and adds a warning to `verdict.warnings`. Treat that warning as a bug in the template or the rows.

## Skip, only, timeouts

- `it.skip` / `describe.skip` mark tests skipped (counted in `verdict.skipped`).
- `it.only` / `describe.only` run ONLY the marked tests; everything else is reported skipped and `verdict.focused` is true. Never commit `.only`; `runAll(root, { forbidOnly = true })` fails such a run.
- `it.failing(name, fn)` keeps a known bug visible as an expected failure.
- Test names must be strings and test bodies functions; anything else fails registration with a placeholder.
- `it(name, fn, { timeout = seconds })` raises the per-test timeout for a yielding test (default 5s, suite-wide default via `runAll(root, { timeout = s })`). The opts argument is also accepted by `it.skip`, `it.only`, and as the third argument after an `it.each(rows)(nameFmt, fn, opts)` template, where it applies to every generated row.
