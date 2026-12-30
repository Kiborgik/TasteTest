local copyOf = require("./copy")
local FakeInstance = require("./fakeInstance")

local DROPPED = { ["function"] = true, thread = true }

local KEY_TEXTS = {
    string = function(key) return key end,
    number = function(key) return ("%d"):format(key) end,
    boolean = function() error("Invalid table key type used", 0) end,
}

local function keyText(key)
    local make = KEY_TEXTS[type(key)]
    return if make then make(key) else ("<%s> (%s)"):format(typeof(key), tostring(key))
end

local function payloadOf(value, above)
    if DROPPED[type(value)] then return nil end
    if type(value) ~= "table" or FakeInstance.is(value) then return copyOf(value) end
    above = above or {}
    if above[value] then error("tables cannot be cyclic", 0) end
    above[value] = true
    local copy, length = {}, rawlen(value)
    for index = 1, length do copy[index] = payloadOf(rawget(value, index), above) end
    if length == 0 then
        for key, item in next, value do copy[keyText(key)] = payloadOf(item, above) end
    end
    above[value] = nil
    return copy
end

return payloadOf
