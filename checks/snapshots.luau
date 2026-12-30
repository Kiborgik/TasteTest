local Format = require("./format")

local Snapshots = { MODULE_NAME = "TasteTestSnapshots" }

local function firstDifferentLine(saved, now)
    local savedLines, nowLines = string.split(saved, "\n"), string.split(now, "\n")
    for index = 1, math.max(#savedLines, #nowLines) do
        if savedLines[index] ~= nowLines[index] then
            return ("line %d was %s and is now %s"):format(index, savedLines[index] or "missing", nowLines[index] or "missing")
        end
    end
    return "they differ"
end

function Snapshots.new(saved, opts)
    return { saved = saved or {}, update = opts.updateSnapshots == true, ci = opts.ci == true, new = {}, changed = {} }
end

function Snapshots.check(snapshots, key, text)
    local saved = snapshots.saved[key]
    if saved == text then return true, nil end
    if saved == nil then
        if snapshots.ci then return false, "there is no saved snapshot; run the test once outside CI and save it" end
        snapshots.new[key] = text
        return true, nil
    end
    if snapshots.update then
        snapshots.changed[key] = text
        return true, nil
    end
    return false, "the snapshot changed: " .. firstDifferentLine(saved, text)
end

function Snapshots.merged(saved, result)
    local all = table.clone(saved or {})
    for _, group in ipairs({ result.new, result.changed }) do
        for key, text in pairs(group) do all[key] = text end
    end
    return all
end

function Snapshots.source(all)
    local lines = { "return {" }
    for _, key in ipairs(Format.sortedKeys(all)) do table.insert(lines, ("\t[%q] = %q,"):format(key, all[key])) end
    table.insert(lines, "}")
    return table.concat(lines, "\n") .. "\n"
end

function Snapshots.load(specRoot)
    if type(specRoot) ~= "userdata" then return nil end
    local module = specRoot:FindFirstChild(Snapshots.MODULE_NAME)
    return if module then require(module:Clone()) else nil
end

function Snapshots.save(specRoot, result)
    local module = specRoot:FindFirstChild(Snapshots.MODULE_NAME)
    local all = Snapshots.merged(Snapshots.load(specRoot), result)
    if not module then
        module = Instance.new("ModuleScript")
        module.Name = Snapshots.MODULE_NAME
        module.Parent = specRoot
    end
    module.Source = Snapshots.source(all)
end

return Snapshots
