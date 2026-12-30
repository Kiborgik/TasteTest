local Context = require("../running/context")

local function world()
    local ctx = Context.running("world")
    if type(game) ~= "userdata" then error("world needs Roblox; there are no Instances here", 2) end
    local folder = Instance.new("Folder")
    folder.Name = "TasteTestWorld"
    folder.Parent = workspace
    table.insert(ctx.leftovers, function()
        local names = {}
        for _, child in ipairs(folder:GetChildren()) do table.insert(names, child.Name) end
        folder:Destroy()
        return if #names > 0 then "in the test world: " .. table.concat(names, ", ") else nil
    end)
    return folder
end

return world
