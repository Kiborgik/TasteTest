local Format = require("../checks/format")

local Threads = {}

function Threads.of(fnOrThread)
    if type(fnOrThread) == "thread" then return fnOrThread end
    return coroutine.create(fnOrThread)
end

function Threads.resume(ctx, thread, ...)
    local ok, err = coroutine.resume(thread, ...)
    if not ok then table.insert(ctx.soft, "error in a spawned thread: " .. Format.error(err)) end
end

function Threads.start(ctx, fnOrThread, ...)
    local thread = Threads.of(fnOrThread)
    Threads.resume(ctx, thread, ...)
    return thread
end

return Threads
