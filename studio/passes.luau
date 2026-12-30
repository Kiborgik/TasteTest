local Combine = require("./combine")
local Helpers = require("./helpers")
local Options = require("../running/options")
local pathOf = require("./pathOf")
local Runner = require("../running/runner")
local Sessions = require("./sessions")
local Settings = require("./settings")
local Verdict = require("../running/verdict")

local Passes = { OPTIONS = Options.joined(Runner.SHARED_OPTIONS, { "panel", "muted", "weakTests" }) }

local function sessionOptions(opts, ids)
    local options = Options.pick(opts, Passes.OPTIONS)
    for name, value in pairs(options) do
        if typeof(value) == "Instance" then options[name] = { path = pathOf(value) } end
    end
    options.ids = ids
    return options
end

local function stillGoing(result)
    local passed, ids = {}, {}
    for _, row in ipairs(result.verdict.tests) do passed[row.id] = row.outcome == "passed" end
    for _, id in ipairs(result.unfinished) do
        if passed[id] then table.insert(ids, id) end
    end
    return ids
end

local function anyStarted(verdict)
    for _, row in ipairs(verdict.tests) do
        if row.outcome ~= "skipped" and row.kind ~= "placeholder" then return true end
    end
    return false
end

function Passes.run(runSession, specRoot, opts)
    local waiting = { { part = 1, carry = {}, ids = opts.ids } }
    local verdict = nil
    while #waiting > 0 do
        local pass = table.remove(waiting, 1)
        local result = runSession({
            tasteTest = true, root = pathOf(specRoot), players = Sessions.playersFor(opts), part = pass.part, carry = pass.carry,
            options = sessionOptions(opts, pass.ids), copies = Helpers.COPIES_PATH,
        }, opts.account)
        local started, unfinished = anyStarted(result.verdict), stillGoing(result)
        verdict = Combine.pass(verdict, result.verdict)
        if #result.postponed > 0 and started then
            table.insert(waiting, { part = pass.part, carry = pass.carry, ids = result.postponed })
        elseif #result.postponed > 0 then
            Verdict.fail(verdict, {
                kind = "noPlayers", path = "(players)",
                error = "a player left or came before the first test could start, so these never ran: " .. table.concat(result.postponed, ", "),
            })
        end
        if #unfinished > 0 then table.insert(waiting, { part = pass.part + 1, carry = result.carry, ids = unfinished }) end
    end
    return verdict
end

function Passes.runDevices(runSession, specRoot, opts)
    local total = nil
    for _, device in ipairs(opts.devices) do
        local pass = table.clone(opts)
        pass.device, pass.devices, pass.network = device, nil, nil
        local ok, verdict = pcall(Settings.with, pass, function() return Passes.run(runSession, specRoot, pass) end)
        if not ok then error(device .. ": " .. tostring(verdict), 0) end
        total = Combine.device(total, verdict, device)
    end
    return total
end

return Passes
