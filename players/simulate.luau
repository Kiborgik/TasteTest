local Actions = require("./actions")
local Clock = require("../fakes/clock")
local Context = require("../running/context")
local FakeInstance = require("../fakes/fakeInstance")
local Messages = require("./messages")
local Options = require("../running/options")
local Sides = require("./sides")
local Signal = require("../fakes/signal")
local Threads = require("../running/threads")

local Simulate = {
    OPTIONS = {
        "players", "remotes", "limits", "faults", "latency", "clock", "startServer", "startClient", "client", "server", "onlySimulated",
    },
}

local REPLY_LIMIT_SEC = 60

local function folderOf(remotes)
    local function find(_, name) return rawget(remotes, name) end
    return setmetatable(remotes, { __index = { FindFirstChild = find, WaitForChild = find } })
end

function Simulate.new(opts)
    local ctx = Context.running("simulate")
    opts = opts or {}
    local kinds = Messages.kindsOf(opts.remotes)
    local problem = Options.problem("simulate", opts, Simulate.OPTIONS) or Messages.limitsProblem(opts.limits, kinds)
    if problem then error(problem, 2) end
    ctx.players = "simulated"
    local clock = opts.clock or Clock.new()
    local network = Messages.new(ctx, clock, opts)
    local joinedCount = 0
    local session = { clock = clock, log = network.log, players = {}, server = Sides.newSide("server", opts.server) }

    local function sideOf(player)
        for _, side in ipairs(session.players) do
            if side.player == player then return side end
        end
        return nil
    end

    local function send(remote, from, to, deliver, ...)
        local message = { kind = kinds[remote], remote = remote, from = from.name, to = to.name, args = table.pack(...) }
        Messages.send(network, message, function(...)
            if to.left then return end
            Messages.arrive(network, message, ...)
            deliver(...)
        end)
    end

    local function serverRemote(name)
        local remote = { Name = name, OnServerEvent = Signal.new(ctx) }
        function remote:FireClient(player, ...)
            local side = sideOf(player)
            if not side then return end
            send(name, session.server, side, function(...) side.remotes[name].OnClientEvent:Fire(...) end, ...)
        end
        function remote:FireAllClients(...)
            for _, side in ipairs(table.clone(session.players)) do remote:FireClient(side.player, ...) end
        end
        return remote
    end

    local function clientRemote(side, name)
        local remote = { Name = name, OnClientEvent = Signal.new(ctx) }
        function remote:FireServer(...)
            send(name, side, session.server, function(...)
                session.server.remotes[name].OnServerEvent:Fire(side.player, ...)
            end, ...)
        end
        function remote:InvokeServer(...)
            local reply, waitingThread = nil, nil
            local function finish(...)
                if waitingThread then Threads.resume(ctx, waitingThread, ...) else reply = table.pack(...) end
            end
            send(name, side, session.server, function(...)
                Threads.start(ctx, function(...)
                    send(name, session.server, side, finish, session.server.remotes[name].OnServerInvoke(side.player, ...))
                end, ...)
            end, ...)
            if not Context.ownsRunningThread(ctx) then
                waitingThread = coroutine.running()
                return coroutine.yield()
            end
            local limitAt = clock.now() + REPLY_LIMIT_SEC
            while not reply and clock.now() < limitAt do clock.wait() end
            if not reply then error(("%s got no reply within %d s"):format(name, REPLY_LIMIT_SEC), 2) end
            return table.unpack(reply, 1, reply.n)
        end
        return remote
    end

    local function remotesFor(make)
        local remotes = {}
        for name in pairs(kinds) do remotes[name] = make(name) end
        return folderOf(remotes)
    end

    session.server.remotes = remotesFor(serverRemote)
    session.Players = FakeInstance.new(ctx, "Players", { PlayerAdded = Signal.new(ctx), PlayerRemoving = Signal.new(ctx) })

    function session.Players:GetPlayers()
        local list = {}
        for index, side in ipairs(session.players) do list[index] = side.player end
        return list
    end

    function session.Players:GetPlayerByUserId(userId)
        for _, side in ipairs(session.players) do
            if side.player.UserId == userId then return side.player end
        end
        return nil
    end

    function session:join(returning)
        if not returning then joinedCount += 1 end
        local number = if returning then returning.number else joinedCount
        local side = Sides.newSide("Player" .. number, opts.client)
        side.number = number
        side.player = FakeInstance.new(ctx, side.name, { UserId = -number, Parent = session.Players })
        side.remotes = remotesFor(function(name) return clientRemote(side, name) end)
        function side:fire(remote, ...) side.remotes[remote]:FireServer(...) end
        for _, action in ipairs(Actions.names) do
            side[action] = side[action] or function()
                error(action .. " needs real players; leave out startServer to run this test only with them", 2)
            end
        end
        table.insert(session.players, side)
        session.Players.PlayerAdded:Fire(side.player)
        if opts.startClient then opts.startClient(side, session) end
        return side
    end

    function session:leave(side)
        session.Players.PlayerRemoving:Fire(side.player)
        side.left = true
        side.player.Parent = nil
        table.remove(session.players, table.find(session.players, side))
    end

    function session:wait(seconds) clock.advance(seconds) end

    Sides.addTo(session, { kinds = kinds, seesCalls = true, arrived = network.arrived, settle = function() end })
    if opts.startServer then opts.startServer(session) end
    for _ = 1, opts.players or 1 do session:join() end
    return session
end

return Simulate
