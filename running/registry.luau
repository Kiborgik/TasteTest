local Executor = require("./executor")
local Options = require("./options")
local ordered = require("./ordered")

local Registry = {
    TEST_OPTIONS = { "timeout", "id", "checks", "check", "leftovers", "expectedErrors" },
}

local MODIFIERS = {
    skip = { skip = true },
    only = { only = true },
    failing = { failing = true },
}
local HOOKS = { "beforeAll", "afterAll", "beforeEach", "afterEach" }

local active = nil

local function collectingRun(apiName)
    if active then return active end
    return nil, apiName .. " can only be called while specs are collected, inside a spec's returned function or a describe() block"
end

local function argumentProblem(apiName, name, fn)
    if type(name) ~= "string" then return apiName .. " requires a string name, got " .. type(name) end
    if type(fn) ~= "function" then return apiName .. " requires a function, got " .. type(fn) end
    return nil
end

local function flagsFor(kind, modifier, userOpts)
    local problem = Options.problem(kind.name, userOpts, kind.options)
    if problem then error(problem, 3) end
    local flags = Options.pick(userOpts or {}, kind.options)
    for name, value in pairs(modifier and MODIFIERS[modifier] or {}) do flags[name] = value end
    return flags
end

local function newDescribe(run, name, flags)
    return {
        kind = "describe",
        name = name,
        file = run.currentFile,
        beforeAll = {}, afterAll = {}, beforeEach = {}, afterEach = {},
        items = {},
        skip = flags.skip == true,
        only = flags.only == true,
    }
end

local function placeholderTest(run, name, err, moduleName)
    return {
        kind = "test",
        name = name,
        file = run.currentFile,
        placeholderError = tostring(err),
        moduleName = moduleName,
    }
end

local function addWarning(run, message)
    table.insert(run.warnings, message)
end

