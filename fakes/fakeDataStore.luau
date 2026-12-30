local Context = require("../running/context")
local copyOf = require("./copy")
local Faults = require("./faults")
local Options = require("../running/options")
local payloadOf = require("./payload")

local FakeDataStore = {}

local QUEUE_FULL_CODES = {
    GetAsync = 301, SetAsync = 302, IncrementAsync = 303, UpdateAsync = 304, GetSortedAsync = 305, RemoveAsync = 306,
}
local STORABLE_TYPES = { ["nil"] = true, boolean = true, number = true, string = true, table = true, buffer = true }
local DEFAULT_PAGE_SIZE = 50
local OPTIONS = { "data", "ordered", "faults", "clock" }
local FAULT_OPTIONS = { "fault", "times", "on", "key", "store", "seconds", "code", "message" }

local function fail(code, message) error(("%d: %s"):format(code, message), 0) end

local FAULTS = {
    error = {
        before = function(_, _, fault) fail(fault.code or 500, fault.message or "the request failed") end,
    },
    queueFull = {
        before = function(_, method) fail(QUEUE_FULL_CODES[method], method .. " request dropped. Request was throttled but queue was full.") end,
    },
    slow = {
        before = function(service, _, fault) service.wait(fault.seconds or 1) end,
    },
    replyLost = {
        after = function() fail(500, "the request went through, but its reply was lost") end,
    },
}

local function checkStorable(value, above)
    if not STORABLE_TYPES[type(value)] then
        fail(104, ("Cannot store %s in data store."):format(typeof(value)))
    end
    if type(value) ~= "table" then return end
    above = above or {}
    if above[value] then fail(104, "Cannot store a cyclic table in data store.") end
    above[value] = true
    for _, item in next, value do checkStorable(item, above) end
    above[value] = nil
end

local function checkWholeNumber(value)
    if type(value) == "number" and value % 1 == 0 then return end
    fail(103, ("%s is not allowed in an ordered data store."):format(if type(value) == "number" then "double" else typeof(value)))
end

local function request(service, store, method, key, action)
    local fault = Faults.take(service.faults, function(row)
        return (row.on == nil or row.on == method) and (row.key == nil or row.key == key)
            and (row.store == nil or row.store == store.Name)
    end)
    local behavior = if fault then FAULTS[fault.fault] else nil
    table.insert(service.requests, { store = store.Name, method = method, key = key, fault = fault and fault.fault })
    if behavior and behavior.before then behavior.before(service, method, fault) end
    local results = table.pack(action())
    if behavior and behavior.after then behavior.after(service, method, fault) end
    return table.unpack(results, 1, results.n)
end

local function keyInfoOf(entry)
    return {
        Version = tostring(entry.version),
        GetUserIds = function() return copyOf(entry.userIds or {}) end,
        GetMetadata = function() return copyOf(entry.metadata or {}) end,
    }
end

local KINDS = {
    data = { check = checkStorable, infoOf = keyInfoOf },
    ordered = { check = checkWholeNumber, infoOf = function() return nil end },
}

local function read(kind, entry)
    if entry == nil then return nil, nil end
    return copyOf(entry.value), kind.infoOf(entry)
end

local function writeTo(kind, entries, key, value, userIds, metadata)
    kind.check(value)
    local previous = entries[key]
    entries[key] = {
        value = payloadOf(value),
        userIds = userIds,
        metadata = metadata,
        version = if previous then previous.version + 1 else 1,
    }
end

local function pagesOf(rows, pageSize)
    local first = 1
    return {
        IsFinished = first + pageSize > #rows,
        GetCurrentPage = function() return table.move(rows, first, math.min(first + pageSize - 1, #rows), 1, {}) end,
        AdvanceToNextPageAsync = function(pages)
            first += pageSize
            pages.IsFinished = first + pageSize > #rows
        end,
    }
end

local function addSorting(service, store)
    function store:GetSortedAsync(ascending, pageSize, minValue, maxValue)
        return request(service, store, "GetSortedAsync", nil, function()
            local rows = {}
            for key, entry in pairs(store.entries) do
                local inRange = (minValue == nil or entry.value >= minValue) and (maxValue == nil or entry.value <= maxValue)
                if inRange then table.insert(rows, { key = key, value = entry.value }) end
            end
            table.sort(rows, function(a, b)
                if a.value == b.value then return a.key < b.key end
                return (a.value < b.value) == ascending
            end)
            return pagesOf(rows, pageSize or DEFAULT_PAGE_SIZE)
        end)
    end
end

local function newStore(service, name, kind, startingData)
    local entries = {}
    for key, value in pairs(startingData or {}) do writeTo(kind, entries, key, value) end
    local store = { Name = name, entries = entries }

    function store:GetAsync(key)
        return request(service, store, "GetAsync", key, function() return read(kind, entries[key]) end)
    end

    function store:SetAsync(key, value, userIds, options)
        return request(service, store, "SetAsync", key, function()
            writeTo(kind, entries, key, value, userIds, options and options:GetMetadata())
            return tostring(entries[key].version)
        end)
    end

    function store:UpdateAsync(key, transform)
        return request(service, store, "UpdateAsync", key, function()
            local value, userIds, metadata = transform(read(kind, entries[key]))
            if value == nil then return nil end
            writeTo(kind, entries, key, value, userIds, metadata)
            return read(kind, entries[key])
        end)
    end

    function store:IncrementAsync(key, delta)
        return request(service, store, "IncrementAsync", key, function()
            local current = if entries[key] then entries[key].value else 0
            writeTo(kind, entries, key, current + (delta or 1))
            return entries[key].value
        end)
    end

    function store:RemoveAsync(key)
        return request(service, store, "RemoveAsync", key, function()
            local entry = entries[key]
            entries[key] = nil
            return read(kind, entry)
        end)
    end

    if kind == KINDS.ordered then addSorting(service, store) end
    return store
end

function FakeDataStore.new(opts)
    local ctx = Context.running("fakeDataStoreService")
    local problem = Options.problem("fakeDataStoreService", opts, OPTIONS)
    if problem then error(problem, 2) end
    opts = opts or {}
    local service = {
        faults = Faults.new(ctx, opts.faults, FAULTS, FAULT_OPTIONS),
        wait = if opts.clock then opts.clock.wait else ctx.wait,
        requests = {},
    }

    function service.addFault(row)
        table.move(Faults.new(ctx, { row }, FAULTS, FAULT_OPTIONS), 1, 1, #service.faults + 1, service.faults)
    end

    local function addKind(name, kind, getter)
        local stores, startingData = {}, opts[name] or {}
        local function open(fullName)
            stores[fullName] = stores[fullName] or newStore(service, fullName, kind, startingData[fullName])
            return stores[fullName]
        end
        for fullName in pairs(startingData) do open(fullName) end
        service[getter] = function(_, storeName, scope)
            return open(if scope and scope ~= "global" then scope .. "/" .. storeName else storeName)
        end
        service[name] = function()
            local saved = {}
            for fullName, store in pairs(stores) do
                saved[fullName] = {}
                for key, entry in pairs(store.entries) do saved[fullName][key] = copyOf(entry.value) end
            end
            return saved
        end
    end

    addKind("data", KINDS.data, "GetDataStore")
    addKind("ordered", KINDS.ordered, "GetOrderedDataStore")
    return service
end

return FakeDataStore
