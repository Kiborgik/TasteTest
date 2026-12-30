local Options = require("./options")
local RealTime = require("./realTime")

local Waits = {}

Waits.FRAME_SECONDS = 1 / 60

local DEFAULT_WITHIN_SEC = 5
local SPARE_SEC = 0.1

local MODES = {
    eventually = {
        options = { "within", "clock" },
        stopsWhen = true,
        limit = function(ctx, opts)
            if opts.within then return opts.within end
            return if opts.clock then DEFAULT_WITHIN_SEC else math.min(DEFAULT_WITHIN_SEC, Waits.secondsLeft(ctx))
        end,
        explain = function(text, seconds) return ("waited %.2fs: %s"):format(seconds, text) end,
    },
    always = {
        options = { "during", "clock" },
        stopsWhen = false,
        limit = function(_, opts) return opts.during end,
        explain = function(text, seconds) return ("stopped being true after %.2fs: %s"):format(seconds, text) end,
    },
}

function Waits.secondsLeft(ctx) return math.max(ctx.deadline - RealTime.clock() - SPARE_SEC, 0) end

local function timeSource(ctx, opts)
    if opts.clock then return opts.clock.now, opts.clock.advance end
    return RealTime.clock, ctx.wait
end

function Waits.problemWith(owner, modeName, opts)
    local problem = Options.problem(owner, opts, MODES[modeName].options)
    if problem then return problem end
    if modeName == "always" and type(opts.during) ~= "number" then return owner .. " needs { during = seconds }" end
    return nil
end

function Waits.poll(check, limitSec)
    local endsAt = RealTime.clock() + limitSec
    while not check() do
        if RealTime.clock() >= endsAt then return false end
        task.wait()
    end
    return true
end

function Waits.run(ctx, modeName, opts, attempt)
    local mode = MODES[modeName]
    local now, pause = timeSource(ctx, opts)
    local startedAt = now()
    local endsAt = startedAt + mode.limit(ctx, opts)
    local isLast = false
    while true do
        local ok, text, misuse = attempt()
        if misuse then return false, text, true end
        local left = endsAt - now()
        if ok == mode.stopsWhen or isLast or left <= 0 then
            return ok, if ok then nil else mode.explain(text, now() - startedAt), false
        end
        if not pause then return false, "no scheduler to wait with; pass { clock = ... } or opts.wait to runAll", true end
        isLast = left <= Waits.FRAME_SECONDS
        pause(math.min(Waits.FRAME_SECONDS, left))
    end
end

return Waits
