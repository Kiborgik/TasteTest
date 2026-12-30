local Scheduler = {}

local MAX_RUNS_PER_ADVANCE = 100000

function Scheduler.new(startAt, pick)
    return { now = startAt, pick = pick, entries = {}, order = {} }
end

function Scheduler.add(scheduler, delaySec, label, run)
    local entry = { dueAt = scheduler.now + math.max(delaySec, 0), label = label, run = run }
    table.insert(scheduler.entries, entry)
    return entry
end

function Scheduler.remove(scheduler, entry)
    local index = table.find(scheduler.entries, entry)
    if index then table.remove(scheduler.entries, index) end
end

local function nextEntry(scheduler, target)
    local dueAt = math.huge
    for _, entry in ipairs(scheduler.entries) do dueAt = math.min(dueAt, entry.dueAt) end
    if dueAt > target then return nil end
    local ready = {}
    for _, entry in ipairs(scheduler.entries) do
        if entry.dueAt == dueAt then table.insert(ready, entry) end
    end
    local choice = if scheduler.pick and #ready > 1 then scheduler.pick(#ready) else 1
    return ready[choice]
end

function Scheduler.advance(scheduler, seconds)
    local target = scheduler.now + seconds
    local runs = 0
    local entry = nextEntry(scheduler, target)
    while entry do
        runs += 1
        if runs > MAX_RUNS_PER_ADVANCE then
            error("the test clock ran " .. MAX_RUNS_PER_ADVANCE .. " timers in one jump; something keeps scheduling itself", 0)
        end
        Scheduler.remove(scheduler, entry)
        scheduler.now = math.max(scheduler.now, entry.dueAt)
        table.insert(scheduler.order, entry.label)
        entry.run()
        entry = nextEntry(scheduler, target)
    end
    scheduler.now = math.max(scheduler.now, target)
end

return Scheduler
