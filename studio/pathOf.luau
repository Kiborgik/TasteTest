local function pathOf(instance)
    local names = {}
    while instance and instance ~= game do
        table.insert(names, 1, instance.Name)
        instance = instance.Parent
    end
    return names
end

return pathOf