local function addDescribe(name, fn, flags, level)
    local run, closed = collectingRun("describe")
    if not run then error(closed, level) end
    local problem = argumentProblem("describe", name, fn)
    if problem then error(problem, level) end
    local node = newDescribe(run, name, flags)
    local hadOnly = run.hasOnly
    if node.only then run.hasOnly = true end
    table.insert(run.stack[#run.stack].items, node)
    table.insert(run.stack, node)
    local ok, err = pcall(fn)
    table.remove(run.stack)
    if not ok then
        run.hasOnly = hadOnly
        node.beforeAll, node.afterAll, node.beforeEach, node.afterEach = {}, {}, {}, {}
        node.items = { placeholderTest(run, "(describe '" .. name .. "' errored during registration)", err) }
    end
end

function Registry.addTest(name, fn, flags, level)
    local run, closed = collectingRun("it")
    if not run then error(closed, level) end
    local problem = argumentProblem("it", name, fn)
    if problem then error(problem, level) end
    if flags.failing and type(flags.check) ~= "string" then
        error("it.failing needs { check = \"name\" }, the name of the expect.named check that fails today", level)
    end
    if flags.only then run.hasOnly = true end
    local test = table.clone(flags)
    test.kind = "test"
    test.name = name
    test.fn = fn
    test.file = run.currentFile
    table.insert(run.stack[#run.stack].items, test)
end

local function classifyRow(row)
    local hasNumeric, hasStringKey = false, false
    for k in pairs(row) do
        if type(k) == "number" and k >= 1 and k % 1 == 0 then
            hasNumeric = true
        elseif type(k) == "string" then
            hasStringKey = true
        end
    end
    if hasNumeric and hasStringKey then return "mixed" end
    if hasNumeric then return "array" end
    if next(row) == nil then return "empty" end
    return "dict"
end

local function rowShape(rows)
    local kind
    for i, row in ipairs(rows) do
        if type(row) ~= "table" then
            return nil, "each: row " .. i .. " is " .. type(row) .. ", expected table"
        end
        local rowKind = classifyRow(row)
        if rowKind == "mixed" then
            return nil, ("each: row %d has both numerical and string keys; pick one shape (array OR dict)"):format(i)
        end
        if rowKind == "empty" then rowKind = "array" end
        if kind == nil then
            kind = rowKind
        elseif rowKind ~= kind then
            return nil, ("each: rows must all be arrays or all be dicts; row %d is %s, row 1 is %s"):format(i, rowKind, kind)
        end
    end
    return kind ~= "dict"
end

local function eachBind(rows, kind)
    local isArray, shapeProblem = rowShape(rows)
    if shapeProblem then error(shapeProblem, 3) end
    local pattern = isArray and "%$(%d+)" or "%$([%w_]+)"

    local function bind(nameFmt, fn, flags)
        if type(nameFmt) ~= "string" then
            error("each: name template must be a string, got " .. type(nameFmt), 3)
        end
        for index, row in ipairs(rows) do
            local rowFlags = flags
            if flags.id then
                rowFlags = table.clone(flags)
                rowFlags.id = ("%s[%d]"):format(flags.id, index)
            end
            local missingTokens
            local name = (nameFmt:gsub(pattern, function(token)
                local value = row[isArray and tonumber(token) or token]
                if value == nil then
                    missingTokens = missingTokens or {}
                    table.insert(missingTokens, "$" .. token)
                    return ""
                end
                return tostring(value)
            end))
            if missingTokens and active then
                addWarning(active, ("it.each: name template '%s' has no value for %s in a row"):format(
                    nameFmt, table.concat(missingTokens, ", ")))
            end
            if isArray then
                local arity = 0
                for k in pairs(row) do
                    if type(k) == "number" and k > arity then arity = k end
                end
                kind.register(name, function() return fn(table.unpack(row, 1, arity)) end, rowFlags, 4)
            else
                kind.register(name, function() return fn(row) end, rowFlags, 4)
            end
        end
    end

    local binder = setmetatable({}, {
        __call = function(_, nameFmt, fn, userOpts) bind(nameFmt, fn, flagsFor(kind, nil, userOpts)) end,
    })
    for _, modifier in ipairs(kind.modifiers) do
        binder[modifier] = function(nameFmt, fn, userOpts) bind(nameFmt, fn, flagsFor(kind, modifier, userOpts)) end
    end
    return binder
end

local function buildApi(kind)
    local api = setmetatable({
        each = function(rows) return eachBind(rows, kind) end,
    }, {
        __call = function(_, name, fn, userOpts) kind.register(name, fn, flagsFor(kind, nil, userOpts), 3) end,
    })
    for _, modifier in ipairs(kind.modifiers) do
        api[modifier] = function(name, fn, userOpts) kind.register(name, fn, flagsFor(kind, modifier, userOpts), 3) end
    end
    return api
end

Registry.describe = buildApi({ name = "describe", options = {}, modifiers = { "skip", "only" }, register = addDescribe })
Registry.it = buildApi({ name = "it", options = Registry.TEST_OPTIONS, modifiers = { "skip", "only", "failing" }, register = Registry.addTest })

for _, hookName in ipairs(HOOKS) do
    Registry[hookName] = function(fn)
        local run, closed = collectingRun(hookName)
        if not run then error(closed, 2) end
        if #run.stack <= 1 then
            error(hookName .. " must be called inside a describe() block; top-level hooks leak across spec files", 2)
        end
        if type(fn) ~= "function" then
            error(hookName .. " requires a function, got " .. type(fn), 2)
        end
        table.insert(run.stack[#run.stack][hookName], fn)
    end
end

local function baseName(path)
    return path:match("([^/]+)$") or path
end

local function addPlaceholder(run, name, err, moduleName)
    table.insert(run.root.items, placeholderTest(run, name, err, moduleName))
end

local function forgetUnfinished(run, kept, hadOnly)
    run.stack, run.hasOnly = { run.root }, hadOnly
    for index = #run.root.items, kept + 1, -1 do table.remove(run.root.items, index) end
end

local function register(run, label, moduleName, fn)
    local kept, hadOnly = #run.root.items, run.hasOnly
    local worked, problem = false, nil
    local finished, stuck = Executor.runFn(function() worked, problem = pcall(fn) end, run.limitSec, run.wait)
    if not finished then
        forgetUnfinished(run, kept, hadOnly)
        problem = stuck
    end
    if not worked then addPlaceholder(run, "(spec registration failed) " .. label, problem, moduleName) end
end

local function load(run, label, moduleName, loader, failurePrefix)
    local loaded = nil
    local ok, problem = Executor.runFn(function() loaded = loader() end, run.limitSec, run.wait)
    if not ok then
        addPlaceholder(run, failurePrefix .. label, problem, moduleName)
    elseif type(loaded) ~= "function" then
        addPlaceholder(run, "(spec did not return function) " .. label,
            "spec module must return a function; got " .. type(loaded), moduleName)
    else
        register(run, label, moduleName, loaded)
    end
end

local function collectEntries(run, entries)
    for i, entry in ipairs(entries) do
        local valid = type(entry) == "table" and type(entry.name) == "string"
            and (type(entry.fn) == "function" or type(entry.load) == "function")
        if not valid then
            addPlaceholder(run, ("(invalid spec entry #%d)"):format(i),
                "expected { name = string, fn = function } or { name = string, load = function }")
        else
            run.currentFile = entry.name
            local moduleName = baseName(entry.name)
            if type(entry.load) == "function" then
                load(run, entry.name, moduleName, entry.load, "(spec load failed) ")
            else
                register(run, entry.name, moduleName, entry.fn)
            end
        end
    end
end

function Registry.isSpec(name) return name:sub(-5) == ".spec" end

local function collectInstances(run, root)
    local modules = {}
    for _, descendant in ipairs(root:GetDescendants()) do
        if descendant:IsA("ModuleScript") and Registry.isSpec(descendant.Name) then table.insert(modules, descendant) end
    end
    for _, module in ipairs(ordered(modules, function(module) return module:GetFullName() end)) do
        run.currentFile = module:GetFullName()
        load(run, module.Name, module.Name, function() return require(module) end, "(spec require failed) ")
    end
end

function Registry.collect(specRoot, limits)
    local root = newDescribe({ currentFile = nil }, nil, {})
    local run = {
        root = root, stack = { root }, hasOnly = false, warnings = {}, currentFile = nil,
        wait = limits.wait, limitSec = limits.limitSec,
    }
    active = run
    local ok, err = pcall(function()
        if type(specRoot) == "table" then
            collectEntries(run, specRoot)
        else
            collectInstances(run, specRoot)
        end
    end)
    active = nil
    run.currentFile = nil
    if not ok then error(err, 0) end
    return run
end

return Registry
