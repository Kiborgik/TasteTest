local TasteTest = require("../Start")

local Stage = { HEIGHT = 2000 }

local MARK = "TestScreen"

function Stage.screen(side, name)
    local playerGui = side.player:WaitForChild("PlayerGui")
    for _, child in ipairs(playerGui:GetChildren()) do
        if child:GetAttribute(MARK) then child:Destroy() end
    end
    local gui = Instance.new("ScreenGui")
    gui.Name = name
    gui.DisplayOrder = 5000
    gui.ResetOnSpawn = false
    gui:SetAttribute(MARK, true)
    gui.Parent = playerGui
    return gui
end

function Stage.button(gui, name, size, position, text)
    local button = Instance.new("TextButton")
    button.Name = name
    button.Size = UDim2.fromOffset(size.X, size.Y)
    button.Position = UDim2.fromOffset(position.X, position.Y)
    button.Text = text or name
    button.TextSize = 14
    button.Parent = gui
    return button
end

function Stage.part(name, size, position)
    local part = Instance.new("Part")
    part.Name = name
    part.Anchored = true
    part.Size = size
    part.Position = position + Vector3.new(0, Stage.HEIGHT, 0)
    part.Parent = workspace
    TasteTest.onTestFinished(function() part:Destroy() end)
    return part
end

function Stage.place(side, x, z)
    side.player.Character:PivotTo(CFrame.new(x, Stage.HEIGHT + 4, z))
end

return Stage
