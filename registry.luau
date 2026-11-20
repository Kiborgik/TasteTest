local Registry = {}

local MODIFIERS = {
    skip = { skip = true },
    only = { only = true },
    failing = { failing = true },
}
local TEST_MODIFIERS = { "skip", "only", "failing" }
local DESCRIBE_MODIFIERS = { "skip", "only" }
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

local function flagsFor(modifier, userOpts)
    local flags = table.clone(modifier and MODIFIERS[modifier] or {})
    flags.timeout = userOpts and userOpts.timeout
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

local function addTest(name, fn, flags, level)
    local run, closed = collectingRun("it")
    if not run then error(closed, level) end
    local problem = argumentProblem("it", name, fn)
    if problem then error(problem, level) end
    if flags.only then run.hasOnly = true end
    table.insert(run.stack[#run.stack].items, {
        kind = "test",
        name = name,
        fn = fn,
        file = run.currentFile,
        skip = flags.skip == true,
        only = flags.only == true,
        failing = flags.failing == true,
        timeout = flags.timeout,
    })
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
            return nil, ("each: row %d has both numerical and string keys — pick one shape (array OR dict)"):format(i)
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

local function eachBind(rows, register, modifierNames)
    local isArray, shapeProblem = rowShape(rows)
    if shapeProblem then error(shapeProblem, 3) end
    local pattern = isArray and "%$(%d+)" or "%$([%w_]+)"

    local function bind(nameFmt, fn, flags)
        if type(nameFmt) ~= "string" then
            error("each: name template must be a string, got " .. type(nameFmt), 3)
        end
        for _, row in ipairs(rows) do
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
                register(name, function() return fn(table.unpack(row, 1, arity)) end, flags, 4)
            else
                register(name, function() return fn(row) end, flags, 4)
            end
        end
    end

    local binder = setmetatable({}, {
        __call = function(_, nameFmt, fn, userOpts) bind(nameFmt, fn, flagsFor(nil, userOpts)) end,
    })
    for _, modifier in ipairs(modifierNames) do
        binder[modifier] = function(nameFmt, fn, userOpts) bind(nameFmt, fn, flagsFor(modifier, userOpts)) end
    end
    return binder
end

local function buildApi(register, modifierNames)
    local api = setmetatable({
        each = function(rows) return eachBind(rows, register, modifierNames) end,
    }, {
        __call = function(_, name, fn, userOpts) register(name, fn, flagsFor(nil, userOpts), 3) end,
    })
    for _, modifier in ipairs(modifierNames) do
        api[modifier] = function(name, fn, userOpts) register(name, fn, flagsFor(modifier, userOpts), 3) end
    end
    return api
end

Registry.describe = buildApi(addDescribe, DESCRIBE_MODIFIERS)
Registry.it = buildApi(addTest, TEST_MODIFIERS)

for _, hookName in ipairs(HOOKS) do
    Registry[hookName] = function(fn)
        local run, closed = collectingRun(hookName)
        if not run then error(closed, 2) end
        if #run.stack <= 1 then
            error(hookName .. " must be called inside a describe() block — top-level hooks leak across spec files", 2)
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

local function register(run, label, moduleName, fn)
    local ok, err = pcall(fn)
    if not ok then addPlaceholder(run, "(spec registration failed) " .. label, err, moduleName) end
end

local function registerLoaded(run, label, moduleName, okLoad, loaded, failurePrefix)
    if not okLoad then
        addPlaceholder(run, failurePrefix .. label, loaded, moduleName)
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
                local okLoad, loaded = pcall(entry.load)
                registerLoaded(run, entry.name, moduleName, okLoad, loaded, "(spec load failed) ")
            else
                register(run, entry.name, moduleName, entry.fn)
            end
        end
    end
end

local function collectInstances(run, root)
    for _, descendant in ipairs(root:GetDescendants()) do
        if descendant:IsA("ModuleScript") and descendant.Name:sub(-5) == ".spec" then
            run.currentFile = descendant:GetFullName()
            local okRequire, loaded = pcall(require, descendant)
            registerLoaded(run, descendant.Name, descendant.Name, okRequire, loaded, "(spec require failed) ")
        end
    end
end

function Registry.collect(specRoot)
    local root = newDescribe({ currentFile = nil }, nil, {})
    local run = { root = root, stack = { root }, hasOnly = false, warnings = {}, currentFile = nil }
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
