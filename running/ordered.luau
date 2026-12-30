local function ordered(list, nameOf)
    local names, places = {}, {}
    for index, item in ipairs(list) do names[item], places[item] = nameOf(item), index end
    local sorted = table.clone(list)
    table.sort(sorted, function(a, b)
        if names[a] == names[b] then return places[a] < places[b] end
        return names[a] < names[b]
    end)
    return sorted
end

return ordered
