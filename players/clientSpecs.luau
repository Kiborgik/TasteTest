local Registry = require("../running/registry")
local Select = require("../running/select")

local ClientSpecs = {}

local LOAD_LIMIT_SEC = 5

local function moduleNamed(specRoot, file)
    for _, object in ipairs(specRoot:GetDescendants()) do
        if object:GetFullName() == file then return object end
    end
    return nil
end

local function testsIn(module, file)
    local entry = { name = file, load = function() return require(module) end }
    local run = Registry.collect({ entry }, { wait = task.wait, limitSec = LOAD_LIMIT_SEC })
    Select.mark(run, {})
    local tests, problem = {}, nil
    local function visit(node)
        for _, item in ipairs(node.items) do
            if item.kind == "describe" then
                visit(item)
            else
                tests[item.id] = item
                problem = problem or item.placeholderError
            end
        end
    end
    visit(run.root)
    return tests, problem
end

function ClientSpecs.new(specRoot)
    local specs = {}

    local function loaded(file)
        local module = specRoot and moduleNamed(specRoot, file)
        if not module then error("players cannot load this spec from here; keep it in ReplicatedStorage", 0) end
        local tests, problem = testsIn(module, file)
        specs[file] = { tests = tests, problem = problem }
        return specs[file]
    end

    return function(file, testId, action)
        local spec = specs[file] or loaded(file)
        local test = spec.tests[testId]
        if not test then
            error(("this spec does not load on a player's side (%s); require server modules inside the test or a server action, not at the top of the file"):format(
                tostring(spec.problem)), 0)
        end
        return test.client[action]
    end
end

return ClientSpecs
