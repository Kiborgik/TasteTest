return function()
    local TasteTest = require("../Start")
    local Gaps = require("../reports/gaps")
    local Limits = require("../checks/limits")
    local DailyReward = require("./DailyReward")
    local runOne = require("./RunOne")
    local it, expect = TasteTest.it, TasteTest.expect
    local describe = if type(game) == "userdata" then TasteTest.describe else TasteTest.describe.skip

    local function newPart(name, parent)
        local part = Instance.new("Part")
        part.Name = name
        part.Parent = parent
        return part
    end

    describe("inside Roblox", function()
        it("names a part that was left in the test world, and removes it", function()
            local world = nil
            local ok, err = runOne(function()
                world = TasteTest.world()
                newPart("Forgotten", world)
                expect(1).toBe(1)
            end)
            expect(ok).toBe(false)
            expect(err).toEqual(expect.stringMatching("Forgotten"))
            expect(world.Parent).toBeNil()
        end)

        it("puts a property of an object back after a failed test", function()
            local part = newPart("Swapped")
            local during = nil
            runOne(function()
                TasteTest.swap(part, "Transparency", 1)
                during = part.Transparency
                error("the test broke")
            end)
            expect(during).toBe(1)
            expect(part.Transparency).toBe(0)
            part:Destroy()
        end)

        it("puts an attribute back after a failed test, also one that wasn't there before", function()
            local part = newPart("Swapped")
            part:SetAttribute("Level", 3)
            local during = nil
            runOne(function()
                TasteTest.swap(part, "$Level", 4)
                TasteTest.swap(part, "$Shield", true)
                during = { part:GetAttribute("Level"), part:GetAttribute("Shield") }
                error("the test broke")
            end)
            expect(during).toEqual({ 4, true })
            expect(part).toHaveAttribute("Level", 3)
            expect(part:GetAttribute("Shield")).toBeNil()
            part:Destroy()
        end)

        it("gives the test clock only to the module it was installed in", function()
            local clock = TasteTest.clock({ epoch = 1000 })
            clock.install(DailyReward)
            local reward = DailyReward.new()
            reward.claim()
            expect(reward.claimedAt).toBe(1000)
            expect(os.time()).toBeGreaterThan(clock.time() + DailyReward.DAY)
            clock.advance(DailyReward.DAY)
        end)

        it("knows what a player is still missing", function()
            local folder = Instance.new("Folder")
            local link = require("../players/link").create(folder, script)
            local player = { Name = "Late", Parent = nil }
            expect(link.problemWith(player)).toEqual(expect.stringMatching("left"))
            player.Parent = game
            expect(link.problemWith(player)).toEqual(expect.stringMatching("window"))
            link.ready[player] = true
            expect(link.problemWith(player)).toEqual(expect.stringMatching("character"))
            player.Character = newPart("Body", workspace)
            expect(link.problemWith(player)).toBeNil()
            player.Character:Destroy()
            folder:Destroy()
        end)

        it("starts runs with the code that is in the folder now, not with the code it loaded first", function()
            local copy = script.Parent.Parent:Clone()
            copy.Parent = workspace
            local studio = require(copy.Start).studio
            expect(studio.start).toBeDefined()
            copy.studio.run:Destroy()
            local newer = copy.fakes.scheduler:Clone()
            newer.Name = "run"
            newer.Parent = copy.studio
            expect(studio.start).toBeNil()
            expect(studio.advance).toBeDefined()
            copy:Destroy()
        end)

        it("tells modules with one name apart by their folder when it looks for gaps", function()
            local root = Instance.new("Folder")
            for _, name in ipairs({ "Tested", "Forgotten" }) do
                local folder = Instance.new("Folder")
                folder.Name = name
                folder.Parent = root
                script.Parent.Shop:Clone().Parent = folder
            end
            script.Parent["Shop.spec"]:Clone().Parent = root.Tested
            local gaps = Gaps.finish(Gaps.track(root))
            root:Destroy()
            expect(gaps.withoutSpec).toEqual({ { name = "Forgotten.Shop", calls = 0 } })
        end)

        it("tells errors of scripts and warnings apart from the rest of the earlier output", function()
            local Kind = Enum.MessageType
            local errors, warnings = require("../running/capture").earlier({
                { messageType = Kind.MessageError, message = "ServerScriptService.Shop:12: no price" },
                { messageType = Kind.MessageInfo, message = "Stack Begin" },
                { messageType = Kind.MessageError, message = "an error without a place" },
                { messageType = Kind.MessageInfo, message = "Stack Begin" },
                { messageType = Kind.MessageError, message = "ServerScriptService.Broken:3: Expected 'end'" },
                { messageType = Kind.MessageError, message = "a file of Studio could not be loaded" },
                { messageType = Kind.MessageWarning, message = "an image is missing" },
                { messageType = Kind.MessageOutput, message = "Shop:1: hello" },
            })
            expect(errors).toEqual({
                "ServerScriptService.Shop:12: no price", "an error without a place", "ServerScriptService.Broken:3: Expected 'end'",
            })
            expect(warnings).toEqual({ "an image is missing" })
        end)

        it("says so when a run starts from a copy outside the place", function()
            expect(TasteTest.studio.run(nil, { folder = Instance.new("Folder") })).toMatchObject({
                ok = false, problem = expect.stringMatching("outside the place"),
            })
        end)

        it("names the objects when they keep piling up", function()
            local folder = Instance.new("Folder")
            folder.Parent = workspace
            local problem = Limits.growthProblem(function() newPart("Extra", folder) end, { times = 400, memoryKb = math.huge })
            folder:Destroy()
            expect(problem).toEqual(expect.stringMatching("objects"))
        end)

        it.each({
            { by = "class", selector = "Part" },
            { by = "tag", selector = ".TasteTestPad" },
            { by = "name", selector = "#Pad" },
            { by = "attribute", selector = "[$PlotIndex = 2]" },
        })("finds an object by its $by", function(row)
            local folder = Instance.new("Folder")
            local pad = newPart("Pad", folder)
            pad:SetAttribute("PlotIndex", 2)
            pad:AddTag("TasteTestPad")
            local found = TasteTest.find(folder, row.selector)
            folder:Destroy()
            expect(#found).toBe(1)
            expect(found[1].object).toBe(pad)
        end)
    end)
end
