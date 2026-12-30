local Saved = { RUNNING = "RUNNING", GREEN = "GREEN", NOT_GREEN = "NOT GREEN", INCOMPLETE = "INCOMPLETE" }

local FOLDER_NAME = "__TasteTestRuns"
local CHUNK_LENGTH = 190000
local MAX_EARLIER_RUNS = 10

function Saved.folder()
    local storage = game:GetService("ServerStorage")
    local folder = storage:FindFirstChild(FOLDER_NAME)
    if folder then return folder end
    folder = Instance.new("Folder")
    folder.Name = FOLDER_NAME
    folder.Archivable = false
    folder.Parent = storage
    return folder
end

function Saved.numbered(number)
    local folder = game:GetService("ServerStorage"):FindFirstChild(FOLDER_NAME)
    return if folder then folder:FindFirstChild(tostring(number or #folder:GetChildren())) else nil
end

function Saved.isRunning(holder) return holder:GetAttribute("outcome") == Saved.RUNNING end

function Saved.new()
    local folder = Saved.folder()
    local holder = Instance.new("Folder")
    holder.Name = tostring(#folder:GetChildren() + 1)
    holder:SetAttribute("outcome", Saved.RUNNING)
    holder:SetAttribute("startedAt", os.time())
    holder.Parent = folder
    return holder
end

function Saved.write(holder, value)
    local text = game:GetService("HttpService"):JSONEncode(value)
    for index = 1, math.ceil(#text / CHUNK_LENGTH) do
        local chunk = Instance.new("StringValue")
        chunk.Name = tostring(index)
        chunk.Value = string.sub(text, (index - 1) * CHUNK_LENGTH + 1, index * CHUNK_LENGTH)
        chunk.Parent = holder
    end
    holder:SetAttribute("outcome", if value.problem then Saved.INCOMPLETE elseif value.ok then Saved.GREEN else Saved.NOT_GREEN)
end

function Saved.read(holder)
    local chunks = {}
    for index = 1, #holder:GetChildren() do chunks[index] = holder[tostring(index)].Value end
    return game:GetService("HttpService"):JSONDecode(table.concat(chunks))
end

function Saved.earlierText(holder)
    local last = tonumber(holder.Name) - 1
    local parts = {}
    for number = math.max(1, last - MAX_EARLIER_RUNS + 1), last do
        table.insert(parts, ("%d %s"):format(number, Saved.numbered(number):GetAttribute("outcome")))
    end
    return if #parts > 0 then "\n\nEARLIER RUNS: " .. table.concat(parts, ", ") else ""
end

return Saved
