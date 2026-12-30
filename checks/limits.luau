local RealTime = require("../running/realTime")

local Limits = {
    TIME_OPTIONS = { "runs", "now" },
    GROWTH_OPTIONS = { "times", "memoryKb", "objects" },
}

local DEFAULT_RUNS = 50
local WARM_UP_RUNS = 10
local LOOP_LENGTH = 200000
local FIXED_LOOPS = 5
local BUSY_RATIO = 1.5
local ROUNDS = 6
local CLEAN_UPS = 3
local MAX_CLEAN_UP_STEPS = 100000
local CLEAN_UP_STEP_LENGTH = 1000
local DEFAULT_TIMES = 100
local DEFAULT_ALLOWANCE = { memoryKb = 64, objects = 10 }

local function newWitness() return setmetatable({ {} }, { __mode = "v" }) end

local function usedMemoryKb()
    local lowest = math.huge
    for _ = 1, CLEAN_UPS do
        local witness = newWitness()
        lowest = math.huge
        for _ = 1, MAX_CLEAN_UP_STEPS do
            if witness[1] == nil then break end
            table.create(CLEAN_UP_STEP_LENGTH, 0)
            lowest = math.min(lowest, gcinfo())
        end
    end
    return lowest
end

local METERS = {
    { name = "memoryKb", text = "script memory grew by %.0f KB, allowed is %.0f", read = usedMemoryKb },
    {
        name = "objects",
        text = "the number of objects grew by %.0f, allowed is %.0f",
        read = function() return if type(game) == "userdata" then game:GetService("Stats").InstanceCount else 0 end,
    },
}

local function timed(fn, now)
    local startedAt = now()
    fn()
    return (now() - startedAt) * 1000
end

local function fixedLoop()
    local total = 0
    for index = 1, LOOP_LENGTH do total += index % 7 end
    return total
end

local function middleOf(values)
    table.sort(values)
    return values[math.ceil(#values / 2)]
end

function Limits.time(fn, opts)
    local runs, now = opts.runs or DEFAULT_RUNS, opts.now or RealTime.clock
    local times, loopsMs, fastestLoopMs = {}, 0, math.huge
    local function timeLoops()
        for _ = 1, FIXED_LOOPS do
            local loopMs = timed(fixedLoop, now)
            loopsMs += loopMs
            fastestLoopMs = math.min(fastestLoopMs, loopMs)
        end
    end
    timeLoops()
    for index = 1, runs do times[index] = timed(fn, now) end
    timeLoops()
    local averageLoopMs = loopsMs / (2 * FIXED_LOOPS)
    return {
        middleMs = middleOf(times),
        runs = runs,
        averageLoopMs = averageLoopMs,
        fastestLoopMs = fastestLoopMs,
        busy = averageLoopMs > fastestLoopMs * BUSY_RATIO,
    }
end

local function keepsGrowing(samples)
    for index = 2, #samples do
        if samples[index] <= samples[index - 1] then return false end
    end
    return true
end

function Limits.growthProblem(fn, opts)
    opts = opts or {}
    local perRound = math.ceil((opts.times or DEFAULT_TIMES) / ROUNDS)
    local samples = {}
    for _, meter in ipairs(METERS) do samples[meter.name] = {} end
    local function readAll()
        for _, meter in ipairs(METERS) do table.insert(samples[meter.name], meter.read()) end
    end
    for _ = 1, WARM_UP_RUNS do fn() end
    readAll()
    for _ = 1, ROUNDS do
        for _ = 1, perRound do fn() end
        readAll()
    end
    for _, meter in ipairs(METERS) do
        local values = samples[meter.name]
        local grown = values[#values] - values[1]
        local allowed = opts[meter.name] or DEFAULT_ALLOWANCE[meter.name]
        if grown > allowed and keepsGrowing(values) then return meter.text:format(grown, allowed) end
    end
    return nil
end

return Limits
