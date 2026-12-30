local placeName = require("../checks/placeName")

local GuiPress = {}

function GuiPress.centerOf(object) return object.AbsolutePosition + object.AbsoluteSize / 2 end

local function isInside(point, box)
    local offset = point - box.AbsolutePosition
    return offset.X >= 0 and offset.Y >= 0 and offset.X <= box.AbsoluteSize.X and offset.Y <= box.AbsoluteSize.Y
end

function GuiPress.hiddenProblem(object)
    local current = object
    while current and current ~= game do
        if current:IsA("GuiObject") and not current.Visible then return current.Name .. " is not visible" end
        if current:IsA("LayerCollector") and not current.Enabled then return current.Name .. " is switched off" end
        current = current.Parent
    end
    return nil
end

function GuiPress.offScreenProblem(object)
    local layer = object:FindFirstAncestorWhichIsA("LayerCollector")
    if not layer then return object.Name .. " is not inside a ScreenGui" end
    return if isInside(GuiPress.centerOf(object), layer) then nil else object.Name .. " is off screen"
end

function GuiPress.cutOffProblem(object)
    local point = GuiPress.centerOf(object)
    local around = object:FindFirstAncestorWhichIsA("GuiObject")
    while around do
        if around.ClipsDescendants and not isInside(point, around) then return ("%s is cut off by %s; scroll to it first"):format(object.Name, around.Name) end
        around = around:FindFirstAncestorWhichIsA("GuiObject")
    end
    return nil
end

function GuiPress.disabledProblem(object)
    return if object.Interactable then nil else object.Name .. " is disabled"
end

function GuiPress.coveredProblem(object)
    local point = GuiPress.centerOf(object)
    local playerGui = object:FindFirstAncestorWhichIsA("BasePlayerGui")
    if not playerGui then return nil end
    for _, other in ipairs(playerGui:GetGuiObjectsAtPosition(point.X, point.Y)) do
        if other == object then return nil end
        if other:IsA("GuiButton") or other.Active then
            return ("%s is covered by %s"):format(object.Name, placeName(other))
        end
    end
    return nil
end

local TO_SEE = { GuiPress.hiddenProblem, GuiPress.offScreenProblem, GuiPress.cutOffProblem }

local function firstProblem(checks, object)
    for _, check in ipairs(checks) do
        local problem = check(object)
        if problem then return problem end
    end
    return nil
end

function GuiPress.unseenProblem(object) return firstProblem(TO_SEE, object) end

local TO_PRESS = { GuiPress.unseenProblem, GuiPress.disabledProblem, GuiPress.coveredProblem }

function GuiPress.problemWith(object) return firstProblem(TO_PRESS, object) end

function GuiPress.isText(object)
    return object:IsA("TextLabel") or object:IsA("TextButton") or object:IsA("TextBox")
end

return GuiPress
