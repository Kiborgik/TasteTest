local Options = require("../running/options")
local RealTime = require("../running/realTime")
local Report = require("./report")

local Ctrf = {}

local SPEC_VERSION = "0.4.0"
local OPTIONS = { "projectRoot", "finishedAt" }
local STATUS_OF = {
    passed = "passed", failed = "failed", skipped = "skipped", knownBug = "other", notMeasured = "other",
}

local function testEntry(row, projectRoot)
    local seconds = (row.setupSec or 0) + (row.bodySec or 0) + (row.cleanupSec or 0)
    return {
        name = row.path,
        status = STATUS_OF[row.outcome],
        duration = math.floor(seconds * 1000 + 0.5),
        message = if row.error then Report.clean(Report.shortError(row.error), projectRoot) else row.reason,
        extra = { id = row.id, outcome = row.outcome, players = row.players },
    }
end

local function errorsOf(verdict, projectRoot)
    local errors = {}
    for _, entries in ipairs({ Report.failuresOfTheRun(verdict), verdict.beforeAllErrors or {}, verdict.afterAllErrors or {} }) do
        for _, entry in ipairs(entries) do
            table.insert(errors, { message = Report.clean(Report.problemLine(entry), projectRoot) })
        end
    end
    return if #errors > 0 then errors else nil
end

function Ctrf.fromVerdict(verdict, opts)
    local problem = Options.problem("ctrf", opts, OPTIONS)
    if problem then error(problem, 2) end
    opts = opts or {}
    local tests, counts = {}, { passed = 0, failed = 0, skipped = 0, other = 0 }
    for index, row in ipairs(verdict.tests) do
        tests[index] = testEntry(row, opts.projectRoot)
        counts[tests[index].status] += 1
    end
    local stop = (opts.finishedAt or RealTime.time()) * 1000
    return {
        reportFormat = "CTRF",
        specVersion = SPEC_VERSION,
        results = {
            tool = { name = "TasteTest" },
            summary = {
                tests = #tests,
                passed = counts.passed,
                failed = counts.failed,
                skipped = counts.skipped,
                pending = 0,
                other = counts.other,
                start = stop - math.floor((verdict.durationSec or 0) * 1000),
                stop = stop,
            },
            tests = tests,
            errors = errorsOf(verdict, opts.projectRoot),
        },
    }
end

return Ctrf
