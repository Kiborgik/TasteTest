return function()
    local TasteTest = require("../Start")
    local Trade = require("./Trade")
    local describe, expect = TasteTest.describe, TasteTest.expect

    local trade = nil

    local OPTIONS = {
        players = 2,
        timeout = 180,
        remotes = { Trade.MOVE, Trade.BAGS },
        startServer = function(session) trade = Trade.start(session.server.remotes, session.Players) end,
        client = {
            listen = function(side)
                side.remotes[Trade.BAGS].OnClientEvent:Connect(function(bags) side.bags = bags end)
            end,
            bags = function(side) return side.bags end,
        },
        server = { bags = function() return trade.bags end },
    }

    local function idOf(side) return tostring(side.player.UserId) end

    local function serverGets(session, what, read, expected)
        expect.eventually(what, read, { clock = session.clock, within = 10 }).toEqual(expected)
    end

    local function bothOffer(session)
        local first, second = session.players[1], session.players[2]
        for _, side in ipairs(session.players) do side:run("listen") end
        trade.give(first.player, "sword")
        trade.give(second.player, "bow")
        session:agree("bags")
        first:fire(Trade.MOVE, "offer", "sword")
        second:fire(Trade.MOVE, "offer", "bow")
        serverGets(session, "both offers", function() return trade.offers end, { [idOf(first)] = "sword", [idOf(second)] = "bow" })
        return first, second
    end

    describe("a trade", function()
        if type(game) == "userdata" then
            local folder = nil
            TasteTest.beforeAll(function()
                folder = Instance.new("Folder")
                folder.Name = "TasteTestTrade"
                local remotes = {}
                for _, name in ipairs(OPTIONS.remotes) do
                    remotes[name] = Instance.new("RemoteEvent")
                    remotes[name].Name = name
                    remotes[name].Parent = folder
                end
                folder.Parent = game:GetService("ReplicatedStorage")
                trade = Trade.start(remotes, game:GetService("Players"))
            end)
            TasteTest.afterAll(function() folder:Destroy() end)
        end

        TasteTest.multiplayer("gives each player the other one's item", OPTIONS, function(session)
            local first, second = bothOffer(session)
            first:fire(Trade.MOVE, "accept")
            second:fire(Trade.MOVE, "accept")
            local swapped = { [idOf(first)] = "bow", [idOf(second)] = "sword" }
            serverGets(session, "the swap", function() return trade.bags end, swapped)
            session:agree("bags")
            expect(first:run("bags")).toEqual(swapped)
        end)

        TasteTest.multiplayer("changes nothing when a player leaves in the middle", OPTIONS, function(session)
            local first, second = bothOffer(session)
            first:fire(Trade.MOVE, "accept")
            session:leave(second)
            session:wait(0.5)
            serverGets(session, "the trade is called off", function() return trade.offers end, {})
            session:agree("bags")
            expect(trade.bags).toEqual({ [idOf(first)] = "sword", [idOf(second)] = "bow" })
        end)
    end)
end
