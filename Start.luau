local clock = require("./fakes/clock")
local ctrf = require("./reports/ctrf")
local expect = require("./checks/expect")
local fakeDataStore = require("./fakes/fakeDataStore")
local fakePurchases = require("./fakes/fakePurchases")
local find = require("./players/find")
local multiplayer = require("./players/multiplayer")
local panel = require("./reports/panel")
local race = require("./fakes/race")
local report = require("./reports/report")
local runner = require("./running/runner")
local signal = require("./fakes/signal")
local simulate = require("./players/simulate")
local spy = require("./fakes/spy")
local spyOn = require("./fakes/spyOn")
local strictTable = require("./fakes/strictTable")
local studio = require("./studio/current")
local swap = require("./fakes/swap")
local testInfo = require("./reports/testInfo")
local timeline = require("./reports/timeline")
local world = require("./fakes/world")

local TasteTest = {}

TasteTest.spy = spy
TasteTest.spyOn = spyOn
TasteTest.strictTable = strictTable
TasteTest.swap = swap.field
TasteTest.swapModule = swap.module
TasteTest.clock = clock.new
TasteTest.race = race
TasteTest.fakeDataStoreService = fakeDataStore.new
TasteTest.fakePurchases = fakePurchases.new
TasteTest.simulate = simulate.new
TasteTest.multiplayer = multiplayer
TasteTest.signal = signal.watched
TasteTest.world = world

TasteTest.report = report.text
TasteTest.timeline = timeline
TasteTest.ctrf = ctrf.fromVerdict
TasteTest.panel = panel.open
TasteTest.studio = studio
TasteTest.find = find.find

TasteTest.describe = runner.describe
TasteTest.it = runner.it
TasteTest.beforeEach = runner.beforeEach
TasteTest.afterEach = runner.afterEach
TasteTest.beforeAll = runner.beforeAll
TasteTest.afterAll = runner.afterAll
TasteTest.onTestFinished = runner.onTestFinished

TasteTest.step = testInfo.step
TasteTest.value = testInfo.value
TasteTest.cannotMeasure = testInfo.cannotMeasure

TasteTest.expect = expect.expect
TasteTest.assert = expect.assert
TasteTest.addMatcher = expect.addMatcher
TasteTest.matcherUtils = expect.utils

function TasteTest.runAll(specRoot, opts)
    return runner.runAll(specRoot, opts or {})
end

return TasteTest
