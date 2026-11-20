local Suite = {}

Suite.expectedWarnings = {
    { pattern = "TasteTest self-test expected warning", reason = "WarningGate.spec capture dogfood" },
}

Suite.expectedRegistrationWarnings = {
    "it.each: name template",
}

local function isExpectedRegistration(message)
    for _, pattern in ipairs(Suite.expectedRegistrationWarnings) do
        if string.find(message, pattern, 1, true) then return true end
    end
    return false
end

function Suite.problems(verdict, selfCheckFailures)
    local problems = {}
    if verdict.focused then
        table.insert(problems, "focused run: a .only limited the suite to a subset")
    end
    if #verdict.expectedWarnings < 1 then
        table.insert(problems, "warning capture broke: WarningGate.spec's allowlisted warn was not captured")
    end
    for _, message in ipairs(verdict.warnings or {}) do
        if not isExpectedRegistration(message) then
            table.insert(problems, "unexpected registration warning: " .. message)
        end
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
