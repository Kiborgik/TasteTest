local setOf = require("./setOf")

local Select = {}

local function dotted(file)
    local withoutEnding = string.gsub(file or "", "%.luau$", "")
    return "." .. string.gsub(withoutEnding, "[/\\]", ".")
end

local function isFile(file, wanted)
    local name = dotted(wanted)
    return string.sub(dotted(file), -#name) == name
end

local function isAnyFile(file, wanted)
    for _, name in ipairs(wanted) do
        if isFile(file, name) then return true end
    end
    return false
end

local RULES = {
    {
        reason = "skip",
        drops = function(test, scope) return scope.skip or test.skip end,
    },
    {
        reason = "only",
        drops = function(test, scope, choice) return choice.hasOnly and not (scope.only or test.only) end,
    },
    {
        reason = "needs real players",
        drops = function(test, _, choice) return test.needsReal and not choice.realPlayers end,
    },
    {
        reason = "runs without real players",
        drops = function(test, _, choice) return choice.realPlayers and not test.players end,
    },
    {
        reason = "only simulated",
        drops = function(test, _, choice) return choice.realPlayers and test.onlySimulated end,
    },
    {
        reason = "needs a different number of players",
        drops = function(test, _, choice) return choice.realPlayers and test.players ~= choice.realPlayers.count end,
    },
    {
        reason = "shard",
        drops = function(test, _, choice)
            local shard = choice.shard
            return shard ~= nil and choice.fileNumber(test.file) % shard.count ~= shard.index % shard.count
        end,
    },
    {
        reason = "file",
        drops = function(test, _, choice) return choice.files ~= nil and not isAnyFile(test.file, choice.files) end,
    },
    {
        reason = "ids",
        drops = function(test, _, choice) return choice.ids ~= nil and not choice.ids[test.id] end,
    },
    {
        reason = "filter",
        drops = function(test, _, choice) return choice.filter ~= nil and not choice.filter(test.path) end,
    },
}

local function reasonToSkip(test, scope, choice)
    for _, rule in ipairs(RULES) do
        if rule.drops(test, scope, choice) then return rule.reason end
    end
    return nil
end

local function joined(parentPath, name)
    if parentPath == nil then return name end
    return parentPath .. " > " .. name
end

local function fileCounter()
    local numbers, count = {}, 0
    return function(file)
        local key = file or ""
        if not numbers[key] then
            count += 1
            numbers[key] = count
        end
        return numbers[key]
    end
end

local function checkShard(shard)
    if shard == nil then return end
    local valid = type(shard) == "table" and type(shard.index) == "number" and type(shard.count) == "number"
        and shard.index >= 1 and shard.index <= shard.count
    if not valid then error("opts.shard must look like { index = 1, count = 4 }", 0) end
end

local function claimId(test, choice)
    test.id = test.id or test.path
    if test.placeholderError ~= nil then return end
    local owner = choice.idOwners[test.id]
    if not owner then
        choice.idOwners[test.id] = test
    elseif owner.path == test.path then
        table.insert(choice.duplicates, ("two tests are called '%s', in %s and in %s; give one of them another name or an id"):format(
            test.path, tostring(owner.file), tostring(test.file)))
    else
        table.insert(choice.duplicates, ("test ID '%s' is used by '%s' and '%s'"):format(test.id, owner.path, test.path))
    end
end

local function markNode(node, scope, choice)
    node.path = scope.path
    node.skip = scope.skip
    for _, item in ipairs(node.items) do
        if item.kind == "describe" then
            markNode(item, {
                path = joined(scope.path, item.name),
                skip = scope.skip or item.skip,
                only = scope.only or item.only,
            }, choice)
        else
            choice.testCount += 1
            item.number = choice.testCount
            item.path = joined(scope.path, item.name)
            claimId(item, choice)
            table.insert(choice.tests, item)
            if item.placeholderError == nil then item.skipReason = reasonToSkip(item, scope, choice) end
        end
    end
end

local CHOSEN = {
    {
        option = "files", problem = "no test comes from a file named '%s'",
        matches = function(test, value) return isFile(test.file, value) end,
    },
    {
        option = "ids", problem = "no test has the ID '%s'",
        matches = function(test, value) return test.id == value end,
    },
}

local function unknownChoices(opts, tests)
    local problems = {}
    for _, row in ipairs(CHOSEN) do
        for _, value in ipairs(opts[row.option] or {}) do
            local found = false
            for _, test in ipairs(tests) do found = found or row.matches(test, value) end
            if not found then table.insert(problems, row.problem:format(value)) end
        end
    end
    return problems
end

function Select.mark(run, opts)
    checkShard(opts.shard)
    local choice = {
        hasOnly = run.hasOnly,
        filter = opts.filter,
        ids = setOf(opts.ids),
        files = opts.files,
        shard = opts.shard,
        realPlayers = opts.realPlayers,
        fileNumber = fileCounter(),
        idOwners = {},
        tests = {},
        duplicates = {},
        testCount = 0,
    }
    markNode(run.root, { path = nil, skip = false, only = false }, choice)
    return { count = choice.testCount, duplicates = choice.duplicates, unknown = unknownChoices(opts, choice.tests) }
end

return Select
