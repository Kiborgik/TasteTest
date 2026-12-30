# Contributing to TasteTest

## What kind of changes fit

TasteTest is meant to stay a single folder that works when copied into `ReplicatedStorage`, with the same core running in Roblox Studio and under Lune. Before starting work, check your idea against these constraints:

- The framework has to keep working with nothing else installed. Changes that depend on Rojo, Wally, a build step, or a companion plugin will not be merged.
- Core code runs in both runtimes. Roblox-only APIs are acceptable behind a runtime guard (`Capture.install` in `running/capture.luau` shows the pattern), as long as the behavior in the other runtime is documented.
- Each module has one job, listed under [Layout](#layout). What varies is a row in a table: a new device rule, fault, network or report line is a new row, not a new branch. A new module goes into the folder of its job. Only `Start` and `GUIDE` stay in the root, and the release build refuses anything else there.
- The public API (`Start.luau` exports, options, result fields, what a check accepts) stays backward compatible. Additions are fine. A change that can turn a green suite red waits for the next major version and gets a "Breaking" line in the CHANGELOG.

## Development setup

1. Clone the repository.
2. Install [Lune](https://github.com/lune-org/lune); it is a single binary.
3. Run `lune run Tests/RunInLune.luau` from the repo root. A passing run exits 0 and reports no unexpected warnings.

To test inside Roblox Studio as well, copy the folder into `ReplicatedStorage` of any place and run:

```lua
local TasteTest = require(game.ReplicatedStorage.TasteTest.Start)
print(game:GetService("HttpService"):JSONEncode(TasteTest.runAll(game.ReplicatedStorage.TasteTest.Tests)))
```

CI runs the Lune suite on every push and pull request. It can't start Studio, so run the parts that need Roblox yourself and say so in the pull request:

```lua
local folder = game.ReplicatedStorage.TasteTest
require(folder.Start).studio.start(folder.Tests, {
    players = 1, strictWarnings = true, expectedWarnings = require(folder.Tests.Suite).expectedWarnings,
})
```

Run it once without `players`, once with `players = 1` and once with `players = 2`. `TasteTest.studio.check()` shows the result.

## Layout

The entry module is called `Start` and not `init`, because Studio's Script Sync doesn't turn a folder with an `init.luau` into one module.

```
Start              what require returns
GUIDE              the text of the skill, for assistants inside Studio

running/           from finding the specs to the result
  registry         describe, it and hooks, and finding the specs
  select           which tests run, and why the others don't
  setOf            turns a list into a set
  options          the options a call takes, and misspelled ones
  ordered          one order for a list from Roblox
  runner           runAll
  executor         one test after the other, with hooks, timeouts and clean-up
  context          the test that is running now, and what it changed
  threads          starts threads and keeps their errors
  waits            eventually, always, time limits, waiting until something is true
  realTime         TasteTest's own time functions, kept from the moment it loads
  capture          warnings and errors from the output
  record           what happened in a run, step by step
  verdict          builds the result table

checks/            expect
  expect           expect, assert, your own checks
  matchers         checks of plain values, errors and spies
  gameMatchers     checks for snapshots, limits, screens and maps
  compare          same contents, and the first difference
  like             flexible values such as expect.any
  snapshots        compares and saves snapshots
  limits           time and memory
  format           values and errors as text
  placeName        where an object is, without player names

fakes/             what stands in for the real thing
  spy, spyOn       record calls
  swap, copy       change something for one test, copy a table
  payload          a table after Roblox has sent or saved it
  strictTable      fixtures that catch typos
  clock, scheduler the test clock and its timers
  race, seeded     other orders, and random numbers that repeat
  faults           which request goes wrong, and how often
  fakeDataStore, fakePurchases, fakeInstance, signal, world

players/           simulated and real players
  multiplayer      TasteTest.multiplayer
  simulate         simulated players
  realServer, realClient, realSession, link
                   the same test in Studio windows
  sides            what both kinds of session can do
  messages         remotes: a list of all messages, faults and limits
  actions          click, type, walk and the rest
  clientSpecs      loads the spec of a test that has its own player actions
  guiPress         if a person could press this
  uiRules          rules for screens
  mute             a session without sound
  sight, walk, positionOf, find
                   maps

reports/           what you get to see
  report           the short text
  timeline         a web page with every step
  ctrf             a table for other tools
  panel            the steps on a player's screen
  testInfo         step, value and cannotMeasure
  gaps             code that no test touches
  weakTests        changes to the code that no test notices

studio/            a run in Studio
  current          loads run as it is in the folder now, also after an update
  run              studio.start, check, result and stop
  passes           session after session, until every test had its turn
  combine          the results of several sessions as one
  sessions         one session, and whose account plays
  settings         network and device, put back after the run
  helpers          the two scripts a session needs
  saved            the results of earlier runs
  pathOf           where an object is, as a list of names

skills/tastetest   the guide for AI tools
Tests/             TasteTest's own specs
Tools/             builds and checks the release file
.github/media/     the clips in the README
```

## Tests

Behavior changes need specs in `Tests/`; a new spec file also gets an entry in the list inside `Tests/RunInLune.luau`, and the Lune run fails when a `Tests/*.spec.luau` file is missing from that list. For bug fixes, include a regression test and confirm it fails on the old code before fixing.

Only one `runAll` can run at a time, so TasteTest tests itself in three ways:

- **One made-up test.** `Tests/RunOne.luau` runs a function as a test and returns whether it passed, its error and its row. Most specs use it.
- **A whole made-up run.** `Tests/SelfCheck.luau` runs small suites through `runAll` and checks the result: focus, hook failures, order, broken specs.
- **Real players.** `RealPlayers`, `Screens`, `Maps` and `Trade` need Studio windows and are skipped everywhere else. `Tests/Stage.luau` builds their screens and floors.

The suite runs with the strict warning gate enabled. If a change legitimately emits a warning, add it to the allowlist in `Tests/Suite.luau` together with a reason rather than loosening the gate; both the Lune entry and Studio runners read it.

Tests must be deterministic: no raw `math.random`, no reliance on `pairs` ordering, and time comes from `TasteTest.clock()`. Pass time and random functions in as parameters.

In Lune all files share their globals, in Roblox every script has its own. A test clock that a test installs therefore replaces `os` and `task` in every file there. Framework code that runs in both and needs the real time takes it from `running/realTime`, not from `os`.

## Code and docs style

Plain Luau, four-space indent, LF line endings (enforced through `.gitattributes`). Write comments only where they capture a constraint the code itself cannot show. Keep user-facing error messages in ASCII, and include the name of the matcher or function that produced them.

When public behavior changes, update `README.md`, the matching page under `skills/tastetest/references/`, `skills/tastetest/SKILL.md` if the recipe changed, and the Unreleased section of `CHANGELOG.md`. `GUIDE.luau` holds the text of the skill for assistants inside Studio. Make every change in both; CI fails when they differ. The same goes for the first example in the README, which lives in `Tests/Shop.luau` and `Tests/Shop.spec.luau`. The skill folder must stand on its own (its folder name matches the skill's `name`, and it only links to files inside it), so it can be copied into any agent's skills folder. Code examples in the docs should work when pasted as they are.

Write docs in plain English: short sentences, one change per changelog bullet, and say what a change means for the person using TasteTest.

## Pull requests and releases

Keep a pull request to one logical change, and split refactors from fixes. In the description, state what changed, why, and how it was verified (Lune output, Studio notes, or both). Commit messages are short imperative sentences without attribution trailers.

Versions follow semver. A change that can turn a green suite red bumps the major version, an addition the minor version, a fix the patch version. Contributors add their changes under an Unreleased heading in `CHANGELOG.md`; maintainers do the release:

1. Rename the Unreleased heading to the new version and date, for example `## 0.3.0 (2026-10-23)`.
2. Commit, then create and push the tag: `git tag v0.3.0` and `git push origin v0.3.0`.
3. The release workflow runs the tests in Lune, builds `TasteTest.rbxm` with `Tools/BuildRbxm.luau`, and attaches it to a new GitHub release. The text of the release is the version's section of `CHANGELOG.md`, and without such a section the workflow stops.
4. Optionally, download the release file and compare it with a local build using `Tools/VerifyRelease.luau`.
