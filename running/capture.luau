local Waits = require("./waits")

local Capture = {}

local SETTLE_TIMEOUT_SEC = 5

local installCount = 0

function Capture.classify(messages, expectedPatterns)
    local expected, unexpected = {}, {}
    for _, message in ipairs(messages) do
        local matched = false
        for _, entry in ipairs(expectedPatterns) do
            local pattern = type(entry) == "table" and entry.pattern or entry
            if type(pattern) == "string" and pattern ~= "" and string.find(message, pattern, 1, true) then
                matched = true
                break
            end
        end
        if matched then
            table.insert(expected, message)
        else
            table.insert(unexpected, message)
        end
    end
    return expected, unexpected
end

local function findService(name)
    if type(game) ~= "userdata" then return nil end
    local ok, service = pcall(function() return game:GetService(name) end)
    return if ok then service else nil
end

function Capture.install(warnings)
    local log = { warnings = warnings, messages = {}, errors = {}, complete = true }
    local LogService, ScriptContext = findService("LogService"), findService("ScriptContext")
    if not LogService or not ScriptContext then
        return log, function() end, function() end
    end

    installCount += 1
    local endLine = ("TasteTest has read the output up to here (%d)"):format(installCount)
    local runningNumber = nil
    local marker = Instance.new("BindableEvent")
    log.complete = false

    local connections = {
        marker.Event:Connect(function(number) runningNumber = number end),
        LogService.MessageOut:Connect(function(message, messageType)
            if message == endLine then
                log.complete = true
            elseif messageType == Enum.MessageType.MessageWarning then
                table.insert(warnings, message)
            elseif messageType == Enum.MessageType.MessageError then
                table.insert(log.messages, message)
            end
        end),
        ScriptContext.Error:Connect(function(message)
            table.insert(log.errors, { number = runningNumber, message = message })
        end),
    }

    local function mark(number) marker:Fire(number) end

    local function finish()
        print(endLine)
        Waits.poll(function() return log.complete end, SETTLE_TIMEOUT_SEC)
        for _, connection in ipairs(connections) do connection:Disconnect() end
        marker:Destroy()
    end

    return log, mark, finish
end

local function isFromScript(entry, nextEntry)
    local hasPlace = string.find(entry.message, "^[^\n]-:%d+: ") ~= nil
    return hasPlace or (nextEntry ~= nil and nextEntry.message == "Stack Begin")
end

function Capture.earlier(history)
    history = history or game:GetService("LogService"):GetLogHistory()
    local errors, warnings = {}, {}
    for index, entry in ipairs(history) do
        if entry.messageType == Enum.MessageType.MessageWarning then
            table.insert(warnings, entry.message)
        elseif entry.messageType == Enum.MessageType.MessageError and isFromScript(entry, history[index + 1]) then
            table.insert(errors, entry.message)
        end
    end
    return errors, warnings
end

function Capture.causesFor(moduleName, errors)
    local causes = {}
    local marker = "." .. moduleName .. ":"
    for _, message in ipairs(errors) do
        if string.find(message, marker, 1, true) then table.insert(causes, message) end
    end
    return causes
end

return Capture
