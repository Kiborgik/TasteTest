local Capture = require("../running/capture")
local Link = require("./link")
local mute = require("./mute")
local RealSession = require("./realSession")
local Runner = require("../running/runner")
local Waits = require("../running/waits")
local WeakTests = require("../reports/weakTests")

local RealServer = { PROGRESS_NAME = "__TasteTestProgress" }

local FIND_LIMIT_SEC = 30
local PLAYERS_LIMIT_SEC = 120

local PROGRESS = {
    runStarted = function(event) return { total = event.totalTests, finished = 0 } end,
    testStarted = function(event) return { test = event.path, step = "" } end,
    step = function(event) return { step = event.name } end,
    testEnded = function(_, folder) return { finished = folder:GetAttribute("finished") + 1 } end,
}

local function newProgress()
    local folder = Instance.new("Folder")
    folder.Name = RealServer.PROGRESS_NAME
    folder:SetAttribute("startedAt", os.time())
    folder.Parent = game:GetService("ReplicatedStorage")
    return function(event)
        local update = PROGRESS[event.type]
        if not update then return end
        for name, value in pairs(update(event, folder)) do folder:SetAttribute(name, value) end
    end
end

local function instanceAt(path)
    local current = game:GetService(path[1])
    for index = 2, #path do
        current = current:WaitForChild(path[index], FIND_LIMIT_SEC)
        if not current then error("could not find " .. table.concat(path, "."), 0) end
    end
    return current
end

local function waitForPlayers(link, count)
    local ready, problems = 0, {}
    local function everyoneIsReady()
        ready, problems = 0, {}
        for _, player in ipairs(game:GetService("Players"):GetPlayers()) do
            local problem = link.problemWith(player)
            if problem then table.insert(problems, "; " .. player.Name .. " " .. problem) else ready += 1 end
        end
        return ready >= count
    end
    if Waits.poll(everyoneIsReady, PLAYERS_LIMIT_SEC) then return end
    error(("only %d of %d players were ready within %d s%s"):format(ready, count, PLAYERS_LIMIT_SEC, table.concat(problems)), 0)
end

local function whetherPlayersChanged()
    local Players = game:GetService("Players")
    local first = Players:GetPlayers()
    return function()
        if #Players:GetPlayers() ~= #first then return true end
        for _, player in ipairs(first) do
            if player.Parent ~= Players then return true end
        end
        return false
    end
end

local function runWith(folder, args)
    local specRoot = instanceAt(args.root)
    local options = args.options
    for name, value in pairs(options) do
        if type(value) == "table" and value.path then options[name] = instanceAt(value.path) end
    end
    if options.muted then mute() end
    local showProgress = newProgress()
    local link, real = nil, nil
    if args.players then
        link = Link.create(folder, specRoot)
        link.set("Panel", options.panel == true)
        link.set("Muted", options.muted == true)
        waitForPlayers(link, args.players)
        real = {
            count = args.players, part = args.part, carry = args.carry, unfinished = {}, postponed = {},
            isStale = whetherPlayersChanged(),
        }
        function real.open(testOpts) return RealSession.new(link, testOpts) end
        function real.postpone(test) table.insert(real.postponed, test.id) end
        options.realPlayers = real
    end
    options.onEvent = function(event)
        showProgress(event)
        if link then link.tell({ kind = "event", event = { type = event.type, path = event.path, name = event.name, outcome = event.outcome } }) end
    end
    options.earlierErrors, options.capturedWarnings = Capture.earlier()
    local target = options.weakTests
    options.weakTests, options.panel, options.muted = nil, nil, nil
    local verdict = if target
        then WeakTests.run({ name = target.Name, module = require(target) }, WeakTests.copiesIn(instanceAt(args.copies), target), specRoot, options)
        else Runner.runAll(specRoot, options)
    return {
        verdict = verdict,
        carry = if real then real.carry else {},
        unfinished = if real then real.unfinished else {},
        postponed = if real then real.postponed else {},
    }
end

function RealServer.run(folder)
    local StudioTestService = game:GetService("StudioTestService")
    local args = StudioTestService:GetTestArgs()
    if type(args) ~= "table" or args.tasteTest ~= true then return end
    local HttpService = game:GetService("HttpService")
    local ok, text = pcall(function() return HttpService:JSONEncode(runWith(folder, args)) end)
    StudioTestService:EndTest(if ok then text else HttpService:JSONEncode({ problem = tostring(text) }))
end

return RealServer
