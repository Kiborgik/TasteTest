local matchers = require("./matchers")
local runner = require("./runner")
local spy = require("./spy")
local spyOn = require("./spyOn")
local strictTable = require("./strictTable")

local TasteTest = {}

TasteTest.spy = spy
TasteTest.spyOn = spyOn
TasteTest.strictTable = strictTable

TasteTest.describe = runner.describe
TasteTest.it = runner.it
TasteTest.beforeEach = runner.beforeEach
TasteTest.afterEach = runner.afterEach
TasteTest.beforeAll = runner.beforeAll
TasteTest.afterAll = runner.afterAll
TasteTest.onTestFinished = runner.onTestFinished

TasteTest.expect = matchers.expect
TasteTest.addMatcher = matchers.addMatcher
TasteTest.matcherUtils = matchers.utils

function TasteTest.runAll(specRoot, opts)
    return runner.runAll(specRoot, opts or {})
end

return TasteTest
