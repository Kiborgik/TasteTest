local Format = require("../checks/format")
local Options = require("../running/options")

local Report = {}

local OPTIONS = { "projectRoot", "rerun" }

local MAX_LISTED = 10
local MAX_VALUE_LENGTH = 200
local MAX_ERROR_LENGTH = 2000
local OUTSIDE = "(outside the project)"

local PRIVATE = {
    { pattern = "%a:[\\/]Users[\\/][^%s:]*", instead = OUTSIDE },
    { pattern = "/Users/[^%s:]*", instead = OUTSIDE },
    { pattern = "/home/[^%s:]*", instead = OUTSIDE },
    { pattern = "Players%.[%w_]+%.Player(%a+)", instead = "Players.(player).Player%1" },
}

local COUNTS = {
    { field = "failed", word = "failed" },
    { field = "notMeasured", word = "couldn't measure" },
    { field = "knownBugs", word = "known bugs" },
    { field = "skipped", word = "skipped" },
    { field = "passed", word = "passed" },
}

local OUTCOME_LISTS = {
    { outcome = "notMeasured", title = "COULDN'T MEASURE" },
    { outcome = "knownBug", title = "KNOWN BUGS" },
}

local HOOK_LISTS = {
    { field = "beforeAllErrors", title = "BEFOREALL FAILED" },
    { field = "afterAllErrors", title = "AFTERALL FAILED" },
}

local SNAPSHOT_LISTS = {
    { title = "SNAPSHOTS CHANGED", names = function(verdict) return Format.sortedKeys(verdict.snapshots and verdict.snapshots.changed or {}) end },
    { title = "NEW SNAPSHOTS", names = function(verdict) return Format.sortedKeys(verdict.snapshots and verdict.snapshots.new or {}) end },
}

local MORE_LISTS = {
    { title = "MISTAKES IN SPECS", names = function(verdict) return verdict.warnings or {} end },
    { title = "UNEXPECTED WARNINGS", names = function(verdict) return Format.distinct(verdict.unexpectedWarnings or {}) end },
    {
        title = "MODULES WITHOUT A SPEC, MOST USED FIRST",
        names = function(verdict)
            local names = {}
            for index, module in ipairs(verdict.gaps and verdict.gaps.withoutSpec or {}) do
                names[index] = ("%s (%s calls)"):format(module.name, tostring(module.calls or "unknown"))
            end
            return names
        end,
    },
    { title = "MODULES WHOSE CALLS CANNOT BE COUNTED", names = function(verdict) return verdict.gaps and verdict.gaps.notWatched or {} end },
    { title = "FUNCTIONS NO TEST CALLED", names = function(verdict) return verdict.gaps and verdict.gaps.neverCalled or {} end },
    { title = "CHANGES NO TEST NOTICED", names = function(verdict) return verdict.weakTests and verdict.weakTests.unnoticed or {} end },
}

local function escaped(text) return (text:gsub("%p", "%%%0")) end

function Report.clean(text, projectRoot)
    if projectRoot and projectRoot ~= "" then text = text:gsub(escaped((projectRoot:gsub("[/\\]+$", ""))), ".") end
    for _, row in ipairs(PRIVATE) do text = text:gsub(row.pattern, row.instead) end
    return text
end

function Report.shortError(text) return (Format.splitTrace(text)) end

local function shortened(text, limit)
    if #text <= limit then return text end
    while limit > 0 and string.byte(text, limit + 1) >= 0x80 and string.byte(text, limit + 1) < 0xC0 do limit -= 1 end
    return string.sub(text, 1, limit) .. "..."
end

local function indented(text) return "  " .. text:gsub("\n", "\n  ") end

