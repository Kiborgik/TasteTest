# Options, results and specs that don't run

## Ways to run

| Call | Use |
|---|---|
| `TasteTest.studio.start(root, options)`, `.check()` | From the command bar or an AI tool. Uses the current code |
| `TasteTest.studio.check()`, `.stop()` on the Server data model | Shows the current test and step of a running session, or ends it |
| `TasteTest.studio.check(2)`, `.result(2)` | The text or the table of run 2. Runs are kept until Studio closes |
| `TasteTest.runAll(root, options)` | Inside a script or Lune. Returns the result table |
| `TasteTest.report(result, { projectRoot = "C:/MyGame" })` | The short text, with the path of your project cut out of file names. The second argument is optional. `TasteTest.timeline(result)` is a web page, `TasteTest.ctrf(result)` a table for other tools |

## Options

An option that doesn't exist is an error, here and in every other call.

| Option | Meaning |
|---|---|
| `ids`, `files`, `filter`, `shard = { index = 1, count = 4 }` | Which tests run. An ID or a file that doesn't exist fails the run. `"Shop.spec"` is every file with that name, `"Trading/Shop.spec"` only the one in that folder. `filter(path)` only works with `runAll` |
| `failed = true` | `studio.start` only. What failed last time, with the same players, network and devices. If that run used your own account, add `account = "mine"` again |
| `timeout` | Seconds for each test and hook, and for loading each spec. 5 if not given |
| `strictWarnings`, `expectedWarnings = { "text" }` | Any other warning fails the run, and so does a mistake in how a spec is written. An entry can also be `{ pattern = "text", reason = "why" }` |
| `expectedErrors = { "text" }` | Errors in background threads that are fine |
| `forbidOnly`, `passWithNoTests`, `ci` | Fail on `.only`; allow an empty run; fail on a missing snapshot |
| `gapsIn = folder` | Lists modules without a spec and functions no test called. A module that returns a frozen table or no table is listed apart, because its calls can't be counted |
| `weakTests = module` | `studio.start` only. Lists small changes to this module that no test noticed |
| `onEvent = function(event)` | `runAll` only. Gets every step as it happens. `TasteTest.panel().onEvent` shows it on screen |
| `account` | `studio.start` only. `"test"` is the default. `"mine"` plays one player as yourself, with your own save. `device` and `devices` need it, because Studio shows a device only when you play yourself |
| `muted = true` | `studio.start` only. No sound from `Sound` objects in the test windows. Your own volume stays as it is |
| `players`, `network`, `device`, `devices`, `panel` | `studio.start` only. Networks: `fiber`, `wired`, `wifi`, `4g`, `3g`. If Studio crashes in such a run it stays slow, until the next `studio.start` puts it back |
| `wait`, `capturedWarnings` | Lune only. `Tests/RunInLune.luau` shows both |

`studio.start(root, { weakTests = root.Shop, files = { "Shop.spec" } })` makes up to 50 small changes to copies of `Shop` and lists the ones no test noticed. The tests have to be green first, and it works without players only. A listed change can be harmless, when both versions give the same result.

## Result fields

- `ok`, `passed`, `failed`, `knownBugs`, `notMeasured`, `skipped`, `totalTests`, `focused`, `durationSec`.
- `tests`: one row per test with `id`, `path`, `file`, `outcome`, `reason`, `error`, `checks`, `values`, `lastStep`, `players`, and the seconds for setup, body and cleanup.
- `failures`: failed rows, plus problems of the whole run such as `noTests`, `focus`, `duplicateId`, `noPlayers`, `background` and `warningGate`.
- `beforeAllErrors`, `afterAllErrors`, `warnings` (mistakes in how a spec is written), `unexpectedWarnings`, `snapshots`, `gaps`, `events`.

Add your own with `TasteTest.step("sells the ore")` and `TasteTest.value("coins", coins)`. Call `TasteTest.cannotMeasure("reason")` when a test can't see what it should check.

## Order

```
beforeAll > beforeEach (outer, inner) > test > afterEach (inner, outer) > onTestFinished (newest first) > afterAll
```

- Tests and nested blocks run in the order they are written.
- If `beforeAll` fails, every test in its block fails.
- `afterEach` and `onTestFinished` always run. If one fails, the test fails.
- A block with nothing to run skips its `beforeAll` and `afterAll`.

## Waiting and other threads

- A test that waits is checked every frame until its timeout. In Lune that needs `wait = task.wait`.
- A failed check in another thread fails the running test, but doesn't stop that thread. Wait for the thread inside the test: a check that comes too late counts for the next test.
- In Roblox, an error in any script during a test fails that test. An error while the game starts fails the run. Warnings of the server and of every player are collected too, also from the start of the game. Lune only sees errors in threads that a test clock started.

## A spec that doesn't run

| You see | Cause |
|---|---|
| Nothing at all | The name doesn't end in `.spec`, or it isn't under the folder you gave |
| `spec did not return function` | The module returns something else |
| `spec require failed`, `spec load failed` | The spec or a module it needs breaks while loading. `caused by` shows the real error |
| `spec registration failed` | A hook outside a `describe`, or a test without a text name |
| `timed out` behind one of these | The spec, or a module it needs, waits forever while it loads |
| `attempt to index nil with 'start'` | Studio still holds an older TasteTest. Restart Studio after you replace the folder |
| `invalid spec entry` | An entry isn't `{ name = ..., fn = ... }` or `{ name = ..., load = ... }` |
