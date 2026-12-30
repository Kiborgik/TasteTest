local Registry = require("./registry")
local Executor = require("./executor")
local Capture = require("./capture")
local Gaps = require("../reports/gaps")
local Options = require("./options")
local RealTime = require("./realTime")
local Record = require("./record")
local Select = require("./select")
local Snapshots = require("../checks/snapshots")
local Verdict = require("./verdict")

local Runner = {
    SHARED_OPTIONS = {
        "ids", "files", "shard", "timeout", "strictWarnings", "expectedWarnings", "expectedErrors", "forbidOnly", "passWithNoTests",
        "ci", "snapshots", "updateSnapshots", "gapsIn",
    },
}

Runner.describe = Registry.describe
Runner.it = Registry.it
Runner.beforeAll = Registry.beforeAll
Runner.afterAll = Registry.afterAll
Runner.beforeEach = Registry.beforeEach
Runner.afterEach = Registry.afterEach
Runner.onTestFinished = Executor.onTestFinished

local running = false

local DEFAULT_TIMEOUT_SEC = 5
local OPTIONS = Options.joined(Runner.SHARED_OPTIONS, { "filter", "onEvent", "wait", "capturedWarnings", "earlierErrors", "realPlayers" })

local function schedulerWait(opts)
    if opts.wait then return opts.wait end
    if type(task) == "table" and type(task.wait) == "function" then return task.wait end
    return nil
end

function Runner.runAll(specRoot, opts)
    local problem = Options.problem("runAll", opts, OPTIONS)
    if problem then error(problem, 3) end
    assert(not running, "Runner.runAll is not reentrant: a suite is already running")

    opts = opts or {}
    local wait, timeout = schedulerWait(opts), opts.timeout or DEFAULT_TIMEOUT_SEC
    local record = Record.new(opts.onEvent)
    local snapshots = Snapshots.new(opts.snapshots or Snapshots.load(specRoot), opts)
    local log, mark, finishCapture = Capture.install(opts.capturedWarnings or {})
    for _, message in ipairs(opts.earlierErrors or {}) do table.insert(log.errors, { message = message }) end
    local tracked = nil
    running = true

    local ok, result = pcall(function()
        if opts.gapsIn then tracked = Gaps.track(opts.gapsIn) end
        local run = Registry.collect(specRoot, { wait = wait, limitSec = timeout })
        local marked = Select.mark(run, opts)
        Record.emit(record, "runStarted", { totalTests = marked.count })
        local startedAt = RealTime.clock()
        Executor.visit(run.root, {
            wait = wait,
            timeout = timeout,
            record = record,
            mark = mark,
            realPlayers = opts.realPlayers,
            snapshots = snapshots,
        })
        return { run = run, marked = marked, durationSec = RealTime.clock() - startedAt }
    end)

    local gaps = if tracked then Gaps.finish(tracked) else nil
    finishCapture()
    running = false
    if not ok then error(result, 0) end

    result.record, result.log, result.opts = record, log, opts
    result.snapshots, result.gaps = snapshots, gaps
    local verdict = Verdict.build(result)
    local heard = #record.problems
    Record.emit(record, "runEnded", { ok = verdict.ok, passed = verdict.passed, failed = verdict.failed })
    if #record.problems > heard then
        Verdict.fail(verdict, { kind = "listener", path = "(opts.onEvent)", error = record.problems[#record.problems] })
    end
    return verdict
end

return Runner
