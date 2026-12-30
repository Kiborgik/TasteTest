return function()
    local TasteTest = require("../Start")
    local expect = TasteTest.expect
    local onPlayerSide = type(game) == "userdata" and game:GetService("Players").LocalPlayer ~= nil
    if onPlayerSide then coroutine.yield() end

    TasteTest.describe("a spec that only loads on the server", function()
        TasteTest.multiplayer("does not keep the players from joining", { players = 2 }, function(session)
            expect(#session.players).toBe(2)
        end)

        TasteTest.multiplayer("says why its own player actions cannot run", {
            players = 2,
            client = { look = function() end },
        }, function(session)
            expect(function() session.players[1]:run("look") end).toThrow("top of the file")
        end)
    end)
end
