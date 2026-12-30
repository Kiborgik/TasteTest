local Snapshots = require("../checks/snapshots")
local StudioSettings = require("../studio/settings")
local WeakTests = require("../reports/weakTests")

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
    local function pass() expect(1).toBe(1) end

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
        spec("focused", function() it.only("focused passes", pass) end),
        spec("broken", function() error("broken spec registration") end),
    })
    check("a broken spec fails a focused run",
        verdict.ok == false and verdict.passed == 1 and verdict.failed == 1
            and verdict.failures[1] ~= nil and verdict.failures[1].kind == "placeholder", verdict)

    verdict = run({
        spec("plain", function() it("plain passes", pass) end),
        spec("discarded", function()
            describe("throws after focusing", function()
                it.only("discarded focus", pass)
                error("describe registration broke")
            end)
        end),
    })
    check("a discarded focus neither skips other tests nor hides the error",
        verdict.ok == false and verdict.passed == 1 and verdict.failed == 1 and verdict.skipped == 0, verdict)

    verdict = run({ spec("afterAll", function()
        describe("teardown", function()
            TasteTest.afterAll(function() error("teardown broke") end)
            it("passes", pass)
        end)
    end) })
    check("an afterAll error fails the run", verdict.ok == false and verdict.passed == 1 and #verdict.afterAllErrors == 1, verdict)

    verdict = run({ spec("beforeAll", function()
        describe("setup without tests", function()
            TasteTest.beforeAll(function() error("setup broke") end)
        end)
        it("sibling passes", pass)
    end) })
    check("a beforeAll error with no tests fails the run",
        verdict.ok == false and verdict.passed == 1 and #verdict.beforeAllErrors == 1, verdict)

    verdict = run({ spec("failing", function()
        it.failing("documents a known bug", function() expect.named("sum", 1).toBe(2) end, { check = "sum" })
    end) })
    check("a known bug keeps the run green and is counted apart",
        verdict.ok == true and verdict.knownBugs == 1 and verdict.passed == 0 and verdict.failed == 0, verdict)

    verdict = run({ spec("failing fixed", function()
        it.failing("bug is fixed", function() expect.named("sum", 1).toBe(1) end, { check = "sum" })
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
                    it("passes", pass)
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
            describe("inner", function() it("nested", pass) end)
            it("direct", pass)
        end)
    end) })
    check("a beforeAll failure cascades into nested describes",
        verdict.ok == false and verdict.failed == 2 and #verdict.beforeAllErrors == 1
            and allKinds(verdict.failures, "beforeAll"), verdict)

    verdict = run({ spec("stuck setup", function()
        describe("outer", function()
            TasteTest.beforeAll(function() coroutine.yield() end)
            it("depends on setup", pass)
        end)
    end) }, { wait = function() end, timeout = 0.2 })
    check("a beforeAll that never finishes times out instead of hanging",
        verdict.ok == false and verdict.failed == 1 and #verdict.beforeAllErrors == 1, verdict)

    verdict = run({ spec("late registration", function()
        it("registers during a run", function() it("never collected", pass) end)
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
        describe.skip("skipped", function() it.only("focused", pass) end)
    end) })
    check("a focused test inside a skipped block does not pass an empty run",
        verdict.ok == false and verdict.focused == true and allKinds(verdict.failures, "noTests"), verdict)

    verdict = run({ spec("forbidden focus", function()
        it.only("focused", pass)
        it("other", pass)
    end) }, { forbidOnly = true })
    check("forbidOnly fails a focused run",
        verdict.ok == false and verdict.passed == 1 and allKinds(verdict.failures, "focus"), verdict)

    verdict = run({ spec("focused setup", function()
        describe("unrelated", function()
            TasteTest.beforeAll(function() error("unrelated setup broke") end)
            it("not focused", pass)
        end)
        it.only("focused", pass)
    end) })
    check("a focused run skips setup for blocks with nothing to run",
        verdict.ok == true and verdict.passed == 1 and #verdict.beforeAllErrors == 0, verdict)

    local order = {}
    verdict = run({ spec("order", function()
        describe("block", function()
            it("first", function() table.insert(order, "first") end, { checks = false })
            describe("nested", function() it("second", function() table.insert(order, "second") end, { checks = false }) end)
            it("third", function() table.insert(order, "third") end, { checks = false })
        end)
    end) })
    check("tests run in declaration order across nested blocks",
        verdict.ok == true and order[1] == "first" and order[2] == "second" and order[3] == "third", verdict)

    verdict = run({ spec("filtered", function()
        it("kept", pass)
        it("dropped", function() error("must not run") end)
    end) }, { filter = function(path) return path == "kept" end })
    check("a filter runs only the matching tests",
        verdict.ok == true and verdict.passed == 1 and verdict.skipped == 1, verdict)

    verdict = run({
        spec("plain sibling", function() it("plain runs", pass) end),
        spec("throwing focus", function()
            describe.only("focused block", function()
                it("inside", pass)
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

    verdict = run({ spec("unmeasured", function()
        it("cannot see", function() TasteTest.cannotMeasure("no camera") end)
    end) })
    check("a test that could not measure is neither passed nor failed, and the run is not green",
        verdict.ok == false and verdict.notMeasured == 1 and verdict.passed == 0 and verdict.failed == 0, verdict)

    verdict = run({ spec("shared ID", function()
        it("one", pass, { id = "X" })
        it("two", pass, { id = "X" })
    end) })
    check("two tests with one ID fail the run",
        verdict.ok == false and verdict.passed == 2 and allKinds(verdict.failures, "duplicateId"), verdict)

    verdict = run({ spec("rows", function()
        it("kept", pass)
        it.skip("left out", pass)
    end) })
    check("every test has a row, and a skipped one says why",
        #verdict.tests == 2 and verdict.tests[1].outcome == "passed" and verdict.tests[2].reason == "skip", verdict)

    local eventTypes = {}
    verdict = run({ spec("events", function() it("passes", pass) end) }, {
        onEvent = function(event) table.insert(eventTypes, event.type) end,
    })
    check("a run reports its start, each test and its end",
        table.concat(eventTypes, " ") == "runStarted testStarted testEnded runEnded", verdict)

    if type(game) == "userdata" then
        local function crashes()
            task.spawn(function() error("background crash") end)
            pass()
        end
        verdict = run({ spec("background", function()
            it("starts a thread that crashes", crashes)
            it("comes next", pass)
        end) })
        check("a crash in a background thread fails the test that caused it",
            verdict.ok == false and verdict.failed == 1 and verdict.tests[1].outcome == "failed" and verdict.tests[2].outcome == "passed", verdict)
        check("the timeline shows the outcome the result has",
            string.find(TasteTest.timeline(verdict), "failed: " .. verdict.tests[1].path, 1, true) ~= nil, verdict)

        verdict = run({ spec("expected crash", function()
            it("expects it", crashes, { expectedErrors = { "background crash" } })
        end) })
        check("an expected crash keeps the test green", verdict.ok == true and verdict.passed == 1, verdict)

        local noisy = { spec("noisy", function()
            it("warns", function()
                warn("planted warning")
                pass()
            end)
        end) }
        verdict = run(noisy, { strictWarnings = true })
        check("a warning in the output fails a strict run",
            verdict.ok == false and verdict.passed == 1 and allKinds(verdict.failures, "warningGate"), verdict)
        verdict = run(noisy, { strictWarnings = true, expectedWarnings = { "planted warning" } })
        check("an expected warning is fine in a strict run", verdict.ok == true and #verdict.expectedWarnings == 1, verdict)
    end

    local function withFaults(startServer)
        return run({ spec("players", function()
            TasteTest.multiplayer("loses a message", { players = 1, faults = { { fault = "lose" } }, startServer = startServer }, pass)
        end) }, { realPlayers = { count = 1, isStale = function() return false end }, passWithNoTests = true })
    end
    verdict = withFaults(nil)
    check("message faults without a simulated server are refused",
        verdict.ok == false and allKinds(verdict.failures, "placeholder"), verdict)
    verdict = withFaults(function() end)
    check("a test with message faults does not run with real players",
        verdict.ok == true and verdict.tests[1].reason == "only simulated", verdict)

    if type(game) == "userdata" then
        local stations = Instance.new("Folder")
        for index, plot in ipairs({ 1, 5, 3 }) do
            local pad = Instance.new("Part")
            pad.Name = "Pad" .. index
            pad:SetAttribute("PlotIndex", plot)
            pad.Parent = stations
        end
        verdict = run({ spec("stations", function()
            it.each(TasteTest.find(stations, "Part"))("$name has its own plot number", function(row)
                expect("Pad" .. row.object:GetAttribute("PlotIndex")).toBe(row.object.Name)
            end)
        end) })
        stations:Destroy()
        check("a station with a wrong plot number fails by name",
            verdict.failed == 1 and verdict.passed == 2 and string.find(verdict.failures[1].path, "Pad2", 1, true) ~= nil, verdict)
    end

    local passing = { spec("passing", function() it("passes", pass) end) }
    local earlier = { "Shop:12: broke while starting" }
    verdict = run(passing, { earlierErrors = earlier })
    check("an error while the game starts fails the run although every test passes",
        verdict.ok == false and verdict.passed == 1 and #verdict.failures == 1 and verdict.failures[1].kind == "background", verdict)
    verdict = run(passing, { earlierErrors = earlier, expectedErrors = { "broke while starting" } })
    check("an expected error while the game starts is fine", verdict.ok == true, verdict)

    verdict = run(passing, { files = { "passing", "missing" }, passWithNoTests = true })
    check("a chosen file that doesn't exist fails the run",
        verdict.ok == false and verdict.passed == 1 and allKinds(verdict.failures, "unknownChoice"), verdict)
    verdict = run(passing, { files = { "passing" } })
    check("a chosen file that exists is fine", verdict.ok == true and verdict.passed == 1, verdict)

    local careless = { spec("careless", function() it.each({ { name = "a" } })("says $word", pass) end) }
    check("a mistake in a spec is only shown", run(careless, {}).ok == true, run(careless, {}))
    verdict = run(careless, { strictWarnings = true })
    check("a mistake in a spec fails a strict run",
        verdict.ok == false and verdict.passed == 1 and allKinds(verdict.failures, "specMistake"), verdict)
    verdict = run(careless, { strictWarnings = true, expectedWarnings = { "it.each: name template" } })
    check("an expected mistake in a spec is fine in a strict run", verdict.ok == true, verdict)

    local bag = { fits = function(count) return count < 10 end }
    local changes = {}
    for index, change in ipairs(WeakTests.changesOf("return { fits = function(count) return count < 10 end }")) do
        local isLimit = string.find(change.source, "count <= 10", 1, true) ~= nil
        changes[index] = {
            text = change.text,
            load = function()
                return { fits = function(count) return if isLimit then count <= 10 else count < 10 end }
            end,
        }
    end
    local function unnoticedWith(count, expected)
        local specs = { spec("bag", function()
            it("knows what fits", function() expect(bag.fits(count)).toBe(expected) end)
        end) }
        return #WeakTests.run({ name = "Bag", module = bag }, changes, specs, { wait = wait or nil, capturedWarnings = {} }).weakTests.unnoticed
    end
    check("a change that no test noticed is listed", unnoticedWith(5, true) == 1, verdict)
    check("a test at the limit notices the change", unnoticedWith(10, false) == 0, verdict)
    check("weakTests tries at most 50 changes", #WeakTests.changesOf(string.rep("x = a == b\n", 60)) == 50, verdict)

    verdict = run(passing, {
        onEvent = function(event)
            if event.type == "runEnded" then error("the listener broke") end
        end,
    })
    check("an error of onEvent on the last event fails the run",
        verdict.ok == false and verdict.passed == 1 and allKinds(verdict.failures, "listener"), verdict)

    local hookRuns, postponed = 0, {}
    verdict = run({ spec("postponed", function()
        describe("block", function()
            TasteTest.beforeAll(function() hookRuns += 1 end)
            TasteTest.multiplayer("waits for new windows", { players = 1 }, pass)
        end)
    end) }, {
        passWithNoTests = true,
        realPlayers = {
            count = 1,
            isStale = function() return true end,
            postpone = function(test) table.insert(postponed, test.id) end,
        },
    })
    check("a block whose tests all wait for new windows runs no hooks",
        verdict.ok == true and hookRuns == 0 and #postponed == 1 and verdict.tests[1].outcome == "skipped", verdict)

    if type(game) == "userdata" then
        local quietBag = { size = function() return 10 end }
        local tries = {
            {
                text = "warns", load = function()
                    return { size = function()
                        warn("planted warning")
                        return 10
                    end }
                end,
            },
            { text = "changes nothing", load = function() return { size = function() return 10 end } end },
        }
        local specs = { spec("quiet bag", function()
            it("has a size", function() expect(quietBag.size()).toBe(10) end)
        end) }
        verdict = WeakTests.run({ name = "Bag", module = quietBag }, tries, specs, { wait = wait or nil, capturedWarnings = {}, strictWarnings = true })
        check("a warning in one try of weakTests does not count for the next",
            #verdict.weakTests.unnoticed == 1 and string.find(verdict.weakTests.unnoticed[1], "changes nothing", 1, true) ~= nil, verdict)
    end

    local canWriteSource = type(game) == "userdata" and pcall(function() Instance.new("ModuleScript").Source = "" end)
    if canWriteSource then
        local folder = Instance.new("Folder")
        for _, name in ipairs({ "first", "second", "third" }) do Snapshots.save(folder, { new = { [name] = name }, changed = {} }) end
        local saved = require(folder:FindFirstChild(Snapshots.MODULE_NAME):Clone())
        check("saving snapshots again keeps the earlier ones",
            saved.first == "first" and saved.second == "second" and saved.third == "third", verdict)

        local network = settings().Network
        local before = network.InboundNetworkMinDelayMs
        local during = nil
        local worked = pcall(StudioSettings.with, { network = "3g" }, function()
            during = network.InboundNetworkMinDelayMs
            error("the setup broke")
        end)
        check("the network goes back when the setup of a run breaks",
            not worked and during ~= before and network.InboundNetworkMinDelayMs == before, verdict)

        local outboundBefore = network.OutboundNetworkMinDelayMs
        for _, direction in ipairs({ "inbound", "outbound" }) do
            local half = pcall(StudioSettings.with, { network = { [direction] = { 90, 0, 0 } } }, function() end)
            check("the network goes back when a network table has only " .. direction,
                not half and network.InboundNetworkMinDelayMs == before and network.OutboundNetworkMinDelayMs == outboundBefore, verdict)
            network.InboundNetworkMinDelayMs, network.OutboundNetworkMinDelayMs = before, outboundBefore
        end
    end

    verdict = run({
        { name = "stuck", load = function() coroutine.yield() end },
        spec("stuck in a block", function()
            it.only("a focus that never counts", pass)
            describe("never closed", function() coroutine.yield() end)
        end),
        spec("fine", function() it("passes", pass) end),
    }, { timeout = 0.2 })
    check("a spec that never finishes loading fails by name, and the next one still runs",
        verdict.failed == 2 and verdict.passed == 1 and verdict.focused == false
            and allKinds(verdict.failures, "placeholder") and string.find(verdict.failures[1].path, "stuck", 1, true) ~= nil, verdict)

    return failures
end
