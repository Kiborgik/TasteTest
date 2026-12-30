return function()
    local TasteTest = require("../Start")
    local Passes = require("../studio/passes")
    local Run = require("../studio/run")
    local describe, it, expect = TasteTest.describe, TasteTest.it, TasteTest.expect

    describe("a run whose options do not fit together", function()
        it.each({
            { case = "an option nobody knows", options = { strictWarning = true }, problem = "strictWarning" },
            { case = "an account nobody knows", options = { players = 1, account = "yours" }, problem = "mine, test" },
            { case = "your own account for two players", options = { players = 2, account = "mine" }, problem = "one player" },
            { case = "your own account without players", options = { account = "mine" }, problem = "one player" },
            { case = "a device with a test account", options = { device = "iphone_13" }, problem = 'account = "mine"' },
            { case = "weak tests with players", options = { players = 1, weakTests = {} }, problem = "without players" },
            { case = "several devices with a test account", options = { devices = { "iphone_13" } }, problem = 'account = "mine"' },
        })("$case stops before a window opens", function(row)
            expect(TasteTest.studio.run(nil, row.options)).toMatchObject({ ok = false, problem = expect.stringMatching(row.problem) })
        end)
    end)

    describe("running only what failed", function()
        local function last(options)
            return {
                options = options,
                verdict = { tests = { { id = "a", outcome = "failed" }, { id = "b", outcome = "passed" }, { id = "c", outcome = "notMeasured" } } },
            }
        end

        it("keeps the players, the network and the devices of the last run", function()
            expect(Run.again({ failed = true, timeout = 9 }, last({ players = 2, network = "3g", devices = { "iphone_13" } }))).toEqual({
                ids = { "a", "c" }, players = 2, network = "3g", devices = { "iphone_13" }, timeout = 9,
            })
        end)

        it("takes what is asked for now over what was asked for then", function()
            expect(Run.again({ failed = true, players = 1 }, last({ players = 2 })).players).toBe(1)
        end)

        it("asks again before it plays with your own account", function()
            local mine = last({ players = 1, account = "mine" })
            expect(function() Run.again({ failed = true }, mine) end).toThrow('account = "mine"')
            expect(Run.again({ failed = true, account = "mine" }, mine)).toMatchObject({ players = 1, account = "mine" })
        end)

        it("needs a finished run in which something failed", function()
            expect(function() Run.again({ failed = true }, nil) end).toThrow("no complete run")
            expect(function() Run.again({ failed = true }, { options = {}, verdict = { tests = { { id = "a", outcome = "passed" } } } }) end).toThrow("nothing failed")
        end)
    end)

    describe("tests that wait for new windows", function()
        local function part(outcomes, postponed, brokenSpec)
            local tests = {}
            for id, outcome in pairs(outcomes) do
                table.insert(tests, { kind = "test", id = id, path = id, outcome = outcome, checks = 1, setupSec = 0, bodySec = 0, cleanupSec = 0 })
            end
            if brokenSpec then table.insert(tests, { kind = "placeholder", id = brokenSpec, path = brokenSpec, outcome = "failed" }) end
            return {
                carry = {}, unfinished = {}, postponed = postponed,
                verdict = {
                    ok = true, tests = tests, failures = {}, beforeAllErrors = {}, afterAllErrors = {}, events = {},
                    capturedWarnings = {}, expectedWarnings = {}, unexpectedWarnings = {}, warningsClean = true,
                    snapshots = { new = {}, changed = {} }, durationSec = 0,
                },
            }
        end

        local function runWith(parts)
            local sessions = 0
            local verdict = Passes.run(function()
                sessions += 1
                if sessions > #parts + 3 then error("it never ends") end
                return parts[math.min(sessions, #parts)]
            end, nil, { players = 2 })
            return verdict, sessions
        end

        it("run in the next session", function()
            local verdict, sessions = runWith({ part({ a = "passed", b = "skipped" }, { "b" }), part({ a = "skipped", b = "passed" }, {}) })
            expect(sessions).toBe(2)
            expect(verdict).toMatchObject({ ok = true, passed = 2, skipped = 0 })
        end)

        it("end the run with a failure when no session can start them, and the results stay", function()
            local verdict, sessions = runWith({ part({ a = "passed", b = "skipped" }, { "b" }), part({ a = "skipped", b = "skipped" }, { "b" }) })
            expect(sessions).toBe(2)
            expect(verdict).toMatchObject({ ok = false, passed = 1, skipped = 1 })
            expect(verdict.failures).toEqual({ expect.objectContaining({ kind = "noPlayers", error = expect.stringMatching("b") }) })
        end)

        it("end the run also when another spec fails to load in every session", function()
            local _, sessions = runWith({ part({ b = "skipped" }, { "b" }, "broken.spec") })
            expect(sessions).toBe(1)
        end)
    end)
end
