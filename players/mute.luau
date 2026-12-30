local GROUP_NAME = "TasteTestSilence"
local ROOTS = { "Workspace", "SoundService", "Players", "ReplicatedStorage", "ReplicatedFirst", "Lighting" }

local silence = nil

local function mute()
    if silence then return end
    silence = Instance.new("SoundGroup")
    silence.Name = GROUP_NAME
    silence.Volume = 0
    silence.Parent = game:GetService("SoundService")

    local function quiet(object)
        if object:IsA("Sound") then object.SoundGroup = silence end
    end

    for _, name in ipairs(ROOTS) do
        local root = game:GetService(name)
        root.DescendantAdded:Connect(quiet)
        for _, object in ipairs(root:GetDescendants()) do quiet(object) end
    end
end

return mute
