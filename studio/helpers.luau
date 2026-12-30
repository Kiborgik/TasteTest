local pathOf = require("./pathOf")
local WeakTests = require("../reports/weakTests")

local NAME, COPIES_NAME = "__TasteTestHelpers", "copies"
local SCRIPTS = {
    { context = "Server", module = "realServer" },
    { context = "Client", module = "realClient" },
}

local Helpers = { COPIES_PATH = { "Workspace", NAME, COPIES_NAME } }

function Helpers.remove()
    local found = workspace:FindFirstChild(NAME)
    while found do
        found:Destroy()
        found = workspace:FindFirstChild(NAME)
    end
end

function Helpers.add(folder, weakTests)
    Helpers.remove()
    local place = "game"
    for _, name in ipairs(pathOf(folder)) do place ..= (":WaitForChild(%q)"):format(name) end
    local helpers = Instance.new("Folder")
    helpers.Name = NAME
    for _, row in ipairs(SCRIPTS) do
        local instance = Instance.new("Script")
        instance.Name = row.module
        instance.RunContext = Enum.RunContext[row.context]
        instance.Source = ("local folder = %s\nrequire(folder:WaitForChild(\"players\"):WaitForChild(%q)).run(folder)"):format(place, row.module)
        instance.Parent = helpers
    end
    if weakTests then
        local copies = Instance.new("Folder")
        copies.Name = COPIES_NAME
        WeakTests.addCopies(copies, weakTests)
        copies.Parent = helpers
    end
    helpers.Parent = workspace
end

return Helpers
