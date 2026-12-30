return function()
    local TasteTest = require("../Start")
    local Gaps = require("../reports/gaps")
    local describe, it, expect = TasteTest.describe, TasteTest.it, TasteTest.expect

    describe("test gaps", function()
        it("lists functions no test called and puts the module back", function()
            local shop = { buy = function() return "bought" end, refund = function() end }
            local original = table.clone(shop)
            local tracked = Gaps.track({ { name = "Shop", module = shop } })
            expect(shop.buy()).toBe("bought")
            local gaps = Gaps.finish(tracked)
            expect(gaps.neverCalled).toEqual({ "Shop.refund" })
            expect(gaps.withoutSpec).toEqual({ { name = "Shop", calls = 1 } })
            expect(shop).toEqual(original)
        end)

        it("names the modules it cannot watch", function()
            local tracked = Gaps.track({ { name = "Rules", module = table.freeze({ price = 60 }) }, { name = "roll", module = function() end } })
            local gaps = Gaps.finish(tracked)
            expect(gaps.notWatched).toEqual({ "Rules", "roll" })
            expect(TasteTest.report({ gaps = gaps })).toEqual(expect.stringMatching("Rules.*roll"))
        end)
    end)
end
