local A_PLAYER = "(player)"

local function placeName(instance)
    local Players = game:GetService("Players")
    local names = {}
    local current = instance
    while current and current ~= game do
        if current:IsA("Player") then
            if current == instance then table.insert(names, A_PLAYER) end
            break
        end
        local isCharacter = current:IsA("Model") and Players:GetPlayerFromCharacter(current) ~= nil
        table.insert(names, 1, if isCharacter then A_PLAYER else current.Name)
        current = current.Parent
    end
    return table.concat(names, ".")
end

return placeName
