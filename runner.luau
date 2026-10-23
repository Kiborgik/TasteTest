local Registry = require("./registry")
local Executor = require("./executor")
local Capture = require("./capture")

local Runner = {}

Runner.describe = Registry.describe
Runner.it = Registry.it
Runner.beforeAll = Registry.beforeAll
Runner.afterAll = Registry.afterAll
Runner.beforeEach = Registry.beforeEach
Runner.afterEach = Registry.afterEach
Runner.onTestFinished = Executor.onTestFinished

local running = false

local DEFAULT_TIMEOUT_SEC = 5

local function schedulerWait(opts)
    if opts.wait then return opts.wait end
    if type(task) == "table" and type(task.wait) == "function" then return task.wait end
    return nil
end

local function runFailure(kind, path, err)
    return { kind = kind, path = path, file = nil, error = err }
end

local function attachCauses(failures, errors)
    for _, entry in ipairs(failures) do
        if entry.kind == "placeholder" and entry.moduleName then
            local causes = Capture.causesFor(entry.moduleName, errors)
            if #causes > 0 then
                entry.error = entry.error .. "\ncaused by:\n" .. table.concat(causes, "\n")
            end
        end
        entry.moduleName = nil
    end
end

local function emptyRunMessage(totalTests)
    if totalTests == 0 then
        return "no tests were registered; pass opts.passWithNoTests to allow an empty run"
    end
    return ("no tests ran: all %d registered tests were skipped or filtered out; pass opts.passWithNoTests to allow it"):format(totalTests)
end

function Runner.runAll(specRoot, opts)
    assert(not running, "Runner.runAll is not reentrant — a suite is already running")

    opts = opts or {}
    local settings = {
        wait = schedulerWait(opts),
        timeout = opts.timeout or DEFAULT_TIMEOUT_SEC,
        filter = opts.filter,
        hasOnly = false,
    }
    local capturedWarnings = opts.capturedWarnings or {}
    local capturedErrors = {}
    local uninstallCapture = Capture.install(capturedWarnings, capturedErrors, settings.wait)
    running = true

    local ok, result = pcall(function()
        local run = Registry.collect(specRoot)
        settings.hasOnly = run.hasOnly
        local startTime = os.clock()
        local counters = Executor.visit(run.root, settings)
        local executed = counters.passed + counters.failed
        local emptyAllowed = opts.passWithNoTests == true
        if executed == 0 and not emptyAllowed then
            table.insert(counters.failures, runFailure("noTests", "(no tests)", emptyRunMessage(counters.totalTests)))
        end
        local focusForbidden = opts.forbidOnly == true and run.hasOnly
        if focusForbidden then
            table.insert(counters.failures, runFailure("focus", "(focused run)", "a focused test (.only) ran while opts.forbidOnly is set"))
        end
        return {
            ok = counters.failed == 0
                and #counters.beforeAllErrors == 0
                and #counters.afterAllErrors == 0
                and (executed > 0 or emptyAllowed)
                and not focusForbidden,
            focused = run.hasOnly,
            passed = counters.passed,
            failed = counters.failed,
            skipped = counters.skipped,
            totalTests = counters.totalTests,
            durationSec = os.clock() - startTime,
            failures = counters.failures,
            beforeAllErrors = counters.beforeAllErrors,
            afterAllErrors = counters.afterAllErrors,
            warnings = run.warnings,
        }
    end)

    local uninstallOk, uninstallErr = pcall(uninstallCapture)
    running = false
    if not ok then error(result, 0) end
    if not uninstallOk then error(uninstallErr, 0) end

    attachCauses(result.failures, capturedErrors)
    local expectedList, unexpectedList = Capture.classify(capturedWarnings, opts.expectedWarnings or {})
    result.capturedWarnings = capturedWarnings
    result.expectedWarnings = expectedList
    result.unexpectedWarnings = unexpectedList
    result.warningsClean = #unexpectedList == 0
    if opts.strictWarnings and not result.warningsClean then
        result.ok = false
        table.insert(result.failures, runFailure("warningGate", "(warning gate)", string.format(
            "%d unexpected warning(s):\n%s", #unexpectedList, table.concat(unexpectedList, "\n"))))
    end
    return result
end

return Runner
