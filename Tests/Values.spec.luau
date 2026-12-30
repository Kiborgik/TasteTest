return function()
    local TasteTest = require("../Start")
    local Snapshots = require("../checks/snapshots")
    local runOne = require("./RunOne")
    local describe, it, expect = TasteTest.describe, TasteTest.it, TasteTest.expect

    describe("flexible values", function()
        it.each({
            { case = "anything", value = expect.anything(), fits = 0, not_fits = nil },
            { case = "any number", value = expect.any("number"), fits = 3, not_fits = "3" },
            { case = "close to", value = expect.closeTo(4, 1), fits = 4.04, not_fits = 4.06 },
            { case = "text", value = expect.stringMatching("^Player%d$"), fits = "Player1", not_fits = "Player" },
            { case = "a list with", value = expect.arrayContaining({ "a" }), fits = { "b", "a" }, not_fits = { "b" } },
            { case = "a table with", value = expect.objectContaining({ id = 1 }), fits = { id = 1, x = 2 }, not_fits = { id = 2 } },
        })("$case", function(row)
            expect({ field = row.fits }).toEqual({ field = row.value })
            expect({ field = row.not_fits, other = 1 }).never.toEqual({ field = row.value, other = 1 })
        end)

        it("a failure shows the fields and items it wanted", function()
            expect(function() expect({ a = 1 }).toEqual(expect.objectContaining({ a = 2 })) end).toThrow("a=2")
            expect(function() expect({ 1 }).toEqual(expect.arrayContaining({ 7 })) end).toThrow("{7}")
        end)

        it("work the same in every place", function()
            local spy = TasteTest.spy()
            spy({ id = 7 })
            local sale = { id = expect.any("number") }
            expect({ id = 7 }).toEqual(sale)
            expect({ id = 7, x = 1 }).toMatchObject(sale)
            expect({ { id = 7 } }).toContain(sale)
            expect(spy).toHaveBeenCalledWith(sale)
        end)
    end)

    describe("toMatchSnapshot", function()
        local function check(value, opts)
            local _, _, row = runOne(function() expect(value).toMatchSnapshot("shop") end, opts)
            return row.outcome
        end
        local saved = { ["made-up test #shop"] = "{\n  [\"price\"] = 60\n}" }

        it("passes for the saved value and fails for a changed one", function()
            expect(check({ price = 60 }, { snapshots = saved })).toBe("passed")
            expect(check({ price = 61 }, { snapshots = saved })).toBe("failed")
        end)

        it("names the first line that changed", function()
            local _, err = runOne(function() expect({ price = 61 }).toMatchSnapshot("shop") end, { snapshots = saved })
            expect(err).toEqual(expect.stringMatching("60[^\n]*61"))
        end)

        it("accepts a change only when asked to", function()
            expect(check({ price = 61 }, { snapshots = saved, updateSnapshots = true })).toBe("passed")
        end)

        it("accepts a new one, but not in CI", function()
            expect(check({ price = 1 })).toBe("passed")
            expect(check({ price = 1 }, { ci = true })).toBe("failed")
        end)

        it("writes the same text for the same table every time", function()
            local source = Snapshots.source({ b = "2", a = "1" })
            expect(source).toBe(Snapshots.source({ a = "1", b = "2" }))
        end)
    end)
end
