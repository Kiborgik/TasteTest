return function()
    local TasteTest = require("../Start")
    local Panel = require("../reports/panel")
    local Stage = require("./Stage")
    local describe, expect = TasteTest.describe, TasteTest.expect

    local BUTTON = { X = 120, Y = 60 }
    local MISTAKES = {
        { rule = "tapSize", name = "Small", numbers = "20[^\n]*44" },
        { rule = "onScreen", name = "Outside", numbers = "30" },
        { rule = "overlap", name = "Cover", numbers = "60" },
        { rule = "textFits", name = "Cut" },
        { rule = "gamepad", name = "MouseOnly" },
    }

    local function build(side)
        local gui = Stage.screen(side, "TestScreen")
        Stage.button(gui, "Fine", BUTTON, Vector2.new(40, 40))
        Stage.button(gui, "Small", Vector2.new(20, 20), Vector2.new(200, 40), "x")
        Stage.button(gui, "Cut", Vector2.new(60, 60), Vector2.new(260, 40), "far too long for this button")
        Stage.button(gui, "Covered", BUTTON, Vector2.new(360, 40))
        Stage.button(gui, "Cover", BUTTON, Vector2.new(360, 40))
        Stage.button(gui, "Outside", BUTTON, Vector2.new(-30, 120))
        Stage.button(gui, "MouseOnly", BUTTON, Vector2.new(200, 120)).Selectable = false
        Stage.button(gui, "Snug", BUTTON, Vector2.new(360, 120), "Rebirth now")
        task.wait()
    end

    local CLIENT = {
        build = build,
        hide = function(side) side.player.PlayerGui.TestScreen.Enabled = false end,
        follow = function(side, options) expect(side.player.PlayerGui.TestScreen).toFollowUiRules(options) end,
        viewport = function()
            local size = workspace.CurrentCamera.ViewportSize
            return size.X, size.Y
        end,
        panel = function(side)
            local panel = Panel.open()
            panel.onEvent({ type = "testStarted", path = "a test" })
            panel.onEvent({ type = "step", name = "a step" })
            local gui = side.player.PlayerGui.TasteTestPanel
            local text = gui.TextLabel.Text
            panel.point(gui.TextLabel)
            local marked = gui:FindFirstChildOfClass("Frame") ~= nil
            panel.close()
            return text, marked
        end,
    }

    local function pattern(rule, name, numbers)
        return expect.stringMatching(("%s: [^\n]*%s[^\n]*%s"):format(rule, name, numbers or ""))
    end

    describe("a screen", function()
        TasteTest.multiplayer("breaks a rule for every planted mistake, with the numbers", {
            players = 1,
            client = CLIENT,
        }, function(session)
            local player = session.players[1]
            player:run("build")
            local width, height = player:run("viewport")
            TasteTest.value("viewport", ("%d x %d"):format(width, height))
            local found = table.concat(player:checkUi("PlayerGui.TestScreen"), "\n")
            for _, mistake in ipairs(MISTAKES) do
                expect(found).toEqual(pattern(mistake.rule, mistake.name, mistake.numbers))
            end
            expect(found).never.toEqual(expect.stringMatching("Fine"))
            expect(function() player:run("follow") end).toThrow("Small")
        end)

        TasteTest.multiplayer("breaks with longer words only where there is no room", {
            players = 1,
            client = CLIENT,
        }, function(session)
            local player = session.players[1]
            player:run("build")
            local plain = table.concat(player:checkUi("PlayerGui.TestScreen"), "\n")
            local longer = table.concat(player:checkUi("PlayerGui.TestScreen", { longerText = 1.8 }), "\n")
            expect(plain).never.toEqual(pattern("textFits", "Snug"))
            expect(longer).toEqual(pattern("textFits", "Snug"))
        end)

        TasteTest.multiplayer("lets one object break one rule when that is meant", {
            players = 1,
            client = CLIENT,
        }, function(session)
            local player = session.players[1]
            player:run("build")
            local found = table.concat(player:checkUi("PlayerGui.TestScreen", {
                except = { gamepad = { "MouseOnly" }, overlap = { "Cover" }, onScreen = { "Small" } },
            }), "\n")
            expect(found).never.toEqual(pattern("gamepad", "MouseOnly"))
            expect(found).never.toEqual(pattern("overlap", "Cover"))
            expect(found).toEqual(pattern("tapSize", "Small"))
        end)

        TasteTest.multiplayer("proves nothing while it is hidden", {
            players = 1,
            client = CLIENT,
        }, function(session)
            local player = session.players[1]
            player:run("build")
            player:run("hide")
            expect(player:checkUi("PlayerGui.TestScreen")).toEqual({ expect.stringMatching("TestScreen") })
        end)

        TasteTest.multiplayer("can hold the live panel, which shows the step and marks an object", {
            players = 1,
            client = CLIENT,
        }, function(session)
            local text, marked = session.players[1]:run("panel")
            expect(text).toBe("a test\na step")
            expect(marked).toBe(true)
        end)
    end)
end
