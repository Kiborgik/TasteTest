local Compare = require("./compare")
local Context = require("../running/context")
local Format = require("./format")
local GameMatchers = require("./gameMatchers")
local Like = require("./like")
local Matchers = require("./matchers")
local Options = require("../running/options")
local Record = require("../running/record")
local Waits = require("../running/waits")

local Expect = {}

local RESERVED = { never = true }

local registry, BUILT_IN = {}, {}
for _, group in ipairs({ Matchers, GameMatchers }) do
    for name, matcher in pairs(group) do registry[name], BUILT_IN[name] = matcher, true end
end

local function resolveMessage(msg, name)
    if type(msg) == "function" then msg = msg() end
    if msg == nil then return name end
    return tostring(msg)
end

local function recordedSoftly(ctx, text, soft)
    if ctx and (soft or not Context.ownsRunningThread(ctx)) then
        table.insert(ctx.soft, text)
        return true
    end
    return false
end

local function thrownText(ctx, text, soft)
    if recordedSoftly(ctx, text, soft) then return nil end
    if ctx then table.insert(ctx.thrownChecks, text) end
    return text
end

local chainStates = setmetatable({}, { __mode = "k" })
local chainMeta = {}

local function newChain(actual, isNegated, isSoft, checkName, waiting)
    local chain = setmetatable({}, chainMeta)
    chainStates[chain] = {
        actual = actual, isNegated = isNegated, isSoft = isSoft, checkName = checkName, waiting = waiting,
    }
    return chain
end

local function recordFailure(ctx, checkName, text, soft)
    if checkName then text = ("[%s] %s"):format(checkName, text) end
    if ctx then
        table.insert(ctx.failedChecks, { name = checkName, text = text })
        Record.emit(ctx.record, "checkFailed", { id = ctx.test.id, text = text })
    end
    return thrownText(ctx, text, soft)
end

local function evaluate(state, name, matcherFn, ...)
    local actual = if state.waiting then state.waiting.read() else state.actual
    local ok, msg, misuse = matcherFn(actual, ...)
    if misuse then return false, resolveMessage(msg, name), true end
    if state.isNegated then ok = not ok end
    if ok then return true, nil, false end
    return false, (if state.isNegated then "NOT: " else "") .. resolveMessage(msg, name), false
end

local function evaluateWaiting(ctx, state, name, matcherFn, ...)
    local args = table.pack(...)
    return Waits.run(ctx, state.waiting.mode, state.waiting.opts, function()
        return evaluate(state, name, matcherFn, table.unpack(args, 1, args.n))
    end)
end

function chainMeta.__index(chain, name)
    local state = chainStates[chain]
    if name == "never" then
        if state.isNegated then error("expect(...).never cannot be negated twice", 2) end
        local negated = newChain(state.actual, true, state.isSoft, state.checkName, state.waiting)
        rawset(chain, "never", negated)
        return negated
    end
    local matcherFn = registry[name]
    if type(matcherFn) ~= "function" then
        error(("unknown matcher '%s'"):format(tostring(name)), 2)
    end
    return function(...)
        local ctx = Context.current()
        if ctx then ctx.assertions += 1 end
        local ok, text, misuse
        if state.waiting then
            ok, text, misuse = evaluateWaiting(ctx, state, name, matcherFn, ...)
        else
            ok, text, misuse = evaluate(state, name, matcherFn, ...)
        end
        if ok then return end
        local thrown
        if misuse then
            thrown = thrownText(ctx, text, false)
        else
            thrown = recordFailure(ctx, state.checkName, text, state.isSoft)
        end
        if thrown then error(thrown, 2) end
    end
end

Expect.expect = setmetatable({
    named = function(checkName, actual)
        if type(checkName) ~= "string" then
            error("expect.named requires a name for the check, got " .. type(checkName), 2)
        end
        return newChain(actual, false, false, checkName)
    end,
    soft = function(actual)
        Context.running("expect.soft")
        return newChain(actual, false, true)
    end,
    assertions = function(count)
        local ctx = Context.running("expect.assertions")
        if type(count) ~= "number" or count < 0 or count % 1 ~= 0 then
            error("expect.assertions requires a whole number, got " .. tostring(count), 2)
        end
        ctx.expected = count
    end,
    hasAssertions = function()
        Context.running("expect.hasAssertions").requireAny = true
    end,
}, {
    __call = function(_, actual)
        return newChain(actual, false, false)
    end,
})

for name, make in pairs(Like.makers) do Expect.expect[name] = make end

for _, modeName in ipairs({ "eventually", "always" }) do
    Expect.expect[modeName] = function(checkName, read, opts)
        opts = opts or {}
        local owner = "expect." .. modeName
        Context.running(owner)
        if type(checkName) ~= "string" or type(read) ~= "function" then
            error(owner .. " requires a name and a function that reads the value", 2)
        end
        local problem = Waits.problemWith(owner, modeName, opts)
        if problem then error(problem, 2) end
        return newChain(nil, false, false, checkName, { mode = modeName, read = read, opts = opts })
    end
end

function Expect.assert(value, message, ...)
    local ctx = Context.current()
    if ctx then ctx.assertions += 1 end
    if value then return value, message, ... end
    local text = if message == nil then "assertion failed!" else Format.error(message)
    local thrown = recordFailure(ctx, nil, text, false)
    if thrown then error(thrown, 2) end
    return value, message, ...
end

function Expect.judge(ctx, checkName, ok, text)
    ctx.assertions += 1
    if ok then return nil end
    return recordFailure(ctx, checkName, text, false)
end

function Expect.addMatcher(name, fn, opts)
    if type(name) ~= "string" or type(fn) ~= "function" then
        error("addMatcher(name: string, fn: function, opts: { override: boolean }?)", 2)
    end
    local problem = Options.problem("addMatcher", opts, { "override" })
    if problem then error(problem, 2) end
    if RESERVED[name] then
        error(("addMatcher: '%s' is reserved"):format(name), 2)
    end
    if BUILT_IN[name] and not (opts and opts.override == true) then
        error(("addMatcher: '%s' is a built-in matcher; pass { override = true } to replace it"):format(name), 2)
    end
    registry[name] = fn
end

function Expect._evaluate(name, actual, ...)
    local matcherFn = registry[name]
    if type(matcherFn) ~= "function" then
        error(("unknown matcher '%s'"):format(tostring(name)), 2)
    end
    local ok, msg, misuse = matcherFn(actual, ...)
    return ok == true, misuse == true, resolveMessage(msg, name)
end

Expect.utils = table.freeze({
    equals = Compare.equals,
    diff = Compare.difference,
    format = Format.value,
    formatError = Format.error,
})

return Expect