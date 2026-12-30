<img src=".github/media/taste.webp" alt="An AI chef bakes a game update. The TasteTest monster takes a bite, turns green and finds a bug. The chef fixes it, the monster loves it, and the players get the good one.">

# TasteTest

[![CI](https://github.com/Kiborgik/TasteTest/actions/workflows/ci.yml/badge.svg)](https://github.com/Kiborgik/TasteTest/actions/workflows/ci.yml)

**Taste your Roblox game before your players do.**

Trading works when you try it. Then someone's friend leaves in the middle of a trade, and the sword is gone.

TasteTest tries it first. It plays your game with two players, presses the real buttons, jumps to tomorrow and sends the same payment twice. When something breaks, it tells you what and why, so you or your AI can fix it before anyone notices.

Why not just press Play?

- You can't trade with yourself. TasteTest plays both players.
- You don't want to wait until tomorrow to test a daily gift.
- Two clicks at the same moment are rare, and that's how dupes happen. TasteTest makes them happen on purpose.
- Your AI says "fixed!". TasteTest checks if that's true.

## What it can do

### Two players, no friends needed

<img src=".github/media/two-players.webp" alt="TasteTest presses the buttons on two screens. Player 1 offers a sword, player 2 offers a bow, both accept, and the items change places.">

TasteTest opens a real Studio window for each player and clicks the real buttons. They play on test accounts, not on yours. Give it `network = "3g"` and it plays with slow internet.

<details>
<summary><b>The whole test for the lost sword</b></summary>

```lua
return function()
    local TasteTest = require(game.ReplicatedStorage.TasteTest.Start)
    local expect = TasteTest.expect

    TasteTest.multiplayer("my sword comes back when my friend leaves", {
        players = 2,
        client = { bag = function(side) return side.player.PlayerGui.Trade.Window.Bag.Text end },
    }, function(session)
        local me, friend = session.players[1], session.players[2]
        local function bag() return me:run("bag") end

        expect.eventually("I have a sword", bag).toBe("sword")
        me:click("PlayerGui.Trade.Window.Offer")
        expect.eventually("I offered it", bag).toBe("empty")
        session:leave(friend)
        expect.eventually("I have it again", bag, { within = 3 })
            .toBe("sword")
    end)
end
```

This runs it with two players:

```lua
require(game.ReplicatedStorage.TasteTest.Start).studio.start(game.ReplicatedStorage.MyGame, { players = 2 })
```

</details>

### And a lot more

<table>
<tr>
<td width="50%" valign="top"><img src=".github/media/dupes.webp" alt="Two messages race to the server. In the fourth try Accept comes before Cancel, and there are two swords."><br><b>Catches dupes.</b> Two messages arrive at the same moment. TasteTest tries them in other orders until the sword gets copied, and gives you a number that repeats it.</td>
<td width="50%" valign="top"><img src=".github/media/skip-a-day.webp" alt="Sun and moon fly over a gift. 24 hours pass at once and the gift opens."><br><b>Skips a whole day.</b> Test daily gifts, cooldowns and timers without waiting.</td>
</tr>
<tr>
<td width="50%" valign="top"><img src=".github/media/pretend-robux.webp" alt="The same receipt goes into the till twice, and the player gets 100 gems for one payment."><br><b>Pretend Robux.</b> Buy things in a test without paying. Send a receipt twice or too late, or make a save fail.</td>
<td width="50%" valign="top"><img src=".github/media/phones.webp" alt="A finger misses a tiny Buy button on a phone. The button is 24 pixels high and needs 44."><br><b>Checks phone screens.</b> It finds buttons that are too small, covered or off the screen, and text that gets cut off.</td>
</tr>
<tr>
<td width="50%" valign="top"><img src=".github/media/map.webp" alt="A player runs to the shop and stops at a gap in the ground."><br><b>Walks your map.</b> It finds the shop nobody can get to, and the sign nobody can see.</td>
<td width="50%" valign="top"><img src=".github/media/wild.webp" alt="TasteTest presses random buttons until the screen crashes."><br><b>Goes wild on buttons.</b> It presses random buttons until something breaks. The same number presses them again in the same order.</td>
</tr>
</table>

Also on the menu:

- players who join late, leave, or come back with their saved items
- messages that get lost, arrive twice or arrive late
- code that is too slow, or fills up more and more memory
- known bugs that stay on the list until they are fixed
- a list of the code that no test touches

### It shows you why

<img src=".github/media/why.webp" alt="The result of a failed test, with three marked parts: what went wrong, what the player saw, and the line that runs the test again.">

Every failed test names the line, what it wanted and what it got. With real players you also see what was on their screen. The last line runs only this test again.

### No fake yum

<img src=".github/media/empty-plate.webp" align="right" width="46%" alt="An AI chef serves an empty plate and says that it works. TasteTest answers: my plate is empty. NOT GREEN.">

GREEN means that every test you asked for ran, checked something and passed. None of these can be green:

- a run without tests
- a test without a check
- a failed check that a `pcall` hides
- an error in a script in the background

Tests that were left out are listed with the reason.

<br clear="right">

## Start in three steps

<img src=".github/media/start.webp" alt="Three steps: copy the TasteTest folder into ReplicatedStorage, write a small test, run it in Studio. The result is GREEN: 2 passed.">

**1. Copy one folder in.** Download `TasteTest.rbxm` from the [latest release](https://github.com/Kiborgik/TasteTest/releases/latest) and drag it into `ReplicatedStorage`. If you keep your game in files, copy this folder there instead. You don't need Rojo, a terminal or anything else.

**2. Write a test.** Make a folder called `MyGame` in `ReplicatedStorage` and put two ModuleScripts in it. `Shop` is the code of your game:

```lua
local Shop = {}

function Shop.buy(wallet, item, price)
    if wallet.coins < price then error("not enough coins") end
    wallet.coins -= price
    table.insert(wallet.items, item)
end

return Shop
```

`Shop.spec` is the test. TasteTest finds every ModuleScript whose name ends in `.spec`:

```lua
return function()
    local TasteTest = require(game.ReplicatedStorage.TasteTest.Start)
    local describe, it, expect = TasteTest.describe, TasteTest.it, TasteTest.expect
    local Shop = require(script.Parent.Shop)

    describe("Shop.buy", function()
        it("takes the price once", function()
            local wallet = { coins = 100, items = {} }
            Shop.buy(wallet, "pickaxe", 60)
            expect(wallet).toEqual({ coins = 40, items = { "pickaxe" } })
        end)

        it("refuses when one coin is missing", function()
            local wallet = { coins = 59, items = {} }
            local function buy() Shop.buy(wallet, "pickaxe", 60) end
            expect(buy).toThrow("not enough coins")
            expect(wallet.coins).toBe(59)
        end)
    end)
end
```

**3. Run it.** Paste this into Studio's command bar:

```lua
require(game.ReplicatedStorage.TasteTest.Start).studio.start(game.ReplicatedStorage.MyGame)
```

A moment later, this prints the result:

```lua
print(require(game.ReplicatedStorage.TasteTest.Start).studio.check())
```

You should see `GREEN: 2 passed`. Want to see a red one? Change `-= price` to `-= 1` in `Shop` and run both lines again.

## Let your AI do it

Paste this into Studio's Assistant, with your own bug in it:

> Read ReplicatedStorage.TasteTest.GUIDE and follow it. My players lose their item when a friend leaves in the middle of a trade. Write a test with two players that fails because of this bug. Then fix the bug and run the test again. Show me both results.

Claude Code, Cursor and other tools that work with files read [skills/tastetest](skills/tastetest/SKILL.md) instead. Copy that folder into the tool's skills folder. For Claude Code that is `.claude/skills/tastetest/`.

## Which one is right for you?

| You want | Use |
|---|---|
| One folder, real players, and an AI that tests its own work | TasteTest |
| Everything Jest can do, in the version Roblox uses for its own apps | [Jest Roblox](https://github.com/Roblox/jest-roblox) |
| To see which lines your tests reach, to write in TypeScript, or to run tests in Roblox's cloud from a terminal | [jest-roblox-cli](https://github.com/christopher-buss/jest-roblox-cli) |
| A Studio plugin only for sessions with real players | [Rehearse](https://github.com/alexander-michaelides/rehearse) |

The folder you copied is yours. No update can break your tests.

## What it can't do

- **Judge looks.** It measures size and place. Whether your shop looks good is up to you.
- **Press gamepad buttons.** Roblox has no way to do that in a test. It does check that a gamepad can reach every button.
- **Count tested lines.** It lists functions that no test called.
- **Play without Studio.** Real players need Studio open on your PC. Tests that use nothing from Roblox can also run on GitHub, as [this workflow](.github/workflows/ci.yml) shows.
- **Protect your real saves.** With real players your whole game runs. If Studio may use your live data stores, so can the test players. They have test accounts. Your own account and its save are only used when you write `account = "mine"`.

## More

- [Every check](skills/tastetest/references/matchers.md)
- [Players, screens and maps](skills/tastetest/references/players.md)
- [Fake services, swaps and time](skills/tastetest/references/spies-and-fixtures.md)
- [Options, results and specs that don't run](skills/tastetest/references/debugging.md)
- [What changed](CHANGELOG.md) and [how to help](CONTRIBUTING.md)

MIT license, see [LICENSE](LICENSE).
