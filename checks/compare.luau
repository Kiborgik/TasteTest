local Format = require("./format")
local Like = require("./like")

local Compare = {}

local formatValue = Format.value

local function isNaN(v)
    return type(v) == "number" and v ~= v
end

local function markVisited(visited, a, b)
    local partners = visited[a]
    if partners and partners[b] then return false end
    if not partners then
        partners = {}
        visited[a] = partners
    end
    partners[b] = true
    return true
end

local function deepEqual(a, b, visited)
    if Like.isFlexible(b) then return b.accepts(a, deepEqual) end
    if Like.isFlexible(a) then return a.accepts(b, deepEqual) end
    if isNaN(a) and isNaN(b) then return true end
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    if rawequal(a, b) then return true end
    visited = visited or {}
    if not markVisited(visited, a, b) then return true end
    for k, v in pairs(a) do if not deepEqual(v, rawget(b, k), visited) then return false end end
    for k in pairs(b) do if rawget(a, k) == nil then return false end end
    return true
end

local function childPath(path, k)
    return path == "" and tostring(k) or (path .. "." .. tostring(k))
end

local function firstDifference(actual, expected, path, visited)
    if deepEqual(actual, expected) then return nil end
    if type(actual) ~= "table" or type(expected) ~= "table" or Like.isFlexible(expected) then
        local where = path == "" and "at top level" or ("at " .. path)
        return string.format("%s: expected %s, got %s", where, formatValue(expected), formatValue(actual))
    end
    visited = visited or {}
    if not markVisited(visited, actual, expected) then return nil end
    for k, expectedV in pairs(expected) do
        local subPath = childPath(path, k)
        local actualV = rawget(actual, k)
        if actualV == nil then
            return string.format("at %s: missing, expected %s", subPath, formatValue(expectedV))
        end
        local diff = firstDifference(actualV, expectedV, subPath, visited)
        if diff then return diff end
    end
    for k, actualV in pairs(actual) do
        if rawget(expected, k) == nil then
            return string.format("at %s: unexpected key, got %s", childPath(path, k), formatValue(actualV))
        end
    end
    return nil
end

local function matchObject(actual, expected, path)
    local pathLabel = path == "" and "<root>" or path
    if type(actual) ~= "table" then
        return false, string.format("at %s: expected table, got %s", pathLabel, type(actual))
    end
    if type(expected) ~= "table" then
        return false, string.format("at %s: matcher expected table, got %s", pathLabel, type(expected))
    end
    for k, v in pairs(expected) do
        local subPath = childPath(path, k)
        local actualV = rawget(actual, k)
        if Like.isFlexible(v) then
            if not deepEqual(actualV, v) then
                return false, string.format("at %s: expected %s, got %s", subPath, formatValue(v), formatValue(actualV))
            end
        elseif type(v) == "table" then
            local ok, msg = matchObject(actualV, v, subPath)
            if not ok then return false, msg end
        elseif actualV == nil and v ~= nil then
            return false, string.format("at %s: missing, expected %s", subPath, formatValue(v))
        elseif actualV ~= v then
            return false, string.format("at %s: expected %s, got %s", subPath, formatValue(v), formatValue(actualV))
        end
    end
    return true
end

function Compare.equals(a, b) return deepEqual(a, b) end

function Compare.difference(actual, expected) return firstDifference(actual, expected, "") end

function Compare.part(actual, expected) return matchObject(actual, expected, "") end

return Compare
