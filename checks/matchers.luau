local Compare = require("./compare")
local Context = require("../running/context")
local Format = require("./format")

local Matchers = {}

local formatValue = Format.value

function Matchers.toBe(actual, expected)
    return actual == expected, function()
        return string.format("expected %s == %s", formatValue(actual), formatValue(expected))
    end
end

function Matchers.toEqual(actual, expected)
    if Compare.equals(actual, expected) then
        return true, function()
            return string.format("expected deep-equal: actual=%s expected=%s", formatValue(actual), formatValue(expected))
        end
    end
    return false, function()
        local diff = Compare.difference(actual, expected) or "values differ"
        return string.format("expected deep-equal: %s (actual=%s expected=%s)", diff, formatValue(actual), formatValue(expected))
    end
end

function Matchers.toMatchObject(actual, expected)
    if type(actual) ~= "table" or type(expected) ~= "table" then
        return false, string.format("toMatchObject requires tables; got actual=%s expected=%s",
            type(actual), type(expected)), true
    end
    local ok, msg = Compare.part(actual, expected)
    if ok then
        return true, function() return "matches " .. formatValue(expected) end
    end
    return false, msg
end

function Matchers.toBeTruthy(actual)
    return (actual and true or false), function()
        return string.format("expected truthy, got %s", formatValue(actual))
    end
end

function Matchers.toBeFalsy(actual)
    return (not actual), function()
        return string.format("expected falsy, got %s", formatValue(actual))
    end
end

function Matchers.toBeNil(actual)
    return actual == nil, function()
        return string.format("expected %s == nil", formatValue(actual))
    end
end

function Matchers.toBeDefined(actual)
    return actual ~= nil, function()
        return string.format("expected %s ~= nil", formatValue(actual))
    end
end

function Matchers.toHaveAttribute(actual, name, ...)
    if type(name) ~= "string" then
        return false, string.format("toHaveAttribute requires an attribute name string, got %s", formatValue(name)), true
    end
    local readable, getter = pcall(function() return actual.GetAttribute end)
    if not readable or type(getter) ~= "function" then
        return false, string.format("toHaveAttribute requires an object with GetAttribute, got %s", formatValue(actual)), true
    end
    local value = getter(actual, name)
    if select("#", ...) == 0 then
        return value ~= nil, function()
            return string.format("expected attribute %s to be set, got %s", name, formatValue(value))
        end
    end
    local expected = ...
    return value == expected, function()
        return string.format("expected attribute %s == %s, got %s", name, formatValue(expected), formatValue(value))
    end
end

local DEFAULT_CLOSE_DIGITS = 10

function Matchers.toBeCloseTo(actual, expected, numDigits)
    if type(actual) ~= "number" or type(expected) ~= "number" then
        return false, string.format("toBeCloseTo requires numbers; got actual=%s expected=%s",
            type(actual), type(expected)), true
    end
    if numDigits ~= nil and (type(numDigits) ~= "number" or numDigits % 1 ~= 0 or numDigits < 0) then
        return false, string.format("toBeCloseTo numDigits must be a whole number of decimal places, got %s",
            formatValue(numDigits)), true
    end
    local tolerance = 0.5 * (10 ^ -(numDigits or DEFAULT_CLOSE_DIGITS))
    local diff = math.abs(actual - expected)
    return diff < tolerance, function()
        return string.format("expected %s to be close to %s (within %s, actual diff = %s)",
            tostring(actual), tostring(expected), tostring(tolerance), tostring(diff))
    end
end

local function numberMisuse(name, role, v)
    if type(v) == "number" then return nil end
    return string.format("%s requires a number for %s, got %s (%s)", name, role, type(v), formatValue(v))
end

local COMPARISONS = {
    toBeGreaterThan = { phrase = "to be greater than", compare = function(a, b) return a > b end },
    toBeGreaterThanOrEqual = { phrase = "to be >=", compare = function(a, b) return a >= b end },
    toBeLessThan = { phrase = "to be less than", compare = function(a, b) return a < b end },
    toBeLessThanOrEqual = { phrase = "to be <=", compare = function(a, b) return a <= b end },
}

for name, comparison in pairs(COMPARISONS) do
    Matchers[name] = function(actual, expected)
        local misuse = numberMisuse(name, "actual", actual) or numberMisuse(name, "expected", expected)
        if misuse then return false, misuse, true end
        return comparison.compare(actual, expected), function()
            return string.format("expected %s %s %s", tostring(actual), comparison.phrase, tostring(expected))
        end
    end
end

function Matchers.toContain(actual, item)
    if type(actual) ~= "table" then
        return false, string.format("toContain requires a table, got %s", type(actual)), true
    end
    for _, v in ipairs(actual) do
        if Compare.equals(v, item) then
            return true, function() return string.format("(contains %s)", formatValue(item)) end
        end
    end
    return false, function()
        return string.format("expected list to contain %s; got %s", formatValue(item), formatValue(actual))
    end
end

local function forgive(notes, first, textOf, thrown)
    for index = #notes, first, -1 do
        if string.find(thrown, textOf(notes[index]), 1, true) then table.remove(notes, index) end
    end
end

function Matchers.toThrow(actual, pattern)
    if type(actual) ~= "function" then
        return false, "toThrow requires a function: expect(function() ... end).toThrow()", true
    end
    if pattern ~= nil then
        local patternOk, patternErr = pcall(string.find, "", pattern)
        if type(pattern) ~= "string" or not patternOk then
            return false, string.format("toThrow received an invalid Lua pattern %s: %s",
                formatValue(pattern), tostring(patternErr)), true
        end
    end
    local ctx = Context.current()
    local thrownBefore, failedBefore = if ctx then #ctx.thrownChecks else 0, if ctx then #ctx.failedChecks else 0
    local ok, err = pcall(actual)
    if ok then return false, "expected to throw, but did not" end
    local thrown = Format.error(err)
    if ctx then
        forgive(ctx.thrownChecks, thrownBefore + 1, function(text) return text end, thrown)
        forgive(ctx.failedChecks, failedBefore + 1, function(failed) return failed.text end, thrown)
    end
    if pattern and not string.find(thrown, pattern) then
        return false, string.format("expected error to match %q, got %q", pattern, thrown)
    end
    return true, function() return "(threw: " .. thrown .. ")" end
end

local function spyMatcher(name, check)
    Matchers[name] = function(actual, ...)
        if type(actual) ~= "table" or type(actual.calls) ~= "table" then
            return false, name .. " expected a spy (a table with a .calls array), got " .. type(actual), true
        end
        return check(actual.calls, ...)
    end
end

spyMatcher("toHaveBeenCalled", function(calls)
    return #calls > 0, function()
        return string.format("expected spy to have been called, call count is %d", #calls)
    end
end)

spyMatcher("toHaveBeenCalledTimes", function(calls, n)
    if type(n) ~= "number" then
        return false, "toHaveBeenCalledTimes requires a number, got " .. type(n), true
    end
    return #calls == n, function()
        return string.format("expected spy to have been called %d times, call count is %d", n, #calls)
    end
end)

spyMatcher("toHaveBeenCalledWith", function(calls, ...)
    local expectedArgs = table.pack(...)
    for _, call in ipairs(calls) do
        if Compare.equals(call, expectedArgs) then
            return true, "(spy was called with the expected arguments)"
        end
    end
    return false, function()
        local argParts = {}
        for i = 1, expectedArgs.n do argParts[i] = formatValue(expectedArgs[i]) end
        return string.format("expected spy to have been called with (%s), %d recorded calls had no match",
            table.concat(argParts, ", "), #calls)
    end
end)

return Matchers