local function listed(rows, lineOf)
    local lines = {}
    for index, row in ipairs(rows) do
        if index > MAX_LISTED then
            table.insert(lines, ("  and %d more"):format(#rows - MAX_LISTED))
            break
        end
        table.insert(lines, "  " .. lineOf(row))
    end
    return table.concat(lines, "\n")
end

local function summaryLine(verdict)
    local parts = {}
    for _, count in ipairs(COUNTS) do
        local value = verdict[count.field] or 0
        if value > 0 then table.insert(parts, ("%d %s"):format(value, count.word)) end
    end
    local head = if verdict.ok then "GREEN" else "NOT GREEN"
    local detail = if #parts > 0 then table.concat(parts, ", ") else "nothing ran"
    return ("%s: %s (%.2fs)"):format(head, detail, verdict.durationSec or 0)
end

local function withOutcome(tests, outcome)
    local rows = {}
    for _, row in ipairs(tests) do
        if row.outcome == outcome then table.insert(rows, row) end
    end
    return rows
end

local function grouped(rows, keyOf)
    local groups, byKey = {}, {}
    for _, row in ipairs(rows) do
        local key = keyOf(row)
        if key ~= nil and not byKey[key] then
            byKey[key] = { key = key, rows = {} }
            table.insert(groups, byKey[key])
        end
        if key ~= nil then table.insert(byKey[key].rows, row) end
    end
    return groups
end

local function defaultRerun(ids) return "runAll(root, { ids = " .. Format.literal(ids) .. " })" end

local DETAILS = {
    function(row) return row.lastStep and "last step: " .. row.lastStep end,
    function(row)
        if not row.values or #row.values == 0 then return nil end
        local parts = {}
        for index, entry in ipairs(row.values) do parts[index] = entry.name .. " = " .. shortened(entry.value, MAX_VALUE_LENGTH) end
        return "values: " .. table.concat(parts, ", ")
    end,
    function(row)
        if not row.bodySec then return nil end
        return ("time: setup %.2fs, test %.2fs, cleanup %.2fs"):format(row.setupSec, row.bodySec, row.cleanupSec)
    end,
    function(row) return row.players and "players: " .. row.players end,
    function(row) return row.saw and "what each player saw:\n" .. indented(row.saw) end,
}

local function pathOf(row) return row.path end

local function failureText(group, rerun)
    local ids = {}
    for index, row in ipairs(group.rows) do ids[index] = row.id end
    local lines = {}
    if #group.rows == 1 then
        table.insert(lines, "FAILED: " .. group.rows[1].path)
        table.insert(lines, indented(shortened(group.key, MAX_ERROR_LENGTH)))
        for _, detail in ipairs(DETAILS) do
            local text = detail(group.rows[1])
            if text then table.insert(lines, indented(text)) end
        end
    else
        table.insert(lines, ("FAILED: %d tests with the same error"):format(#group.rows))
        table.insert(lines, indented(shortened(group.key, MAX_ERROR_LENGTH)))
        table.insert(lines, listed(group.rows, pathOf))
    end
    table.insert(lines, "  run again: " .. rerun(ids))
    return table.concat(lines, "\n")
end

local ALWAYS_NAMED = { skip = true, only = true }

local function leftOutText(tests)
    local parts = {}
    for _, group in ipairs(grouped(withOutcome(tests, "skipped"), function(row) return row.reason end)) do
        local title = ("NOT RUN (%s)"):format(group.key)
        local named = ALWAYS_NAMED[group.key] or #group.rows <= MAX_LISTED
        table.insert(parts, if named then title .. "\n" .. listed(group.rows, pathOf) else ("%s: %d tests"):format(title, #group.rows))
    end
    return if #parts > 0 then table.concat(parts, "\n") else nil
end

local function playersText(tests)
    local parts = {}
    for _, group in ipairs(grouped(tests, function(row) return row.players end)) do
        table.insert(parts, ("%d with %s players"):format(#group.rows, group.key))
    end
    return if #parts > 0 then "PLAYERS: " .. table.concat(parts, ", ") else nil
end

local function weakTestsText(weakTests)
    if not weakTests then return nil end
    return ("WEAK TESTS: %d changes tried, %d not noticed"):format(weakTests.tried, #weakTests.unnoticed)
end

function Report.problemLine(entry) return entry.path .. ": " .. Report.shortError(entry.error) end

function Report.failuresOfTheRun(verdict)
    local failures = {}
    for _, failure in ipairs(verdict.failures or {}) do
        if failure.id == nil then table.insert(failures, failure) end
    end
    return failures
end

local function addLists(parts, lists, rowsOf, lineOf)
    for _, list in ipairs(lists) do
        local rows = rowsOf(list)
        if #rows > 0 then table.insert(parts, list.title .. "\n" .. listed(rows, lineOf)) end
    end
end

local function rowLine(row)
    return if row.reason then ("%s: %s"):format(row.path, row.reason) else row.path
end

function Report.text(verdict, opts)
    local problem = Options.problem("report", opts, OPTIONS)
    if problem then error(problem, 2) end
    opts = opts or {}
    local tests = verdict.tests or {}
    local function namesOf(list) return list.names(verdict) end
    local parts = { summaryLine(verdict) }
    addLists(parts, SNAPSHOT_LISTS, namesOf, tostring)
    table.insert(parts, leftOutText(tests))
    table.insert(parts, playersText(tests))
    table.insert(parts, weakTestsText(verdict.weakTests))
    addLists(parts, OUTCOME_LISTS, function(list) return withOutcome(tests, list.outcome) end, rowLine)
    addLists(parts, MORE_LISTS, namesOf, tostring)
    addLists(parts, HOOK_LISTS, function(list) return verdict[list.field] or {} end, Report.problemLine)
    for _, failure in ipairs(Report.failuresOfTheRun(verdict)) do
        table.insert(parts, ("FAILED: %s\n%s"):format(failure.path, indented(failure.error)))
    end
    for _, group in ipairs(grouped(withOutcome(tests, "failed"), function(row) return Report.shortError(row.error) end)) do
        table.insert(parts, failureText(group, opts.rerun or defaultRerun))
    end
    return Report.clean(table.concat(parts, "\n\n"), opts.projectRoot)
end

return Report
