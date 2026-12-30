local run = require("./run")

local function currentCode()
    if type(game) ~= "userdata" then return run end
    local folder = script.Parent.Parent
    local current = require(folder:Clone().studio.run)
    current.folder = folder
    return current
end

return setmetatable({}, { __index = function(_, name) return currentCode()[name] end })
