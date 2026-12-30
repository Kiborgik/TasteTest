local Context = require("../running/context")
local Format = require("../checks/format")
local Record = require("../running/record")

local TestInfo = {}

function TestInfo.step(name)
    local ctx = Context.running("step")
    ctx.lastStep = tostring(name)
    Record.emit(ctx.record, "step", { id = ctx.test.id, name = ctx.lastStep })
end

function TestInfo.value(name, value)
    local ctx = Context.running("value")
    local entry = { name = tostring(name), value = Format.value(value) }
    table.insert(ctx.values, entry)
    Record.emit(ctx.record, "value", { id = ctx.test.id, name = entry.name, value = entry.value })
end

function TestInfo.cannotMeasure(reason)
    local ctx = Context.running("cannotMeasure")
    ctx.notMeasured = tostring(reason)
    error("could not measure: " .. ctx.notMeasured, 2)
end

return TestInfo
