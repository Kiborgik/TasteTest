return function()
    local TasteTest = require("../Start")
    local describe, it, expect = TasteTest.describe, TasteTest.it, TasteTest.expect
    local function nothing() end

    local CALLS = {
        { call = "runAll", use = function(opts) TasteTest.runAll({}, opts) end },
        { call = "it", use = function(opts) it("x", nothing, opts) end },
        { call = "it.each", use = function(opts) it.each({ { 1 } })("x $1", nothing, opts) end },
        { call = "describe", use = function(opts) describe("x", nothing, opts) end },
        {
            call = "multiplayer",
            use = function(opts)
                opts.players = 1
                TasteTest.multiplayer("x", opts, nothing)
            end,
        },
        { call = "simulate", use = function(opts) TasteTest.simulate(opts) end },
        { call = "agree", use = function(opts) TasteTest.simulate({ server = { coins = nothing } }):agree("coins", opts) end },
        { call = "a message fault", use = function(opts)
            opts.fault = "lose"
            TasteTest.simulate({ faults = { opts } })
        end },
        { call = "a message limit", use = function(opts) TasteTest.simulate({ remotes = { "Say" }, limits = { Say = opts } }) end },
        { call = "expect.eventually", use = function(opts) expect.eventually("x", nothing, opts) end },
        { call = "expect.always", use = function(opts)
            opts.during = 1
            expect.always("x", nothing, opts)
        end },
        { call = "clock", use = function(opts) TasteTest.clock(opts) end },
        { call = "race", use = function(opts) TasteTest.race(nothing, opts) end },
        { call = "fakeDataStoreService", use = function(opts) TasteTest.fakeDataStoreService(opts) end },
        { call = "a data store fault", use = function(opts)
            opts.fault = "slow"
            TasteTest.fakeDataStoreService({ faults = { opts } })
        end },
        { call = "toFollowUiRules", use = function(opts) expect(nil).toFollowUiRules(opts) end },
        { call = "toReach", use = function(opts) expect(nil).toReach(nil, opts) end },
        { call = "toBeSeenFrom", use = function(opts) expect(nil).toBeSeenFrom(nil, opts) end },
        { call = "toRunWithin", use = function(opts) expect(nothing).toRunWithin(1, opts) end },
        { call = "toNotGrow", use = function(opts) expect(nothing).toNotGrow(opts) end },
        { call = "addMatcher", use = function(opts) TasteTest.addMatcher("toBeOdd", nothing, opts) end },
        { call = "report", use = function(opts) TasteTest.report({ tests = {} }, opts) end },
        { call = "timeline", use = function(opts) TasteTest.timeline({ events = {} }, opts) end },
        { call = "ctrf", use = function(opts) TasteTest.ctrf({ tests = {} }, opts) end },
    }

    describe("an option that nobody knows", function()
        it.each(CALLS)("is an error in $call", function(row)
            expect(function() row.use({ typo = 1 }) end).toThrow("typo")
        end)
    end)

    describe("a name that nobody knows", function()
        it.each({
            { case = "a remote in limits", use = function() TasteTest.simulate({ remotes = { "Say" }, limits = { Sya = { entries = 1 } } }) end, name = "Sya" },
            { case = "a screen rule to skip", use = function() expect(nil).toFollowUiRules({ skip = { "overlaps" } }) end, name = "overlaps" },
            { case = "a screen rule with an exception", use = function() expect(nil).toFollowUiRules({ except = { gamepda = { "X" } } }) end, name = "gamepda" },
        })("is an error: $case", function(row)
            expect(row.use).toThrow(row.name)
        end)
    end)
end
