local Find = require("./find")
local Format = require("../checks/format")
local GuiPress = require("./guiPress")
local Options = require("../running/options")
local ordered = require("../running/ordered")
local placeName = require("../checks/placeName")
local positionOf = require("./positionOf")
local seeded = require("../fakes/seeded")
local Sight = require("./sight")
local UiRules = require("./uiRules")
local Waits = require("../running/waits")
local Walk = require("./walk")

local Actions = { onTarget = nil }

local MAX_SEEN_TEXTS = 20
local MAX_NAMED_MATCHES = 5
local DEFAULT_RANDOM_STEPS = 100
local PROMPT_SPARE_SEC = 0.1
local DRAW_LIMIT_SEC = 5
local RANDOM_OPTIONS = { "noLiveData", "root", "seed", "steps" }

local virtualInput = nil
local held = {}
local lastTouchId = 0

local function input()
    if not virtualInput then
        virtualInput = game:GetService("UserInputService"):CreateVirtualInput()
        virtualInput.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
    end
    return virtualInput
end

local function localPlayer() return game:GetService("Players").LocalPlayer end

local function lookUp(path)
    if typeof(path) == "Instance" then return { { object = path } } end
    local place, selector = string.match(path, "^(.-) >> (.+)$")
    if place then
        local around, missing = lookUp(place)
        if missing then return {}, missing end
        return Find.matches(around[1].object, selector)
    end
    local current = nil
    for name in string.gmatch(path, "[^%.]+") do
        local found = if current then current:FindFirstChild(name)
            else localPlayer():FindFirstChild(name) or game:FindFirstChild(name)
        if not found then return {}, ("there is no '%s' in %s"):format(name, if current then placeName(current) else "the player or the game") end
        current = found
    end
    return { { object = current } }
end

