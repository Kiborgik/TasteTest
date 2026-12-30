local Actions = require("./actions")
local Context = require("../running/context")
local Executor = require("../running/executor")
local Link = require("./link")
local Messages = require("./messages")
local Sides = require("./sides")
local Waits = require("../running/waits")

local RealSession = {}

local SETTLE_ROUNDS = 2

local function remotesNamed(names)
    local all, remotes = Link.remotes(), {}
    for name in pairs(Messages.kindsOf(names)) do
        local remote = all[name]
        if not remote then error(("there is no remote named '%s' in ReplicatedStorage"):format(name), 0) end
        remotes[name] = remote
    end
    return remotes
end

local function newServerSide(actions)
    local side = Sides.newSide("server", actions)
    side.remotes = Link.remotes()
    return side
end

local function playersFrom(...)
    local args = table.pack(...)
    for index = 1, args.n do
        local value = args[index]
        if type(value) == "table" and value.isSide then args[index] = value.player end
    end
    return table.unpack(args, 1, args.n)
end

function RealSession.new(link, opts)
    local ctx = Context.current()
    ctx.players = "real"
    local Players = game:GetService("Players")
    local session = { players = {}, Players = Players, server = newServerSide(opts.server) }
    local network = Messages.watching(ctx, opts)
    session.log = network.log
    local connections, watchedNames = {}, {}
    local names, nameCount = {}, 0

    local function nameOf(player)
        if not names[player] then
            nameCount += 1
            names[player] = "Player" .. nameCount
        end
        return names[player]
    end

    local function newSide(player)
        local side = { name = nameOf(player), player = player, isSide = true }
        local function ask(action, ...)
            local own = opts.client ~= nil and opts.client[action] ~= nil
            if not own and not Actions.list[action] then
                return { n = 2, false, ("there is no player action named '%s'"):format(tostring(action)) }
            end
            local request = { action = action, testId = ctx.test.id, file = if own then ctx.test.file else nil }
            return table.pack(link.ask(player, Waits.secondsLeft(ctx), request, playersFrom(...)))
        end
        local function method(fixedAction)
            return function(_, ...)
                local results = if fixedAction then ask(fixedAction, ...) else ask(...)
                if not results[1] then error(("%s: %s"):format(side.name, tostring(results[2])), 2) end
                return table.unpack(results, 2, results.n)
            end
        end
        side.run = method(nil)
        for _, name in ipairs(Actions.names) do side[name] = method(name) end
        return side
    end

    local function waitUntil(check, what)
        if not Waits.poll(check, Waits.secondsLeft(ctx)) then error(what() .. ", and the time of this test is over", 0) end
    end

    local function settle()
        for _ = 1, SETTLE_ROUNDS do
            local open, silent = #session.players, {}
            for _, side in ipairs(session.players) do
                task.spawn(function()
                    local answered = link.ask(side.player, Waits.secondsLeft(ctx), {})
                    if not answered and side.player.Parent then table.insert(silent, side.name) end
                    open -= 1
                end)
            end
            while open > 0 do task.wait() end
            if #silent > 0 then return table.concat(silent, ", ") .. " did not answer, so messages may be missing" end
        end
        return nil
    end

    local function watch(remoteNames) link.tell({ kind = "watch", names = remoteNames }) end

    function session:join()
        local known = {}
        for _, player in ipairs(Players:GetPlayers()) do known[player] = true end
        game:GetService("StudioTestService"):AddPlayers(1)
        local joined = nil
        waitUntil(function()
            for _, player in ipairs(Players:GetPlayers()) do joined = if known[player] then joined else player end
            return joined ~= nil and link.problemWith(joined) == nil
        end, function() return if joined then ("%s %s"):format(joined.Name, link.problemWith(joined)) else "no new player came" end)
        local side = newSide(joined)
        table.insert(session.players, side)
        watch(watchedNames)
        local problem = settle()
        if problem then error(problem, 2) end
        return side
    end

    function session:leave(side)
        task.spawn(link.ask, side.player, Waits.secondsLeft(ctx), { action = "leave" })
        waitUntil(function() return side.player.Parent == nil end, function() return side.name .. " is still here" end)
        table.remove(session.players, table.find(session.players, side))
    end

    function session:wait(seconds) task.wait(seconds) end

    for _, player in ipairs(Players:GetPlayers()) do table.insert(session.players, newSide(player)) end

    local kinds = {}
    for name, remote in pairs(remotesNamed(opts.remotes)) do
        kinds[name] = if remote:IsA("RemoteFunction") then "function" else "event"
        if kinds[name] == "event" then
            table.insert(watchedNames, name)
            table.insert(connections, remote.OnServerEvent:Connect(function(player, ...)
                Messages.received(network, { remote = name, from = nameOf(player), to = "server", args = table.pack(...) })
            end))
        end
    end
    watch(watchedNames)
    local startProblem = settle()
    link.onMessage = function(player, message)
        Messages.received(network, { remote = message.remote, from = "server", to = nameOf(player), args = table.pack(Link.unpack(message.args)) })
    end

    local function lookAtScreens()
        local seen = {}
        for _, side in ipairs(session.players) do
            local ok, text = pcall(side.run, side, "see")
            table.insert(seen, side.name .. "\n" .. tostring(text) .. (if ok then "" else " (could not look)"))
        end
        ctx.saw = table.concat(seen, "\n")
    end

    Executor.onTestFinished(function()
        local problem = settle()
        for _, connection in ipairs(connections) do connection:Disconnect() end
        watch({})
        link.onMessage = nil
        if ctx.bodyFailed then lookAtScreens() end
        if problem then error(problem, 0) end
    end)
    if startProblem then error(startProblem, 0) end

    Sides.addTo(session, { kinds = kinds, seesCalls = false, arrived = network.arrived, settle = settle })
    return session
end

return RealSession
