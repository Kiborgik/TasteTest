local function copyOfBuffer(bytes)
    local copy = buffer.create(buffer.len(bytes))
    buffer.copy(copy, 0, bytes)
    return copy
end

local function copyOf(value, copies)
    if type(value) == "buffer" then return copyOfBuffer(value) end
    if type(value) ~= "table" or getmetatable(value) then return value end
    copies = copies or {}
    if copies[value] then return copies[value] end
    local copy = {}
    copies[value] = copy
    for key, item in next, value do
        copy[key] = copyOf(item, copies)
    end
    return copy
end

return copyOf
