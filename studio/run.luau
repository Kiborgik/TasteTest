local Format = require("../checks/format")
local Helpers = require("./helpers")
local Options = require("../running/options")
local Passes = require("./passes")
local RealServer = require("../players/realServer")
local Report = require("../reports/report")
local Saved = require("./saved")
local Sessions = require("./sessions")
local Settings = require("./settings")
local Snapshots = require("../checks/snapshots")

local Run = {}

local RERUN_OPTIONS = { "players", "account", "network", "device", "devices" }
local OPTIONS = Options.joined({ "failed", "folder" }, RERUN_OPTIONS, Passes.OPTIONS)

local function folderFor(opts) return opts.folder or Run.folder or script.Parent.Parent end

local PROBLEMS = {
    function(opts) return Options.problem("studio.start", opts, OPTIONS) end,
    Sessions.accountProblem,
    function(opts)
        if opts.weakTests and Sessions.playersFor(opts) then return "weakTests tries many changes, so it works without players only" end
        return nil
    end,
    function(opts)
        if folderFor(opts):IsDescendantOf(game) then return nil end
        return "this TasteTest is a copy outside the place; start the run from the folder in the place"
    end,
}

function Run.run(specRoot, opts)
    opts = opts or {}
    for _, problemOf in ipairs(PROBLEMS) do
        local problem = problemOf(opts)
        if problem then return { ok = false, problem = problem } end
    end
    Settings.repairNetwork()
    local ok, result = pcall(Settings.with, opts, function()
        Helpers.add(folderFor(opts), opts.weakTests)
        local runPasses = if opts.devices then Passes.runDevices else Passes.run
        return runPasses(Sessions.run, specRoot, opts)
    end)
    Helpers.remove()
    if not ok then return { ok = false, problem = tostring(result) } end
    return { ok = result.ok, verdict = result, options = Options.pick(opts, RERUN_OPTIONS) }
end

function Run.again(opts, last)
    if not last or not last.verdict then error("there is no complete run to take failed tests from; run everything", 0) end
    local ids = {}
    for _, row in ipairs(last.verdict.tests) do
        if row.outcome == "failed" or row.outcome == "notMeasured" then table.insert(ids, row.id) end
    end
    if #ids == 0 then error("nothing failed in the last run", 0) end
    if last.options.account == "mine" and opts.account == nil then
        error("the last run used your own account and its save; add account = \"mine\" to use them again", 0)
    end
    local again = table.clone(last.options)
    for name, value in pairs(opts) do again[name] = value end
    again.ids, again.failed = ids, nil
    return again
end

function Run.start(specRoot, opts)
    if opts and opts.failed then opts = Run.again(opts, Run.result()) end
    local last = Saved.numbered()
    if last and Saved.isRunning(last) then error("a run is already going; use studio.check() to see it", 2) end
    local holder = Saved.new()
    task.spawn(function()
        local ok, result = pcall(Run.run, specRoot, opts)
        Saved.write(holder, if ok then result else { ok = false, problem = tostring(result) })
    end)
    return "started"
end

local function rerunWith(options)
    return function(ids)
        local again = table.clone(options)
        again.ids = ids
        return "TasteTest.studio.start(root, " .. Format.literal(again) .. ")"
    end
end

function Run.check(number)
    local progress = game:GetService("ReplicatedStorage"):FindFirstChild(RealServer.PROGRESS_NAME)
    if progress then
        local state = progress:GetAttributes()
        return ("RUNNING: %d of %d done, %d s, test: %s, last step: %s"):format(
            state.finished or 0, state.total or 0, os.time() - state.startedAt, state.test or "none yet", state.step or "none")
    end
    local holder = Saved.numbered(number)
    if not holder then return "NOTHING RAN" end
    if Saved.isRunning(holder) then return ("RUNNING: %d s"):format(os.time() - holder:GetAttribute("startedAt")) end
    local result = Saved.read(holder)
    local text = if result.problem then Saved.INCOMPLETE .. ": " .. result.problem
        else Report.text(result.verdict, { rerun = rerunWith(result.options) })
    return text .. Saved.earlierText(holder)
end

function Run.result(number)
    local holder = Saved.numbered(number)
    return if holder and not Saved.isRunning(holder) then Saved.read(holder) else nil
end

function Run.saveSnapshots(specRoot)
    local result = Run.result()
    if not result or not result.verdict then error("there is no finished run to save snapshots from", 2) end
    Snapshots.save(specRoot, result.verdict.snapshots)
end

function Run.stop()
    game:GetService("StudioTestService"):EndTest(game:GetService("HttpService"):JSONEncode({ problem = "stopped by hand" }))
end

return Run
