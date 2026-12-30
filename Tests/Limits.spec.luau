return function()
    local TasteTest = require("../Start")
    local Limits = require("../checks/limits")
    local runOne = require("./RunOne")
    local describe, it, expect = TasteTest.describe, TasteTest.it, TasteTest.expect

    describe("limits", function()
        local function timerOf(milliseconds)
            local at, index, running = 0, 0, false
            return function()
                if running then
                    index += 1
                    at += milliseconds[index] / 1000
                end
                running = not running
                return at
            end
        end

        local function timed(milliseconds)
            return runOne(function()
                expect(function() end).toRunWithin(3, { runs = 3, now = timerOf(milliseconds) })
            end)
        end

        it("names what a planted leak makes grow", function()
            local kept = {}
            expect(Limits.growthProblem(function() table.insert(kept, table.create(20000, 1)) end, { times = 40 }))
                .toEqual(expect.stringMatching("memory"))
        end)

        it("accepts a function that keeps nothing", function()
            local total = 0
            expect(function() total += 1 end).toNotGrow({ times = 40, objects = 1000 })
        end)

        it("fails a slow function with its time and the limit", function()
            local ok, err = timed({ 1, 1, 1, 1, 1, 5, 5, 5, 1, 1, 1, 1, 1 })
            expect(ok).toBe(false)
            expect(err).toEqual(expect.stringMatching("5%.0[^\n]*3%.0"))
        end)

        it("does not call a function slow while the PC was busy", function()
            local _, _, row = timed({ 1, 1, 9, 1, 1, 5, 5, 5, 1, 9, 1, 1, 1 })
            expect(row.outcome).toBe("notMeasured")
        end)

        it("accepts a fast function, also on a busy PC", function()
            expect((timed({ 1, 1, 9, 1, 1, 2, 2, 2, 1, 9, 1, 1, 1 }))).toBe(true)
            expect(function() end).toRunWithin(1000, { runs = 5 })
        end)
    end)
end
