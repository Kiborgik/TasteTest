return function()
    local TasteTest = require("../Start")
    local mute = require("../players/mute")
    local Stage = require("./Stage")
    local runOne = require("./RunOne")
    local describe, expect = TasteTest.describe, TasteTest.expect

    local REMOTE_NAME, PING_NAME, ASK_NAME = "TasteTestSay", "TasteTestPing", "TasteTestAsk"
    local BUTTON = { X = 120, Y = 60 }
    local CANNOT_PRESS = {
        { name = "Covered", reason = "TestScreen%.Cover" },
        { name = "Hidden", reason = "not visible" },
        { name = "Outside", reason = "off screen" },
        { name = "Disabled", reason = "disabled" },
        { name = "Missing", reason = "no 'Missing'" },
        { name = "List.Below", reason = "cut off by List" },
    }

    local function buildScreen(side)
        local gui = Stage.screen(side, "TestScreen")
        Stage.button(gui, "Say", BUTTON, Vector2.new(40, 40)).Activated:Connect(function()
            side.remotes[REMOTE_NAME]:FireServer("hi")
        end)
        Stage.button(gui, "Dead", BUTTON, Vector2.new(40, 120))
        Stage.button(gui, "Covered", BUTTON, Vector2.new(200, 40))
        Stage.button(gui, "Cover", BUTTON, Vector2.new(200, 40)).ZIndex = 5
        Stage.button(gui, "Hidden", BUTTON, Vector2.new(200, 120)).Visible = false
        Stage.button(gui, "Outside", BUTTON, Vector2.new(-500, 40))
        Stage.button(gui, "Disabled", BUTTON, Vector2.new(360, 40)).Interactable = false
        local list = Instance.new("ScrollingFrame")
        list.Name = "List"
        list.Size = UDim2.fromOffset(200, 100)
        list.Position = UDim2.fromOffset(360, 120)
        list.CanvasSize = UDim2.fromOffset(0, 600)
        list.Parent = gui
        Stage.button(list, "Below", BUTTON, Vector2.new(0, 200))
        task.wait()
    end

    local function listen(side)
        side.remotes[REMOTE_NAME].OnClientEvent:Connect(function(text) side.heard = text end)
    end

    local function watchKeys(side)
        side.bothSec = 0
        local UserInputService = game:GetService("UserInputService")
        game:GetService("RunService").Heartbeat:Connect(function(seconds)
            if UserInputService:IsKeyDown(Enum.KeyCode.J) and UserInputService:IsKeyDown(Enum.KeyCode.K) then side.bothSec += seconds end
        end)
    end

    local function buildForm(side)
        local gui = Stage.screen(side, "TestForm")
        local box = Instance.new("TextBox")
        box.Name = "Field"
        box.Size = UDim2.fromOffset(200, 50)
        box.Position = UDim2.fromOffset(40, 120)
        box.Text = ""
        box.Parent = gui
        local list = Instance.new("ScrollingFrame")
        list.Name = "List"
        list.Size = UDim2.fromOffset(200, 150)
        list.Position = UDim2.fromOffset(40, 190)
        list.CanvasSize = UDim2.fromOffset(0, 1500)
        list.Parent = gui
        side.pressed = {}
        for index = 1, 30 do
            local item = Stage.button(list, "Item" .. index, Vector2.new(180, 48), Vector2.new(0, (index - 1) * 50), tostring(index))
            item.Activated:Connect(function() table.insert(side.pressed, item.Name) end)
        end
        local hold = Stage.button(gui, "Hold", Vector2.new(120, 60), Vector2.new(300, 120), "Hold")
        side.holding = false
        hold.InputBegan:Connect(function(input) side.holding = side.holding or input.UserInputType == Enum.UserInputType.Touch end)
        hold.InputEnded:Connect(function(input) if input.UserInputType == Enum.UserInputType.Touch then side.holding = false end end)
        task.wait()
    end

    local function buildFragile(side)
        local gui = Stage.screen(side, "TestFragile")
        local presses = 0
        Stage.button(gui, "Safe", Vector2.new(120, 60), Vector2.new(40, 120), "Safe")
        Stage.button(gui, "Fragile", Vector2.new(120, 60), Vector2.new(200, 120), "Fragile").Activated:Connect(function()
            presses += 1
            if presses == 3 then error("planted crash") end
        end)
        task.wait()
    end

    local function buildLocking(side)
        local gui = Stage.screen(side, "TestLocking")
        local buy = Stage.button(gui, "Buy", BUTTON, Vector2.new(40, 120))
        local PreRender = game:GetService("RunService").PreRender
        local presses = 0
        buy.Activated:Connect(function()
            presses += 1
            for _ = 1, presses % 10 do PreRender:Wait() end
            buy.Interactable = false
            for _ = 1, 3 do PreRender:Wait() end
            buy.Interactable = true
        end)
        task.wait()
    end

    describe("real players", function()
        local remote, made = nil, {}
        local function inStorage(className, name)
            local object = Instance.new(className)
            object.Name = name
            object.Parent = game:GetService("ReplicatedStorage")
            table.insert(made, object)
            return object
        end
        TasteTest.beforeAll(function()
            remote = inStorage("RemoteEvent", REMOTE_NAME)
            remote.OnServerEvent:Connect(function(_, text) remote:FireAllClients(text) end)
            inStorage("RemoteFunction", ASK_NAME)
            inStorage("Folder", PING_NAME)
            inStorage("RemoteEvent", PING_NAME)
        end)
        TasteTest.afterAll(function()
            for _, object in ipairs(made) do object:Destroy() end
        end)

        TasteTest.multiplayer("a player's window is drawn and its character is there from the first action", {
            players = 2,
            client = {
                look = function(side)
                    return { drawn = workspace.CurrentCamera.ViewportSize.X > 1, character = side.player.Character ~= nil }
                end,
            },
        }, function(session)
            for _, side in ipairs(session.players) do expect(side:run("look")).toEqual({ drawn = true, character = true }) end
        end)

        TasteTest.multiplayer("what a player sees starts with the input that Roblox expects", {
            players = 1,
            client = { inputMode = function() return game:GetService("UserInputService").PreferredInput.Name end },
        }, function(session)
            local player = session.players[1]
            expect(player:see()).toEqual(expect.stringMatching("^input: " .. player:run("inputMode")))
        end)

        TasteTest.multiplayer("a muted player hears nothing, also from a sound that is made later", {
            players = 1,
            client = {
                volumes = function(side)
                    local function newSound()
                        local sound = Instance.new("Sound")
                        sound.Parent = side.player.PlayerGui
                        return sound
                    end
                    local early = newSound()
                    mute()
                    local late = newSound()
                    task.wait()
                    local volumes = { early.SoundGroup.Volume, late.SoundGroup.Volume }
                    early:Destroy()
                    late:Destroy()
                    return volumes
                end,
            },
        }, function(session)
            expect(session.players[1]:run("volumes")).toEqual({ 0, 0 })
        end)

        TasteTest.multiplayer("a message is listed as soon as it was sent", {
            players = 2,
            remotes = { REMOTE_NAME },
        }, function(session)
            remote:FireAllClients("now")
            expect(#session:sent(REMOTE_NAME, "server")).toBe(2)
            task.defer(function()
                task.defer(function() remote:FireAllClients("a moment later") end)
            end)
            expect(#session:sent(REMOTE_NAME, "server")).toBe(4)
            expect(session:received(REMOTE_NAME, session.players[2])).toEqual({ { "now" }, { "a moment later" } })
        end)

        local listening = {
            players = 2,
            remotes = { REMOTE_NAME },
            client = { listen = listen, heard = function(side) return side.heard end },
            server = { heard = function() return "hello" end },
        }
        TasteTest.multiplayer("a player listens the way a game does", listening, function(session)
            for _, side in ipairs(session.players) do side:run("listen") end
            remote:FireAllClients("hello")
            session:agree("heard", { within = 5 })
        end)

        TasteTest.multiplayer("the first message of the next test is listed too", listening, function(session)
            remote:FireAllClients("first")
            for _, side in ipairs(session.players) do expect(session:received(REMOTE_NAME, side)).toEqual({ { "first" } }) end
        end)

        TasteTest.multiplayer("a window that hangs cannot prove that nothing was sent", {
            players = 1,
            timeout = 3,
            remotes = { REMOTE_NAME },
            client = {
                hang = function(_, seconds)
                    task.delay(0.1, function()
                        local endsAt = os.clock() + seconds
                        while os.clock() < endsAt do end
                    end)
                end,
            },
        }, function(session)
            local player = session.players[1]
            player:run("hang", 4)
            task.wait(0.4)
            expect(function() session:received(REMOTE_NAME, player) end).toThrow(player.name)
        end)

        TasteTest.multiplayer("a list needs a remote that the test watches and can see", {
            players = 2,
            remotes = { REMOTE_NAME, [ASK_NAME] = "function" },
        }, function(session)
            expect(session:sent(REMOTE_NAME)).toEqual({})
            expect(function() session:sent("Nobody") end).toThrow("Nobody")
            expect(function() session:sent(ASK_NAME) end).toThrow("RemoteFunction")
        end)

        TasteTest.multiplayer("a remote is found although something else has its name", {
            players = 2,
            remotes = { PING_NAME },
        }, function(session)
            session.players[1]:fire(PING_NAME, 1)
            expect(#session:sent(PING_NAME, session.players[1].name)).toBe(1)
            inStorage("RemoteEvent", PING_NAME)
            expect(function() return session.server.remotes[PING_NAME] end).toThrow("two remotes")
        end)

        TasteTest.multiplayer("a crash in a player's own script counts like one on the server", {
            players = 2,
            expectedErrors = { "planted player crash" },
            client = { crash = function() task.spawn(function() error("planted player crash") end) end },
        }, function(session)
            local seen = {}
            local connection = game:GetService("ScriptContext").Error:Connect(function(message) table.insert(seen, message) end)
            TasteTest.onTestFinished(function() connection:Disconnect() end)
            session.players[1]:run("crash")
            expect.eventually("the server hears of it", function() return table.concat(seen, "\n") end, { within = 2 })
                .toEqual(expect.stringMatching("planted player crash"))
        end)

        TasteTest.multiplayer("a warning on a player's side is a warning of the run", {
            players = 1,
            client = { complain = function() warn("TasteTest self-test warning of a player") end },
        }, function(session)
            local heard = {}
            local connection = game:GetService("LogService").MessageOut:Connect(function(message) table.insert(heard, message) end)
            TasteTest.onTestFinished(function() connection:Disconnect() end)
            session.players[1]:run("complain")
            expect.eventually("the output of the server", function() return heard end)
                .toContain(expect.stringMatching("self%-test warning of a player"))
        end)

        TasteTest.multiplayer("a click travels to everyone, and a player can leave", {
            players = 2,
            timeout = 180,
            remotes = { REMOTE_NAME },
            client = { build = buildScreen, listen = listen, heard = function(side) return side.heard end },
            server = { heard = function() return "hi" end },
        }, function(session)
            for _, side in ipairs(session.players) do
                side:run("listen")
                side:run("build")
            end
            local first, second = session.players[1], session.players[2]
            local clickedAt = os.clock()
            first:click("PlayerGui.TestScreen.Say")
            session:agree("heard")
            TasteTest.value("seconds until everyone heard it", ("%.2f"):format(os.clock() - clickedAt))
            expect(#session:sent(REMOTE_NAME, first.name)).toBe(1)
            expect(#session:sent(REMOTE_NAME, "server")).toBe(2)
            expect(TasteTest.matcherUtils.format(first.player)).never.toEqual(expect.stringMatching(first.player.Name))
            session:leave(second)
            expect(#session.players).toBe(1)
        end)

        TasteTest.multiplayer("somebody leaves and somebody else comes", {
            players = 2,
            timeout = 180,
        }, function(session)
            session:leave(session.players[2])
            session:join()
            expect(#session.players).toBe(2)
        end)

        TasteTest.multiplayer("the next test starts with the first players again", {
            players = 2,
        }, function(session)
            local ids = {}
            for index, side in ipairs(session.players) do ids[index] = side.player.UserId end
            table.sort(ids)
            expect(ids).toEqual({ -2, -1 })
        end)

        TasteTest.multiplayer("a player who joins late takes part like the others", {
            players = 2,
            timeout = 180,
            remotes = { REMOTE_NAME },
            client = { build = buildScreen, listen = listen, heard = function(side) return side.heard end },
            server = { heard = function() return "hi" end },
        }, function(session)
            local late = session:join()
            expect(#session.players).toBe(3)
            for _, side in ipairs(session.players) do
                side:run("listen")
                side:run("build")
            end
            late:click("PlayerGui.TestScreen.Say")
            session:agree("heard")
            expect(#session:sent(REMOTE_NAME, late.name)).toBe(1)
            expect(#session:sent(REMOTE_NAME, "server")).toBe(3)
        end)

        TasteTest.multiplayer("a button that does nothing fails the test", {
            players = 1,
            remotes = { REMOTE_NAME },
            client = { build = buildScreen, listen = listen, heard = function(side) return side.heard end },
        }, function(session)
            local player = session.players[1]
            player:run("listen")
            player:run("build")
            local function answers(button)
                return runOne(function()
                    player:click("PlayerGui.TestScreen." .. button)
                    expect.eventually("the server answers", function() return player:run("heard") end, { within = 2 }).toBe("hi")
                end, { wait = task.wait, timeout = 10 })
            end
            expect((answers("Dead"))).toBe(false)
            expect((answers("Say"))).toBe(true)
        end)

        TasteTest.multiplayer("a button that was made a moment ago can be clicked", {
            players = 1,
            client = {
                openAndClick = function(side)
                    local presses = 0
                    Stage.button(Stage.screen(side, "TestFresh"), "Buy", BUTTON, Vector2.new(200, 40)).Activated:Connect(function() presses += 1 end)
                    require("../players/actions").list.click(side, "PlayerGui.TestFresh.Buy")
                    return presses
                end,
            },
        }, function(session)
            expect(session.players[1]:run("openAndClick")).toBe(1)
        end)

        TasteTest.multiplayer("a button is found by its name anywhere on the screen", {
            players = 1,
            remotes = { REMOTE_NAME },
            client = { build = buildScreen },
        }, function(session)
            local player = session.players[1]
            player:run("build")
            player:click("PlayerGui >> #TestScreen >> #Say")
            expect(session:received(REMOTE_NAME, session.server)).toEqual({ { "hi" } })
            expect(function() player:click("PlayerGui.TestScreen >> #Nobody") end).toThrow("nothing")
            expect(function() player:click("PlayerGui.TestScreen >> TextButton") end).toThrow("Say.*Dead")
        end)

        TasteTest.multiplayer("a question about an object gets a clear answer", {
            players = 1,
            client = { build = buildScreen },
        }, function(session)
            local player = session.players[1]
            player:run("build")
            expect(player:exists("PlayerGui.TestScreen.Say")).toBe(true)
            expect(player:exists("PlayerGui.TestScreen >> TextButton")).toBe(true)
            expect(player:exists("PlayerGui.TestScreen >> #Nobody")).toBe(false)
            expect(player:exists("PlayerGui.NoScreen >> #Say")).toBe(false)
            expect(function() player:exists("PlayerGui.TestScreen >> #Say[") end).toThrow()
        end)

        TasteTest.multiplayer("an action refuses an option that nobody knows", {
            players = 1,
            client = { build = buildScreen },
        }, function(session)
            local player = session.players[1]
            player:run("build")
            expect(function() player:playRandomly({ noLiveData = true, setps = 3 }) end).toThrow("setps")
            expect(function() player:canSee("Workspace", { atLest = 1 }) end).toThrow("atLest")
            expect(function() player:checkUi("PlayerGui.TestScreen", { minTpa = 1 }) end).toThrow("minTpa")
            expect(function() player:checkUi("PlayerGui.TestScreen", { skip = { "overlaps" } }) end).toThrow("overlaps")
        end)

        TasteTest.multiplayer("random play with nothing to press fails", {
            players = 1,
            client = { build = buildScreen },
        }, function(session)
            local player = session.players[1]
            player:run("build")
            expect(function() player:playRandomly({ noLiveData = true, root = "PlayerGui.TestScreen.Say", steps = 3 }) end).toThrow("nothing")
        end)

        TasteTest.multiplayer("a press says why a person could not do it", {
            players = 1,
            client = { build = buildScreen },
        }, function(session)
            local player = session.players[1]
            player:run("build")
            for _, row in ipairs(CANNOT_PRESS) do
                expect(function() player:click("PlayerGui.TestScreen." .. row.name) end).toThrow(row.reason)
            end
        end)

        TasteTest.multiplayer("a player types, scrolls to the last item and taps it", {
            players = 1,
            client = {
                build = buildForm,
                pressed = function(side) return side.pressed end,
                typed = function(side) return side.player.PlayerGui.TestForm.Field.Text end,
                removeFirst = function(side) side.player.PlayerGui.TestForm.List.Item1:Destroy() end,
            },
        }, function(session)
            local player = session.players[1]
            player:run("build")
            player:type("PlayerGui.TestForm.Field", "sam")
            expect(player:run("typed")).toBe("sam")
            player:tap("PlayerGui.TestForm.List.Item1")
            player:scrollTo("PlayerGui.TestForm.List.Item30")
            player:tap("PlayerGui.TestForm.List.Item30")
            expect(player:run("pressed")).toEqual({ "Item1", "Item30" })
            player:run("removeFirst")
            expect(function() player:tap("PlayerGui.TestForm.List.Item1") end).toThrow("Item1")
        end)

        TasteTest.multiplayer("a held touch survives a switch to the keyboard and the mouse", {
            players = 1,
            client = {
                build = buildForm,
                holding = function(side) return side.holding end,
                device = function() return game:GetService("UserInputService"):GetLastInputType().Name end,
                hasMouse = function() return game:GetService("UserInputService").MouseEnabled end,
            },
        }, function(session)
            local player = session.players[1]
            player:run("build")
            player:press("PlayerGui.TestForm.Hold")
            expect(player:run("device")).toBe("Touch")
            player:key("J")
            expect(player:run("device")).toBe("Keyboard")
            player:click("PlayerGui.TestForm.Field")
            expect(player:run("device")).toEqual(expect.stringMatching(if player:run("hasMouse") then "^Mouse" else "^Touch"))
            expect(player:run("holding")).toBe(true)
            player:release("PlayerGui.TestForm.Hold")
            expect(player:run("holding")).toBe(false)
        end)

        local formOf = {
            players = 2,
            client = { build = buildForm, holding = function(side) return side.holding end },
        }
        TasteTest.multiplayer("a test may end with a finger still down", formOf, function(session)
            local player = session.players[1]
            player:run("build")
            player:press("PlayerGui.TestForm.Hold")
            expect.eventually("the finger is down", function() return player:run("holding") end).toBe(true)
        end)

        TasteTest.multiplayer("the next test starts with nothing held", formOf, function(session)
            expect.eventually("the finger is up", function() return session.players[1]:run("holding") end, { within = 2 }).toBe(false)
        end)

        TasteTest.multiplayer("random play finds a planted crash and repeats it from its seed", {
            players = 1,
            expectedErrors = { "planted crash" },
            client = { build = buildFragile },
        }, function(session)
            local player = session.players[1]
            local function crashText()
                player:run("build")
                local _, text = pcall(function()
                    player:playRandomly({ noLiveData = true, root = "PlayerGui.TestFragile", seed = 7, steps = 60 })
                end)
                return text
            end
            local text = crashText()
            expect(text).toEqual(expect.stringMatching("seed 7[^\n]*planted crash"))
            expect(crashText()).toBe(text)
            expect(function() player:playRandomly({ root = "PlayerGui.TestFragile" }) end).toThrow("noLiveData")
        end)

        TasteTest.multiplayer("random play does not blame the game for a button that locks in between", {
            players = 1,
            client = { build = buildLocking },
        }, function(session)
            local player = session.players[1]
            player:run("build")
            expect(player:playRandomly({ noLiveData = true, root = "PlayerGui.TestLocking", steps = 60 })).toBeGreaterThan(0)
        end)

        TasteTest.multiplayer("a second session gets what the first one returned", {
            players = 1,
        }, function(session)
            expect(#session.players).toBe(1)
            return { coins = 40 }
        end, function(_, carried)
            expect(carried).toEqual({ coins = 40 })
        end)

        TasteTest.multiplayer("two held keys stay down", {
            players = 1,
            client = { watchKeys = watchKeys, bothSec = function(side) return side.bothSec end },
        }, function(session)
            local player = session.players[1]
            player:run("watchKeys")
            player:hold({ "J", "K" }, 0.5)
            expect(player:run("bothSec")).toBeGreaterThan(0.4)
        end)
    end)
end
