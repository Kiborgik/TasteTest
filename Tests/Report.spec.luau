return function()
    local TasteTest = require("../Start")
    local Report = require("../reports/report")
    local runOne = require("./RunOne")
    local describe, it, expect = TasteTest.describe, TasteTest.it, TasteTest.expect

    local function row(id, outcome, fields)
        local made = { id = id, path = id, outcome = outcome, setupSec = 0, bodySec = 0, cleanupSec = 0 }
        for key, value in pairs(fields or {}) do made[key] = value end
        return made
    end

    local function verdict(tests, fields)
        local made = { ok = false, tests = tests, failures = {}, events = {}, durationSec = 0 }
        for key, value in pairs(fields or {}) do made[key] = value end
        return made
    end

    local function count(text, part)
        local _, found = string.gsub(text, part, "")
        return found
    end

    describe("the short report", function()
        it("shows one cause once and names every test it hit", function()
            local text = TasteTest.report(verdict({
                row("first", "failed", { error = "setup-broke" }),
                row("second", "failed", { error = "setup-broke" }),
            }))
            expect(count(text, "setup%-broke")).toBe(1)
            expect(text).toEqual(expect.stringMatching("first"))
            expect(text).toEqual(expect.stringMatching("second"))
        end)

        it("gives the line that runs exactly the failed test again", function()
            local rerun = TasteTest.spy(function() return "RERUN-LINE" end)
            local text = TasteTest.report(verdict({ row("a", "passed"), row("b", "failed", { error = "x" }) }), { rerun = rerun })
            expect(rerun).toHaveBeenCalledWith({ "b" })
            expect(text).toEqual(expect.stringMatching("RERUN%-LINE"))
        end)

        it("names skipped tests before the failures", function()
            local text = TasteTest.report(verdict({ row("broken", "failed", { error = "x" }), row("left-out", "skipped", { reason = "only" }) }))
            expect(string.find(text, "left%-out")).toBeLessThan(string.find(text, "broken"))
        end)

        it("names a few tests that were left out, and only counts many", function()
            local many = {}
            for index = 1, 30 do table.insert(many, row("many-" .. index, "skipped", { reason = "needs real players" })) end
            table.insert(many, row("one-more", "skipped", { reason = "ids" }))
            local text = TasteTest.report(verdict(many))
            expect(count(text, "many%-")).toBe(0)
            expect(text).toEqual(expect.stringMatching("needs real players[^\n]*30"))
            expect(text).toEqual(expect.stringMatching("one%-more"))
        end)

        it("shows warnings nobody expected and mistakes in specs, also when green", function()
            local text = TasteTest.report(verdict({ row("a", "passed") }, {
                ok = true, warnings = { "bad-template" }, unexpectedWarnings = { "strange-warning" },
            }))
            expect(text).toEqual(expect.stringMatching("bad%-template"))
            expect(text).toEqual(expect.stringMatching("strange%-warning"))
        end)

        it("says how many changes weakTests tried, also when every one was noticed", function()
            local function textWith(unnoticed)
                return TasteTest.report(verdict({ row("a", "passed") }, { ok = true, weakTests = { tried = 37, unnoticed = unnoticed } }))
            end
            expect(textWith({})).toEqual(expect.stringMatching("37"))
            expect(textWith({ "Shop, line 3" })).toEqual(expect.stringMatching("37[^\n]*1"))
            expect(textWith({ "Shop, line 3" })).toEqual(expect.stringMatching("Shop, line 3"))
        end)

        it("shows a repeated warning once with its number, so it can't hide another one", function()
            local warnings = table.create(12, "the same warning")
            table.insert(warnings, "a rare warning")
            local text = TasteTest.report(verdict({ row("a", "passed") }, { ok = true, unexpectedWarnings = warnings }))
            expect(count(text, "the same warning")).toBe(1)
            expect(text).toEqual(expect.stringMatching("the same warning[^\n]*12"))
            expect(text).toEqual(expect.stringMatching("a rare warning"))
        end)

        it("starts with changed snapshots", function()
            local text = TasteTest.report(verdict({ row("left-out", "skipped", { reason = "skip" }) }, {
                snapshots = { new = {}, changed = { ["shop #1"] = "60" } },
            }))
            expect((string.find(text, "shop #1", 1, true))).toBeLessThan((string.find(text, "left-out", 1, true)))
        end)

        it("says which tests had real players and which simulated ones", function()
            local text = TasteTest.report(verdict({
                row("a", "passed", { players = "real" }), row("b", "passed", { players = "simulated" }),
                row("c", "passed", { players = "simulated" }), row("d", "passed"),
            }))
            expect(text).toEqual(expect.stringMatching("1[^\n]*real[^\n]*2[^\n]*simulated"))
        end)

        it("keeps every problem of a test and drops only the traces", function()
            local _, err = runOne(function()
                TasteTest.clock().delay(1, function() end)
                error("first-problem")
            end)
            local text = TasteTest.report(verdict({ row("a", "failed", { error = err }) }))
            expect(text).toEqual(expect.stringMatching("first%-problem"))
            expect(text).toEqual(expect.stringMatching("left behind"))
            expect(count(text, "TRACE")).toBe(0)
        end)

        it("cuts a value or an error that would flood it", function()
            local flood = string.rep("🗡️", 20000)
            local text = TasteTest.report(verdict({
                row("a", "failed", { error = flood, values = { { name = "bag", value = flood } } }),
            }))
            expect(#text).toBeLessThan(3000)
            expect(utf8.len(text)).toBeDefined()
        end)

        it("leaves out traces and private paths", function()
            local text = TasteTest.report(verdict({
                row("a", "failed", { error = "C:\\Users\\sam\\game\\Shop.luau:3: broke at /home/sam/x\n--TRACE--\nsecret-trace" }),
            }))
            expect(count(text, "sam")).toBe(0)
            expect(count(text, "secret%-trace")).toBe(0)
        end)

        it("shortens the project's own folder", function()
            expect(Report.clean("D:/work/game/src/Shop.luau:3", "D:/work/game")).toBe("./src/Shop.luau:3")
        end)
    end)

    describe("other views of the same run", function()
        it("maps every outcome to a CTRF status", function()
            local ctrf = TasteTest.ctrf(verdict({
                row("a", "passed"), row("b", "failed", { error = "x" }), row("c", "skipped"), row("d", "knownBug"), row("e", "notMeasured"),
            }))
            expect(ctrf.results.summary).toMatchObject({ tests = 5, passed = 1, failed = 1, skipped = 1, other = 2, pending = 0 })
        end)

        it("puts problems of the whole run and of hooks into the errors of CTRF", function()
            local results = TasteTest.ctrf(verdict({ row("a", "passed") }, {
                failures = { { kind = "warningGate", path = "(warning gate)", error = "a strange warning" } },
                beforeAllErrors = { { path = "shop", error = "setup broke" } },
            })).results
            expect(results.errors).toEqual({
                { message = expect.stringMatching("warning gate.*a strange warning") },
                { message = expect.stringMatching("shop.*setup broke") },
            })
            expect(results.summary.failed).toBe(0)
        end)

        it("gives CTRF no errors for a clean run or for a failed test", function()
            local failed = verdict({ row("a", "failed", { error = "x" }) }, { failures = { { kind = "test", id = "a", path = "a", error = "x" } } })
            expect(TasteTest.ctrf(verdict({ row("a", "passed") })).results.errors).toBeNil()
            expect(TasteTest.ctrf(failed).results.errors).toBeNil()
        end)

        it("gives the timeline a lane for each player and escapes text", function()
            local page = TasteTest.timeline(verdict({}, {
                events = { { type = "message", at = 0, clock = 0, from = "Player1", to = "server", remote = "Buy", args = "<b>" } },
            }))
            expect(count(page, "<th>")).toBe(4)
            expect(count(page, "&lt;b&gt;")).toBe(1)
        end)
    end)
end