function Actions.find(path)
    local rows, missing = lookUp(path)
    if missing then error(missing, 0) end
    if #rows == 1 then return rows[1].object end
    local names = {}
    for index = 1, math.min(#rows, MAX_NAMED_MATCHES) do names[index] = rows[index].name end
    error(("%d objects match '%s'; say which one: %s"):format(#rows, path, table.concat(names, ", ")), 0)
end

local function checkOptions(action, given, known)
    local problem = Options.problem(action, given, known)
    if problem then error(problem, 0) end
end

local function waitUntilDrawn()
    local drawn = false
    local connection = game:GetService("RunService").PreRender:Once(function() drawn = true end)
    if Waits.poll(function() return drawn end, DRAW_LIMIT_SEC) then return end
    connection:Disconnect()
    error("this player's window is not being drawn; keep it open and do not minimize it", 0)
end

local function aimAt(object)
    if Actions.onTarget then Actions.onTarget(object) end
end

local function pressable(path)
    waitUntilDrawn()
    local object = Actions.find(path)
    aimAt(object)
    local problem = GuiPress.problemWith(object)
    if problem then error("a player could not press this: " .. problem, 0) end
    return object
end

local function clickOn(object)
    local point = GuiPress.centerOf(object)
    input():SendMousePosition(point)
    input():SendMouseButton(point, Enum.UserInputType.MouseButton1, true)
    waitUntilDrawn()
    input():SendMouseButton(point, Enum.UserInputType.MouseButton1, false)
    waitUntilDrawn()
end

local function keyNamed(name)
    local ok, keyCode = pcall(function() return Enum.KeyCode[name] end)
    return if ok then keyCode else nil
end

local function press(item)
    local keyCode = keyNamed(item)
    if keyCode then
        input():SendKey(true, keyCode)
        held[item] = function() input():SendKey(false, keyCode) end
        return
    end
    local point = GuiPress.centerOf(pressable(item))
    lastTouchId += 1
    local touchId = lastTouchId
    input():SendTouch(touchId, Enum.UserInputState.Begin, point)
    held[item] = function() input():SendTouch(touchId, Enum.UserInputState.End, point) end
end

local function release(item)
    local letGo = held[item]
    if not letGo then error(("'%s' is not being held"):format(tostring(item)), 0) end
    held[item] = nil
    letGo()
end

function Actions.releaseAll()
    for item in pairs(table.clone(held)) do release(item) end
end

local function seenTexts()
    local lines, lastText = {}, nil
    for _, object in ipairs(localPlayer().PlayerGui:GetDescendants()) do
        local text = if GuiPress.isText(object) then string.gsub(object.ContentText, "%s+", " ") else ""
        if text ~= "" and text ~= lastText and not GuiPress.unseenProblem(object) then
            if #lines == MAX_SEEN_TEXTS then
                table.insert(lines, "...")
                break
            end
            lastText = text
            table.insert(lines, ("%s: %s"):format(placeName(object), text))
        end
    end
    return lines
end

local function pressableButtons(root)
    local buttons = {}
    for _, object in ipairs(root:GetDescendants()) do
        if object:IsA("GuiButton") and not GuiPress.problemWith(object) then table.insert(buttons, object) end
    end
    return ordered(buttons, function(button)
        return ("%s %.0f %.0f"):format(placeName(button), button.AbsolutePosition.Y, button.AbsolutePosition.X)
    end)
end

local list = {}

function list.click(_, path) clickOn(pressable(path)) end

function list.press(_, item)
    press(item)
    waitUntilDrawn()
end

function list.release(_, item)
    release(item)
    waitUntilDrawn()
end

function list.tap(side, path)
    list.press(side, path)
    list.release(side, path)
end

function list.key(side, name)
    if not keyNamed(name) then error(("'%s' is not a key; use a name from Enum.KeyCode"):format(tostring(name)), 0) end
    list.press(side, name)
    list.release(side, name)
end

function list.hold(_, items, seconds)
    for _, item in ipairs(items) do press(item) end
    task.wait(seconds)
    for _, item in ipairs(items) do release(item) end
    waitUntilDrawn()
end

function list.type(side, path, text)
    list.click(side, path)
    input():SendTextInput(text)
    waitUntilDrawn()
end

function list.scrollTo(_, path)
    waitUntilDrawn()
    local object = Actions.find(path)
    local frame = object:FindFirstAncestorWhichIsA("ScrollingFrame")
    if not frame then error(object.Name .. " is not inside a ScrollingFrame", 0) end
    frame.CanvasPosition += GuiPress.centerOf(object) - GuiPress.centerOf(frame)
    waitUntilDrawn()
end

function list.walkTo(_, target, within)
    local goal = if type(target) == "string" then Actions.find(target) else target
    local problem, seconds = Walk.to(localPlayer().Character, goal, { within = within })
    if problem then error(problem, 0) end
    return seconds
end

function list.usePrompt(_, path)
    local prompt = Actions.find(path)
    if not prompt.Enabled then error(placeName(prompt) .. " is switched off", 0) end
    local distance = localPlayer():DistanceFromCharacter(positionOf(prompt.Parent))
    if distance > prompt.MaxActivationDistance then
        error(("the prompt is %.0f studs away; it works up to %.0f"):format(distance, prompt.MaxActivationDistance), 0)
    end
    prompt:InputHoldBegin()
    task.wait(prompt.HoldDuration + PROMPT_SPARE_SEC)
    prompt:InputHoldEnd()
end

function list.exists(_, path)
    local rows = lookUp(path)
    return #rows > 0
end

function list.canSee(_, path, opts)
    checkOptions("canSee", opts, Sight.OPTIONS)
    local problem = Sight.problem(Actions.find(path), workspace.CurrentCamera, opts)
    return problem == nil, problem
end

function list.checkUi(_, path, opts)
    checkOptions("checkUi", opts, UiRules.OPTIONS)
    local unknown = UiRules.unknownRule(opts)
    if unknown then error(unknown, 0) end
    waitUntilDrawn()
    return UiRules.problems(Actions.find(path), opts)
end

function list.fire(side, remote, ...) side.remotes[remote]:FireServer(...) end

function list.see()
    waitUntilDrawn()
    local character = localPlayer().Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local lines = { "input: " .. game:GetService("UserInputService").PreferredInput.Name }
    if character then
        local place = character:GetPivot()
        table.insert(lines, ("position: %.0f, %.0f, %.0f"):format(place.X, place.Y, place.Z))
    end
    if humanoid then table.insert(lines, ("health: %.0f of %.0f"):format(humanoid.Health, humanoid.MaxHealth)) end
    for _, line in ipairs(seenTexts()) do table.insert(lines, line) end
    return table.concat(lines, "\n")
end

function list.playRandomly(_, opts)
    checkOptions("playRandomly", opts, RANDOM_OPTIONS)
    opts = opts or {}
    if not opts.noLiveData then
        error("playRandomly needs { noLiveData = true }: a random player could write to real saves", 0)
    end
    local pick = seeded(opts.seed or 1)
    local root = Actions.find(opts.root or "PlayerGui")
    local tries, steps, crash = opts.steps or DEFAULT_RANDOM_STEPS, {}, nil
    local connection = game:GetService("ScriptContext").Error:Connect(function(message) crash = crash or message end)
    local ok, problem = pcall(function()
        for _ = 1, tries do
            waitUntilDrawn()
            local buttons = pressableButtons(root)
            if #buttons > 0 then
                local button = buttons[pick(#buttons)]
                table.insert(steps, placeName(button))
                aimAt(button)
                clickOn(button)
            end
            task.wait()
            if crash then break end
        end
    end)
    connection:Disconnect()
    if not ok then error(problem, 0) end
    if crash then
        error(("seed %d broke it: %s\nlast steps: %s"):format(opts.seed or 1, crash, table.concat(steps, " -> ", math.max(1, #steps - 9))), 0)
    end
    if #steps == 0 then error(("nothing in %s could be pressed, so nothing was tried"):format(placeName(root)), 0) end
    return #steps
end

function list.leave()
    local StudioTestService = game:GetService("StudioTestService")
    if not StudioTestService:CanLeaveTest() then error("this player cannot leave right now", 0) end
    task.defer(function() StudioTestService:LeaveTest() end)
end

Actions.list = list
Actions.names = Format.sortedKeys(list)

return Actions
