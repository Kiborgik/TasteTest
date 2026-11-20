local Capture = {}

local SETTLE_FRAMES = 2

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

function Capture.install(warnings, errors, waitFn)
    if type(game) ~= "userdata" then return function() end end
    local okService, LogService = pcall(function() return game:GetService("LogService") end)
    if not okService or not LogService then return function() end end
    local connection = LogService.MessageOut:Connect(function(message, messageType)
        if messageType == Enum.MessageType.MessageWarning then
            table.insert(warnings, message)
        elseif messageType == Enum.MessageType.MessageError then
            table.insert(errors, message)
        end
    end)
    return function()
        local settled, settleError = true, nil
        if waitFn then
            settled, settleError = pcall(function()
                for _ = 1, SETTLE_FRAMES do waitFn() end
            end)
        end
        connection:Disconnect()
        if not settled then error(settleError, 0) end
    end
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
