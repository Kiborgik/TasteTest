local Format = require("../checks/format")
local Saved = require("./saved")

local Sessions = {}

local WINDOWS_CLOSE_SEC = 15
local DEFAULT_ACCOUNT = "test"

local function waitForOldWindows()
    while os.time() < (Saved.folder():GetAttribute("windowsCloseAt") or 0) do task.wait() end
end

local ACCOUNTS = {
    test = function(StudioTestService, args)
        local ok, answer = pcall(StudioTestService.ExecuteMultiplayerTestAsync, StudioTestService, args.players, args)
        Saved.folder():SetAttribute("windowsCloseAt", os.time() + WINDOWS_CLOSE_SEC)
        if not ok then error(answer, 0) end
        return answer
    end,
    mine = function(StudioTestService, args) return StudioTestService:ExecutePlayModeAsync(args) end,
}

function Sessions.playersFor(opts) return opts.players or (if opts.device or opts.devices then 1 else nil) end

function Sessions.accountProblem(opts)
    local account = opts.account or DEFAULT_ACCOUNT
    if not ACCOUNTS[account] then
        return ("there is no account '%s'; use one of: %s"):format(tostring(account), table.concat(Format.sortedKeys(ACCOUNTS), ", "))
    end
    if account == "mine" and Sessions.playersFor(opts) ~= 1 then return "account = \"mine\" works with one player only" end
    if account ~= "mine" and (opts.device or opts.devices) then
        return "Studio shows a device only when you play yourself, with your own account and its save; if that is fine, add account = \"mine\""
    end
    return nil
end

function Sessions.run(args, account)
    local StudioTestService = game:GetService("StudioTestService")
    waitForOldWindows()
    local answer = if args.players then ACCOUNTS[account or DEFAULT_ACCOUNT](StudioTestService, args)
        else StudioTestService:ExecuteRunModeAsync(args)
    if type(answer) ~= "string" then error("the session ended without a result; close any test window that is still open", 0) end
    local result = game:GetService("HttpService"):JSONDecode(answer)
    if result.problem then error(result.problem, 0) end
    return result
end

return Sessions
