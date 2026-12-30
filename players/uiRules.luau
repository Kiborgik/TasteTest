local Format = require("../checks/format")
local GuiPress = require("./guiPress")
local placeName = require("../checks/placeName")
local setOf = require("../running/setOf")

local UiRules = { OPTIONS = { "minTap", "tolerance", "longerText", "skip", "except" } }

local DEFAULTS = { minTap = 44, tolerance = 1, skip = {}, except = {} }

local function edges(object)
    return object.AbsolutePosition, object.AbsolutePosition + object.AbsoluteSize
end

local function forEachObject(problemOf)
    return function(objects, options)
        local problems = {}
        for _, object in ipairs(objects) do
            local problem = problemOf(object, options)
            if problem then table.insert(problems, placeName(object) .. ": " .. problem) end
        end
        return problems
    end
end

local function overlapPx(a, b)
    local aFirst, aLast = edges(a)
    local bFirst, bLast = edges(b)
    return math.min(math.min(aLast.X, bLast.X) - math.max(aFirst.X, bFirst.X), math.min(aLast.Y, bLast.Y) - math.max(aFirst.Y, bFirst.Y))
end

local function overlapProblems(objects, options)
    local buttons, problems = {}, {}
    for _, object in ipairs(objects) do
        if object:IsA("GuiButton") then table.insert(buttons, object) end
    end
    for index, button in ipairs(buttons) do
        for otherIndex = index + 1, #buttons do
            local other = buttons[otherIndex]
            local related = button:IsDescendantOf(other) or other:IsDescendantOf(button)
            local overlap = overlapPx(button, other)
            if not related and overlap > options.tolerance then
                table.insert(problems, ("%s and %s share %.0f px"):format(placeName(button), placeName(other), overlap))
            end
        end
    end
    return problems
end

local RULES = {
    {
        name = "onScreen",
        problems = forEachObject(function(object, options)
            if object:FindFirstAncestorWhichIsA("ScrollingFrame") then return nil end
            local layer = object:FindFirstAncestorWhichIsA("LayerCollector")
            if not layer then return nil end
            local topLeft, bottomRight = edges(object)
            local first = topLeft - layer.AbsolutePosition
            local last = layer.AbsolutePosition + layer.AbsoluteSize - bottomRight
            local outside = -math.min(first.X, first.Y, last.X, last.Y)
            if outside <= options.tolerance then return nil end
            return ("%.0f px are off screen"):format(outside)
        end),
    },
    {
        name = "tapSize",
        problems = forEachObject(function(object, options)
            local smallest = math.min(object.AbsoluteSize.X, object.AbsoluteSize.Y)
            if not object:IsA("GuiButton") or smallest >= options.minTap then return nil end
            return ("%.0f px to tap, the least is %d"):format(smallest, options.minTap)
        end),
    },
    {
        name = "textFits",
        problems = forEachObject(function(object)
            if not GuiPress.isText(object) or object.TextFits then return nil end
            return ("the text is cut off: %q"):format(object.Text)
        end),
    },
    {
        name = "gamepad",
        problems = forEachObject(function(object)
            if not object:IsA("GuiButton") or object.Selectable then return nil end
            return "a gamepad cannot reach it"
        end),
    },
    { name = "overlap", problems = overlapProblems },
}

function UiRules.unknownRule(opts)
    local known, names = {}, {}
    for index, rule in ipairs(RULES) do
        known[rule.name], names[index] = true, rule.name
    end
    local wanted = table.clone(opts and opts.skip or {})
    for _, name in ipairs(Format.sortedKeys(opts and opts.except or {})) do table.insert(wanted, name) end
    for _, name in ipairs(wanted) do
        if not known[name] then return ("there is no screen rule '%s'; use: %s"):format(tostring(name), table.concat(names, ", ")) end
    end
    return nil
end

local function shownObjects(root)
    local objects = {}
    for _, object in ipairs(root:GetDescendants()) do
        if object:IsA("GuiObject") and not GuiPress.hiddenProblem(object) then table.insert(objects, object) end
    end
    return objects
end

local function withLongerText(objects, factor, check)
    if not factor then return check() end
    local originals = {}
    for _, object in ipairs(objects) do
        if GuiPress.isText(object) and object.Text ~= "" then
            originals[object] = object.Text
            local extra = math.ceil(utf8.len(object.Text) * (factor - 1))
            object.Text ..= " " .. string.rep("m", extra)
        end
    end
    task.wait()
    task.wait()
    local ok, result = pcall(check)
    for object, text in pairs(originals) do object.Text = text end
    if not ok then error(result, 0) end
    return result
end

function UiRules.problems(root, opts)
    local options = table.clone(DEFAULTS)
    for name, value in pairs(opts or {}) do options[name] = value end
    local skipped, exceptions = setOf(options.skip), {}
    for rule, names in pairs(options.except) do exceptions[rule] = setOf(names) end
    local function applies(rule, object)
        return not skipped[rule] and not (exceptions[rule] and exceptions[rule][object.Name])
    end
    local objects = shownObjects(root)
    if #objects == 0 then return { ("nothing in %s is shown, so there is nothing to check"):format(placeName(root)) } end
    return withLongerText(objects, options.longerText, function()
        local problems = {}
        for _, rule in ipairs(RULES) do
            local checked = {}
            for _, object in ipairs(objects) do
                if applies(rule.name, object) then table.insert(checked, object) end
            end
            for _, problem in ipairs(rule.problems(checked, options)) do table.insert(problems, rule.name .. ": " .. problem) end
        end
        return problems
    end)
end

return UiRules
