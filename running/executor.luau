local Context = require("./context")
local Format = require("../checks/format")
local RealTime = require("./realTime")
local Record = require("./record")
local Waits = require("./waits")

local Executor = {}

local function tracedError(e)
    return Format.withTrace(Format.error(e), debug.traceback("", 2))
end

function Executor.runFn(fn, timeoutSec, waitFn)
    local done = false
    local failErr = nil
    local co = coroutine.create(function()
        local ok, err = xpcall(fn, tracedError)
        if not ok then failErr = tostring(err) end
        done = true
    end)
    local ctx = Context.current()
    if ctx then Context.adopt(ctx, co) end

    local resumeOk, resumeErr = coroutine.resume(co)
    if not resumeOk then
        return false, tostring(resumeErr)
    end
    if done then
        return failErr == nil, failErr
    end
    if not waitFn then
        coroutine.close(co)
        return false, "test yielded but no scheduler is available; pass opts.wait to runAll or run inside Roblox"
    end
    local elapsed = 0
    while not done and elapsed < timeoutSec do
        local waitOk, waited = pcall(waitFn)
        if not waitOk then
            coroutine.close(co)
            return false, "scheduler failed: " .. tostring(waited)
        end
        elapsed += if type(waited) == "number" and waited > 0 then waited else Waits.FRAME_SECONDS
    end
    if not done then
        coroutine.close(co)
        return false, string.format("timed out after %.1fs", timeoutSec)
    end
    return failErr == nil, failErr
end

local function countProblem(ctx, test)
    if ctx.expected ~= nil then
        if ctx.assertions == ctx.expected then return nil end
        return string.format("expected %d assertions, got %d", ctx.expected, ctx.assertions)
    end
    if ctx.assertions > 0 or (test.checks == false and not ctx.requireAny) then return nil end
    return "expected at least one assertion, got 0; add a check, or pass { checks = false } if the test has none on purpose"
end

local function addCaughtChecks(problems, ctx, first, last)
    for index = first, last do
        local text = ctx.thrownChecks[index]
        local reported = false
        for _, problem in ipairs(problems) do reported = reported or string.find(problem, text, 1, true) ~= nil end
        if not reported then table.insert(problems, ("a pcall caught a failed check: %s; if it should fail, use expect(fn).toThrow()"):format(text)) end
    end
end

local function bodyProblems(ctx, test, ok, err, softCount, thrownCount)
    local problems = {}
    if not ok and not ctx.notMeasured then table.insert(problems, tostring(err)) end
    for index = 1, softCount do table.insert(problems, "soft assertion failed: " .. ctx.soft[index]) end
    addCaughtChecks(problems, ctx, 1, thrownCount)
    local countText = if ok and not ctx.notMeasured then countProblem(ctx, test) else nil
    if countText then table.insert(problems, countText) end
    return problems
end

local function knownBugProblem(ctx, test, reachedBody, ok, err, softCount, thrownCount)
    if not reachedBody then return "the setup failed first: " .. tostring(err) end
    local explained, known = ok, {}
    for _, failed in ipairs(ctx.failedChecks) do
        if failed.name ~= test.check then return "another check failed: " .. failed.text end
        explained = explained or string.find(err, failed.text, 1, true) ~= nil
        known[failed.text] = true
    end
    for _, noted in ipairs({ { texts = ctx.soft, count = softCount }, { texts = ctx.thrownChecks, count = thrownCount } }) do
        for index = 1, noted.count do
            if not known[noted.texts[index]] then return "something else broke too: " .. noted.texts[index] end
        end
    end
    if not explained then return "it failed for another reason: " .. tostring(err) end
    if #ctx.failedChecks == 0 then
        return "the check passed or never ran; if the bug is fixed, make this a normal test"
    end
    return nil
end

