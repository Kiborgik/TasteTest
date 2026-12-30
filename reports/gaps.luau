local Registry = require("../running/registry")

local Gaps = {}

local function placeIn(source, module)
    local names, current = {}, module
    while current and current ~= source do
        table.insert(names, 1, current.Name)
        current = current.Parent
    end
    return table.concat(names, ".")
end

local function specFinder(specs)
    local beside, byName = {}, {}
    for _, spec in ipairs(specs) do
        local name = spec.Name:sub(1, -6)
        local neighbour = spec.Parent:FindFirstChild(name)
        if neighbour then beside[neighbour] = true else byName[name] = true end
    end
    return function(module) return beside[module] == true or byName[module.Name] == true end
end

local function modulesIn(source)
    if type(source) == "table" then return source end
    local modules, specs = {}, {}
    for _, descendant in ipairs(source:GetDescendants()) do
        if descendant:IsA("ModuleScript") and not descendant:IsDescendantOf(script.Parent.Parent) then
            table.insert(if Registry.isSpec(descendant.Name) then specs else modules, descendant)
        end
    end
    local entries, hasSpec = {}, specFinder(specs)
    for _, module in ipairs(modules) do
        local ok, loaded = pcall(require, module)
        table.insert(entries, { name = placeIn(source, module), module = if ok then loaded else nil, hasSpec = hasSpec(module) })
    end
    return entries
end

function Gaps.track(source)
    local tracked = {}
    for _, entry in ipairs(modulesIn(source)) do
        local module = entry.module
        local originals, calls = nil, {}
        if type(module) == "table" and not table.isfrozen(module) then
            originals = {}
            for name, fn in pairs(module) do
                if type(fn) == "function" then originals[name] = fn end
            end
            for name, fn in pairs(originals) do
                calls[name] = 0
                rawset(module, name, function(...)
                    calls[name] += 1
                    return fn(...)
                end)
            end
        end
        table.insert(tracked, { entry = entry, originals = originals, calls = calls })
    end
    return tracked
end

local function putBack(item, neverCalled)
    local total = 0
    for name, fn in pairs(item.originals) do
        rawset(item.entry.module, name, fn)
        total += item.calls[name]
        if item.calls[name] == 0 then table.insert(neverCalled, item.entry.name .. "." .. tostring(name)) end
    end
    return total
end

function Gaps.finish(tracked)
    local withoutSpec, neverCalled, notWatched = {}, {}, {}
    for _, item in ipairs(tracked) do
        local total = nil
        if item.originals then total = putBack(item, neverCalled) else table.insert(notWatched, item.entry.name) end
        if not item.entry.hasSpec then table.insert(withoutSpec, { name = item.entry.name, calls = total }) end
    end
    table.sort(neverCalled)
    table.sort(withoutSpec, function(a, b)
        local callsA, callsB = a.calls or -1, b.calls or -1
        if callsA == callsB then return a.name < b.name end
        return callsA > callsB
    end)
    return { withoutSpec = withoutSpec, neverCalled = neverCalled, notWatched = notWatched }
end

return Gaps
