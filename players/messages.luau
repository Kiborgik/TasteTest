local copyOf = require("../fakes/copy")
local FakeInstance = require("../fakes/fakeInstance")
local Faults = require("../fakes/faults")
local Format = require("../checks/format")
local Options = require("../running/options")
local payloadOf = require("../fakes/payload")
local Record = require("../running/record")

local Messages = {}

local DEFAULT_LATENCY_SEC = 0.05
local UNRELIABLE_LIMIT_BYTES = 1000
local JITTER_STEPS = 100
local DEFAULT_BYTES = 9
local BYTES = {
    ["nil"] = 1, boolean = 2, number = 9, Vector2 = 9, Vector3 = 13, Color3 = 13, CFrame = 20, EnumItem = 4, Instance = 5,
    string = function(value) return #value + 2 end,
    buffer = function(value) return buffer.len(value) + 2 end,
}

local FAULT_OPTIONS = { "fault", "times", "remote", "from", "to", "seconds" }

local FAULTS = {
    lose = function() return {}, true end,
    delay = function(latency, fault) return { latency + (fault.seconds or 1) }, true end,
    ["repeat"] = function(latency, fault) return { latency, latency + (fault.seconds or 0) }, true end,
    swap = function(latency, fault) return { latency + (fault.seconds or 1) }, false end,
}

local function measure(value, seen)
    local kind = if FakeInstance.is(value) then "Instance" else typeof(value)
    if kind ~= "table" then
        local bytes = BYTES[kind] or DEFAULT_BYTES
        return 0, if type(bytes) == "function" then bytes(value) else bytes
    end
    if seen[value] then return 0, 0 end
    seen[value] = true
    local count, largest, total = 0, 0, 2
    for key, item in next, value do
        local _, keyBytes = measure(key, seen)
        local itemLargest, itemBytes = measure(item, seen)
        count += 1
        largest = math.max(largest, itemLargest)
        total += keyBytes + itemBytes
    end
    return math.max(count, largest), total
end

local function measureArgs(args)
    local entries, bytes = 0, 0
    for index = 1, args.n do
        local argEntries, argBytes = measure(args[index], {})
        entries = math.max(entries, argEntries)
        bytes += argBytes
    end
    return entries, bytes
end

local LIMITS = {
    { name = "entries", text = "%s: %d entries in one table, the limit is %d" },
    { name = "bytes", text = "%s: about %d bytes, the limit is %d" },
}

function Messages.kindsOf(remotes)
    local kinds = {}
    for key, value in pairs(remotes or {}) do
        if type(key) == "number" then kinds[value] = "event" else kinds[key] = value end
    end
    return kinds
end

function Messages.limitsProblem(limits, kinds)
    local names = {}
    for index, limit in ipairs(LIMITS) do names[index] = limit.name end
    for _, remote in ipairs(Format.sortedKeys(limits or {})) do
        if not kinds[remote] then return ("limits: '%s' is not in remotes"):format(tostring(remote)) end
        local problem = Options.problem(("the limit for '%s'"):format(remote), limits[remote], names)
        if problem then return problem end
    end
    return nil
end

function Messages.new(ctx, clock, opts)
    return {
        ctx = ctx,
        clock = clock,
        latency = opts.latency or DEFAULT_LATENCY_SEC,
        limits = opts.limits or {},
        faults = Faults.new(ctx, opts.faults, FAULTS, FAULT_OPTIONS),
        log = {},
        arrived = {},
        lastArrival = {},
    }
end

local function checkLimits(network, message)
    local limits = network.limits[message.remote]
    if not limits then return end
    for _, limit in ipairs(LIMITS) do
        local allowed = limits[limit.name]
        if allowed and message[limit.name] > allowed then
            table.insert(network.ctx.soft, limit.text:format(message.remote, message[limit.name], allowed))
        end
    end
end

local function latencyFor(network)
    local pick = network.clock.pick
    if not pick then return network.latency end
    return network.latency * (1 + pick(JITTER_STEPS) / JITTER_STEPS)
end

local function arrivalsFor(network, message)
    local latency = latencyFor(network)
    local fault = Faults.take(network.faults, function(row)
        return (row.remote == nil or row.remote == message.remote)
            and (row.from == nil or row.from == message.from) and (row.to == nil or row.to == message.to)
    end)
    if not fault then return { latency }, true end
    message.fault = fault.fault
    return FAULTS[fault.fault](latency, fault)
end

function Messages.note(network, message)
    message.at = network.clock.now()
    message.entries, message.bytes = measureArgs(message.args)
    table.insert(network.log, message)
    checkLimits(network, message)
end

local function argsText(args)
    local parts = {}
    for index = 1, args.n do parts[index] = Format.value(args[index]) end
    return table.concat(parts, ", ")
end

function Messages.emit(network, message)
    Record.emit(network.ctx.record, "message", {
        id = network.ctx.test.id, clock = message.at, remote = message.remote, from = message.from, to = message.to,
        args = argsText(message.args), fault = message.fault,
    })
end

local function payloadsOf(args)
    local sent = { n = args.n }
    for index = 1, args.n do sent[index] = payloadOf(args[index]) end
    return sent
end

function Messages.send(network, message, deliver)
    message.args = payloadsOf(message.args)
    Messages.note(network, message)
    local arrivals, inOrder = {}, true
    if message.kind == "unreliable" and message.bytes > UNRELIABLE_LIMIT_BYTES then
        message.fault = "too big to arrive"
    else
        arrivals, inOrder = arrivalsFor(network, message)
    end
    Messages.emit(network, message)
    local channel = message.from .. ">" .. message.to
    for _, delaySec in ipairs(arrivals) do
        local arrival = message.at + delaySec
        if inOrder then
            arrival = math.max(arrival, network.lastArrival[channel] or 0)
            network.lastArrival[channel] = arrival
        end
        local label = ("%s from %s to %s"):format(message.remote, message.from, message.to)
        network.clock.after(arrival - message.at, label, function()
            local args = copyOf(message.args)
            deliver(table.unpack(args, 1, args.n))
        end)
    end
end

function Messages.arrive(network, message, ...)
    table.insert(network.arrived, { remote = message.remote, to = message.to, args = copyOf({ ... }) })
end

function Messages.watching(ctx, opts)
    return { ctx = ctx, clock = { now = os.clock }, limits = opts.limits or {}, log = {}, arrived = {} }
end

function Messages.received(network, message)
    message.args = copyOf(message.args)
    Messages.arrive(network, message, table.unpack(message.args, 1, message.args.n))
    Messages.note(network, message)
    Messages.emit(network, message)
end

return Messages
