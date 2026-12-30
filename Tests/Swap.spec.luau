return function()
    local TasteTest = require("../Start")
    local runOne = require("./RunOne")
    local describe, it, expect = TasteTest.describe, TasteTest.it, TasteTest.expect

    describe("TasteTest.swap", function()
        it("puts a setting back after a failed test", function()
            local config = { price = 60 }
            local during = nil
            runOne(function()
                TasteTest.swap(config, "price", 1)
                during = config.price
                error("the test broke")
            end)
            expect(during).toBe(1)
            expect(config.price).toBe(60)
        end)

        it("undoes several swaps of one field in reverse order", function()
            local config = { price = 60 }
            runOne(function()
                TasteTest.swap(config, "price", 1)
                TasteTest.swap(config, "price", 2)
                expect(config.price).toBe(2)
            end)
            expect(config.price).toBe(60)
        end)

        it("puts a setting back that the code changed again", function()
            local config = { price = 60 }
            runOne(function()
                TasteTest.swap(config, "price", 1)
                TasteTest.swap(config, "sale", true)
                config.price, config.sale = 5, false
                expect(config.price).toBe(5)
            end)
            expect(config).toEqual({ price = 60 })
        end)

        it("refuses a frozen table", function()
            expect(function() TasteTest.swap(table.freeze({ price = 60 }), "price", 1) end).toThrow("frozen")
        end)
    end)

    describe("TasteTest.swapModule", function()
        local function newStore()
            return { load = function() return "real" end, save = function() return "real" end, limit = 5 }
        end

        it("uses the fake and raises on a function the fake does not have", function()
            local store = newStore()
            TasteTest.swapModule(store, { load = function() return "fake" end })
            expect(store.load()).toBe("fake")
            expect(store.limit).toBe(5)
            expect(function() store.save() end).toThrow("save")
        end)

        it("says why a module cannot be swapped", function()
            expect(function() TasteTest.swapModule(function() end, {}) end).toThrow("function")
            expect(function() TasteTest.swapModule(table.freeze({}), {}) end).toThrow("frozen")
        end)

        it("puts the whole module back", function()
            local store = newStore()
            local original = table.clone(store)
            runOne(function()
                TasteTest.swapModule(store, { load = function() return "fake" end, extra = true })
                expect(store.load()).toBe("fake")
            end)
            expect(store).toEqual(original)
        end)
    end)

    describe("recorded calls", function()
        it("stay as they were when the table changes after the call", function()
            local spy = TasteTest.spy()
            local order = { items = { "sword" } }
            spy(order)
            table.insert(order.items, "bow")
            expect(spy).toHaveBeenCalledWith({ items = { "sword" } })
        end)

        it("keep objects with a metatable as they are", function()
            local spy = TasteTest.spy()
            local object = setmetatable({}, { __index = {} })
            spy(object)
            expect(spy.calls[1][1]).toBe(object)
        end)
    end)
end
