local Format = {}

local TABLE_PREVIEW_LIMIT = 6

function Format.value(v)
    if type(v) == "table" then
        local parts = {}
        local seen = 0
        for k, x in pairs(v) do
            seen += 1
            if seen > TABLE_PREVIEW_LIMIT then
                table.insert(parts, "...")
                break
            end
            table.insert(parts, tostring(k) .. "=" .. tostring(x))
        end
        return "{" .. table.concat(parts, ", ") .. "}"
    end
    if type(v) == "string" then return string.format("%q", v) end
    return tostring(v)
end

function Format.error(err)
    if type(err) ~= "table" then return tostring(err) end
    if getmetatable(err) ~= nil then
        local text = tostring(err)
        if string.sub(text, 1, 7) ~= "table: " then return text end
    end
    return Format.value(err)
end

return Format
