local Runner = require("../running/runner")

local WeakTests = {}

local MAX_CHANGES = 50

local CHANGES = {
    { find = "([%w%)%]%s])<=([%s%w%(])", put = "%1<%2" },
    { find = "([%w%)%]%s])>=([%s%w%(])", put = "%1>%2" },
    { find = "([%w%)%]%s])<([%s%w%(])", put = "%1<=%2" },
    { find = "([%w%)%]%s])>([%s%w%(])", put = "%1>=%2" },
    { find = "==", put = "~=" },
    { find = "~=", put = "==" },
    { find = "%f[%w]and%f[%W]", put = "or" },
    { find = "%f[%w]or%f[%W]", put = "and" },
    { find = "%f[%w]true%f[%W]", put = "false" },
    { find = "%f[%w]false%f[%W]", put = "true" },
    { find = " %+ ", put = " - " },
    { find = " %- ", put = " + " },
    { find = " %* ", put = " / " },
}

local function isCode(line)
    return not line:match("^%s*%-%-") and not line:find("require(", 1, true)
end

function WeakTests.changesOf(source)
    local lines = string.split(source, "\n")
    local changes = {}
    for number, line in ipairs(lines) do
        for _, change in ipairs(CHANGES) do
            if #changes == MAX_CHANGES then return changes end
            local changed, count = line:gsub(change.find, change.put, 1)
            if count > 0 and isCode(line) then
                local copy = table.clone(lines)
                copy[number] = changed
                table.insert(changes, {
                    source = table.concat(copy, "\n"),
                    text = ("line %d: %s  ->  %s"):format(number, line:match("^%s*(.-)%s*$"), changed:match("^%s*(.-)%s*$")),
                })
            end
        end
    end
    return changes
end

local PATH_STARTS = {
    ["."] = function(from) return from.Parent end,
    [".."] = function(from) return from.Parent.Parent end,
    ["@self"] = function(from) return from end,
    ["@game"] = function() return game end,
}

local function moduleAt(from, path)
    local parts = string.split(path, "/")
    local start = PATH_STARTS[parts[1]] or error(("a changed copy cannot follow the path '%s'"):format(path), 0)
    local current = start(from)
    for index = 2, #parts do
        local isUp = parts[index] == ".."
        current = if isUp then current.Parent else current:FindFirstChild(parts[index])
        if not current then error(("there is no '%s' on the path '%s'"):format(parts[index], path), 0) end
    end
    return current
end

function WeakTests.addCopies(parent, target)
    for index, change in ipairs(WeakTests.changesOf(target.Source)) do
        local copy = Instance.new("ModuleScript")
        copy.Name = tostring(index)
        copy.Source = "return function(script, require) " .. change.source:gsub("%f[%w]export%s+type%f[%W]", "type") .. "\nend"
        copy:SetAttribute("text", change.text)
        copy.Parent = parent
    end
end

function WeakTests.copiesIn(parent, target)
    local function requireFrom(wanted)
        return require(if type(wanted) == "string" then moduleAt(target, wanted) else wanted)
    end
    local changes = {}
    for index = 1, #parent:GetChildren() do
        local copy = parent[tostring(index)]
        changes[index] = { text = copy:GetAttribute("text"), load = function() return require(copy)(target, requireFrom) end }
    end
    return changes
end

local function passesWith(module, changed, specRoot, opts)
    local originals, again = table.clone(module), table.clone(opts)
    again.capturedWarnings = {}
    for key, value in pairs(changed) do rawset(module, key, value) end
    local ok, verdict = pcall(Runner.runAll, specRoot, again)
    for key in pairs(changed) do rawset(module, key, originals[key]) end
    return ok and verdict.ok
end

function WeakTests.run(target, changes, specRoot, opts)
    if type(target.module) ~= "table" or table.isfrozen(target.module) then
        error(target.name .. " returns a frozen table or no table, so a changed copy cannot stand in for it", 0)
    end
    local verdict = Runner.runAll(specRoot, opts)
    if not verdict.ok then return verdict end
    local tried, unnoticed = 0, {}
    for _, change in ipairs(changes) do
        local loads, changed = pcall(change.load)
        if loads and type(changed) == "table" then
            tried += 1
            if passesWith(target.module, changed, specRoot, opts) then table.insert(unnoticed, target.name .. ", " .. change.text) end
        end
    end
    verdict.weakTests = { tried = tried, unnoticed = unnoticed }
    return verdict
end

return WeakTests
