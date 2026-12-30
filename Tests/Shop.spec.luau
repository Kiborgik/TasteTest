return function()
    local TasteTest = require("../Start")
    local describe, it, expect = TasteTest.describe, TasteTest.it, TasteTest.expect
    local Shop = require("./Shop")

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
