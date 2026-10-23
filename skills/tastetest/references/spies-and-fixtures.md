# Spies and strict-table fixtures

## Spies

`TasteTest.spy(impl?)` returns TWO values bound to the same call record:

```lua
local spy, spyFn = TasteTest.spy()
```

- `spy` is a callable table carrying `.calls`. Pass THIS to the spy matchers.
- `spyFn` is a plain function. Pass THIS into code that validates its inputs with `type(x) == "function"`; callable tables fail that check.

Calls through either form append to the same `.calls` list.

### The call record

Each entry in `.calls` is a `table.pack` result: `spy("a", 1)` records `{ n = 2, [1] = "a", [2] = 1 }`. Consequences:

- `#spy.calls` is the call count; `spy.calls[i].n` is the argument count of call `i` (explicit trailing nils included).
- `expect(spy.calls[1]).toEqual({ "a", 1 })` FAILS because of the `n` field. Either index positionally (`spy.calls[1][1]`) or use `toHaveBeenCalledWith("a", 1)`, which packs its own arguments and therefore compares correctly, including explicit nils by position.

### Return values

```lua
local doubler, doublerFn = TasteTest.spy(function(x) return x * 2 end)
doublerFn(5) -- 10, and the call is recorded
```

Without `impl`, calls return nil. For per-call return sequences there is deliberately no `mockReturnValueOnce` chain; close over an index instead:

```lua
local i = 0
local responses = { "first", "second" }
local stub, stubFn = TasteTest.spy(function()
    i += 1
    return responses[i]
end)
```

### Spying on a module function

`TasteTest.spyOn(target, key, impl?)` replaces `target[key]` with the recording function for the running test and returns the spy table:

```lua
local notify = TasteTest.spyOn(NotificationHub, "notify", function() end)
banner:show(item)
expect(notify).toHaveBeenCalledTimes(1)
expect(notify.calls[1][1].lane).toBe("toast")
```

- Without `impl` it calls through to the original, so behaviour is unchanged and only recorded.
- The original comes back when the test ends, whether it passed or failed. Two spies on the same field are undone newest first. If the target only inherits the function through `__index`, the spy is put directly on the target and removed again afterwards. Call `spyOn` inside a test or a per-test hook such as `beforeEach`, never directly inside `describe`.
- It refuses a frozen table, a field that is not a function, and an `impl` that is not a function.
- Code that captured the function before the test (`local notify = Hub.notify` at module load) keeps the original; spy on the table the code looks up at call time, or inject the dependency.

## Strict-table fixtures

`TasteTest.strictTable(name, knownKeys, factory)` builds fixture factories that fail right where a mistake happens, instead of causing a confusing failure somewhere later:

```lua
local makePlayerData = TasteTest.strictTable("playerData", {
    coins = true, inventory = true, level = true,
}, function(overrides)
    return {
        coins = overrides.coins or 100,
        inventory = overrides.inventory or {},
        level = overrides.level or 1,
    }
end)
```

Two protections:

1. Construction rejects unknown override keys: `makePlayerData({ coinz = 1 })` errors immediately, naming the factory and the bad key. This catches test typos.
2. Reading a key that is not in `knownKeys` errors: `d.unknwon` raises instead of quietly returning nil. This catches the case where the real data changed and the fixture was not updated.

Ways around it: assigning (`d.x = 1`) and looping with `pairs(d)` skip the check, so game code that loops over the table still works. Only string keys are checked; reading a number key (or any other non-string key) returns nil without an error, so list-shaped data inside a fixture is not protected.

Use a strict factory whenever more than one spec constructs the same shaped data. One factory per data shape, defined in a shared fixtures module, is easier to keep current than hand-built tables scattered across specs.
