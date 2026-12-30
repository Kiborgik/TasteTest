local Executor = require("../running/executor")
local Record = require("../running/record")
local Snapshots = require("../checks/snapshots")

local function runOne(body, opts)
    opts = opts or {}
    local test = table.clone(opts.test or {})
    test.fn = body
    test.path = "made-up test"
    test.id = test.id or test.path
    local row = Executor.runTest(test, opts.before or {}, opts.after or {}, {
        wait = opts.wait,
        timeout = opts.timeout or 1,
        record = Record.new(),
        snapshots = Snapshots.new(opts.snapshots, opts),
    })
    return row.outcome ~= "failed", row.error, row
end

return runOne
