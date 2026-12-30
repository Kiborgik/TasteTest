local Actions = require("./actions")
local Capture = require("../running/capture")
local ClientSpecs = require("./clientSpecs")
local Link = require("./link")
local mute = require("./mute")
local Panel = require("../reports/panel")

local RealClient = {}

local LINK_LIMIT_SEC = 60

local function waitForWindow()
    if not game:IsLoaded() then game.Loaded:Wait() end
    while not workspace.CurrentCamera or workspace.CurrentCamera.ViewportSize.X <= 1 do task.wait() end
end

local function forwardOutput(remote)
    local function sendCrash(text) remote:FireServer({ kind = "crash", text = text }) end
    local sent = {}
    local function sendWarning(text)
        if sent[text] then return end
        sent[text] = true
        remote:FireServer({ kind = "warning", text = text })
    end
    local errors, warnings = Capture.earlier()
    for _, text in ipairs(errors) do sendCrash(text) end
    for _, text in ipairs(warnings) do sendWarning(text) end
    game:GetService("ScriptContext").Error:Connect(sendCrash)
    game:GetService("LogService").MessageOut:Connect(function(text, messageType)
        if messageType == Enum.MessageType.MessageWarning then sendWarning(text) end
    end)
end

function RealClient.run(folder)
    local remote = folder:WaitForChild(Link.NAME, LINK_LIMIT_SEC)
    if not remote then return end
    if remote:GetAttribute("Muted") then mute() end
    forwardOutput(remote)
    local ownAction = ClientSpecs.new(remote:WaitForChild("SpecRoot").Value)
    local player = game:GetService("Players").LocalPlayer
    local side = { player = player, remotes = Link.remotes() }
    local panel = if remote:GetAttribute("Panel") then Panel.open() else nil
    if panel then Actions.onTarget = panel.point end
    local watched = {}

    local function act(message)
        if not message.action then return nil end
        local fn = if message.file then ownAction(message.file, message.testId, message.action) else Actions.list[message.action]
        return fn(side, Link.unpack(message.args))
    end

    local HANDLERS = {
        ask = function(message)
            local results = table.pack(pcall(act, message))
            local ok = results[1]
            remote:FireServer({
                kind = "answer",
                number = message.number,
                ok = ok,
                problem = if ok then nil else tostring(results[2]),
                results = if ok then Link.pack(table.unpack(results, 2, results.n)) else nil,
            })
        end,
        event = function(message)
            if message.event.type == "testEnded" then Actions.releaseAll() end
            if panel then panel.onEvent(message.event) end
        end,
        watch = function(message)
            for _, connection in ipairs(watched) do connection:Disconnect() end
            table.clear(watched)
            for _, name in ipairs(message.names) do
                table.insert(watched, side.remotes[name].OnClientEvent:Connect(function(...)
                    remote:FireServer({ kind = "message", remote = name, args = Link.pack(...) })
                end))
            end
        end,
    }
    remote.OnClientEvent:Connect(function(message) HANDLERS[message.kind](message) end)
    waitForWindow()
    remote:FireServer({ kind = "ready" })
end

return RealClient
