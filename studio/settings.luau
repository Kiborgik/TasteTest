local Settings = {}

local NETWORKS = {
    fiber = { inbound = { 8, 0, 0 }, outbound = { 8, 0, 0 } },
    wired = { inbound = { 25, 3, 0 }, outbound = { 25, 3, 0 } },
    wifi = { inbound = { 30, 12, 0.2 }, outbound = { 30, 15, 0.3 } },
    ["4g"] = { inbound = { 45, 20, 0.4 }, outbound = { 55, 30, 0.5 } },
    ["3g"] = { inbound = { 150, 70, 0.5 }, outbound = { 180, 90, 0.5 } },
}
local NETWORK_FIELDS = { "MinDelayMs", "JitterMs", "LossPercent" }
local NETWORK_DIRECTIONS = { inbound = "InboundNetwork", outbound = "OutboundNetwork" }
local CRASH_MARK = 1 / 16

local function networkNamed(network)
    if type(network) == "table" then return network end
    return NETWORKS[network] or error(("unknown network '%s'"):format(tostring(network)), 0)
end

local function setNetwork(name, undo)
    local network, settingsOf = networkNamed(name), settings().Network
    local previous = {}
    table.insert(undo, function()
        for field, value in pairs(previous) do settingsOf[field] = value end
    end)
    for direction, prefix in pairs(NETWORK_DIRECTIONS) do
        for index, field in ipairs(NETWORK_FIELDS) do
            previous[prefix .. field] = settingsOf[prefix .. field]
            settingsOf[prefix .. field] = network[direction][index]
        end
        settingsOf[prefix .. "MinDelayMs"] += CRASH_MARK
    end
end

local function setDevice(deviceId, undo)
    local simulator = game:GetService("StudioDeviceSimulatorService")
    local ok, problem = pcall(simulator.SetDeviceAsync, simulator, deviceId)
    if not ok then
        error(("no device '%s' (%s); use one of: %s"):format(deviceId, tostring(problem), table.concat(simulator:GetDeviceListAsync(), ", ")), 0)
    end
    table.insert(undo, function() simulator:StopSimulationAsync() end)
end

local STEPS = {
    { option = "network", apply = setNetwork },
    { option = "device", apply = setDevice },
}

function Settings.repairNetwork()
    local settingsOf = settings().Network
    if settingsOf.InboundNetworkMinDelayMs % 1 ~= CRASH_MARK then return end
    for _, prefix in pairs(NETWORK_DIRECTIONS) do
        for _, field in ipairs(NETWORK_FIELDS) do settingsOf[prefix .. field] = 0 end
    end
end

function Settings.with(opts, body)
    local undo = {}
    local results = table.pack(pcall(function()
        for _, step in ipairs(STEPS) do
            if opts[step.option] then step.apply(opts[step.option], undo) end
        end
        return body()
    end))
    for _, putBack in ipairs(undo) do putBack() end
    if not results[1] then error(results[2], 0) end
    return table.unpack(results, 2, results.n)
end

return Settings
