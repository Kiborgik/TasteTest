local Context = require("./context")
local Format = require("./format")

local Executor = {}

local FRAME_SECONDS = 1 / 60

local function tracedError(e)
    return Format.error(e) .. "\n--TRACE--\n" .. debug.traceback("", 2)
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
        elapsed += if type(waited) == "number" and waited > 0 then waited else FRAME_SECONDS
    end
    if not done then
        coroutine.close(co)
        return false, string.format("timed out after %.1fs", timeoutSec)
    end
    return failErr == nil, failErr
end

function Executor.runTest(beforeFns, testFn, afterFns, timeoutSec, waitFn, failing)
    local ctx = Context.begin()
    local ok, err = Executor.runFn(function()
        for _, fn in ipairs(beforeFns) do fn() end
        testFn()
    end, timeoutSec, waitFn)
    local bodySoft = #ctx.soft

    local cleanupErrors = {}
    for _, fn in ipairs(afterFns) do
        local afterOk, afterErr = Executor.runFn(fn, timeoutSec, waitFn)
        if not afterOk then table.insert(cleanupErrors, "afterEach failed: " .. tostring(afterErr)) end
    end
    while #ctx.finished > 0 do
        local finishedOk, finishedErr = Executor.runFn(table.remove(ctx.finished), timeoutSec, waitFn)
        if not finishedOk then table.insert(cleanupErrors, "onTestFinished failed: " .. tostring(finishedErr)) end
    end
    Context.finish(ctx)
    for index = bodySoft + 1, #ctx.soft do
        table.insert(cleanupErrors, "soft assertion failed in cleanup: " .. ctx.soft[index])
    end

    local errors = {}
    if not ok then table.insert(errors, tostring(err)) end
    for index = 1, bodySoft do table.insert(errors, "soft assertion failed: " .. ctx.soft[index]) end
    if ok and ctx.expected ~= nil and ctx.assertions ~= ctx.expected then
        table.insert(errors, string.format("expected %d assertions, got %d", ctx.expected, ctx.assertions))
    elseif ok and ctx.requireAny and ctx.assertions == 0 then
        table.insert(errors, "expected at least one assertion, got 0")
    end
    if failing then
        errors = if #errors > 0 then {} else { "it.failing: expected the test to fail, but it passed" }
    end
    for _, message in ipairs(cleanupErrors) do table.insert(errors, message) end
    if #errors == 0 then return true end
    return false, table.concat(errors, "\n")
end

function Executor.onTestFinished(fn)
    local ctx = Context.current()
    if not ctx then error("onTestFinished can only be called inside a test", 2) end
    if type(fn) ~= "function" then error("onTestFinished requires a function, got " .. type(fn), 2) end
    table.insert(ctx.finished, fn)
end

local function joinPath(segments, name)
    if #segments == 0 then return name end
    return table.concat(segments, " > ") .. " > " .. name
end

local function childScope(scope, node)
    local segments = table.clone(scope.segments)
    if node.name then table.insert(segments, node.name) end
    return { skip = scope.skip or node.skip, only = scope.only or node.only, segments = segments }
end

local function shouldRun(test, scope, settings)
    if scope.skip or test.skip then return false end
    if settings.hasOnly and not (scope.only or test.only) then return false end
    if settings.filter and not settings.filter(joinPath(scope.segments, test.name)) then return false end
    return true
end

local function countWork(node, scope, settings)
    local tests, runnable = 0, 0
    for _, item in ipairs(node.items) do
        if item.kind == "test" then
            tests += 1
            if item.placeholderError ~= nil or shouldRun(item, scope, settings) then runnable += 1 end
        else
            local childTests, childRunnable = countWork(item, childScope(scope, item), settings)
            tests += childTests
            runnable += childRunnable
        end
    end
    return tests, runnable
end

local function runHooks(hooks, scope, sink, settings)
    local firstError = nil
    for _, fn in ipairs(hooks) do
        local ok, err = Executor.runFn(fn, settings.timeout, settings.wait)
        if not ok then
            table.insert(sink, { path = table.concat(scope.segments, " > "), error = err })
            firstError = firstError or err
        end
    end
    return firstError
end

local function runItem(test, scope, before, after, inheritedFailure, counters, settings)
    local path = joinPath(scope.segments, test.name)
    counters.totalTests += 1
    local function fail(kind, err)
        counters.failed += 1
        table.insert(counters.failures, { kind = kind, path = path, file = test.file, error = err, moduleName = test.moduleName })
    end
    if test.placeholderError ~= nil then
        fail("placeholder", test.placeholderError)
    elseif not shouldRun(test, scope, settings) then
        counters.skipped += 1
    elseif inheritedFailure then
        fail("beforeAll", "beforeAll failed: " .. inheritedFailure)
    else
        local ok, err = Executor.runTest(before, test.fn, after, test.timeout or settings.timeout, settings.wait, test.failing)
        if ok then
            counters.passed += 1
        else
            fail("test", tostring(err))
        end
    end
end

local function visitNode(node, scope, parentBefore, parentAfter, inheritedFailure, counters, settings)
    local before = table.clone(parentBefore)
    for _, fn in ipairs(node.beforeEach) do table.insert(before, fn) end
    local after = table.clone(node.afterEach)
    for _, fn in ipairs(parentAfter) do table.insert(after, fn) end

    local tests, runnable = countWork(node, scope, settings)
    local hooksRun = not scope.skip and (tests == 0 or runnable > 0)
    local failure = inheritedFailure
    if hooksRun then
        local beforeAllError = runHooks(node.beforeAll, scope, counters.beforeAllErrors, settings)
        failure = failure or beforeAllError
    end

    for _, item in ipairs(node.items) do
        if item.kind == "describe" then
            visitNode(item, childScope(scope, item), before, after, failure, counters, settings)
        else
            runItem(item, scope, before, after, failure, counters, settings)
        end
    end

    if hooksRun then
        runHooks(node.afterAll, scope, counters.afterAllErrors, settings)
    end
end

function Executor.visit(root, settings)
    local counters = {
        passed = 0, failed = 0, skipped = 0, totalTests = 0,
        failures = {},
        beforeAllErrors = {},
        afterAllErrors = {},
    }
    visitNode(root, { skip = false, only = false, segments = {} }, {}, {}, nil, counters, settings)
    return counters
end

return Executor
