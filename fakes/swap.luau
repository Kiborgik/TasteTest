local Context = require("../running/context")
local Executor = require("../running/executor")

local Swap = {}

local function readField(target, key) return target[key] end
local function writeField(target, key, value) target[key] = value end
local function readAttribute(target, key) return target:GetAttribute(string.sub(key, 2)) end
local function writeAttribute(target, key, value) target:SetAttribute(string.sub(key, 2), value) end

local function accessors(target, key)
    if type(target) == "table" then return rawget, rawset end
    if string.sub(key, 1, 1) == "$" then return readAttribute, writeAttribute end
    return readField, writeField
end

local function problemWith(apiName, target)
    local problem = Context.problem(apiName)
    if problem then return problem end
    if type(target) == "userdata" then return nil end
    if type(target) ~= "table" then return apiName .. " requires a table or an Instance, got " .. type(target) end
    if table.isfrozen(target) then return apiName .. " cannot change a frozen table" end
    return nil
end

local function missingFunction(key)
    return function()
        error(("the fake module has no '%s', but the code called it"):format(tostring(key)), 2)
    end
end

function Swap.put(target, key, value)
    local get, set = accessors(target, key)
    local original = get(target, key)
    set(target, key, value)
    Executor.onTestFinished(function() set(target, key, original) end)
end

function Swap.field(target, key, value)
    local problem = problemWith("swap", target)
    if problem then error(problem, 2) end
    Swap.put(target, key, value)
end

function Swap.module(target, fake)
    local problem = problemWith("swapModule", target)
    if problem then error(problem, 2) end
    if type(target) ~= "table" or type(fake) ~= "table" then
        error("swapModule requires the table a module returns and a table to use instead", 2)
    end
    local replacements = table.clone(fake)
    for key, original in pairs(target) do
        if replacements[key] == nil and type(original) == "function" then
            replacements[key] = missingFunction(key)
        end
    end
    for key, value in pairs(replacements) do Swap.put(target, key, value) end
end

return Swap
