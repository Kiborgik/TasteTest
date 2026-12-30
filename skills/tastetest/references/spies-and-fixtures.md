# Spies, swaps, fixtures, fakes and time

## Spies

```lua
local spy, spyFn = TasteTest.spy(function(x) return x * 2 end)
local notify = TasteTest.spyOn(NotificationHub, "notify", function() end)
```

- `spy` is the table for the spy checks. `spyFn` is a plain function for code that tests `type(x) == "function"`. Both record into `spy.calls`.
- `spyOn` replaces a function in a table until the test ends. Without a third argument it still calls the real one.
- Each call keeps a copy of the plain tables it was given, as they were at that moment. Objects with a metatable are kept as they are.
- For another answer on each call, count the calls in the function you pass. There is no `mockReturnValueOnce`.
- `spy.calls[1]` is `{ n = 2, "a", 1 }`. `n` is the number of arguments, with `nil` counted.

## Swaps

| Call | Until the test ends |
|---|---|
| `TasteTest.swap(target, key, value)` | A field of a table or a property of an Instance has another value. `"$Level"` is the attribute `Level` |
| `TasteTest.swapModule(module, fake)` | The fake's fields replace the module's. A function the fake doesn't have raises an error when called |

Everything goes back by itself, newest first, also when the test fails or the code changed the value again. For anything else, call `TasteTest.onTestFinished(function() ... end)` right after you change it.

Two things can't be swapped: a frozen table, and a function that the code saved in a local before the test.

## Fixtures

```lua
local makePlayer = TasteTest.strictTable("player", { coins = true, level = true }, function(overrides)
    return { coins = overrides.coins or 100, level = overrides.level or 1 }
end)
```

An unknown override or reading an unknown text key raises an error, so a typo shows up at once. Assigning, `pairs` and number keys are not checked. Use one factory per kind of data, in a shared module.

## Fake data store

```lua
local service = TasteTest.fakeDataStoreService({
    data = { Players = { Player_1 = { coins = 5 } } },
    faults = { { fault = "replyLost", on = "UpdateAsync" } },
})
local store = service:GetDataStore("Players")
```

- Faults: `error` (`code`, `message`), `queueFull`, `slow` (`seconds`), and `replyLost`, which saves and then errors. Narrow one with `on`, `key`, `store` and `times`. A fault that never happened fails the test, so a typo shows up.
- `service.addFault(row)` adds one during the test. `service.requests` lists every request. `service.data()` returns what is saved.
- It saves tables the way Roblox does: a list ends at its first gap, text keys next to a list are dropped, and other number keys turn into text. Use text keys for IDs.
- `service:GetOrderedDataStore(name)` is a store of its own that takes whole numbers only. It starts from the option `ordered = { Board = { Player_1 = 5 } }`, and `service.ordered()` returns what is saved.
- Give it to code that takes its store as an argument, or put it in with `swap`.

## Fake purchases

`local shop = TasteTest.fakePurchases()` stands in for `MarketplaceService`. The game sets `shop.ProcessReceipt`.

- `shop.buy(player, productId)` sends a receipt and returns it, with `granted` and `deliveries`.
- `shop.deliver(receipt)` sends it again. `shop.create(player, productId)` makes one without sending it, for late or out-of-order receipts.
- `shop.playerJoined(player)` sends again what wasn't granted.

## Test clock

```lua
local clock = TasteTest.clock()
Rewards.start({ now = clock.time, task = clock })
clock.advance(24 * 60 * 60)
```

- `now()`, `time()`, `wait`, `delay`, `spawn`, `defer` and `cancel` work like Roblox's own. `advance(seconds)` runs everything due in that time.
- `clock.install(Module)` gives the clock to code that calls `task.wait`, `os.time` or `tick` itself. In Roblox only that module gets it. In Lune all files share their globals, so there every file has it until the test ends.
- `clock.behind(2)` is the same clock, 2 seconds late, for one player.
- A timer that is still waiting when the test ends counts as left behind.

`TasteTest.race(function(clock) ... end)` runs the function many times with a new order for things due at the same moment. A failure gives the order and a seed. Repeat it with `{ seed = 7 }`.

`TasteTest.signal()` is a fake event and `TasteTest.world()` a folder in Workspace. Both report what the code left in them.
