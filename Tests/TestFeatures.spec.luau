return function()
    local TasteTest = require("../Start")
    local Executor = require("../executor")
    local describe, it, expect = TasteTest.describe, TasteTest.it, TasteTest.expect

    local function runOne(before, body, after, failing)
        return Executor.runTest(before or {}, body, after or {}, 1, nil, failing)
    end

    local function mentions(err, fragment)
        return string.find(tostring(err), fragment, 1, true) ~= nil
    end

    describe("expect.assertions and expect.hasAssertions", function()
        it("fails a test that made fewer assertions than it declared", function()
            local ok, err = runOne(nil, function()
                expect.assertions(2)
                expect(1).toBe(1)
            end)
            expect(ok).toBe(false)
            expect(mentions(err, "expected 2 assertions, got 1")).toBe(true)
        end)

        it("passes a test that made exactly the declared assertions", function()
            local ok = runOne(nil, function()
                expect.assertions(2)
                expect(1).toBe(1)
                expect(2).toBe(2)
            end)
            expect(ok).toBe(true)
        end)

        it("fails a test whose callback never asserted", function()
            local listeners = {}
            local ok, err = runOne(nil, function()
                expect.hasAssertions()
                table.insert(listeners, function() expect(1).toBe(1) end)
            end)
            expect(#listeners).toBe(1)
            expect(ok).toBe(false)
            expect(mentions(err, "expected at least one assertion, got 0")).toBe(true)
        end)

        it("rejects a count that is not a whole number", function()
            local ok, err = runOne(nil, function() expect.assertions(1.5) end)
            expect(ok).toBe(false)
            expect(mentions(err, "expect.assertions requires a whole number")).toBe(true)
        end)

        it("reports the body failure without an extra count complaint", function()
            local ok, err = runOne(nil, function()
                expect.assertions(3)
                error("body broke")
            end)
            expect(ok).toBe(false)
            expect(mentions(err, "body broke")).toBe(true)
            expect(mentions(err, "assertions, got")).toBe(false)
        end)
    end)

    describe("expect.soft", function()
        it("records every failure, keeps running and fails the test at the end", function()
            local reachedEnd = false
            local ok, err = runOne(nil, function()
                expect.soft(1).toBe(2)
                expect.soft("a").toBe("b")
                reachedEnd = true
            end)
            expect(reachedEnd).toBe(true)
            expect(ok).toBe(false)
            local _, softCount = string.gsub(tostring(err), "soft assertion failed:", "")
            expect(softCount).toBe(2)
        end)

        it("passes when every soft assertion holds, and supports .never", function()
            local ok = runOne(nil, function()
                expect.soft(1).toBe(1)
                expect.soft(1).never.toBe(2)
            end)
            expect(ok).toBe(true)
        end)

        it("still throws on matcher misuse", function()
            local reachedEnd = false
            local ok = runOne(nil, function()
                expect.soft(5).toHaveBeenCalled()
                reachedEnd = true
            end)
            expect(ok).toBe(false)
            expect(reachedEnd).toBe(false)
        end)
    end)

    describe("onTestFinished", function()
        it("runs after afterEach, in reverse registration order, even when the body throws", function()
            local order = {}
            local ok = runOne(nil, function()
                TasteTest.onTestFinished(function() table.insert(order, "first registered") end)
                TasteTest.onTestFinished(function() table.insert(order, "second registered") end)
                error("body broke")
            end, { function() table.insert(order, "afterEach") end })
            expect(ok).toBe(false)
            expect(order).toEqual({ "afterEach", "second registered", "first registered" })
        end)

        it("reports a failing cleanup after the body's own error and still runs the other cleanups", function()
            local otherRan = false
            local ok, err = runOne(nil, function()
                TasteTest.onTestFinished(function() otherRan = true end)
                TasteTest.onTestFinished(function() error("cleanup broke") end)
                error("body broke")
            end)
            expect(ok).toBe(false)
            expect(otherRan).toBe(true)
            local bodyAt = string.find(tostring(err), "body broke", 1, true)
            local cleanupAt = string.find(tostring(err), "onTestFinished failed", 1, true)
            expect(bodyAt ~= nil and cleanupAt ~= nil and bodyAt < cleanupAt).toBe(true)
        end)

        it("restores a patched value when an assertion fails first", function()
            local target = { value = "original" }
            local ok = runOne(nil, function()
                local saved = target.value
                target.value = "patched"
                TasteTest.onTestFinished(function() target.value = saved end)
                expect(target.value).toBe("never")
            end)
            expect(ok).toBe(false)
            expect(target.value).toBe("original")
        end)

        it("runs a cleanup that another cleanup registers", function()
            local ran = false
            local ok = runOne(nil, function()
                TasteTest.onTestFinished(function()
                    TasteTest.onTestFinished(function() ran = true end)
                end)
            end)
            expect(ok).toBe(true)
            expect(ran).toBe(true)
        end)
    end)

    describe("it.failing", function()
        it("passes when the body fails and cleanup succeeds", function()
            local ok = runOne(nil, function() error("known bug") end, nil, true)
            expect(ok).toBe(true)
        end)

        it("still fails when a cleanup breaks after the expected body failure", function()
            local ok = runOne(nil, function() error("known bug") end, { function() error("cleanup broke") end }, true)
            expect(ok).toBe(false)
        end)

        it("still fails when a cleanup's soft assertion fails after the expected body failure", function()
            local ok = runOne(nil, function() error("known bug") end, { function() expect.soft(1).toBe(2) end }, true)
            expect(ok).toBe(false)
        end)

        it("fails once the body passes", function()
            local ok = runOne(nil, function() end, nil, true)
            expect(ok).toBe(false)
        end)
    end)
end
