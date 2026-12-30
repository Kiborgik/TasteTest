local Format = require("../checks/format")
local setOf = require("./setOf")

local Options = {}

function Options.problem(owner, given, known)
    if given == nil then return nil end
    if type(given) ~= "table" then return ("%s: the options must be a table, got %s"):format(owner, type(given)) end
    local allowed = setOf(known)
    for _, name in ipairs(Format.sortedKeys(given)) do
        if not allowed[name] then
            local choice = if #known > 0 then "; it takes: " .. table.concat(known, ", ") else ""
            return ("%s has no option '%s'%s"):format(owner, tostring(name), choice)
        end
    end
    return nil
end

function Options.joined(...)
    local names = {}
    for _, list in ipairs({ ... }) do table.move(list, 1, #list, #names + 1, names) end
    return names
end

function Options.pick(given, names)
    local picked = {}
    for _, name in ipairs(names) do picked[name] = given[name] end
    return picked
end

return Options
