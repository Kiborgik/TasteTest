return function()
    local TasteTest = require("../Start")
    local Matchers = require("../matchers")
    local Executor = require("../executor")
    local describe, it, expect = TasteTest.describe, TasteTest.it, TasteTest.expect

    local function runOne(body)
        return Executor.runTest({}, body, {}, 1, nil)
    end

    describe("matcher misuse", function()
        it.each({
            { "toBeGreaterThan" }, { "toBeGreaterThanOrEqual" }, { "toBeLessThan" }, { "toBeLessThanOrEqual" },
        })("$1 reports a non-number expected value as misuse", function(name)
            local ok, misuse = Matchers._evaluate(name, 5, nil)
            expect(ok).toBe(false)
            expect(misuse).toBe(true)
        end)

        it("raises when an unknown matcher is looked up", function()
            local ok = pcall(function() return expect(1).toBeTasteTestUnknown end)
            expect(ok).toBe(false)
        end)

        it("raises when never is chained twice", function()
            local ok = pcall(function() return expect(1).never.never end)
            expect(ok).toBe(false)
        end)
    end)

    describe("deep equality", function()
        it("compares cyclic tables without overflowing", function()
            local a, b = { x = 1 }, { x = 1 }
            a.self, b.self = a, b
            local ok, misuse = Matchers._evaluate("toEqual", a, b)
            expect(ok).toBe(true)
            expect(misuse).toBe(false)
        end)

        it("reports a difference between cyclic tables", function()
            local a, b = { x = 1 }, { x = 2 }
            a.self, b.self = a, b
            local ok = Matchers._evaluate("toEqual", a, b)
            expect(ok).toBe(false)
        end)

        it("treats NaN as equal to NaN", function()
            local ok = Matchers._evaluate("toEqual", { x = 0 / 0 }, { x = 0 / 0 })
            expect(ok).toBe(true)
        end)

        local makeVector = (vector and vector.create) or (Vector3 and Vector3.new)
        local maybeIt = makeVector and it or it.skip
        maybeIt("keeps vectors with a NaN component apart when their other components differ", function()
            local ok = Matchers._evaluate("toEqual", makeVector(0 / 0, 1, 0), makeVector(0 / 0, 2, 0))
            expect(ok).toBe(false)
        end)
    end)

    describe("nil and attribute matchers", function()
        local function attributed(values)
            return { GetAttribute = function(_, name) return values[name] end }
        end

        it("toBeNil passes only for nil, so false is not mistaken for missing", function()
            expect((Matchers._evaluate("toBeNil", nil))).toBe(true)
            expect((Matchers._evaluate("toBeNil", false))).toBe(false)
        end)

        it("toBeDefined accepts false and rejects nil", function()
            expect((Matchers._evaluate("toBeDefined", false))).toBe(true)
            expect((Matchers._evaluate("toBeDefined", nil))).toBe(false)
        end)

        it("toHaveAttribute without a value checks presence", function()
            local subject = attributed({ State = "locked" })
            expect((Matchers._evaluate("toHaveAttribute", subject, "State"))).toBe(true)
            expect((Matchers._evaluate("toHaveAttribute", subject, "Missing"))).toBe(false)
        end)

        it("toHaveAttribute with a value compares it, and an explicit nil means unset", function()
            local subject = attributed({ Level = 3 })
            expect((Matchers._evaluate("toHaveAttribute", subject, "Level", 3))).toBe(true)
            expect((Matchers._evaluate("toHaveAttribute", subject, "Level", 4))).toBe(false)
            expect((Matchers._evaluate("toHaveAttribute", subject, "Missing", nil))).toBe(true)
        end)

        it.each({
            { "an object without GetAttribute", {}, "State" },
            { "a non-string name", attributed({}), 42 },
        })("toHaveAttribute reports $1 as misuse", function(_, subject, name)
            local ok, misuse = Matchers._evaluate("toHaveAttribute", subject, name)
            expect(ok).toBe(false)
            expect(misuse).toBe(true)
        end)
    end)

    describe("thrown values", function()
        it("matches a table error through its __tostring", function()
            local failure = setmetatable({}, { __tostring = function() return "custom-failure-41" end })
            local ok = Matchers._evaluate("toThrow", function() error(failure) end, "custom%-failure%-41")
            expect(ok).toBe(true)
        end)

        it("matches a table error through its __tostring when the metatable is protected", function()
            local failure = setmetatable({}, { __tostring = function() return "locked-failure-42" end, __metatable = "locked" })
            local ok = Matchers._evaluate("toThrow", function() error(failure) end, "locked%-failure%-42")
            expect(ok).toBe(true)
        end)

        it("matches a table error through its __tostring when the metatable is protected by a table", function()
            local failure = setmetatable({}, { __tostring = function() return "guarded-failure-43" end, __metatable = {} })
            local ok = Matchers._evaluate("toThrow", function() error(failure) end, "guarded%-failure%-43")
            expect(ok).toBe(true)
        end)

        it("keeps the thrown error in the negated message", function()
            local ok, _, message = Matchers._evaluate("toThrow", function() error("boom-77", 0) end)
            expect(ok).toBe(true)
            expect(string.find(message, "boom-77", 1, true) ~= nil).toBe(true)
        end)
    end)

    describe("custom matchers", function()
        it("refuses to replace a built-in matcher without override", function()
            expect(pcall(TasteTest.addMatcher, "toBe", function() return true end)).toBe(false)
            expect(pcall(TasteTest.addMatcher, "never", function() return true end)).toBe(false)
        end)

        it("falls back to the matcher name when it returns no message", function()
            TasteTest.addMatcher("toBeTasteTestEven", function(actual) return actual % 2 == 0 end)
            local ok, misuse, message = Matchers._evaluate("toBeTasteTestEven", 3)
            expect(ok).toBe(false)
            expect(misuse).toBe(false)
            expect(message).toBe("toBeTasteTestEven")
        end)

        it("exposes the comparison helpers", function()
            expect(TasteTest.matcherUtils.equals({ a = { 1 } }, { a = { 1 } })).toBe(true)
            expect(TasteTest.matcherUtils.diff({ a = 1 }, { a = 1 })).toBe(nil)
        end)
    end)

    describe("assertions on other threads", function()
        it("fail the test that owns them", function()
            local ok = runOne(function()
                coroutine.resume(coroutine.create(function() expect(1).toBe(2) end))
            end)
            expect(ok).toBe(false)
        end)

        it("count toward hasAssertions when they pass", function()
            local ok = runOne(function()
                expect.hasAssertions()
                coroutine.resume(coroutine.create(function() expect(1).toBe(1) end))
            end)
            expect(ok).toBe(true)
        end)
    end)

    describe("failure location", function()
        it("points at the spec line that asserted", function()
            local assertedLine
            local ok, err = runOne(function()
                assertedLine = debug.info(1, "l"); expect(1).toBe(2)
            end)
            expect(ok).toBe(false)
            local firstLine = string.match(tostring(err), "^[^\n]*")
            expect(string.find(firstLine, ":" .. assertedLine .. ":", 1, true) ~= nil).toBe(true)
        end)
    end)
end
