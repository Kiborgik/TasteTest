# Players, screens and maps

## Multiplayer tests

```lua
TasteTest.multiplayer("both players keep the traded item", {
    players = 2,
    remotes = { "Trade", GetOffer = "function" },
    limits = { Trade = { entries = 24 } },
    startServer = function(session) TradeServer.start(session.server.remotes, session.Players) end,
    startClient = function(side) TradeClient.start(side.remotes) end,
    client = { items = function(side) return Inventory.of(side.player) end },
    server = { items = function(server) return TradeServer.items() end },
}, function(session)
    session.players[1]:fire("Trade", "sword")
    session:agree("items")
    expect(#session:sent("Trade")).toBe(1)
end)
```

- **Simulated or real.** With `startServer`, a normal run simulates the players on a test clock. `studio.start(root, { players = 2 })` runs the same test in real windows, where the game's own scripts are already running and `startServer` is not used.
- **Whose account.** Players are test accounts, also with `players = 1`. To play as yourself, with your own save, write `studio.start(root, { players = 1, account = "mine" })`. Your game's scripts run in both cases, so live data stores can change if Studio may use them.
- **Avatars.** A test account wears Roblox's default avatar, and its hat asks for a texture that Roblox deleted (`81504106`). With `strictWarnings` that warning alone keeps a run from being green. If your tests don't need avatars, set `player.CanLoadCharacterAppearance = false` in `PlayerAdded` for players with a `UserId` below 0. `CharacterAppearanceLoaded` doesn't fire for them then.
- **Windows.** Studio picks their size and place. A test can't change that. For a fixed screen size use `device` with `account = "mine"`. Studio shows a device only when you play yourself.
- **Real only.** Leave out `startServer` for a test that needs real windows.
- **Simulated only.** Add `onlySimulated = true` when the place has no scripts for this test. A test with `faults`, `latency` or `clock` is always simulated only.
- **In a normal test.** `TasteTest.simulate(options)` gives the same simulated session inside an `it`.
- **Tables arrive the way Roblox sends them,** also in a simulated test: a list ends at its first gap, text keys next to a list are dropped, other number keys turn into text, and functions and metatables are gone.
- **Where to keep it.** A player loads the file when a test has its own `client` actions, so keep it in `ReplicatedStorage`. Require server modules inside the test or a `server` action, not at the top of the file. Put `find` over the map in another file: far objects are missing on a player's side.
- **Errors and warnings.** An error in a player's own script fails the test, like one on the server. A warning on a player's side is listed like one on the server, and with `strictWarnings` it fails the run.
- **Coming back.** Give several functions. Each one gets its own session, and what one returns is passed to the next.

| Option | Meaning |
|---|---|
| `remotes` | Names. `Name = "function"` or `Name = "unreliable"` for the other kinds |
| `limits` | Per remote from `remotes`: `entries` in one table, `bytes` (estimated) |
| `faults` | Simulated only: `{ fault = "lose", remote = "Trade", from = "server", times = 1 }`. Also `delay`, `repeat`, `swap`, with `seconds`. A fault that never happened fails the test |
| `client`, `server` | Named actions that run on that side |

| On the session | Does |
|---|---|
| `session:agree(action)` | Waits until the server and all players give the same answer |
| `session:sent(remote, from?)` | Lists the messages so far. The remote has to be in `remotes`. An empty list proves nothing was sent, unless the server is still waiting for something. With real players, calls of a RemoteFunction can't be listed, and a player who doesn't answer fails the check |
| `session:received(remote, side)` | What this player, or `session.server`, received: one list of arguments per message |
| `session:join(side?)`, `session:leave(side)` | A new player joins, or in a simulated test `side` comes back. After someone left, the next test gets new windows. On a slow `network` the server needs a minute to notice, as after a lost connection, so give that test `timeout = 120` |
| `session:wait(seconds)` | Moves the test clock, or waits for real |
| `session.clock` | The test clock, or `nil` with real players. Pass it on: `{ clock = session.clock }` |
| `session.Players`, `session.server.remotes` | Simulated or real, for the server code under test |
| `side:run(action, ...)`, `side:fire(remote, ...)` | Works in both kinds of test |

## What a real player can do

`click`, `tap`, `type(path, text)`, `key(name)`, `press`, `release`, `hold(items, seconds)`, `scrollTo`, `walkTo(target, within)`, `usePrompt`, `see`, `exists`, `canSee`, `checkUi`, `playRandomly`.

- Paths look like `"PlayerGui.Shop.Buy"` or `"Workspace.SellPad"`. `"PlayerGui.Shop >> #Buy"` finds the button by name anywhere inside the shop. After `>>` comes a selector as in [`find`](#maps), and it has to match one object.
- A press fails if a person could not do it: hidden, off screen, cut off by a list, disabled or covered. `scrollTo` brings a button into view.
- `exists(path)` is true for one or more objects. `canSee(path)` is true, or false and the reason: `local seen, why = player:canSee(path)`.
- `walkTo` has only arrived when the character stands there. A fall or a missed jump fails.
- Test held buttons with `players = 1`. A held key only works in the window in front.
- Roblox has no gamepad input for tests. The `gamepad` UI rule checks that a gamepad can reach a button.
- `PreferredInput` follows what is plugged into this PC: with a gamepad, a player starts in `Gamepad`. Clicks and taps of a test don't change it, your own mouse over the window does. `see` and the report name it. If your screen depends on it, choose the mode in the test, so it runs the same on every PC.
- `playRandomly({ noLiveData = true, root = "PlayerGui.Shop", seed = 1, steps = 100 })` presses random buttons on that screen until something breaks. It fails when there is nothing to press. Use it only where it cannot reach real saves.

## Screens

`expect(screenGui).toFollowUiRules(options)` on a client, or `side:checkUi("PlayerGui.Shop", options)`, which returns the problems.

Rules: `onScreen`, `tapSize`, `textFits`, `gamepad`, `overlap`. Options: `minTap = 44`, `longerText = 1.4` to act like a translation, `skip = { "overlap" }` to leave a rule out, `except = { gamepad = { "CloseButton" } }` for one object that breaks a rule on purpose. A screen that shows nothing is a problem too. Run it on several devices with `studio.start(root, { devices = { ... }, account = "mine" })`.

## Maps

```lua
it.each(TasteTest.find(workspace, ".SellPad"))("$name has a prompt", function(row)
    expect(row.object:FindFirstChildWhichIsA("ProximityPrompt", true)).toBeDefined()
end)
```

- `find(root, selector)` picks by class (`Part`), tag (`.SellPad`), name (`#SellPad`) or attribute (`[$PlotIndex = 2]`), and fails when nothing matches.
- `expect(character).toReach(target, { within = 30 })` walks there.
- `expect(object).toBeSeenFrom(camera, { atLeast = 0.5 })` checks that enough of it is on screen with nothing in front.
