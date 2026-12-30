return function()
    local TasteTest = require("../Start")
    local DailyReward = require("./DailyReward")
    local runOne = require("./RunOne")
    local describe, it, expect = TasteTest.describe, TasteTest.it, TasteTest.expect

    local HOUR, DAY = 3600, 86400

    local function waitsAnHour() return task.wait(HOUR) end
    local function newYear() return os.time({ year = 2030, month = 1, day = 1, hour = 0 }) end
    local function today() return os.date("!%Y-%m-%d") end

    describe("the test clock", function()
        it("runs a timer a day ahead without waiting", function()
            local clock = TasteTest.clock()
            local claimed = false
            clock.delay(DAY, function() claimed = true end)
            local startedAt = os.clock()
            clock.advance(DAY)
            expect(claimed).toBe(true)
            expect(os.clock() - startedAt).toBeLessThan(1)
        end)

        it("tells 349 ms from 350 ms", function()
            local clock = TasteTest.clock()
            local seen = false
            clock.delay(0.35, function() seen = true end)
            clock.advance(0.349)
            expect(seen).toBe(false)
            clock.advance(0.35 - clock.now())
            expect(seen).toBe(true)
        end)

        it("resumes waiting threads in the order they are due", function()
            local clock = TasteTest.clock()
            local order = {}
            for _, seconds in ipairs({ 3, 1, 2 }) do
                clock.spawn(function()
                    clock.wait(seconds)
                    table.insert(order, seconds)
                end)
            end
            clock.advance(3)
            expect(order).toEqual({ 1, 2, 3 })
        end)

        it("moves on when the test itself waits", function()
            local clock = TasteTest.clock()
            expect(clock.wait(5)).toBe(5)
            expect(clock.now()).toBe(5)
        end)

        it("does not run a cancelled timer", function()
            local clock = TasteTest.clock()
            local ran = false
            clock.cancel(clock.delay(1, function() ran = true end))
            clock.advance(2)
            expect(ran).toBe(false)
            expect(clock.pending()).toBe(0)
        end)

        it("can run behind for one player", function()
            local clock = TasteTest.clock({ epoch = 1000 })
            clock.advance(10)
            local late = clock.behind(2)
            expect(late.now()).toBe(8)
            expect(late.time()).toBe(1008)
        end)

        it("fails the test when a timer is left behind", function()
            local ok = runOne(function()
                TasteTest.clock().delay(1, function() end)
                expect(1).toBe(1)
            end)
            expect(ok).toBe(false)
        end)

        it("fails the test when a timer breaks", function()
            local ok = runOne(function()
                local clock = TasteTest.clock()
                clock.delay(1, function() error("timer broke") end)
                clock.advance(1)
                expect(1).toBe(1)
            end)
            expect(ok).toBe(false)
        end)
    end)

    describe("fake timers", function()
        it("reach code that calls task.wait itself", function()
            local clock = TasteTest.clock()
            clock.install(waitsAnHour)
            expect(waitsAnHour()).toBe(HOUR)
            expect(clock.now()).toBe(HOUR)
        end)

        it("reach a module that keeps time itself", function()
            local clock = TasteTest.clock({ epoch = 1000 })
            clock.install(DailyReward)
            local reward = DailyReward.new()
            expect(reward.claim()).toBe(true)
            expect(reward.claimedAt).toBe(1000)
            clock.advance(DAY - 1)
            expect(reward.claim()).toBe(false)
            clock.advance(1)
            expect(reward.claim()).toBe(true)
            expect(reward.claimedAt).toBe(1000 + DAY)
            clock.advance(DAY)
        end)

        it("still turn a date into a time, and a time into a date", function()
            local real = newYear()
            local clock = TasteTest.clock({ epoch = 0 })
            clock.install(newYear)
            expect(newYear()).toBe(real)
            expect(today()).toBe("1970-01-01")
        end)

        it("leave the seconds of the test itself alone", function()
            local _, _, row = runOne(function()
                TasteTest.clock({ at = DAY * 365 }).install(DailyReward)
                expect(1).toBe(1)
            end)
            expect(row.bodySec).toBeGreaterThanOrEqual(0)
            expect(row.bodySec).toBeLessThan(1)
        end)

        it("do not keep a wait from giving up", function()
            local tries = 0
            local function countTries()
                tries += 1
                if tries > 1000000 then error("it never gives up") end
                return 0
            end
            local _, err = runOne(function()
                TasteTest.clock().install(DailyReward)
                expect.eventually("coins", function() return 1 end, { within = 0.05 }).toBe(2)
            end, { wait = countTries })
            expect(err).toEqual(expect.stringMatching("%[coins%] waited"))
        end)

        it("are gone in the next test", function()
            expect(rawget(getfenv(waitsAnHour), "task")).toBeNil()
            expect(rawget(getfenv(DailyReward.new), "os")).toBeNil()
        end)
    end)
end
