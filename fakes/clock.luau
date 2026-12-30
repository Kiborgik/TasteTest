local Context = require("../running/context")
local Options = require("../running/options")
local RealTime = require("../running/realTime")
local Scheduler = require("./scheduler")
local Swap = require("./swap")
local Threads = require("../running/threads")
local Waits = require("../running/waits")

local Clock = {}

local DEFAULT_EPOCH = 1700000000
local OPTIONS = { "at", "epoch", "pick" }

local function calledFrom(what)
    local source, line = debug.info(3, "sl")
    return ("%s from %s:%d"):format(what, tostring(source), line or 0)
end

local function falling(fields, original)
    return setmetatable(fields, { __index = original })
end

local function globalsFor(clock)
    local fakes = {
        task = falling({
            wait = clock.wait, spawn = clock.spawn, defer = clock.defer, delay = clock.delay, cancel = clock.cancel,
        }, task),
        os = falling({
            clock = clock.now,
            time = function(parts) return if parts then RealTime.time(parts) else clock.time() end,
            date = function(format, at) return RealTime.date(format, at or clock.time()) end,
        }, os),
        time = clock.now,
        tick = function() return clock.epoch + clock.now() end,
        wait = clock.wait,
        spawn = function(fn) clock.defer(fn) end,
        delay = function(seconds, fn) clock.delay(seconds, fn) end,
    }
    if DateTime then
        fakes.DateTime = falling({
            now = function() return DateTime.fromUnixTimestampMillis(math.floor((clock.epoch + clock.now()) * 1000)) end,
        }, DateTime)
    end
    return fakes
end

local function isLuauFunction(value)
    return type(value) == "function" and debug.info(value, "s") ~= "[C]"
end

local function globalTablesOf(target)
    local owner = nil
    if type(target) == "userdata" then
        owner = target
        target = require(target)
    end
    local values = if type(target) == "table" then target else { target }
    local tables = {}
    for _, value in pairs(values) do
        if isLuauFunction(value) then
            local globals = getfenv(value)
            if owner == nil or globals.script == owner then tables[globals] = true end
        end
    end
    return tables
end

function Clock.new(opts)
    local ctx = Context.running("clock")
    local problem = Options.problem("clock", opts, OPTIONS)
    if problem then error(problem, 2) end
    opts = opts or {}
    local scheduler = Scheduler.new(opts.at or 0, opts.pick)
    local waiting = {}
    local clock = { epoch = opts.epoch or DEFAULT_EPOCH, pick = opts.pick }

    local function schedule(thread, seconds, label, ...)
        local args = table.pack(...)
        waiting[thread] = Scheduler.add(scheduler, seconds, label, function()
            waiting[thread] = nil
            Threads.resume(ctx, thread, table.unpack(args, 1, args.n))
        end)
        return thread
    end

    function clock.now() return scheduler.now end
    function clock.time() return math.floor(clock.epoch + scheduler.now) end
    function clock.advance(seconds) Scheduler.advance(scheduler, seconds or 0) end
    function clock.pending() return #scheduler.entries end
    function clock.order() return table.clone(scheduler.order) end

    function clock.after(seconds, label, run) return Scheduler.add(scheduler, seconds, label, run) end

    function clock.wait(seconds)
        local duration = math.max(seconds or 0, Waits.FRAME_SECONDS)
        local startedAt = scheduler.now
        if Context.ownsRunningThread(ctx) then
            Scheduler.advance(scheduler, duration)
        else
            schedule(coroutine.running(), duration, calledFrom("wait"))
            coroutine.yield()
        end
        return scheduler.now - startedAt
    end

    function clock.spawn(fnOrThread, ...) return Threads.start(ctx, fnOrThread, ...) end

    function clock.defer(fnOrThread, ...)
        return schedule(Threads.of(fnOrThread), 0, calledFrom("defer"), ...)
    end

    function clock.delay(seconds, fnOrThread, ...)
        return schedule(Threads.of(fnOrThread), seconds or 0, calledFrom("timer"), ...)
    end

    function clock.cancel(thread)
        if waiting[thread] then
            Scheduler.remove(scheduler, waiting[thread])
            waiting[thread] = nil
        end
        if coroutine.status(thread) == "suspended" then coroutine.close(thread) end
    end

    function clock.behind(seconds)
        return falling({
            now = function() return clock.now() - seconds end,
            time = function() return math.floor(clock.epoch + clock.now() - seconds) end,
        }, clock)
    end

    function clock.install(...)
        local fakes = globalsFor(clock)
        for index, target in ipairs({ ... }) do
            local tables = globalTablesOf(target)
            if next(tables) == nil then
                error(("clock.install: module %d has no Luau function to give the test clock to"):format(index), 2)
            end
            for globals in pairs(tables) do
                for name, fake in pairs(fakes) do Swap.put(globals, name, fake) end
            end
        end
    end

    table.insert(ctx.leftovers, function()
        if #scheduler.entries == 0 then return nil end
        local parts = {}
        for index, entry in ipairs(scheduler.entries) do
            parts[index] = ("%s, due in %.2fs"):format(entry.label, entry.dueAt - scheduler.now)
        end
        table.clear(scheduler.entries)
        return table.concat(parts, "; ")
    end)

    return clock
end

return Clock
