local Context = require("../running/context")
local Format = require("../checks/format")
local Compare = require("../checks/compare")
local Expect = require("../checks/expect")
local Waits = require("../running/waits")

local Sides = {}

local REFERENCE = "server"

function Sides.newSide(name, actions)
    local side = { name = name }
    function side:run(action, ...)
        local fn = actions and actions[action]
        if type(fn) ~= "function" then error(("%s has no action '%s'"):format(name, tostring(action)), 2) end
        return fn(side, ...)
    end
    return side
end

local function disagreement(players, values)
    local expected = values[REFERENCE]
    local differing = {}
    for _, side in ipairs(players) do
        local value = values[side.name]
        if not Compare.equals(value, expected) then
            table.insert(differing, ("%s has %s"):format(side.name, Format.value(value)))
        end
    end
    if #differing == 0 then return nil end
    return ("%s, but the %s has %s"):format(table.concat(differing, ", "), REFERENCE, Format.value(expected))
end

function Sides.everyone(session, action, ...)
    local values = { [REFERENCE] = session.server:run(action, ...) }
    for _, side in ipairs(session.players) do values[side.name] = side:run(action, ...) end
    return values
end

function Sides.addTo(session, watched)
    function session:everyone(action, ...) return Sides.everyone(session, action, ...) end

    function session:agree(action, opts)
        local ctx = Context.running("agree")
        local waitOpts = table.clone(opts or {})
        local problem = Waits.problemWith("agree", "eventually", waitOpts)
        if problem then error(problem, 2) end
        waitOpts.clock = waitOpts.clock or session.clock
        local ok, text = Waits.run(ctx, "eventually", waitOpts, function()
            local difference = disagreement(session.players, Sides.everyone(session, action))
            return difference == nil, difference
        end)
        local thrown = Expect.judge(ctx, action, ok, text)
        if thrown then error(thrown, 2) end
    end

    local function lookFor(remote)
        local kind = watched.kinds[remote]
        if not kind then error(("this test does not watch '%s'; add it to its remotes"):format(tostring(remote)), 3) end
        if kind == "function" and not watched.seesCalls then
            error(("a test with real players cannot see the calls of the RemoteFunction '%s'"):format(remote), 3)
        end
        local problem = watched.settle()
        if problem then error(problem, 3) end
    end

    function session:received(remote, side)
        lookFor(remote)
        local received = {}
        for _, message in ipairs(watched.arrived) do
            if message.remote == remote and message.to == side.name then table.insert(received, message.args) end
        end
        return received
    end

    function session:sent(remote, from)
        lookFor(remote)
        local messages = {}
        for _, message in ipairs(session.log) do
            if message.remote == remote and (from == nil or message.from == from) then table.insert(messages, message) end
        end
        return messages
    end
end

return Sides
