local process = require("@lune/process")
local task = require("@lune/task")

-- Entry-level warn capture for the warning gate. This must live HERE, not
-- inside the framework: in Lune, global writes from a required module are
-- invisible to other files, so only the entry script can install a warn
-- override that spec code will actually hit. Capture-only, no passthrough:
-- the gate summary below reports everything, so a clean run prints no raw
-- WARN blocks (the dogfood warning otherwise looks like a problem).
local capturedWarnings = {}
local realWarn = warn
warn = function(...)
    local parts = {}
    for i = 1, select("#", ...) do
        parts[i] = tostring(select(i, ...))
    end
    table.insert(capturedWarnings, table.concat(parts, " "))
end

local TasteTest = require("../Start")

local fs = require("@lune/fs")
local Suite = require("./Suite")

local selfCheckFailures = require("./SelfCheck")(TasteTest, task.wait)

local specs = {
    { name = "EachAndMatchers.spec", fn = require("./EachAndMatchers.spec") },
    { name = "Hooks.spec", fn = require("./Hooks.spec") },
    { name = "Matchers.spec", fn = require("./Matchers.spec") },
    { name = "Spy.spec", fn = require("./Spy.spec") },
    { name = "SpyMatchers.spec", fn = require("./SpyMatchers.spec") },
    { name = "StrictTable.spec", fn = require("./StrictTable.spec") },
    { name = "TestFeatures.spec", fn = require("./TestFeatures.spec") },
    { name = "Timeouts.spec", fn = require("./Timeouts.spec") },
    { name = "WarningGate.spec", fn = require("./WarningGate.spec") },
}

local verdict = TasteTest.runAll(specs, {
    wait = task.wait,
    capturedWarnings = capturedWarnings,
    strictWarnings = true,
    expectedWarnings = Suite.expectedWarnings,
})

warn = realWarn

local problems = Suite.problems(verdict, selfCheckFailures)
for _, fileName in ipairs(Suite.missingSpecs(specs, fs.readDir("Tests"))) do
    table.insert(problems, "spec file is not listed in Tests/RunInLune.luau: " .. fileName)
end

print(("TasteTest: %d passed, %d failed, %d skipped (%.3fs)"):format(
    verdict.passed, verdict.failed, verdict.skipped, verdict.durationSec))

for _, failure in ipairs(verdict.failures) do
    print(("FAIL [%s] %s\n  %s"):format(tostring(failure.kind), failure.path, tostring(failure.error)))
end

for _, hookError in ipairs(verdict.beforeAllErrors) do
    print(("BEFOREALL ERROR %s\n  %s"):format(hookError.path, tostring(hookError.error)))
end

for _, hookError in ipairs(verdict.afterAllErrors) do
    print(("AFTERALL ERROR %s\n  %s"):format(hookError.path, tostring(hookError.error)))
end

print(("warning gate: %d captured, %d allowlisted, %d unexpected"):format(
    #verdict.capturedWarnings, #verdict.expectedWarnings, #verdict.unexpectedWarnings))

for _, w in ipairs(verdict.unexpectedWarnings) do
    print("UNEXPECTED WARNING: " .. tostring(w))
end

for _, problem in ipairs(problems) do
    print("SUITE PROBLEM: " .. problem)
end

if not verdict.ok or #problems > 0 then
    process.exit(1)
end
