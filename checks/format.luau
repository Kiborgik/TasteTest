local Like = require("./like")
local placeName = require("./placeName")

local Format = {}

local PREVIEW = { entries = 6, depth = 3 }
local COMPLETE = { entries = math.huge, depth = math.huge }
local TRACE_MARK = "\n--TRACE--\n"

local function comesBefore(a, b)
    if type(a) == type(b) and (type(a) == "number" or type(a) == "string") then return a < b end
    return type(a) .. tostring(a) < type(b) .. tostring(b)
end

function Format.sortedKeys(value)
    local keys = {}
    for key in next, value do table.insert(keys, key) end
    table.sort(keys, comesBefore)
    return keys
end

local function keyText(key)
    if type(key) ~= "string" then return "[" .. tostring(key) .. "]" end
    return if string.match(key, "^[%a_][%w_]*$") then key else ("[%q]"):format(key)
end

local function inline(value, limits, depth)
    if Like.isFlexible(value) then
        return Like.text(value, function(inner) return inline(inner, limits, depth + 1) end)
    end
    if type(value) == "string" then return ("%q"):format(value) end
    if typeof(value) == "Instance" then return placeName(value) end
    if type(value) ~= "table" then return tostring(value) end
    if depth > limits.depth then return "{...}" end
    local parts = {}
    for index, key in ipairs(Format.sortedKeys(value)) do
        if index > limits.entries then
            table.insert(parts, "...")
            break
        end
        local text = inline(rawget(value, key), limits, depth + 1)
        table.insert(parts, if key == index then text else keyText(key) .. "=" .. text)
    end
    return "{" .. table.concat(parts, ", ") .. "}"
end

function Format.value(value) return inline(value, PREVIEW, 1) end

function Format.literal(value) return inline(value, COMPLETE, 1) end

function Format.full(value, indent, seen)
    if type(value) == "function" then return "function" end
    if type(value) ~= "table" or Like.isFlexible(value) then return Format.value(value) end
    indent, seen = indent or "", seen or {}
    if seen[value] then return "<shown above>" end
    seen[value] = true
    local keys = Format.sortedKeys(value)
    if #keys == 0 then return "{}" end
    local inner = indent .. "  "
    local lines = {}
    for index, key in ipairs(keys) do
        lines[index] = ("%s[%s] = %s"):format(inner, Format.value(key), Format.full(rawget(value, key), inner, seen))
    end
    return "{\n" .. table.concat(lines, "\n") .. "\n" .. indent .. "}"
end

function Format.withTrace(text, trace) return text .. TRACE_MARK .. trace end

function Format.splitTrace(text)
    local at = string.find(text, TRACE_MARK, 1, true)
    if not at then return text, nil end
    return string.sub(text, 1, at - 1), string.sub(text, at + #TRACE_MARK)
end

function Format.joined(problems)
    local heads, traces = {}, {}
    for index, problem in ipairs(problems) do
        local head, trace = Format.splitTrace(problem)
        heads[index] = head
        if trace then table.insert(traces, trace) end
    end
    local text = table.concat(heads, "\n")
    return if #traces > 0 then Format.withTrace(text, table.concat(traces, "\n")) else text
end

function Format.error(err)
    if type(err) ~= "table" then return tostring(err) end
    if getmetatable(err) ~= nil then
        local text = tostring(err)
        if string.sub(text, 1, 7) ~= "table: " then return text end
    end
    return Format.value(err)
end

function Format.distinct(texts)
    local counts, order = {}, {}
    for _, text in ipairs(texts) do
        if not counts[text] then table.insert(order, text) end
        counts[text] = (counts[text] or 0) + 1
    end
    for index, text in ipairs(order) do
        if counts[text] > 1 then order[index] = ("%s (%d times)"):format(text, counts[text]) end
    end
    return order
end

return Format
