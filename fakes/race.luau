local Clock = require("./clock")
local Context = require("../running/context")
local Format = require("../checks/format")
local Options = require("../running/options")
local seeded = require("./seeded")

local DEFAULT_RUNS = 30
local ORDER_PREVIEW = 20
local OPTIONS = { "seed", "runs" }

local function orderText(order)
    local shown = table.move(order, 1, math.min(#order, ORDER_PREVIEW), 1, {})
    if #order > ORDER_PREVIEW then table.insert(shown, "...") end
    return if #shown == 0 then "nothing was scheduled" else table.concat(shown, " -> ")
end

local function attempt(ctx, body, seed)
    local softCount = #ctx.soft
    local clock = Clock.new({ pick = seeded(seed) })
    local takeLeftover = table.remove(ctx.leftovers)
    local ok, err = pcall(body, clock)
    local problem = if ok then nil else Format.error(err)
    if #ctx.soft > softCount then
        problem = table.concat(ctx.soft, "\n", softCount + 1)
        for index = #ctx.soft, softCount + 1, -1 do table.remove(ctx.soft, index) end
    end
    local left = takeLeftover()
    if left and not problem and not ctx.test.leftovers then problem = "left behind: " .. left end
    return problem, clock.order()
end

local function race(body, opts)
    local ctx = Context.running("race")
    if type(body) ~= "function" then error("race requires a function(clock), got " .. type(body), 2) end
    local wrongOption = Options.problem("race", opts, OPTIONS)
    if wrongOption then error(wrongOption, 2) end
    opts = opts or {}
    local firstSeed = opts.seed or 1
    local lastSeed = if opts.seed then opts.seed else opts.runs or DEFAULT_RUNS
    for seed = firstSeed, lastSeed do
        local problem, order = attempt(ctx, body, seed)
        if problem then
            error(("this order breaks it: %s\nrepeat it with { seed = %d }\n%s"):format(orderText(order), seed, problem), 2)
        end
    end
end

return race
