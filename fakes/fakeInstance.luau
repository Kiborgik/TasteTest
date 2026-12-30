local Signal = require("./signal")

local FakeInstance = {}

local FAKE = {}
FAKE.__tostring = function(instance) return instance.Name end

function FakeInstance.is(value) return type(value) == "table" and getmetatable(value) == FAKE end

function FakeInstance.new(ctx, name, fields)
    local attributes, changed = {}, {}
    local instance = setmetatable(fields, FAKE)
    instance.Name = name
    function instance:GetAttribute(key) return attributes[key] end
    function instance:GetAttributes() return table.clone(attributes) end
    function instance:SetAttribute(key, value)
        if attributes[key] == value then return end
        attributes[key] = value
        if changed[key] then changed[key]:Fire() end
    end
    function instance:GetAttributeChangedSignal(key)
        changed[key] = changed[key] or Signal.new(ctx)
        return changed[key]
    end
    return instance
end

return FakeInstance
