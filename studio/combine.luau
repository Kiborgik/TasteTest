local Record = require("../running/record")

local Combine = {}

local LISTS = { "events", "capturedWarnings", "expectedWarnings", "unexpectedWarnings" }
local ERROR_LISTS = { "failures", "beforeAllErrors", "afterAllErrors" }
local TIMES = { "setupSec", "bodySec", "cleanupSec" }

local function addNew(errors, others)
    local known = {}
    for _, entry in ipairs(errors) do known[entry.path .. entry.error] = true end
    for _, entry in ipairs(others) do
        if not known[entry.path .. entry.error] then table.insert(errors, entry) end
    end
end

local function append(verdict, other)
    for _, name in ipairs(ERROR_LISTS) do addNew(verdict[name], other[name]) end
    for _, name in ipairs(LISTS) do table.move(other[name], 1, #other[name], #verdict[name] + 1, verdict[name]) end
    for name, entries in pairs(other.snapshots) do
        for key, text in pairs(entries) do verdict.snapshots[name][key] = text end
    end
    local counts = Record.counts(verdict)
    verdict.passed, verdict.failed, verdict.skipped = counts.passed, counts.failed, counts.skipped
    verdict.knownBugs, verdict.notMeasured, verdict.totalTests = counts.knownBug, counts.notMeasured, counts.total
    verdict.ok = verdict.ok and other.ok
    verdict.warningsClean = verdict.warningsClean and other.warningsClean
    verdict.durationSec += other.durationSec
end

local function continued(earlier, row)
    if not (earlier.values and row.values) then return row end
    row.values = table.move(row.values, 1, #row.values, #earlier.values + 1, earlier.values)
    row.checks += earlier.checks
    for _, name in ipairs(TIMES) do row[name] += earlier[name] end
    return row
end

function Combine.pass(verdict, other)
    if not verdict then return other end
    local places = {}
    for index, row in ipairs(verdict.tests) do places[row.id] = index end
    for _, row in ipairs(other.tests) do
        local place = places[row.id]
        if row.outcome ~= "skipped" then verdict.tests[place] = continued(verdict.tests[place], row) end
    end
    append(verdict, other)
    return verdict
end

function Combine.device(verdict, other, device)
    for _, rows in ipairs({ other.tests, other.failures, other.beforeAllErrors, other.afterAllErrors }) do
        for _, row in ipairs(rows) do row.path = device .. ": " .. row.path end
    end
    if not verdict then return other end
    table.move(other.tests, 1, #other.tests, #verdict.tests + 1, verdict.tests)
    append(verdict, other)
    return verdict
end

return Combine
