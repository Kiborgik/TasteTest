local Context = {}

local stack = {}

function Context.begin(test, record)
    local ctx = {
        test = test, record = record,
        assertions = 0, expected = nil, requireAny = false,
        finished = {}, soft = {}, threads = {},
        failedChecks = {}, thrownChecks = {}, values = {}, leftovers = {},
    }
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

function Context.problem(apiName)
    return if Context.current() then nil else apiName .. " can only be used inside a test"
end

function Context.running(apiName)
    local problem = Context.problem(apiName)
    if problem then error(problem, 3) end
    return Context.current()
end

function Context.adopt(ctx, thread)
    ctx.threads[thread] = true
end

function Context.ownsRunningThread(ctx)
    return ctx.threads[coroutine.running()] == true
end

return Context
