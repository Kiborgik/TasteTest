return function()
    local TasteTest = require("../Start")
    local Matchers = require("../matchers")
    local describe, it, expect = TasteTest.describe, TasteTest.it, TasteTest.expect

    describe("toMatchObject", function()
        it("matches a strict subset of keys", function()
            expect({ a = 1, b = 2, c = 3 }).toMatchObject({ a = 1, c = 3 })
        end)

        it("matches when expected is empty", function()
            expect({ a = 1, b = 2 }).toMatchObject({})
        end)

        it("fails when a key value differs", function()
            local ok, misuse = Matchers._evaluate("toMatchObject", { a = 1 }, { a = 2 })
            expect(ok).toBe(false)
            expect(misuse).toBe(false)
        end)

        it("fails when a required key is missing from actual", function()
            local ok, misuse = Matchers._evaluate("toMatchObject", { a = 1 }, { a = 1, b = 2 })
            expect(ok).toBe(false)
            expect(misuse).toBe(false)
        end)

        it("recurses into nested tables (partial-equality semantics)", function()
            expect({ user = { id = 5, name = "Pat", email = "p@x" }, ts = 100 })
                .toMatchObject({ user = { id = 5 } })
        end)

        it("fails with path in error message when nested mismatch", function()
            expect(function()
                expect({ user = { id = 5 } }).toMatchObject({ user = { id = 6 } })
            end).toThrow("user.id")
        end)

        it("reports a non-table actual as misuse", function()
            local ok, misuse = Matchers._evaluate("toMatchObject", 42, { a = 1 })
            expect(ok).toBe(false)
            expect(misuse).toBe(true)
        end)

        it("never.toMatchObject — negation pass", function()
            expect({ a = 1 }).never.toMatchObject({ a = 2 })
        end)

        it("never.toMatchObject — negation fails when it would match", function()
            local ok, misuse = Matchers._evaluate("toMatchObject", { a = 1, b = 2 }, { a = 1 })
            expect(ok).toBe(true)
            expect(misuse).toBe(false)
        end)
    end)

    -- ===== it.each — array rows =====
    -- Sibling-witness pattern: register tests via it.each, then verify them in a sibling describe.
    local arrayRowsSeen = {}
    describe("it.each array rows — registers one test per row", function()
        it.each({
            { 1, 1, 2 },
            { 2, 3, 5 },
            { 10, 20, 30 },
        })("$1 + $2 = $3", function(a, b, sum)
            table.insert(arrayRowsSeen, { a = a, b = b, sum = sum, computed = a + b })
            expect(a + b).toBe(sum)
        end)
    end)
    describe("it.each array rows — verification sibling", function()
        it("registered and ran all three rows in order", function()
            expect(#arrayRowsSeen).toBe(3)
            expect(arrayRowsSeen[1]).toEqual({ a = 1, b = 1, sum = 2, computed = 2 })
            expect(arrayRowsSeen[2]).toEqual({ a = 2, b = 3, sum = 5, computed = 5 })
            expect(arrayRowsSeen[3]).toEqual({ a = 10, b = 20, sum = 30, computed = 30 })
        end)
    end)

    -- ===== it.each — dict rows =====
    local dictRowsSeen = {}
    describe("it.each dict rows", function()
        it.each({
            { name = "alpha", input = "x", out = "X" },
            { name = "beta",  input = "y", out = "Y" },
        })("case: $name (input=$input)", function(row)
            table.insert(dictRowsSeen, row.name)
            expect(row.out).toBe(string.upper(row.input))
        end)
    end)
    describe("it.each dict rows — verification sibling", function()
        it("ran both rows with full row table", function()
            expect(#dictRowsSeen).toBe(2)
            expect(dictRowsSeen[1]).toBe("alpha")
            expect(dictRowsSeen[2]).toBe("beta")
        end)
    end)

    -- ===== it.each — empty rows (sibling-witness pattern) =====
    local emptyEachCallCount = 0
    describe("it.each empty rows — registers nothing", function()
        it.each({})("never runs", function()
            emptyEachCallCount = emptyEachCallCount + 1
        end)
    end)
    describe("it.each empty rows — verification sibling", function()
        it("no rows ran and registration did not error", function()
            expect(emptyEachCallCount).toBe(0)
        end)
    end)

    -- ===== it.each — mixed-shape rows rejection (H2 fix verification) =====
    describe("it.each rejects mixed-key rows at registration", function()
        it("row with both numerical and string keys errors", function()
            expect(function()
                TasteTest.it.each({ { "x", name = "y" } })("test", function() end)
            end).toThrow("both numerical and string keys")
        end)
        it("rows of different shapes (array + dict) errors", function()
            expect(function()
                TasteTest.it.each({ { 1, 2 }, { a = 1, b = 2 } })("test", function() end)
            end).toThrow("must all be arrays or all be dicts")
        end)
        it("non-table row errors", function()
            expect(function()
                TasteTest.it.each({ 42 })("test", function() end)
            end).toThrow("expected table")
        end)
    end)

    -- ===== it.each — missing template variables substitute "" and warn =====
    -- We can't easily observe warnings from inside the same runAll, so this is
    -- a registration-time smoke check that the substitution doesn't error and
    -- that running tests works regardless of misses.
    local missingVarRan = false
    describe("it.each missing template variables — graceful behavior", function()
        it.each({ { name = "x" } })("template has $missing and $name", function(row)
            missingVarRan = true
            expect(row.name).toBe("x")
        end)
    end)
    describe("it.each missing template variables — verification sibling", function()
        it("test ran despite missing $missing token", function()
            expect(missingVarRan).toBe(true)
        end)
    end)

    -- ===== it.each — array rows with nil holes keep their arity =====
    -- Regression: table.unpack(row) alone stops at #row, which is undefined
    -- for { "a", nil, "c" }; the runner now unpacks to the highest numeric key.
    -- (Trailing nils in row literals are still unknowable — Lua drops them at
    -- construction — so only interior holes are guaranteed.)
    describe("it.each nil-hole rows", function()
        it.each({
            { "a", nil, "c" },
        })("interior nil reaches the test as nil", function(a, b, c)
            expect(a).toBe("a")
            expect(b).toBe(nil)
            expect(c).toBe("c")
        end)
    end)

    describe("it.each accepts per-row timeout opts", function()
        it.each({ { 1 } })("row $1 runs with a raised timeout", function(v)
            expect(v).toBe(1)
        end, { timeout = 10 })
    end)

    -- ===== it.each.skip — propagates to all rows =====
    local skipRowsSeen = 0
    describe("it.each.skip propagates skip to all rows", function()
        it.each({ { 1 }, { 2 }, { 3 } }).skip("skipped $1", function(_)
            skipRowsSeen = skipRowsSeen + 1
        end)
    end)
    describe("it.each.skip — verification", function()
        it("no skipped rows ran", function()
            expect(skipRowsSeen).toBe(0)
        end)
    end)

    -- ===== describe.each — runs one describe per row =====
    local describeEachSeen = {}
    describe.each({
        { case = "small", n = 1 },
        { case = "big",   n = 100 },
    })("describe.each: size $case", function(row)
        it("captures the row n=$n", function()
            table.insert(describeEachSeen, row.case)
            expect(row.n > 0).toBeTruthy()
        end)
    end)
    describe("describe.each — verification", function()
        it("created two describes, each ran its own it", function()
            expect(#describeEachSeen).toBe(2)
            expect(describeEachSeen[1]).toBe("small")
            expect(describeEachSeen[2]).toBe("big")
        end)
    end)

    local leadingNilSeen = {}
    describe("it.each rows with a leading nil", function()
        it.each({
            { nil, "value" },
            { [2] = "keyed" },
            { "first", "second" },
        })("row with second value $2", function(...)
            table.insert(leadingNilSeen, { count = select("#", ...), first = (...), second = select(2, ...) })
        end)
    end)
    describe("it.each rows with a leading nil — verification", function()
        it("passes the values positionally instead of the row table", function()
            expect(leadingNilSeen).toEqual({
                { count = 2, first = nil, second = "value" },
                { count = 2, first = nil, second = "keyed" },
                { count = 2, first = "first", second = "second" },
            })
        end)
    end)

    local describeLeadingNilSeen = {}
    describe.each({ { nil, "describe-value" } })("describe.each leading nil $2", function(...)
        local count, first, second = select("#", ...), (...), select(2, ...)
        it("receives the values positionally", function()
            table.insert(describeLeadingNilSeen, { count = count, first = first, second = second })
        end)
    end)
    describe("describe.each leading nil — verification", function()
        it("passed nil and the second value to the describe body", function()
            expect(describeLeadingNilSeen).toEqual({ { count = 2, first = nil, second = "describe-value" } })
        end)
    end)

    describe("toEqual compares raw table contents", function()
        it("ignores fields an __index metatable would synthesize", function()
            local synthesized = setmetatable({}, { __index = { x = 1 } })
            local ok = pcall(function() expect(synthesized).toEqual({ x = 1 }) end)
            assert(not ok, "a synthesized field must not satisfy toEqual")
            expect(synthesized).never.toEqual({ x = 1 })
        end)

        it("ignores an __eq metamethod that claims equality", function()
            local lying = { __eq = function() return true end }
            local a = setmetatable({ x = 1 }, lying)
            local b = setmetatable({ x = 2 }, lying)
            local ok = pcall(function() expect(a).toEqual(b) end)
            assert(not ok, "a lying __eq must not satisfy toEqual")
        end)

        it("treats a strict fixture missing an expected key as unequal instead of throwing its guard", function()
            local strict = setmetatable({ a = 1 }, { __index = function(_, key) error("unknown field " .. tostring(key)) end })
            local ok, err = pcall(function() expect(strict).toEqual({ a = 1, b = 2 }) end)
            assert(not ok, "a missing key must fail toEqual")
            assert(string.find(tostring(err), "unknown field", 1, true) == nil, "the fixture guard must not run during comparison")
            expect(strict).never.toEqual({ a = 1, b = 2 })
        end)

        it("applies raw equality inside nested tables and containment", function()
            local nested = { inner = setmetatable({}, { __index = { x = 1 } }) }
            expect(nested).never.toEqual({ inner = { x = 1 } })
            expect({ setmetatable({}, { __index = { x = 1 } }) }).never.toContain({ x = 1 })
        end)
    end)

    describe("negated matchers reject invalid usage", function()
        it.each({
            { "toThrow on a non-function", function() expect(5).never.toThrow() end },
            { "toThrow with a malformed pattern", function() expect(function() error("boom") end).never.toThrow("[") end },
            { "toHaveBeenCalled on a non-spy", function() expect(5).never.toHaveBeenCalled() end },
            { "toHaveBeenCalledTimes with a non-number", function() expect(TasteTest.spy()).never.toHaveBeenCalledTimes("x") end },
            { "toBeGreaterThan on a non-number", function() expect("5").never.toBeGreaterThan(1) end },
            { "toContain on a non-table", function() expect(5).never.toContain(1) end },
            { "toMatchObject on a non-table", function() expect(5).never.toMatchObject({}) end },
            { "toBeCloseTo with fractional digits", function() expect(1).never.toBeCloseTo(2, 0.001) end },
        })("$1 throws", function(_, misuse)
            local ok = pcall(misuse)
            assert(not ok, "invalid usage must throw under .never")
        end)

        it("keeps valid negations passing", function()
            expect(function() end).never.toThrow()
            expect(function() error("boom") end).never.toThrow("other")
            expect(TasteTest.spy()).never.toHaveBeenCalled()
            expect(1).never.toBeGreaterThan(2)
            expect({ 1 }).never.toContain(2)
            expect(1).never.toBeCloseTo(2, 3)
        end)
    end)
end
