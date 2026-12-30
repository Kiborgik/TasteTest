local Format = require("../checks/format")
local Options = require("../running/options")

local Faults = {}

local function unusedFaults(ctx)
    local unused = {}
    for _, entry in ipairs(ctx.faults) do
        if not entry.happened then table.insert(unused, Format.literal(entry.row)) end
    end
    if ctx.bodyFailed or #unused == 0 then return nil end
    return "a fault that never happened: " .. table.concat(unused, "; ")
end

local function entryFor(ctx, row)
    if not ctx.faults then
        ctx.faults = {}
        table.insert(ctx.leftovers, function() return unusedFaults(ctx) end)
    end
    for _, entry in ipairs(ctx.faults) do
        if entry.row == row then return entry end
    end
    local entry = { row = row, happened = false }
    table.insert(ctx.faults, entry)
    return entry
end

function Faults.new(ctx, rows, known, options)
    local faults = {}
    for index, row in ipairs(rows or {}) do
        if known[row.fault] == nil then
            local names = table.concat(Format.sortedKeys(known), ", ")
            error(("fault %d is '%s'; use one of: %s"):format(index, tostring(row.fault), names), 0)
        end
        local problem = Options.problem(("fault %d"):format(index), row, options)
        if problem then error(problem, 0) end
        local fault = table.clone(row)
        fault.left, fault.entry = row.times or 1, entryFor(ctx, row)
        table.insert(faults, fault)
    end
    return faults
end

function Faults.take(faults, matches)
    for _, fault in ipairs(faults) do
        if fault.left > 0 and matches(fault) then
            fault.left -= 1
            fault.entry.happened = true
            return fault
        end
    end
    return nil
end

return Faults
