local Panel = {}

local DISPLAY_ORDER = 1000000
local TEXT_SIZE = 18
local PADDING = 12
local BACKGROUND = "#1c1c28"
local TEXT_COLOR = "#ffffff"
local MARK_COLOR = "#ffaa00"
local MARK_THICKNESS = 4

local LINES = {
    testStarted = function(event, lines) lines.test, lines.step = event.path, "" end,
    step = function(event, lines) lines.step = event.name end,
    testEnded = function(event, lines) lines.step = event.outcome end,
}

local function defaultParent()
    local player = game:GetService("Players").LocalPlayer
    return if player then player:WaitForChild("PlayerGui") else game:GetService("CoreGui")
end

local function newLabel(gui)
    local label = Instance.new("TextLabel")
    label.AnchorPoint = Vector2.new(0.5, 1)
    label.Position = UDim2.new(0.5, 0, 1, -PADDING)
    label.AutomaticSize = Enum.AutomaticSize.XY
    label.BackgroundColor3 = Color3.fromHex(BACKGROUND)
    label.BackgroundTransparency = 0.15
    label.TextColor3 = Color3.fromHex(TEXT_COLOR)
    label.TextSize = TEXT_SIZE
    label.Text = ""
    label.Parent = gui
    local padding = Instance.new("UIPadding")
    for _, side in ipairs({ "PaddingTop", "PaddingBottom", "PaddingLeft", "PaddingRight" }) do
        padding[side] = UDim.new(0, PADDING)
    end
    padding.Parent = label
    return label
end

local function markFor(target, gui)
    if target:IsA("GuiObject") then
        local frame = Instance.new("Frame")
        frame.BackgroundTransparency = 1
        frame.Position = UDim2.fromOffset(target.AbsolutePosition.X, target.AbsolutePosition.Y)
        frame.Size = UDim2.fromOffset(target.AbsoluteSize.X, target.AbsoluteSize.Y)
        local stroke = Instance.new("UIStroke")
        stroke.Color = Color3.fromHex(MARK_COLOR)
        stroke.Thickness = MARK_THICKNESS
        stroke.Parent = frame
        frame.Parent = gui
        return frame
    end
    local highlight = Instance.new("Highlight")
    highlight.FillTransparency = 1
    highlight.OutlineColor = Color3.fromHex(MARK_COLOR)
    highlight.Adornee = target
    highlight.Parent = gui
    return highlight
end

function Panel.open(parent)
    local gui = Instance.new("ScreenGui")
    gui.Name = "TasteTestPanel"
    gui.DisplayOrder = DISPLAY_ORDER
    gui.ResetOnSpawn = false
    gui.Parent = parent or defaultParent()
    local label = newLabel(gui)
    local lines = { test = "", step = "" }
    local mark = nil
    local panel = {}

    function panel.onEvent(event)
        local update = LINES[event.type]
        if not update then return end
        update(event, lines)
        label.Text = lines.test .. "\n" .. lines.step
    end

    function panel.point(target)
        if mark then mark:Destroy() end
        mark = if target then markFor(target, gui) else nil
    end

    function panel.close() gui:Destroy() end

    return panel
end

return Panel
