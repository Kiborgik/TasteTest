local Context = {}

local stack = {}

function Context.begin()
    local ctx = { assertions = 0, expected = nil, requireAny = false, finished = {}, soft = {}, threads = {} }
    table.insert(stack, ctx)
    return ctx
end

function Context.finish(ctx)
    for index = #stack, 1, -1 do
        if stack[index] == ctx then
            table.remove(stack, index)
            return
        end
    end
end

function Context.current()
    return stack[#stack]
end

function Context.adopt(ctx, thread)
    ctx.threads[thread] = true
end

function Context.ownsRunningThread(ctx)
    return ctx.threads[coroutine.running()] == true
end

return Context