local function cleanUp(ctx, test, afterFns, timeoutSec, waitFn)
    local problems = {}
    local softCount, thrownCount = #ctx.soft, #ctx.thrownChecks
    local function run(fn, label)
        ctx.deadline = RealTime.clock() + timeoutSec
        local ok, err = Executor.runFn(fn, timeoutSec, waitFn)
        if not ok then table.insert(problems, label .. " failed: " .. tostring(err)) end
    end
    for _, fn in ipairs(afterFns) do run(fn, "afterEach") end
    while #ctx.finished > 0 do run(table.remove(ctx.finished), "onTestFinished") end
    for _, takeLeftover in ipairs(ctx.leftovers) do
        local left = takeLeftover()
        if left and not test.leftovers then table.insert(problems, "left behind: " .. left) end
    end
    for index = softCount + 1, #ctx.soft do
        table.insert(problems, "soft assertion failed in cleanup: " .. ctx.soft[index])
    end
    addCaughtChecks(problems, ctx, thrownCount + 1, #ctx.thrownChecks)
    return problems
end

function Executor.runTest(test, beforeFns, afterFns, settings)
    local ctx = Context.begin(test, settings.record)
    local timeoutSec = test.timeout or settings.timeout
    local startedAt = RealTime.clock()
    ctx.wait, ctx.deadline = settings.wait, startedAt + timeoutSec
    ctx.realPlayers, ctx.snapshots = settings.realPlayers, settings.snapshots
    local bodyStartedAt = nil
    local ok, err = Executor.runFn(function()
        for _, fn in ipairs(beforeFns) do fn() end
        bodyStartedAt = RealTime.clock()
        test.fn()
    end, timeoutSec, settings.wait)
    local bodyEndedAt = RealTime.clock()
    local softCount, thrownCount = #ctx.soft, #ctx.thrownChecks
    ctx.bodyFailed = not ok or softCount > 0 or thrownCount > 0
    local cleanupProblems = cleanUp(ctx, test, afterFns, timeoutSec, settings.wait)
    Context.finish(ctx)

    local outcome, problems
    if test.failing and not ctx.notMeasured then
        local problem = knownBugProblem(ctx, test, bodyStartedAt ~= nil, ok, err, softCount, thrownCount)
        outcome = "knownBug"
        problems = if problem then { ("known bug '%s': %s"):format(test.check, problem) } else {}
    else
        outcome = if ctx.notMeasured then "notMeasured" else "passed"
        problems = bodyProblems(ctx, test, ok, err, softCount, thrownCount)
    end
    table.move(cleanupProblems, 1, #cleanupProblems, #problems + 1, problems)

    return {
        outcome = if #problems > 0 then "failed" else outcome,
        error = if #problems > 0 then Format.joined(problems) else nil,
        reason = ctx.notMeasured,
        checks = ctx.assertions,
        values = ctx.values,
        lastStep = ctx.lastStep,
        players = ctx.players,
        saw = ctx.saw,
        setupSec = (bodyStartedAt or bodyEndedAt) - startedAt,
        bodySec = if bodyStartedAt then bodyEndedAt - bodyStartedAt else 0,
        cleanupSec = RealTime.clock() - bodyEndedAt,
    }
end

function Executor.onTestFinished(fn)
    local ctx = Context.running("onTestFinished")
    if type(fn) ~= "function" then error("onTestFinished requires a function, got " .. type(fn), 2) end
    table.insert(ctx.finished, fn)
end

local function countWork(node)
    local tests, runnable = 0, 0
    for _, item in ipairs(node.items) do
        if item.kind == "test" then
            tests += 1
            if item.skipReason == nil then runnable += 1 end
        else
            local childTests, childRunnable = countWork(item)
            tests += childTests
            runnable += childRunnable
        end
    end
    return tests, runnable
end

local function runHooks(hooks, node, sink, settings)
    local firstError = nil
    for _, fn in ipairs(hooks) do
        local ok, err = Executor.runFn(fn, settings.timeout, settings.wait)
        if not ok then
            table.insert(sink, { path = node.path or "", error = err })
            firstError = firstError or err
        end
    end
    return firstError
end

local function runItem(test, before, after, inheritedFailure, settings)
    local row
    if test.placeholderError ~= nil then
        row = { kind = "placeholder", outcome = "failed", error = test.placeholderError, moduleName = test.moduleName }
    elseif test.skipReason then
        row = { kind = "test", outcome = "skipped", reason = test.skipReason }
    elseif settings.realPlayers and settings.realPlayers.isStale() then
        settings.realPlayers.postpone(test)
        row = { kind = "test", outcome = "skipped", reason = "needs a fresh session" }
    elseif inheritedFailure then
        row = { kind = "beforeAll", outcome = "failed", error = "beforeAll failed: " .. inheritedFailure }
    else
        settings.mark(test.number)
        Record.emit(settings.record, "testStarted", { id = test.id, path = test.path, file = test.file })
        row = Executor.runTest(test, before, after, settings)
        row.kind = "test"
        settings.mark(nil)
    end
    row.number, row.id, row.path, row.file = test.number, test.id, test.path, test.file
    row.expectedErrors = test.expectedErrors
    Record.addTest(settings.record, row)
end

local function visitNode(node, parentBefore, parentAfter, inheritedFailure, settings)
    local before = table.clone(parentBefore)
    for _, fn in ipairs(node.beforeEach) do table.insert(before, fn) end
    local after = table.clone(node.afterEach)
    for _, fn in ipairs(parentAfter) do table.insert(after, fn) end

    local tests, runnable = countWork(node)
    local waitsForWindows = settings.realPlayers ~= nil and settings.realPlayers.isStale()
    local hooksRun = not node.skip and not waitsForWindows and (tests == 0 or runnable > 0)
    local failure = inheritedFailure
    if hooksRun then
        local beforeAllError = runHooks(node.beforeAll, node, settings.record.beforeAllErrors, settings)
        failure = failure or beforeAllError
    end

    for _, item in ipairs(node.items) do
        if item.kind == "describe" then
            visitNode(item, before, after, failure, settings)
        else
            runItem(item, before, after, failure, settings)
        end
    end

    if hooksRun then
        runHooks(node.afterAll, node, settings.record.afterAllErrors, settings)
    end
end

function Executor.visit(root, settings)
    visitNode(root, {}, {}, nil, settings)
end

return Executor
