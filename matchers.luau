local Context = require("./context")
local Format = require("./format")

local Matchers = {}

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
    if type(actual) ~= "table" or type(expected) ~= "table" then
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

local registry = {}

function registry.toBe(actual, expected)
    return actual == expected, function()
        return string.format("expected %s == %s", formatValue(actual), formatValue(expected))
    end
end

function registry.toEqual(actual, expected)
    if deepEqual(actual, expected) then
        return true, function()
            return string.format("expected deep-equal: actual=%s expected=%s", formatValue(actual), formatValue(expected))
        end
    end
    return false, function()
        local diff = firstDifference(actual, expected, "") or "values differ"
        return string.format("expected deep-equal: %s (actual=%s expected=%s)", diff, formatValue(actual), formatValue(expected))
    end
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
        if type(v) == "table" then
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

function registry.toMatchObject(actual, expected)
    if type(actual) ~= "table" or type(expected) ~= "table" then
        return false, string.format("toMatchObject requires tables; got actual=%s expected=%s",
            type(actual), type(expected)), true
    end
    local ok, msg = matchObject(actual, expected, "")
    if ok then
        return true, function() return "matches " .. formatValue(expected) end
    end
    return false, msg
end

function registry.toBeTruthy(actual)
    return (actual and true or false), function()
        return string.format("expected truthy, got %s", formatValue(actual))
    end
end

function registry.toBeFalsy(actual)
    return (not actual), function()
        return string.format("expected falsy, got %s", formatValue(actual))
    end
end

function registry.toBeNil(actual)
    return actual == nil, function()
        return string.format("expected %s == nil", formatValue(actual))
    end
end

function registry.toBeDefined(actual)
    return actual ~= nil, function()
        return string.format("expected %s ~= nil", formatValue(actual))
    end
end

function registry.toHaveAttribute(actual, name, ...)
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

function registry.toBeCloseTo(actual, expected, numDigits)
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
    registry[name] = function(actual, expected)
        local misuse = numberMisuse(name, "actual", actual) or numberMisuse(name, "expected", expected)
        if misuse then return false, misuse, true end
        return comparison.compare(actual, expected), function()
            return string.format("expected %s %s %s", tostring(actual), comparison.phrase, tostring(expected))
        end
    end
end

function registry.toContain(actual, item)
    if type(actual) ~= "table" then
        return false, string.format("toContain requires a table, got %s", type(actual)), true
    end
    for _, v in ipairs(actual) do
        if deepEqual(v, item) then
            return true, function() return string.format("(contains %s)", formatValue(item)) end
        end
    end
    return false, function()
        return string.format("expected list to contain %s; got %s", formatValue(item), formatValue(actual))
    end
end

function registry.toThrow(actual, pattern)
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
    local ok, err = pcall(actual)
    if ok then return false, "expected to throw, but did not" end
    local thrown = Format.error(err)
    if pattern and not string.find(thrown, pattern) then
        return false, string.format("expected error to match %q, got %q", pattern, thrown)
    end
    return true, function() return "(threw: " .. thrown .. ")" end
end


local function spyMatcher(name, check)
    registry[name] = function(actual, ...)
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
        if deepEqual(call, expectedArgs) then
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

local BUILT_IN = {}
for name in pairs(registry) do BUILT_IN[name] = true end
local RESERVED = { never = true }

local function resolveMessage(msg, name)
    if type(msg) == "function" then msg = msg() end
    if msg == nil then return name end
    return tostring(msg)
end

local function recordedSoftly(ctx, text, soft)
    if ctx and (soft or not Context.ownsRunningThread(ctx)) then
        table.insert(ctx.soft, text)
        return true
    end
    return false
end

local chainStates = setmetatable({}, { __mode = "k" })
local chainMeta = {}

local function newChain(actual, isNegated, isSoft)
    local chain = setmetatable({}, chainMeta)
    chainStates[chain] = { actual = actual, isNegated = isNegated, isSoft = isSoft }
    return chain
end

function chainMeta.__index(chain, name)
    local state = chainStates[chain]
    if name == "never" then
        if state.isNegated then error("expect(...).never cannot be negated twice", 2) end
        local negated = newChain(state.actual, true, state.isSoft)
        rawset(chain, "never", negated)
        return negated
    end
    local matcherFn = registry[name]
    if type(matcherFn) ~= "function" then
        error(("unknown matcher '%s'"):format(tostring(name)), 2)
    end
    return function(...)
        local ctx = Context.current()
        if ctx then ctx.assertions += 1 end
        local ok, msg, misuse = matcherFn(state.actual, ...)
        if misuse then
            local text = resolveMessage(msg, name)
            if not recordedSoftly(ctx, text, false) then error(text, 2) end
            return
        end
        if state.isNegated then ok = not ok end
        if ok then return end
        local text = (if state.isNegated then "NOT: " else "") .. resolveMessage(msg, name)
        if not recordedSoftly(ctx, text, state.isSoft) then error(text, 2) end
    end
end

local function testContext(apiName)
    local ctx = Context.current()
    if ctx then return ctx end
    return nil, apiName .. " can only be used inside a test"
end

Matchers.expect = setmetatable({
    soft = function(actual)
        local ctx, problem = testContext("expect.soft")
        if not ctx then error(problem, 2) end
        return newChain(actual, false, true)
    end,
    assertions = function(count)
        local ctx, problem = testContext("expect.assertions")
        if not ctx then error(problem, 2) end
        if type(count) ~= "number" or count < 0 or count % 1 ~= 0 then
            error("expect.assertions requires a whole number, got " .. tostring(count), 2)
        end
        ctx.expected = count
    end,
    hasAssertions = function()
        local ctx, problem = testContext("expect.hasAssertions")
        if not ctx then error(problem, 2) end
        ctx.requireAny = true
    end,
}, {
    __call = function(_, actual)
        return newChain(actual, false, false)
    end,
})

function Matchers.addMatcher(name, fn, opts)
    if type(name) ~= "string" or type(fn) ~= "function" then
        error("addMatcher(name: string, fn: function, opts: { override: boolean }?)", 2)
    end
    if RESERVED[name] then
        error(("addMatcher: '%s' is reserved"):format(name), 2)
    end
    if BUILT_IN[name] and not (opts and opts.override == true) then
        error(("addMatcher: '%s' is a built-in matcher; pass { override = true } to replace it"):format(name), 2)
    end
    registry[name] = fn
end

function Matchers._evaluate(name, actual, ...)
    local matcherFn = registry[name]
    if type(matcherFn) ~= "function" then
        error(("unknown matcher '%s'"):format(tostring(name)), 2)
    end
    local ok, msg, misuse = matcherFn(actual, ...)
    return ok == true, misuse == true, resolveMessage(msg, name)
end

Matchers.utils = table.freeze({
    equals = function(a, b) return deepEqual(a, b) end,
    diff = function(actual, expected) return firstDifference(actual, expected, "") end,
    format = formatValue,
    formatError = Format.error,
})

return Matchers
