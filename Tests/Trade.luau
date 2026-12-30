local Trade = { MOVE = "TasteTestTradeMove", BAGS = "TasteTestTradeBags" }

function Trade.start(remotes, Players)
    local trade = { bags = {}, offers = {} }
    local accepted = {}

    local function share() remotes[Trade.BAGS]:FireAllClients(trade.bags) end

    local function callOff()
        trade.offers, accepted = {}, {}
    end

    local function swapWhenBothAccepted()
        local ids = {}
        for id in pairs(trade.offers) do table.insert(ids, id) end
        local first, second = ids[1], ids[2]
        if not (first and second and accepted[first] and accepted[second]) then return end
        trade.bags[first], trade.bags[second] = trade.offers[second], trade.offers[first]
        callOff()
        share()
    end

    local MOVES = {
        offer = function(id, item)
            if trade.bags[id] ~= item then return end
            trade.offers[id] = item
            accepted = {}
        end,
        accept = function(id) accepted[id] = true end,
    }

    remotes[Trade.MOVE].OnServerEvent:Connect(function(player, move, item)
        if not MOVES[move] then return end
        MOVES[move](tostring(player.UserId), item)
        swapWhenBothAccepted()
    end)
    Players.PlayerRemoving:Connect(callOff)

    function trade.give(player, item)
        trade.bags[tostring(player.UserId)] = item
        share()
    end

    return trade
end

return Trade
