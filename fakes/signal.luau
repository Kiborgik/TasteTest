local Context = require("../running/context")
local Threads = require("../running/threads")

local Signal = {}

function Signal.new(ctx)
    local connections = {}
    local signal = {}

    local function connect(fn, once)
        local connection = { Connected = true }
        function connection.Disconnect()
            connection.Connected = false
            local index = table.find(connections, connection)
            if index then table.remove(connections, index) end
        end
        function connection.run(...)
            if once then connection.Disconnect() end
            Threads.start(ctx, fn, ...)
        end
        table.insert(connections, connection)
        return connection
    end

    function signal:Connect(fn) return connect(fn, false) end
    function signal:Once(fn) return connect(fn, true) end
    function signal:Wait()
        local thread = coroutine.running()
        connect(function(...) Threads.resume(ctx, thread, ...) end, true)
        return coroutine.yield()
    end
    function signal:Fire(...)
        for _, connection in ipairs(table.clone(connections)) do
            if connection.Connected then connection.run(...) end
        end
    end
    function signal.connectionCount() return #connections end

    return signal
end

function Signal.watched()
    local ctx = Context.running("signal")
    local signal = Signal.new(ctx)
    table.insert(ctx.leftovers, function()
        local count = signal.connectionCount()
        return if count > 0 then ("%d connection(s) on a signal"):format(count) else nil
    end)
    return signal
end

return Signal
