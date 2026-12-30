---
name: tastetest
description: Use when adding, running or fixing tests for Roblox Luau code in a project that has a TasteTest folder (usually ReplicatedStorage.TasteTest). Covers unit, multiplayer, UI and map tests, saves and purchases, flaky tests, a red or incomplete run, and requests such as "test this module".
compatibility: Roblox Studio or Lune 0.10+; Luau projects only.
---

# TasteTest

Every test:

1. **Expected values come from the design or the request,** never from the code under test.
2. **Test what the player gets.** Press the real button or send the real message, then check the final result.
3. **Test both sides of a limit:** 24 and 25 entries, 349 ms and 350 ms.
4. **A bug fix starts with a test that fails for that bug.**
5. **Keep a test as strict as you found it.** If the test itself is wrong, say so and say what you changed.
6. **Measure with a test, judge looks with a screenshot.** Colors, style and low graphics need a screenshot.

## 1. Write

A spec is a ModuleScript named `<Thing>.spec` next to `<Thing>` (`<Thing>.spec.luau` on disk). It returns one function.

```lua
return function()
    local TasteTest = require(game.ReplicatedStorage.TasteTest.Start)
    local describe, it, expect = TasteTest.describe, TasteTest.it, TasteTest.expect
    local Shop = require(script.Parent.Shop)

    describe("Shop.buy", function()
        it("takes the price once", function()
            local wallet = { coins = 100, items = {} }
            Shop.buy(wallet, "pickaxe", 60)
            expect(wallet.coins).toBe(40)
        end)
        it("refuses when one coin is missing", function()
            expect(function() Shop.buy({ coins = 59, items = {} }, "pickaxe", 60) end).toThrow("not enough coins")
        end)
    end)
end
```

- Call everything with a dot: `expect(x).toBe(y)`.
- Check the value itself, so a failure shows it: `expect(coins).toBe(5)`, not `expect(coins == 5).toBe(true)`.
- Let the code under test take its random function as an argument, so a test can pass a fixed one.
- Put tests inside the returned function and hooks inside a `describe`.
- Every test needs a check. A test that has none on purpose takes `{ checks = false }` as its third argument.
- Specs written with plain `assert` count too, after `local assert = TasteTest.assert` at the top.
- For a spec that also runs in Lune, require by path: `require("./Shop")`.

| You need | Use |
|---|---|
| Part of a table to be flexible | `expect.any("number")`, `expect.closeTo(4, 2)` inside `toEqual` |
| Another function, setting, attribute or module for one test | `spyOn`, `swap`, `swapModule` |
| Time to pass | `TasteTest.clock()`, then `clock.advance(86400)` |
| To wait for something | `expect.eventually("coins arrive", function() return coins end).toBe(10)` |
| Replies in any order | `TasteTest.race(function(clock) ... end)` |
| Saves or purchases that fail | `fakeDataStoreService`, `fakePurchases` |
| Several players | `TasteTest.multiplayer(name, options, function(session) ... end)` |
| A screen checked | `expect(screenGui).toFollowUiRules()` |
| A map checked | `it.each(TasteTest.find(workspace, ".SellPad"))`, `toReach`, `toBeSeenFrom` |
| Speed or memory checked | `toRunWithin(ms)`, `toNotGrow()` |
| A known bug kept visible | `it.failing(name, fn, { check = "refund" })` with `expect.named("refund", x)` |

## 2. Run

From Studio's command bar or an `execute_luau` tool. `start` returns at once and uses the current code:

```lua
local TasteTest = require(game.ReplicatedStorage.TasteTest.Start)
TasteTest.studio.start(game.ReplicatedStorage.MyModules)
```

Then call `TasteTest.studio.check()` until the answer no longer starts with `RUNNING`. Useful options for `start`: `failed = true` (only what failed last time, with the same players), `ids`, `files = { "Shop.spec" }`, `players = 2`, `network = "3g"`, `devices`, `muted = true`, `forbidOnly = true`. An option that doesn't exist is an error. Players are test accounts. `account = "mine"` uses the developer's own account and save, and `devices` needs it: ask the developer first.

## 3. Read the result

| It says | It means | Do |
|---|---|---|
| `GREEN` | Everything asked for ran and passed | Say if players were simulated or real |
| `FAILED` | A check, the setup or a background thread broke | Fix the cause, then use the `run again` line |
| `COULDN'T MEASURE` | No proof either way | Report it as unproven and measure another way |
| `INCOMPLETE` | The run was cut short | Nothing is proven. Run again |
| `NOT RUN (reason)` | These tests were left out | Name them and the reason |
| `KNOWN BUGS` | Still broken, as expected | If its check passes now, make it a normal test |
| `left behind` | The code left a timer, connection or part, or a fault of the test never happened | Clean it up in the code or fix the fault. Pass `{ leftovers = true }` if it should stay |

## Mistakes that cost the most time

- `TasteTest.spy()` returns two values: a table with `.calls` for the spy checks, and a plain function for code that tests `type(x) == "function"`.
- `spy.calls[1]` also has a field `n`. Use `toHaveBeenCalledWith("a", 1)` or `spy.calls[1][1]`.
- `toContain` is for lists. For text use `expect.stringMatching(pattern)` or `toThrow(pattern)`. These are Lua patterns, so a dot is `%.`.
- A test that waits has 5 seconds. Give it more with `{ timeout = 30 }`. A loop that never yields cannot be stopped.
- A failed check that a `pcall` catches still fails the test. If a check should fail, write `expect(fn).toThrow()`.
- Code that saved a function in a local before the test keeps the real one.
- Call `runAll` and `studio.start` from outside a test.

## References

- [references/matchers.md](references/matchers.md): every check, custom checks, `each`, snapshots.
- [references/spies-and-fixtures.md](references/spies-and-fixtures.md): spies, swaps, fixtures, fake services, the test clock.
- [references/players.md](references/players.md): multiplayer tests, player actions, UI and map checks.
- [references/debugging.md](references/debugging.md): options, result fields, hook order, specs that don't run.
