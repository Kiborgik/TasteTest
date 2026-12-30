return function()
    local TasteTest = require("../Start")
    local runOne = require("./RunOne")
    local describe, it, expect = TasteTest.describe, TasteTest.it, TasteTest.expect

    local PLAYER = { UserId = -1 }

    local function storeWith(opts)
        local service = TasteTest.fakeDataStoreService(opts)
        return service:GetDataStore("Players"), service
    end

    describe("the fake data store", function()
        it("saves and then loses the reply", function()
            local store = storeWith({ data = { Players = { a = { coins = 5 } } }, faults = { { fault = "replyLost", on = "UpdateAsync" } } })
            local function addTen(data) return { coins = data.coins + 10 } end
            expect(pcall(function() store:UpdateAsync("a", addTen) end)).toBe(false)
            expect((store:GetAsync("a"))).toEqual({ coins = 15 })
        end)

        it("fails without saving on an error", function()
            local store = storeWith({ faults = { { fault = "error", on = "SetAsync" } } })
            expect(pcall(function() store:SetAsync("a", 1) end)).toBe(false)
            expect((store:GetAsync("a"))).toBeNil()
        end)

        it("uses Roblox's code for a full queue, as often as asked", function()
            local store = storeWith({ faults = { { fault = "queueFull", on = "UpdateAsync", times = 2 } } })
            local function one() return 1 end
            for _ = 1, 2 do expect(function() store:UpdateAsync("a", one) end).toThrow("^304") end
            expect((store:UpdateAsync("a", one))).toBe(1)
        end)

        it("waits on the test clock when it is slow", function()
            local clock = TasteTest.clock()
            local store = storeWith({ clock = clock, faults = { { fault = "slow", seconds = 7 } } })
            store:GetAsync("a")
            expect(clock.now()).toBe(7)
        end)

        it("hands out copies, so the saved data only changes through a save", function()
            local store = storeWith({ data = { Players = { a = { coins = 5 } } } })
            local data = store:GetAsync("a")
            data.coins = 99
            expect((store:GetAsync("a"))).toEqual({ coins = 5 })
        end)

        it("removes a key and hands back what it held", function()
            local store = storeWith({ data = { Players = { a = 5 } } })
            expect((store:RemoveAsync("a"))).toBe(5)
            expect((store:GetAsync("a"))).toBeNil()
        end)

        it("refuses what a real store cannot save", function()
            local store = storeWith()
            expect(function() store:SetAsync("a", { run = function() end }) end).toThrow("^104")
        end)

        it.each({
            { case = "text keys next to a list", value = { 1, 2, a = 3 }, saved = { 1, 2 } },
            { case = "number keys that are no list", value = { [5] = "x", [7] = { [9] = true } }, saved = { ["5"] = "x", ["7"] = { ["9"] = true } } },
            { case = "an object with a metatable", value = setmetatable({ a = 1 }, { __index = { b = 2 } }), saved = { a = 1 } },
        })("changes $case the way Roblox does", function(row)
            local store = storeWith()
            store:SetAsync("a", row.value)
            local read = store:GetAsync("a")
            expect(read).toEqual(row.saved)
            expect(getmetatable(read)).toBeNil()
        end)

        it("keeps its own copy of a buffer", function()
            local store = storeWith()
            local bytes = buffer.fromstring("ab")
            store:SetAsync("a", { bytes = bytes })
            buffer.writestring(bytes, 0, "XY")
            expect(buffer.tostring(store:GetAsync("a").bytes)).toBe("ab")
        end)

        it("refuses a table that holds itself, and a key that is true or false", function()
            local store = storeWith()
            local loop = {}
            loop.again = loop
            expect(function() store:SetAsync("a", loop) end).toThrow("cyclic")
            expect(function() store:SetAsync("a", { [true] = 1 }) end).toThrow("key")
        end)

        it("tells the version after an update, as after a read", function()
            local store = storeWith()
            local value, info = store:UpdateAsync("a", function() return 5 end)
            expect(value).toBe(5)
            expect(info).toBeDefined()
            expect(info.Version).toBe(select(2, store:GetAsync("a")).Version)
        end)

        it("shows the saves of a store that nobody opened", function()
            local service = TasteTest.fakeDataStoreService({ data = { Old = { a = 1 } } })
            expect(service.data()).toEqual({ Old = { a = 1 } })
        end)

        it.each({
            { case = "method", fault = { fault = "replyLost", on = "GetAsinc" }, name = "GetAsinc" },
            { case = "key", fault = { fault = "error", key = "Player_1" }, name = "Player_1" },
        })("fails the test when a fault with a misspelled $case never happened", function(row)
            local ok, err = runOne(function()
                TasteTest.fakeDataStoreService({ faults = { row.fault } }):GetDataStore("Players"):GetAsync("player_1")
                expect(1).toBe(1)
            end)
            expect(ok).toBe(false)
            expect(err).toEqual(expect.stringMatching(row.name))
        end)

        it("starts from an old save or one that is newer than the code", function()
            local store = storeWith({ data = { Players = { old = { version = 1 }, newer = { version = 99, pets = {} } } } })
            expect((store:GetAsync("old"))).toEqual({ version = 1 })
            expect((store:GetAsync("newer"))).toEqual({ version = 99, pets = {} })
        end)

        it("names a fault it does not know", function()
            expect(function() storeWith({ faults = { { fault = "tired" } } }) end).toThrow("tired")
        end)
    end)

    describe("the fake ordered data store", function()
        local function boardWith(opts)
            local service = TasteTest.fakeDataStoreService(opts)
            return service:GetOrderedDataStore("Board"), service
        end

        it("sorts pages and says when they end", function()
            local pages = boardWith({ ordered = { Board = { a = 1, b = 3, c = 2 } } }):GetSortedAsync(false, 2)
            expect(pages:GetCurrentPage()).toEqual({ { key = "b", value = 3 }, { key = "c", value = 2 } })
            expect(pages.IsFinished).toBe(false)
            pages:AdvanceToNextPageAsync()
            expect(pages:GetCurrentPage()).toEqual({ { key = "a", value = 1 } })
            expect(pages.IsFinished).toBe(true)
        end)

        it("is another store than a normal one with the same name", function()
            local board, service = boardWith()
            local store = service:GetDataStore("Board")
            board:SetAsync("a", 1)
            store:SetAsync("a", { coins = 5 })
            expect((board:GetAsync("a"))).toBe(1)
            expect((store:GetAsync("a"))).toEqual({ coins = 5 })
            expect(store.GetSortedAsync).toBeNil()
            expect(service.data()).toEqual({ Board = { a = { coins = 5 } } })
            expect(service.ordered()).toEqual({ Board = { a = 1 } })
        end)

        it("takes whole numbers only and knows no versions", function()
            local board = boardWith()
            expect(function() board:SetAsync("a", 1.5) end).toThrow("^103")
            expect(function() board:SetAsync("a", { coins = 1 }) end).toThrow("^103")
            board:SetAsync("a", 2)
            expect((select(2, board:GetAsync("a")))).toBeNil()
        end)
    end)

    describe("fake purchases", function()
        local function newShop()
            local shop, paid = TasteTest.fakePurchases(), {}
            shop.ProcessReceipt = function(info)
                if not paid[info.PurchaseId] then paid[info.PurchaseId] = info.ProductId end
                return "PurchaseGranted"
            end
            return shop, paid
        end

        it("two shops never hand out the same purchase ID, so a real save can keep them", function()
            local function newId() return TasteTest.fakePurchases().create({ UserId = -1 }, 7).info.PurchaseId end
            expect(newId()).never.toBe(newId())
        end)

        it("can prove that one receipt sent twice pays out once", function()
            local shop, paid = newShop()
            local receipt = shop.buy(PLAYER, 7)
            shop.deliver(receipt)
            expect(receipt.deliveries).toBe(2)
            expect(paid).toEqual({ [receipt.info.PurchaseId] = 7 })
        end)

        it("sends an open receipt again when the player comes back", function()
            local shop, paid = newShop()
            local works = shop.ProcessReceipt
            shop.ProcessReceipt = function() return "NotProcessedYet" end
            local receipt = shop.buy(PLAYER, 7)
            expect(receipt.granted).toBe(false)
            shop.ProcessReceipt = works
            shop.playerJoined(PLAYER)
            expect(receipt.granted).toBe(true)
            expect(paid[receipt.info.PurchaseId]).toBe(7)
        end)

        it("keeps a receipt open while the player is away", function()
            local session = TasteTest.simulate()
            local shop = TasteTest.fakePurchases()
            shop.ProcessReceipt = function(info)
                return if session.Players:GetPlayerByUserId(info.PlayerId) then "PurchaseGranted" else "NotProcessedYet"
            end
            session.Players.PlayerAdded:Connect(shop.playerJoined)
            local side = session.players[1]
            local receipt = shop.create(side.player, 7)
            session:leave(side)
            shop.deliver(receipt)
            expect(receipt.granted).toBe(false)
            session:join(side)
            expect(receipt.granted).toBe(true)
        end)

        it("can send receipts late and out of order", function()
            local shop, paid = newShop()
            local first, second = shop.create(PLAYER, 1), shop.create(PLAYER, 2)
            shop.deliver(second)
            expect(paid[first.info.PurchaseId]).toBeNil()
            shop.deliver(first)
            expect(first.granted and second.granted).toBe(true)
        end)
    end)
end
