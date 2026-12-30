local Format = require("../checks/format")
local RealTime = require("./realTime")

local Record = {}

local OUTCOMES = { "passed", "failed", "knownBug", "skipped", "notMeasured" }

function Record.new(onEvent)
    return {
        startedAt = RealTime.clock(),
        onEvent = onEvent,
        events = {},
        tests = {},
        ended = {},
        beforeAllErrors = {},
        afterAllErrors = {},
        problems = {},
    }
end

function Record.emit(record, eventType, fields)
    local event = table.clone(fields or {})
    event.type = eventType
    event.at = RealTime.clock() - record.startedAt
    table.insert(record.events, event)
    if record.onEvent then
        local ok, err = pcall(record.onEvent, event)
        if not ok then table.insert(record.problems, "opts.onEvent failed: " .. tostring(err)) end
    end
    return event
end

function Record.addTest(record, row)
    table.insert(record.tests, row)
    record.ended[row] = Record.emit(record, "testEnded", row)
end

function Record.failLater(record, row, text)
    row.error = if row.error then Format.joined({ row.error, text }) else text
    row.outcome = "failed"
    local event = record.ended[row]
    event.error, event.outcome = row.error, row.outcome
end

function Record.counts(record)
    local counts = { total = #record.tests }
    for _, outcome in ipairs(OUTCOMES) do counts[outcome] = 0 end
    for _, row in ipairs(record.tests) do counts[row.outcome] += 1 end
    return counts
end

return Record
