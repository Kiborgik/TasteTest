local Context = require("../running/context")
local Format = require("./format")
local Limits = require("./limits")
local Options = require("../running/options")
local placeName = require("./placeName")
local Sight = require("../players/sight")
local Snapshots = require("./snapshots")
local TestInfo = require("../reports/testInfo")
local UiRules = require("../players/uiRules")
local Walk = require("../players/walk")

local OPTIONS = {
    toFollowUiRules = { place = 1, names = UiRules.OPTIONS },
    toBeSeenFrom = { place = 2, names = Sight.OPTIONS },
    toReach = { place = 2, names = Walk.OPTIONS },
    toRunWithin = { place = 2, names = Limits.TIME_OPTIONS },
    toNotGrow = { place = 1, names = Limits.GROWTH_OPTIONS },
}

local MEASURED = {
    toMatchSnapshot = function(actual, name)
        local problem = Context.problem("toMatchSnapshot")
        if problem then return false, problem, true end
        local ctx = Context.current()
        ctx.snapshotCount = (ctx.snapshotCount or 0) + 1
        local key = ("%s #%s"):format(ctx.test.id, tostring(name or ctx.snapshotCount))
        return Snapshots.check(ctx.snapshots, key, Format.full(actual))
    end,
    toFollowUiRules = function(actual, opts)
        local unknown = UiRules.unknownRule(opts)
        if unknown then return false, unknown, true end
        local problems = UiRules.problems(actual, opts)
        return #problems == 0, function() return "the screen breaks these rules:\n" .. table.concat(problems, "\n") end
    end,
    toBeSeenFrom = function(actual, camera, opts)
        local problem = Sight.problem(actual, camera, opts)
        return problem == nil, function() return ("%s cannot be seen: %s"):format(placeName(actual), tostring(problem)) end
    end,
    toReach = function(actual, target, opts)
        local problem, seconds = Walk.to(actual, target, opts)
        return problem == nil, function() return problem or ("got there in %.1f s"):format(seconds) end
    end,
    toRunWithin = function(actual, limitMs, opts)
        if type(actual) ~= "function" or type(limitMs) ~= "number" then
            return false, "toRunWithin requires a function and a number of milliseconds", true
        end
        local result = Limits.time(actual, opts or {})
        local text = ("took %.3f ms (middle of %d runs), the limit is %.3f ms"):format(result.middleMs, result.runs, limitMs)
        if result.middleMs > limitMs and result.busy then
            TestInfo.cannotMeasure(("%s, but the PC was busy: the same fixed loop took %.2f ms at best and %.2f ms on average"):format(
                text, result.fastestLoopMs, result.averageLoopMs))
        end
        return result.middleMs <= limitMs, text
    end,
    toNotGrow = function(actual, opts)
        if type(actual) ~= "function" then return false, "toNotGrow requires a function to repeat", true end
        local problem = Limits.growthProblem(actual, opts)
        return problem == nil, problem or "nothing kept growing"
    end,
}

local function withOptions(name, matcher)
    local taken = OPTIONS[name]
    if not taken then return matcher end
    return function(actual, ...)
        local problem = Options.problem(name, (select(taken.place, ...)), taken.names)
        if problem then return false, problem, true end
        return matcher(actual, ...)
    end
end

local GameMatchers = {}
for name, matcher in pairs(MEASURED) do GameMatchers[name] = withOptions(name, matcher) end

return GameMatchers
