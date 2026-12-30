local placeName = require("../checks/placeName")
local Waits = require("../running/waits")

local Link = { NAME = "__TasteTestLink" }

local ON_PLAYERS_SIDE = "on a player's side: "

local function remoteNamed(_, name)
    local found = nil
    for _, object in ipairs(game:GetService("ReplicatedStorage"):GetDescendants()) do
        local isRemote = object.Name == name and (object:IsA("BaseRemoteEvent") or object:IsA("RemoteFunction"))
        if isRemote and found then error(("two remotes are named '%s': %s and %s"):format(name, placeName(found), placeName(object)), 2) end
        if isRemote then found = object end
    end
    return found
end

function Link.remotes() return setmetatable({}, { __index = remoteNamed }) end

function Link.pack(...)
    local values = {}
    for index = 1, select("#", ...) do values[tostring(index)] = (select(index, ...)) end
    return { count = select("#", ...), values = values }
end

function Link.unpack(packed)
    local values = {}
    for index = 1, packed.count do values[index] = packed.values[tostring(index)] end
    return table.unpack(values, 1, packed.count)
end

function Link.create(parent, specRoot)
    local remote = Instance.new("RemoteEvent")
    remote.Name = Link.NAME
    local root = Instance.new("ObjectValue")
    root.Name = "SpecRoot"
    root.Value = specRoot
    root.Parent = remote

    local link = { ready = {}, onMessage = nil }
    local answers, asked = {}, 0

    local HANDLERS = {
        ready = function(player) link.ready[player] = true end,
        answer = function(_, message) answers[message.number] = message end,
        message = function(player, message)
            if link.onMessage then link.onMessage(player, message) end
        end,
        crash = function(_, message)
            task.spawn(function() error(ON_PLAYERS_SIDE .. message.text, 0) end)
        end,
        warning = function(_, message) warn(ON_PLAYERS_SIDE .. message.text) end,
    }
    remote.OnServerEvent:Connect(function(player, message) HANDLERS[message.kind](player, message) end)
    remote.Parent = parent

    function link.set(name, value) remote:SetAttribute(name, value) end

    function link.problemWith(player)
        if player.Parent == nil then return "left again" end
        if not link.ready[player] then return "is here, but the window has not answered" end
        local needsCharacter = game:GetService("Players").CharacterAutoLoads
        if needsCharacter and not (player.Character and player.Character:IsDescendantOf(workspace)) then return "has no character" end
        return nil
    end

    function link.tell(message) remote:FireAllClients(message) end

    function link.ask(player, limitSec, request, ...)
        asked += 1
        local number = asked
        local message = table.clone(request)
        message.kind, message.number, message.args = "ask", number, Link.pack(...)
        remote:FireClient(player, message)
        Waits.poll(function() return answers[number] ~= nil or player.Parent == nil end, limitSec)
        local answer = answers[number]
        answers[number] = nil
        if not answer then
            if player.Parent == nil then return false, "this player left the game" end
            return false, ("no answer to '%s' within %.0f s"):format(tostring(request.action), limitSec)
        end
        if not answer.ok then return false, answer.problem end
        return true, Link.unpack(answer.results)
    end

    return link
end

return Link
