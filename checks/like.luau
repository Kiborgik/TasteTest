local Like = {}

local FLEXIBLE = {}
FLEXIBLE.__tostring = function(value) return "<" .. value.label .. ">" end

local DEFAULT_CLOSE_DIGITS = 2

local function flexible(label, accepts, inner)
    return setmetatable({ label = label, accepts = accepts, inner = inner }, FLEXIBLE)
end

function Like.text(value, show)
    return "<" .. value.label .. (if value.inner then " " .. show(value.inner) else "") .. ">"
end

function Like.isFlexible(value)
    return type(value) == "table" and getmetatable(value) == FLEXIBLE
end

Like.makers = {
    anything = function()
        return flexible("anything", function(actual) return actual ~= nil end)
    end,
    any = function(typeName)
        return flexible("any " .. tostring(typeName), function(actual)
            return type(actual) == typeName or typeof(actual) == typeName
        end)
    end,
    closeTo = function(expected, digits)
        local tolerance = 0.5 * 10 ^ -(digits or DEFAULT_CLOSE_DIGITS)
        return flexible("close to " .. tostring(expected), function(actual)
            return type(actual) == "number" and math.abs(actual - expected) < tolerance
        end)
    end,
    stringMatching = function(pattern)
        return flexible("text matching " .. tostring(pattern), function(actual)
            return type(actual) == "string" and string.find(actual, pattern) ~= nil
        end)
    end,
    arrayContaining = function(items)
        return flexible("a list containing", function(actual, equals)
            if type(actual) ~= "table" then return false end
            for _, item in ipairs(items) do
                local found = false
                for _, value in ipairs(actual) do found = found or equals(value, item) end
                if not found then return false end
            end
            return true
        end, items)
    end,
    objectContaining = function(fields)
        return flexible("a table containing", function(actual, equals)
            if type(actual) ~= "table" then return false end
            for key, expected in pairs(fields) do
                if not equals(rawget(actual, key), expected) then return false end
            end
            return true
        end, fields)
    end,
}

return Like
