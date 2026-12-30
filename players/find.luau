local placeName = require("../checks/placeName")

local Find = {}

function Find.matches(root, selector)
    local rows = {}
    for _, object in ipairs(root:QueryDescendants(selector)) do
        table.insert(rows, { object = object, name = placeName(object) })
    end
    return rows, if #rows > 0 then nil else ("nothing in %s matches '%s'"):format(placeName(root), selector)
end

function Find.find(root, selector)
    local rows, problem = Find.matches(root, selector)
    if problem then error(problem, 2) end
    return rows
end

return Find
