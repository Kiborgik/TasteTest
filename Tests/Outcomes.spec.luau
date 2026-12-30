return function()
    local TasteTest = require("../Start")
    local ordered = require("../running/ordered")
    local Select = require("../running/select")
    local runOne = require("./RunOne")
    local describe, it, expect = TasteTest.describe, TasteTest.it, TasteTest.expect

    local function outcomeOf(body, test)
        local _, _, row = runOne(body, { test = test })
        return row.outcome
    end

    describe("what a test ends as", function()
        it("fails without a check, unless it has none on purpose", function()
            expect(outcomeOf(function() end)).toBe("failed")
            expect(outcomeOf(function() end, { checks = false })).toBe("passed")
        end)

        it("counts plain asserts as checks", function()
            expect(outcomeOf(function() TasteTest.assert(1 == 1) end)).toBe("passed")
            expect(outcomeOf(function() TasteTest.assert(1 == 2) end)).toBe("failed")
        end)

        it("keeps 'could not measure' apart from passed and failed", function()
            expect(outcomeOf(function() TasteTest.cannotMeasure("no camera") end)).toBe("notMeasured")
        end)

        it("still fails when a check broke before it could not measure", function()
            expect(outcomeOf(function()
                expect.soft(1).toBe(2)
                TasteTest.cannotMeasure("no camera")
            end)).toBe("failed")
        end)

        it("fails when a failed check was caught by a pcall, but not inside toThrow", function()
            local function failing() expect(1).toBe(2) end
            expect(outcomeOf(function()
                pcall(failing)
                expect(1).toBe(1)
            end)).toBe("failed")
            expect(outcomeOf(function() expect(failing).toThrow() end)).toBe("passed")
        end)

        it("fails when a pcall inside toThrow caught a check that nobody expected", function()
            local function hidden() pcall(function() expect(1).toBe(2) end) end
            expect(outcomeOf(function() expect(hidden).never.toThrow() end)).toBe("failed")
            expect(outcomeOf(function()
                expect(function()
                    hidden()
                    error("something else")
                end).toThrow("something else")
            end)).toBe("failed")
        end)

        it("fails when a connection is left behind, unless that is allowed", function()
            local function leaves()
                TasteTest.signal():Connect(function() end)
                expect(1).toBe(1)
            end
            expect(outcomeOf(leaves)).toBe("failed")
            expect(outcomeOf(leaves, { leftovers = true })).toBe("passed")
        end)

        it("keeps steps, values and times in its row", function()
            local _, _, row = runOne(function()
                TasteTest.step("sells")
                TasteTest.value("coins", 5)
                expect(1).toBe(1)
            end)
            expect(row).toMatchObject({ lastStep = "sells", checks = 1, values = { { name = "coins", value = "5" } } })
            expect(row.setupSec).toBeGreaterThanOrEqual(0)
            expect(row.bodySec).toBeGreaterThanOrEqual(0)
        end)
    end)

    describe("a list from Roblox", function()
        it("gets one order, and equal names stay as they came", function()
            local first, second = { name = "b", at = 1 }, { name = "b", at = 2 }
            expect(ordered({ first, { name = "a" }, second }, function(item) return item.name end)).toEqual({ { name = "a" }, first, second })
        end)
    end)

    describe("choosing tests", function()
        local function newRun()
            local function test(name, file, id) return { kind = "test", name = name, file = file, id = id } end
            return {
                hasOnly = false,
                root = {
                    kind = "describe",
                    items = {
                        test("one", "Game.Shop.spec", "SHOP-1"),
                        { kind = "describe", name = "group", items = { test("two", "Game.Shop.spec") } },
                        test("three", "Game.Mine.spec"),
                    },
                },
            }
        end

        local function chosen(opts)
            local run = newRun()
            Select.mark(run, opts)
            local names = {}
            local function visit(node)
                for _, item in ipairs(node.items) do
                    if item.kind == "describe" then visit(item) elseif not item.skipReason then table.insert(names, item.name) end
                end
            end
            visit(run.root)
            return names
        end

        it.each({
            { case = "a fixed ID", opts = { ids = { "SHOP-1" } }, expected = { "one" } },
            { case = "a full name", opts = { ids = { "group > two" } }, expected = { "two" } },
            { case = "a file", opts = { files = { "Mine.spec" } }, expected = { "three" } },
            { case = "a file as the report writes it", opts = { files = { "Game.Mine.spec" } }, expected = { "three" } },
            { case = "a file with its folder", opts = { files = { "Game/Mine.spec" } }, expected = { "three" } },
            { case = "the first half", opts = { shard = { index = 1, count = 2 } }, expected = { "one", "two" } },
            { case = "the second half", opts = { shard = { index = 2, count = 2 } }, expected = { "three" } },
        })("picks by $case", function(row)
            expect(chosen(row.opts)).toEqual(row.expected)
        end)

        it("asks the filter once for each test", function()
            local filter = TasteTest.spy(function() return true end)
            chosen({ filter = filter })
            expect(filter).toHaveBeenCalledTimes(3)
        end)

        it("reports an ID that two tests share", function()
            local run = newRun()
            run.root.items[3].id = "SHOP-1"
            expect(#Select.mark(run, {}).duplicates).toBe(1)
        end)

        it("tells two files with one name apart by their folder", function()
            local function chosenBy(file)
                local function test(name, from) return { kind = "test", name = name, file = from } end
                local items = { test("root", "Game.Config.spec"), test("nested", "Game.Predicates.Config.spec") }
                Select.mark({ hasOnly = false, root = { kind = "describe", items = items } }, { files = { file } })
                local names = {}
                for _, item in ipairs(items) do
                    if not item.skipReason then table.insert(names, item.name) end
                end
                return names
            end
            expect(chosenBy("Predicates/Config.spec")).toEqual({ "nested" })
            expect(chosenBy("Game.Config.spec")).toEqual({ "root" })
            expect(chosenBy("Config.spec")).toEqual({ "root", "nested" })
        end)

        it("reports two tests with one name, and where they are", function()
            local run = newRun()
            run.root.items[2] = { kind = "test", name = "three", file = "Game.Shop.spec" }
            local duplicates = Select.mark(run, {}).duplicates
            expect(#duplicates).toBe(1)
            expect(duplicates[1]).toEqual(expect.stringMatching("three.*Game%.Shop%.spec.*Game%.Mine%.spec"))
        end)

        it("names every chosen file and ID that doesn't exist", function()
            local unknown = Select.mark(newRun(), {
                files = { "Mine.spec", "Game.Shpo.spec" },
                ids = { "SHOP-1", "group > two", "SHOP-9" },
            }).unknown
            expect(#unknown).toBe(2)
            expect(unknown[1]).toEqual(expect.stringMatching("Shpo"))
            expect(unknown[2]).toEqual(expect.stringMatching("SHOP%-9"))
        end)
    end)
end
