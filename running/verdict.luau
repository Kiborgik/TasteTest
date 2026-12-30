local Capture = require("./capture")
local Format = require("../checks/format")
local Record = require("./record")

local Verdict = {}

local function listed(messages)
    if #messages == 0 then return nil end
    return table.concat(messages, "\n")
end

local function emptyRunMessage(totalTests)
    if totalTests == 0 then
        return "no tests were registered; pass opts.passWithNoTests to allow an empty run"
    end
    return ("no tests ran: all %d registered tests were skipped or filtered out; pass opts.passWithNoTests to allow it"):format(totalTests)
end

local RUN_CHECKS = {
    {
        kind = "noTests",
        path = "(no tests)",
        problem = function(state)
            local counts = state.counts
            if counts.total > counts.skipped or state.opts.passWithNoTests == true then return nil end
            return emptyRunMessage(counts.total)
        end,
    },
    {
        kind = "focus",
        path = "(focused run)",
        problem = function(state)
            if not (state.opts.forbidOnly == true and state.run.hasOnly) then return nil end
            return "a focused test (.only) ran while opts.forbidOnly is set"
        end,
    },
    {
        kind = "duplicateId",
        path = "(test IDs)",
        problem = function(state) return listed(state.marked.duplicates) end,
    },
    {
        kind = "unknownChoice",
        path = "(chosen tests)",
        problem = function(state) return listed(state.marked.unknown) end,
    },
    {
        kind = "specMistake",
        path = "(mistakes in specs)",
        problem = function(state)
            if not state.opts.strictWarnings then return nil end
            local _, unexpected = Capture.classify(state.run.warnings, state.opts.expectedWarnings or {})
            return listed(unexpected)
        end,
    },
    {
        kind = "background",
        path = "(outside any test)",
        problem = function(state) return listed(state.outsideErrors) end,
    },
    {
        kind = "listener",
        path = "(opts.onEvent)",
        problem = function(state) return listed(state.record.problems) end,
    },
    {
        kind = "warningGate",
        path = "(warning gate)",
        problem = function(state)
            if not state.opts.strictWarnings then return nil end
            if not state.log.complete then return "the output could not be read to its end, so warnings may be missing" end
            local unexpected = state.unexpectedWarnings
            if #unexpected == 0 then return nil end
            return "unexpected warnings:\n" .. table.concat(Format.distinct(unexpected), "\n")
        end,
    },
}

local function attachCauses(record, messages)
    for _, row in ipairs(record.tests) do
        if row.kind == "placeholder" and row.moduleName then
            local causes = Capture.causesFor(row.moduleName, messages)
            if #causes > 0 then Record.failLater(record, row, "caused by:\n" .. table.concat(causes, "\n")) end
        end
    end
end

local function explainsPlaceholder(record, message)
    for _, row in ipairs(record.tests) do
        if row.kind == "placeholder" and row.moduleName and #Capture.causesFor(row.moduleName, { message }) > 0 then
            return true
        end
    end
    return false
end

local function isExpected(message, patterns)
    return #Capture.classify({ message }, patterns or {}) > 0
end

local function chargeBackgroundErrors(state)
    local rowsByNumber = {}
    for _, row in ipairs(state.record.tests) do rowsByNumber[row.number] = row end
    local outside = {}
    for _, entry in ipairs(state.log.errors) do
        local row = entry.number and rowsByNumber[entry.number]
        local expected = isExpected(entry.message, state.opts.expectedErrors)
            or (row ~= nil and isExpected(entry.message, row.expectedErrors))
        if not expected and row then
            Record.failLater(state.record, row, "error in a background thread: " .. entry.message)
        elseif not expected and not explainsPlaceholder(state.record, entry.message) then
            table.insert(outside, entry.message)
        end
    end
    return outside
end

local function collectFailures(state)
    local failures = {}
    for _, row in ipairs(state.record.tests) do
        if row.outcome == "failed" then
            table.insert(failures, { kind = row.kind, id = row.id, path = row.path, file = row.file, error = row.error })
        end
    end
    for _, check in ipairs(RUN_CHECKS) do
        local problem = check.problem(state)
        if problem then table.insert(failures, { kind = check.kind, path = check.path, error = problem }) end
    end
    return failures
end

function Verdict.fail(verdict, failure)
    verdict.ok = false
    table.insert(verdict.failures, failure)
end

function Verdict.build(state)
    local record, log, opts = state.record, state.log, state.opts
    attachCauses(record, log.messages)
    state.outsideErrors = chargeBackgroundErrors(state)
    state.counts = Record.counts(record)
    local expectedWarnings, unexpectedWarnings = Capture.classify(log.warnings, opts.expectedWarnings or {})
    state.unexpectedWarnings = unexpectedWarnings
    local failures = collectFailures(state)
    local counts = state.counts
    return {
        ok = #failures == 0 and counts.notMeasured == 0
            and #record.beforeAllErrors == 0 and #record.afterAllErrors == 0,
        focused = state.run.hasOnly,
        passed = counts.passed,
        failed = counts.failed,
        knownBugs = counts.knownBug,
        notMeasured = counts.notMeasured,
        skipped = counts.skipped,
        totalTests = counts.total,
        durationSec = state.durationSec,
        failures = failures,
        beforeAllErrors = record.beforeAllErrors,
        afterAllErrors = record.afterAllErrors,
        warnings = state.run.warnings,
        capturedWarnings = log.warnings,
        expectedWarnings = expectedWarnings,
        unexpectedWarnings = unexpectedWarnings,
        warningsClean = #unexpectedWarnings == 0,
        tests = record.tests,
        events = record.events,
        snapshots = { new = state.snapshots.new, changed = state.snapshots.changed },
        gaps = state.gaps,
    }
end

return Verdict
