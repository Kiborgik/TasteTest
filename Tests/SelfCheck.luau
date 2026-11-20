local function spec(name, fn)
    return { name = name, fn = fn }
end

local function describeVerdict(verdict)
    return string.format("ok=%s passed=%s failed=%s skipped=%s beforeAllErrors=%d afterAllErrors=%d",
        tostring(verdict.ok), tostring(verdict.passed), tostring(verdict.failed), tostring(verdict.skipped),
        #verdict.beforeAllErrors, #verdict.afterAllErrors)
end

return function(TasteTest, wait)
    local failures = {}
    local it, describe, expect = TasteTest.it, TasteTest.describe, TasteTest.expect

    local function check(name, condition, verdict)
        if not condition then
            table.insert(failures, name .. ": " .. describeVerdict(verdict))
        end
    end

    local function run(specs, opts)
        opts = opts or {}
        opts.capturedWarnings = {}
        if opts.wait == nil then opts.wait = wait end
        return TasteTest.runAll(specs, opts)
    end

    local verdict = run({ spec("passing", function()
        it("passes", function() expect(1).toBe(1) end)
    end) })
    check("a passing assertion passes", verdict.ok == true and verdict.passed == 1 and verdict.failed == 0, verdict)

    verdict = run({ spec("failing", function()
        it("fails", function() expect(1).toBe(2) end)
    end) })
    check("a failing assertion fails the run", verdict.ok == false and verdict.passed == 0 and verdict.failed == 1, verdict)

    verdict = run({ spec("negated misuse", function()
        it("misuses a negated matcher", function() expect(5).never.toHaveBeenCalled() end)
    end) })
    check("a negated matcher misuse fails the test", verdict.ok == false and verdict.failed == 1, verdict)

    verdict = run({
        spec("focused", function() it.only("focused passes", function() end) end),
        spec("broken", function() error("broken spec registration") end),
    })
    check("a broken spec fails a focused run",
        verdict.ok == false and verdict.passed == 1 and verdict.failed == 1
            and verdict.failures[1] ~= nil and verdict.failures[1].kind == "placeholder", verdict)

    verdict = run({
        spec("plain", function() it("plain passes", function() end) end),
        spec("discarded", function()
            describe("throws after focusing", function()
                it.only("discarded focus", function() end)
                error("describe registration broke")
            end)
        end),
    })
    check("a discarded focus neither skips other tests nor hides the error",
        verdict.ok == false and verdict.passed == 1 and verdict.failed == 1 and verdict.skipped == 0, verdict)

    verdict = run({ spec("afterAll", function()
        describe("teardown", function()
            TasteTest.afterAll(function() error("teardown broke") end)
            it("passes", function() end)
        end)
    end) })
    check("an afterAll error fails the run", verdict.ok == false and verdict.passed == 1 and #verdict.afterAllErrors == 1, verdict)

    verdict = run({ spec("beforeAll", function()
        describe("setup without tests", function()
            TasteTest.beforeAll(function() error("setup broke") end)
        end)
        it("sibling passes", function() end)
    end) })
    check("a beforeAll error with no tests fails the run",
        verdict.ok == false and verdict.passed == 1 and #verdict.beforeAllErrors == 1, verdict)

    verdict = run({ spec("failing", function()
        it.failing("documents a known bug", function() expect(1).toBe(2) end)
    end) })
    check("it.failing passes while its body fails", verdict.ok == true and verdict.passed == 1 and verdict.failed == 0, verdict)

    verdict = run({ spec("failing fixed", function()
        it.failing("bug is fixed", function() expect(1).toBe(1) end)
    end) })
    check("it.failing fails once its body passes", verdict.ok == false and verdict.failed == 1, verdict)

    local outsideCalls = {
        { "onTestFinished outside a test throws", function() TasteTest.onTestFinished(function() end) end },
        { "expect.soft outside a test throws", function() expect.soft(1) end },
        { "expect.assertions outside a test throws", function() expect.assertions(1) end },
    }
    for _, entry in ipairs(outsideCalls) do
        if pcall(entry[2]) then
            table.insert(failures, entry[1] .. ": the call returned normally")
        end
    end

    verdict = run({})
    check("an empty run fails", verdict.ok == false and verdict.totalTests == 0, verdict)
    verdict = run({}, { passWithNoTests = true })
    check("an empty run passes when allowed", verdict.ok == true, verdict)

    local schedulers = {
        { name = "fake scheduler", wait = function(dt) return dt end },
        { name = "default scheduler", wait = false },
    }
    for _, scheduler in ipairs(schedulers) do
        local outerCleanupRan = false
        verdict = run({ spec("cleanup", function()
            describe("outer", function()
                TasteTest.afterEach(function() outerCleanupRan = true end)
                describe("inner", function()
                    TasteTest.afterEach(function() coroutine.yield() end)
                    it("passes", function() end)
                end)
            end)
        end) }, { wait = scheduler.wait, timeout = 0.2 })
        check("a stuck afterEach still runs later cleanups with the " .. scheduler.name,
            verdict.ok == false and verdict.failed == 1 and outerCleanupRan, verdict)
    end

    local function allKinds(entries, kind)
        for _, entry in ipairs(entries) do
            if entry.kind ~= kind then return false end
        end
        return #entries > 0
    end

    verdict = run({ spec("cascade", function()
        describe("outer", function()
            TasteTest.beforeAll(function() error("setup broke") end)
            describe("inner", function() it("nested", function() end) end)
            it("direct", function() end)
        end)
    end) })
    check("a beforeAll failure cascades into nested describes",
        verdict.ok == false and verdict.failed == 2 and #verdict.beforeAllErrors == 1
            and allKinds(verdict.failures, "beforeAll"), verdict)

    verdict = run({ spec("stuck setup", function()
        describe("outer", function()
            TasteTest.beforeAll(function() coroutine.yield() end)
            it("depends on setup", function() end)
        end)
    end) }, { wait = function() end, timeout = 0.2 })
    check("a beforeAll that never finishes times out instead of hanging",
        verdict.ok == false and verdict.failed == 1 and #verdict.beforeAllErrors == 1, verdict)

    verdict = run({ spec("late registration", function()
        it("registers during a run", function() it("never collected", function() end) end)
    end) })
    check("registering a test while a test runs fails that test",
        verdict.ok == false and verdict.failed == 1 and verdict.totalTests == 1, verdict)

    for _, entry in ipairs({
        { "a nil hook", function() describe("block", function() TasteTest.beforeEach(nil) end) end },
        { "a non-string test name", function() it(nil, function() end) end },
        { "a top-level hook", function() TasteTest.afterEach(function() end) end },
    }) do
        verdict = run({ spec("bad registration", entry[2]) })
        check(entry[1] .. " fails registration with a placeholder",
            verdict.ok == false and verdict.failed == 1 and allKinds(verdict.failures, "placeholder"), verdict)
    end

    verdict = run({ spec("located", function()
        it.each({ { player_id = 7 } })("id $player_id", function() error("deliberate") end)
    end) })
    local located = verdict.failures[1]
    check("each substitutes underscore keys and failures carry their spec file",
        located ~= nil and located.kind == "test" and located.path == "id 7" and located.file == "located", verdict)

    verdict = run({ spec("focus under skip", function()
        describe.skip("skipped", function() it.only("focused", function() end) end)
    end) })
    check("a focused test inside a skipped block does not pass an empty run",
        verdict.ok == false and verdict.focused == true and allKinds(verdict.failures, "noTests"), verdict)

    verdict = run({ spec("forbidden focus", function()
        it.only("focused", function() end)
        it("other", function() end)
    end) }, { forbidOnly = true })
    check("forbidOnly fails a focused run",
        verdict.ok == false and verdict.passed == 1 and allKinds(verdict.failures, "focus"), verdict)

    verdict = run({ spec("focused setup", function()
        describe("unrelated", function()
            TasteTest.beforeAll(function() error("unrelated setup broke") end)
            it("not focused", function() end)
        end)
        it.only("focused", function() end)
    end) })
    check("a focused run skips setup for blocks with nothing to run",
        verdict.ok == true and verdict.passed == 1 and #verdict.beforeAllErrors == 0, verdict)

    local order = {}
    verdict = run({ spec("order", function()
        describe("block", function()
            it("first", function() table.insert(order, "first") end)
            describe("nested", function() it("second", function() table.insert(order, "second") end) end)
            it("third", function() table.insert(order, "third") end)
        end)
    end) })
    check("tests run in declaration order across nested blocks",
        verdict.ok == true and order[1] == "first" and order[2] == "second" and order[3] == "third", verdict)

    verdict = run({ spec("filtered", function()
        it("kept", function() end)
        it("dropped", function() error("must not run") end)
    end) }, { filter = function(path) return path == "kept" end })
    check("a filter runs only the matching tests",
        verdict.ok == true and verdict.passed == 1 and verdict.skipped == 1, verdict)

    verdict = run({
        spec("plain sibling", function() it("plain runs", function() end) end),
        spec("throwing focus", function()
            describe.only("focused block", function()
                it("inside", function() end)
                error("focused describe broke")
            end)
        end),
    })
    check("a throwing describe.only cancels its own focus and keeps its failure",
        verdict.ok == false and verdict.passed == 1 and verdict.failed == 1 and verdict.skipped == 0
            and verdict.focused == false, verdict)

    local schedulerCleanupRan = false
    local schedulerReturned, schedulerVerdict = pcall(run, { spec("throwing scheduler", function()
        describe("block", function()
            TasteTest.afterEach(function() schedulerCleanupRan = true end)
            it("yields", function() coroutine.yield() end)
        end)
    end) }, { wait = function() error("scheduler broke") end, timeout = 1 })
    local contextCleared = not pcall(function() expect.soft(1) end)
    check("a throwing scheduler still runs cleanups and clears the test context",
        schedulerCleanupRan and contextCleared
            and (not schedulerReturned or (schedulerVerdict.ok == false and schedulerVerdict.failed == 1)),
        schedulerReturned and schedulerVerdict or { ok = "threw", beforeAllErrors = {}, afterAllErrors = {} })

    return failures
end
