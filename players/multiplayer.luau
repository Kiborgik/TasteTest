local Context = require("../running/context")
local Messages = require("./messages")
local Options = require("../running/options")
local Registry = require("../running/registry")
local Simulate = require("./simulate")

local MAX_PLAYERS = 8
local DEFAULT_TIMEOUT_SEC = 30
local SIMULATED_OPTIONS = { "faults", "latency", "clock" }
local OPTIONS = Options.joined(Simulate.OPTIONS, Registry.TEST_OPTIONS)

local function onlySimulated(opts)
    for _, name in ipairs(SIMULATED_OPTIONS) do
        if opts[name] ~= nil then return true end
    end
    return opts.onlySimulated == true
end

local function problemWith(name, opts, body)
    if type(name) ~= "string" or type(opts) ~= "table" or type(body) ~= "function" then
        return "multiplayer requires a name, a table of options and a function(session)"
    end
    local players = opts.players
    if type(players) ~= "number" or players < 1 or players > MAX_PLAYERS or players % 1 ~= 0 then
        return ("multiplayer: players must be a whole number from 1 to %d"):format(MAX_PLAYERS)
    end
    if onlySimulated(opts) and opts.startServer == nil then
        return "multiplayer: " .. table.concat(SIMULATED_OPTIONS, ", ") .. " and onlySimulated need startServer, because real players cannot run this test"
    end
    return Options.problem("multiplayer", opts, OPTIONS) or Messages.limitsProblem(opts.limits, Messages.kindsOf(opts.remotes))
end

local function multiplayer(name, opts, ...)
    local bodies = { ... }
    local problem = problemWith(name, opts, bodies[1])
    if problem then error(problem, 2) end
    local flags = Options.pick(opts, Registry.TEST_OPTIONS)
    flags.timeout = opts.timeout or DEFAULT_TIMEOUT_SEC
    flags.players, flags.client = opts.players, opts.client
    flags.needsReal, flags.onlySimulated = opts.startServer == nil, onlySimulated(opts)
    Registry.addTest(name, function()
        local ctx = Context.current()
        local real = ctx.realPlayers
        if not real then
            local carried = nil
            for _, body in ipairs(bodies) do carried = body(Simulate.new(Options.pick(opts, Simulate.OPTIONS)), carried) end
            return
        end
        local testId = ctx.test.id
        real.carry[testId] = bodies[real.part](real.open(opts), real.carry[testId])
        if #bodies > real.part then table.insert(real.unfinished, testId) end
    end, flags, 3)
end

return multiplayer
