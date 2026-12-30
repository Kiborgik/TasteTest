return function()
    local TasteTest = require("../Start")
    local runOne = require("./RunOne")
    local describe, it, expect = TasteTest.describe, TasteTest.it, TasteTest.expect

    local function echoServer(session)
        session.server.remotes.Say.OnServerEvent:Connect(function(player, text)
            session.server.remotes.Say:FireAllClients(player.Name, text)
        end)
    end

    local function listening(side)
        side.heard = {}
        side.remotes.Say.OnClientEvent:Connect(function(_, text) table.insert(side.heard, text) end)
    end

    local function options(extra)
        local opts = { players = 2, onlySimulated = true, remotes = { "Say" }, startServer = echoServer, startClient = listening }
        for key, value in pairs(extra or {}) do opts[key] = value end
        return opts
    end

    TasteTest.multiplayer("a message reaches the server and comes back to everyone", options({
        client = { heard = function(side) return side.heard[1] end },
        server = { heard = function() return "hi" end },
    }), function(session)
        session.players[1]:fire("Say", "hi")
        session:agree("heard")
        expect(#session:sent("Say", "Player1")).toBe(1)
        expect(#session:sent("Say", "server")).toBe(2)
    end)

    TasteTest.multiplayer("a fault that happened in one session of a test is enough", options({
        faults = { { fault = "lose", from = "Player1" } },
    }), function(session)
        session.players[1]:fire("Say", "hi")
        session:wait(1)
        expect(session.players[2].heard).toEqual({})
    end, function(session)
        expect(#session.players).toBe(2)
    end)

    local joins = {}
    TasteTest.multiplayer("a second session starts over with what the first one returned", options({
        startClient = function(side) table.insert(joins, side.player.UserId) end,
    }), function()
        expect(joins).toEqual({ -1, -2 })
        return { coins = 40 }
    end, function(_, carried)
        expect(carried).toEqual({ coins = 40 })
        expect(joins).toEqual({ -1, -2, -1, -2 })
    end)

    local service = nil
    TasteTest.multiplayer("a reward whose save lost its reply is paid once after coming back", {
        players = 1,
        onlySimulated = true,
        remotes = { "Collect" },
        startServer = function(session)
            service = service or TasteTest.fakeDataStoreService({ faults = { { fault = "replyLost", on = "UpdateAsync" } } })
            local store = service:GetDataStore("Rewards")
            session.server.remotes.Collect.OnServerEvent:Connect(function(player, rewardId)
                pcall(function()
                    store:UpdateAsync(tostring(player.UserId), function(saved)
                        saved = saved or { coins = 0, paid = {} }
                        if not saved.paid[rewardId] then
                            saved.paid[rewardId] = true
                            saved.coins += 10
                        end
                        return saved
                    end)
                end)
            end)
        end,
    }, function(session)
        session.players[1]:fire("Collect", "day-1")
        session:wait(1)
        expect(service.requests[1].fault).toBe("replyLost")
        expect(service.data().Rewards["-1"].coins).toBe(10)
    end, function(session)
        session.players[1]:fire("Collect", "day-1")
        session:wait(1)
        expect(#service.requests).toBe(2)
        expect(service.data().Rewards["-1"].coins).toBe(10)
    end)

    describe("simulated players", function()
        it("log what was sent at that moment", function()
            local session = TasteTest.simulate(options())
            local offer = { "sword" }
            session.players[1]:fire("Say", offer)
            table.insert(offer, "bow")
            expect(session:sent("Say", "Player1")[1].args[1]).toEqual({ "sword" })
            session:wait(1)
        end)

        it("get tables the way Roblox sends them", function()
            local session = TasteTest.simulate(options())
            local pet = setmetatable({ level = 3 }, { __index = { speak = function() end } })
            session.players[1]:fire("Say", { 1, 2, note = "x" })
            session.players[1]:fire("Say", { [5] = pet })
            session:wait(1)
            local heard = session.players[2].heard
            expect(heard).toEqual({ { 1, 2 }, { ["5"] = { level = 3 } } })
            expect(heard[2]["5"]).never.toBe(pet)
        end)

        it("get a player as the same object", function()
            local session = TasteTest.simulate(options())
            local friend = session.players[2].player
            session.players[1]:fire("Say", { friend = friend })
            session:wait(1)
            expect(session.players[2].heard[1].friend).toBe(friend)
        end)

        it("cannot send a key that is true or false", function()
            local session = TasteTest.simulate(options())
            expect(function() session.players[1]:fire("Say", { [true] = 1 }) end).toThrow("key")
        end)

        it("fail the test when a fault never happened", function()
            local ok, err = runOne(function()
                local session = TasteTest.simulate(options({ faults = { { fault = "lose", from = "Player9" } } }))
                session.players[1]:fire("Say", "hi")
                session:wait(1)
                expect(1).toBe(1)
            end)
            expect(ok).toBe(false)
            expect(err).toEqual(expect.stringMatching("Player9"))
        end)

        it("list what each side received, and not what got lost or is still on its way", function()
            local session = TasteTest.simulate(options({ faults = { { fault = "lose", from = "server", to = "Player1" } } }))
            session.players[1]:fire("Say", "hi")
            expect(session:received("Say", session.server)).toEqual({})
            session:wait(1)
            expect(session:received("Say", session.server)).toEqual({ { "hi" } })
            expect(session:received("Say", session.players[1])).toEqual({})
            expect(session:received("Say", session.players[2])).toEqual({ { "Player1", "hi" } })
        end)

        it("refuse to list a remote that the test does not watch", function()
            local session = TasteTest.simulate(options())
            expect(function() session:sent("Nobody") end).toThrow("Nobody")
        end)

        it("can prove that nothing was sent", function()
            local session = TasteTest.simulate(options())
            session:wait(1)
            expect(session:sent("Say")).toEqual({})
        end)

        it.each({
            { over = "entries", allowed = 24, message = table.create(25, 1), measured = "25" },
            { over = "bytes", allowed = 100, message = string.rep("x", 200), measured = "202" },
        })("fail the test when a message has too many $over", function(row)
            local ok, err = runOne(function()
                local session = TasteTest.simulate(options({ limits = { Say = { [row.over] = row.allowed } } }))
                session.players[1]:fire("Say", row.message)
                session:wait(1)
                expect(1).toBe(1)
            end)
            expect(ok).toBe(false)
            expect(err).toEqual(expect.stringMatching(("Say[^\n]*%s[^\n]*%d"):format(row.measured, row.allowed)))
        end)

        it("accept a message right at its limit", function()
            local session = TasteTest.simulate(options({ limits = { Say = { entries = 24 } } }))
            session.players[1]:fire("Say", table.create(24, 1))
            session:wait(1)
            expect(#session.players[2].heard).toBe(1)
        end)

        it("drop an unreliable message that is too big", function()
            local session = TasteTest.simulate(options({ remotes = { Say = "unreliable" } }))
            session.players[1]:fire("Say", string.rep("x", 1100))
            session:wait(1)
            expect(session.players[2].heard).toEqual({})
        end)

        it.each({
            { fault = "lose", heard = { "b" } },
            { fault = "repeat", heard = { "a", "a", "b" } },
            { fault = "delay", heard = { "a", "b" } },
            { fault = "swap", heard = { "b", "a" } },
        })("$fault changes what arrives", function(row)
            local session = TasteTest.simulate(options({ faults = { { fault = row.fault, from = "Player1" } } }))
            session.players[1]:fire("Say", "a")
            session.players[1]:fire("Say", "b")
            session:wait(5)
            expect(session.players[2].heard).toEqual(row.heard)
        end)

        it("can lose only the reply to one player", function()
            local session = TasteTest.simulate(options({ faults = { { fault = "lose", from = "server", to = "Player1" } } }))
            session.players[1]:fire("Say", "hi")
            session:wait(1)
            expect(session.players[1].heard).toEqual({})
            expect(session.players[2].heard).toEqual({ "hi" })
            expect(#session:sent("Say", "server")).toBe(2)
        end)

        it("can join late and hear only what comes after", function()
            local session = TasteTest.simulate(options())
            session.players[1]:fire("Say", "early")
            session:wait(1)
            local late = session:join()
            session.players[1]:fire("Say", "now")
            session:wait(1)
            expect(late.player.UserId).toBe(-3)
            expect(late.heard).toEqual({ "now" })
        end)

        it("leave a log that takes flexible values", function()
            local session = TasteTest.simulate(options())
            session.players[1]:fire("Say", "hello")
            session:wait(1)
            expect(session:sent("Say")).toContain(expect.objectContaining({
                from = "Player1", args = expect.arrayContaining({ expect.stringMatching("^hel") }),
            }))
        end)

        it("stop hearing after they leave, and keep their ID when they come back", function()
            local session = TasteTest.simulate(options())
            local leaver = session.players[2]
            session.players[1]:fire("Say", "a")
            session:leave(leaver)
            session:wait(1)
            expect(leaver.heard).toEqual({})
            local back = session:join(leaver)
            expect(back.player.UserId).toBe(leaver.player.UserId)
            expect(#session.Players:GetPlayers()).toBe(2)
        end)

        it("get an answer from a remote function", function()
            local session = TasteTest.simulate({
                remotes = { Price = "function" },
                startServer = function(created)
                    created.server.remotes.Price.OnServerInvoke = function(_, count) return count * 60 end
                end,
            })
            expect(session.players[1].remotes.Price:InvokeServer(2)).toBe(120)
        end)

        it("name the player who sees something else", function()
            local ok, err = runOne(function()
                local session = TasteTest.simulate(options({
                    client = { coins = function(side) return if side.name == "Player2" then 7 else 10 end },
                    server = { coins = function() return 10 end },
                }))
                session:agree("coins", { within = 1 })
            end)
            expect(ok).toBe(false)
            expect(string.find(err, "Player2", 1, true)).toBeDefined()
            expect(string.find(err, "Player1", 1, true)).toBeNil()
        end)
    end)
end
