local function setOf(list)
    if list == nil then return nil end
    local set = {}
    for _, value in ipairs(list) do set[value] = true end
    return set
end

return setOf
