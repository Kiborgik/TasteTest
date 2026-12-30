local Suite = {}

Suite.expectedWarnings = {
    { pattern = "TasteTest self-test expected warning", reason = "WarningGate.spec capture dogfood" },
    { pattern = "it.each: name template", reason = "EachAndMatchers.spec leaves a value out on purpose" },
    { pattern = "TasteTest self-test warning of a player", reason = "RealPlayers.spec checks that it arrives" },
}

local REFERENCES_URL = "https://github.com/Kiborgik/TasteTest/blob/main/skills/tastetest/references/"

function Suite.guideFrom(skill)
    local body = string.match(skill, "^%-%-%-\n.-\n%-%-%-\n+(.*)$") or error("the skill has no header between --- lines", 0)
    return "return [=[\n" .. string.gsub(body, "%]%(references/", "](" .. REFERENCES_URL) .. "]=]\n"
end

local README_REQUIRES = {
    { here = 'require("../Start")', readme = "require(game.ReplicatedStorage.TasteTest.Start)" },
    { here = 'require("./Shop")', readme = "require(script.Parent.Shop)" },
}

function Suite.inReadme(source)
    for _, row in ipairs(README_REQUIRES) do
        local from, to = string.find(source, row.here, 1, true)
        if from then source = string.sub(source, 1, from - 1) .. row.readme .. string.sub(source, to + 1) end
    end
    return "```lua\n" .. source .. "```"
end

function Suite.problems(verdict, selfCheckFailures)
    local problems = {}
    if verdict.focused then
        table.insert(problems, "focused run: a .only limited the suite to a subset")
    end
    if #verdict.expectedWarnings < 1 then
        table.insert(problems, "warning capture broke: WarningGate.spec's allowlisted warn was not captured")
    end
    for _, failure in ipairs(selfCheckFailures) do
        table.insert(problems, "self-check: " .. failure)
    end
    return problems
end

function Suite.missingSpecs(listed, fileNames)
    local listedSet = {}
    for _, entry in ipairs(listed) do listedSet[entry.name .. ".luau"] = true end
    local missing = {}
    for _, fileName in ipairs(fileNames) do
        if fileName:sub(-10) == ".spec.luau" and not listedSet[fileName] then
            table.insert(missing, fileName)
        end
    end
    table.sort(missing)
    return missing
end

return Suite
