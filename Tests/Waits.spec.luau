return function()
    local TasteTest = require("../Start")
    local runOne = require("./RunOne")
    local describe, it, expect = TasteTest.describe, TasteTest.it, TasteTest.expect

    describe("expect.eventually", function()
        it("passes as soon as the value arrives", function()
            local clock = TasteTest.clock()
            local coins = 0
            clock.delay(2, function() coins = 10 end)
            expect.eventually("coins arrive", function() return coins end, { clock = clock, within = 5 }).toBe(10)
            expect(clock.now()).toBeCloseTo(2, 1)
        end)

        it("names the wait and the last value when it gives up", function()
            local ok, err = runOne(function()
                local clock = TasteTest.clock()
                expect.eventually("coins arrive", function() return 7 end, { clock = clock, within = 1 }).toBe(10)
            end)
            expect(ok).toBe(false)
            expect(err).toEqual(expect.stringMatching("coins arrive"))
            expect(err).toEqual(expect.stringMatching("waited 1%.0%ds[^\n]*7"))
        end)
    end)

    describe("expect.eventually without a limit", function()
        it("gives up after 5 seconds, so one check cannot use up a long test", function()
            local waited = nil
            runOne(function()
                local clock = TasteTest.clock()
                TasteTest.onTestFinished(function() waited = clock.now() end)
                expect.eventually("coins arrive", function() return 7 end, { clock = clock }).toBe(10)
            end)
            expect(waited).toBeCloseTo(5, 1)
        end)
    end)

    describe("expect.always", function()
        local function shownFor(seconds)
            return runOne(function()
                local clock = TasteTest.clock()
                local shown = true
                clock.delay(seconds, function() shown = false end)
                expect.always("the badge stays", function() return shown end, { clock = clock, during = 0.35 }).toBe(true)
            end, { test = { leftovers = true } })
        end

        it("passes when it stays true for the whole time", function()
            expect(shownFor(0.5)).toBe(true)
        end)

        it("fails when it stops too early", function()
            expect(shownFor(0.3)).toBe(false)
        end)

        it.each({
            { case = "that has run for a while", clockOf = function(clock) return clock end },
            { case = "that is late", clockOf = function(clock) return clock.behind(9.9) end },
        })("ends in time on a clock $case", function(row)
            local running = TasteTest.clock()
            running.advance(10)
            local clock, steps = row.clockOf(running), 0
            local counted = setmetatable({
                advance = function(seconds)
                    steps += 1
                    if steps > 1000 then error("it never ends") end
                    clock.advance(seconds)
                end,
            }, { __index = clock })
            expect.always("the badge stays", function() return true end, { clock = counted, during = 0.35 }).toBe(true)
            expect(running.now()).toBeCloseTo(10.35, 3)
        end)

        it("needs to know for how long", function()
            expect(function() expect.always("x", function() return true end) end).toThrow("during")
        end)
    end)

    describe("TasteTest.race", function()
        local function inOrder(clock)
            local log = {}
            clock.delay(1, function() table.insert(log, "reply") end)
            clock.delay(1, function() table.insert(log, "save") end)
            clock.advance(1)
            expect(log[1]).toBe("reply")
        end

        it("finds a wrong order and repeats it from its seed", function()
            local ok, err = runOne(function() TasteTest.race(inOrder) end)
            expect(ok).toBe(false)
            local seed = tonumber(string.match(err, "seed = (%d+)"))
            expect(seed).toBeDefined()
            expect(runOne(function() TasteTest.race(inOrder, { seed = seed }) end)).toBe(false)
        end)

        it("passes when no order breaks it", function()
            TasteTest.race(function(clock)
                local count = 0
                clock.delay(1, function() count += 1 end)
                clock.delay(1, function() count += 1 end)
                clock.advance(1)
                expect(count).toBe(2)
            end)
        end)
    end)
end
