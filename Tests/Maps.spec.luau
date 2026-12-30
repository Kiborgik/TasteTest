return function()
    local TasteTest = require("../Start")
    local Stage = require("./Stage")
    local Walk = require("../players/walk")
    local describe, expect = TasteTest.describe, TasteTest.expect

    local PLACE = "%-?%d+, %-?%d+, %-?%d+"

    local function lookAt(_, from, target)
        workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
        workspace.CurrentCamera.CFrame = CFrame.lookAt(from, target)
        task.wait()
    end

    local function waitUntilLoaded(player, path)
        expect.eventually(path .. " has loaded", function() return player:exists(path) end).toBe(true)
    end

    describe("the map", function()
        TasteTest.multiplayer("a wall in front of a pad is named", {
            players = 1,
            client = { lookAt = lookAt },
        }, function(session)
            local player = session.players[1]
            Stage.part("TestFloor", Vector3.new(40, 1, 40), Vector3.new(0, 0, 0))
            Stage.place(player, 15, 15)
            local pad = Stage.part("TestPad", Vector3.new(6, 6, 1), Vector3.new(0, 10, 0))
            player:run("lookAt", pad.Position + Vector3.new(0, 0, 30), pad.Position)
            waitUntilLoaded(player, "Workspace.TestPad")
            expect((player:canSee("Workspace.TestPad"))).toBe(true)
            Stage.part("TestWall", Vector3.new(20, 20, 1), Vector3.new(0, 10, 10))
            expect.eventually("the wall is in the way", function() return (player:canSee("Workspace.TestPad")) end).toBe(false)
            expect((select(2, player:canSee("Workspace.TestPad")))).toEqual(expect.stringMatching("TestWall"))
        end)

        TasteTest.multiplayer("a gap in the floor stops the walk and gives the place", {
            players = 1,
        }, function(session)
            local player = session.players[1]
            Stage.part("TestFloor", Vector3.new(40, 1, 20), Vector3.new(0, 0, 0))
            local island = Stage.part("TestIsland", Vector3.new(10, 1, 10), Vector3.new(90, 0, 0))
            Stage.place(player, -15, 0)
            task.wait(1)
            expect(player:walkTo(Vector3.new(12, Stage.HEIGHT + 1, 0), 15)).toBeGreaterThan(0)
            expect(function() player:walkTo(island.Position, 15) end).toThrow(PLACE)
        end)

        TasteTest.multiplayer("a character that cannot get up there has not arrived", {
            players = 1,
            timeout = 60,
        }, function(session)
            local player = session.players[1]
            Stage.part("TestFloor", Vector3.new(40, 1, 40), Vector3.new(0, 0, 0))
            Stage.part("TestBox", Vector3.new(4, 5, 4), Vector3.new(0, 3, 0))
            Stage.place(player, -15, 0)
            task.wait(1)
            local top, humanoid = Vector3.new(0, Stage.HEIGHT + 5.5, 0), player.player.Character.Humanoid
            local jumps = { JumpPower = humanoid.JumpPower, JumpHeight = humanoid.JumpHeight }
            for name in pairs(jumps) do humanoid[name] = 0 end
            expect(function() player:walkTo(top, 6) end).toThrow(PLACE)
            for name, value in pairs(jumps) do humanoid[name] = value end
            expect(player:walkTo(top, 15)).toBeGreaterThan(0)
        end)

        TasteTest.multiplayer("a jump beside a taller object still leads to the goal", {
            players = 1,
        }, function(session)
            local player = session.players[1]
            local ground = Stage.HEIGHT + 0.5
            Stage.part("TestFloor", Vector3.new(40, 1, 40), Vector3.new(0, 0, 0))
            Stage.part("TestBlock", Vector3.new(4, 3.8, 4), Vector3.new(0, 2.4, 2.7))
            Stage.place(player, -8, 0)
            task.wait(1)
            local character = player.player.Character
            local problem = Walk.along(character.Humanoid, character.HumanoidRootPart, {
                { Position = Vector3.new(0, ground, 0), Action = Enum.PathWaypointAction.Jump },
                { Position = Vector3.new(8, ground, 0), Action = Enum.PathWaypointAction.Walk },
            }, 8)
            expect(problem).toBeNil()
        end)

        TasteTest.multiplayer("a far object is missing for the player until it has loaded", {
            players = 1,
        }, function(session)
            local player = session.players[1]
            Stage.part("TestFloor", Vector3.new(40, 1, 40), Vector3.new(0, 0, 0))
            Stage.place(player, 0, 0)
            Stage.part("TestNear", Vector3.new(4, 4, 4), Vector3.new(10, 3, 0))
            Stage.part("TestFar", Vector3.new(4, 4, 4), Vector3.new(15000, 0, 0))
            waitUntilLoaded(player, "Workspace.TestNear")
            expect(player:exists("Workspace.TestFar")).toBe(not workspace.StreamingEnabled)
        end)

        TasteTest.multiplayer("a prompt works up close and not from far away", {
            players = 1,
        }, function(session)
            local player = session.players[1]
            Stage.part("TestFloor", Vector3.new(60, 1, 60), Vector3.new(0, 0, 0))
            Stage.place(player, 0, 0)
            local stand = Stage.part("TestStand", Vector3.new(2, 2, 2), Vector3.new(4, 2, 0))
            local prompt = Instance.new("ProximityPrompt")
            prompt.MaxActivationDistance = 10
            prompt.RequiresLineOfSight = false
            local triggered = 0
            prompt.Triggered:Connect(function() triggered += 1 end)
            prompt.Parent = stand
            waitUntilLoaded(player, "Workspace.TestStand.ProximityPrompt")
            task.wait(0.5)
            player:usePrompt("Workspace.TestStand.ProximityPrompt")
            expect.eventually("the prompt fires", function() return triggered end, { within = 3 }).toBe(1)
            stand.Position += Vector3.new(25, 0, 0)
            task.wait(0.5)
            expect(function() player:usePrompt("Workspace.TestStand.ProximityPrompt") end).toThrow("studs")
        end)
    end)
end
