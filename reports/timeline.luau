local Options = require("../running/options")
local Report = require("./report")

local SERVER, TEST = "server", "test"
local OPTIONS = { "projectRoot" }

local STYLE = [[
body{font:14px system-ui,sans-serif;margin:24px;background:#fff;color:#1c1c28}
table{border-collapse:collapse;width:100%}
th,td{border-bottom:1px solid #ddd;padding:6px 8px;text-align:left;vertical-align:top}
th{position:sticky;top:0;background:#f4f4f8}
td.time{white-space:nowrap;color:#5a5a6a}
tr.test td{background:#eef2ff;font-weight:600}
tr.failed td{background:#ffe9e9}
.fault{color:#a33;font-weight:600}
]]

local ESCAPES = { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;" }

local function escape(text) return (tostring(text):gsub('[&<>"]', ESCAPES)) end

local ROWS = {
    testStarted = function(event) return { class = "test", cells = { [TEST] = "start: " .. event.path } } end,
    step = function(event) return { cells = { [TEST] = "step: " .. event.name } } end,
    value = function(event) return { cells = { [TEST] = event.name .. " = " .. event.value } } end,
    checkFailed = function(event) return { class = "failed", cells = { [TEST] = event.text } } end,
    message = function(event)
        local text = ("%s %s"):format(event.remote, event.args)
        return {
            fault = event.fault,
            cells = { [event.from] = "sends to " .. event.to .. ": " .. text, [event.to] = "from " .. event.from .. ": " .. event.remote },
        }
    end,
    testEnded = function(event)
        local text = ("%s: %s"):format(event.outcome, event.path)
        if event.error then text ..= "\n" .. Report.shortError(event.error) end
        return { class = if event.outcome == "failed" then "failed" else "test", cells = { [TEST] = text } }
    end,
}

local function lanesOf(events)
    local seen, players = {}, {}
    for _, event in ipairs(events) do
        for _, name in ipairs({ event.from or SERVER, event.to or SERVER }) do
            if event.type == "message" and name ~= SERVER and not seen[name] then
                seen[name] = true
                table.insert(players, name)
            end
        end
    end
    table.sort(players)
    return { TEST, SERVER, table.unpack(players) }
end

local function rowHtml(event, lanes)
    local make = ROWS[event.type]
    if not make then return nil end
    local row = make(event)
    local cells = { ("<td class=\"time\">%.3f s%s</td>"):format(event.at, if event.clock then ("<br>clock %.3f s"):format(event.clock) else "") }
    for _, lane in ipairs(lanes) do
        local text = escape(row.cells[lane] or ""):gsub("\n", "<br>")
        if row.fault and lane == event.from then text ..= " <span class=\"fault\">" .. escape(row.fault) .. "</span>" end
        table.insert(cells, "<td>" .. text .. "</td>")
    end
    return ("<tr class=\"%s\">%s</tr>"):format(row.class or "", table.concat(cells))
end

local function timeline(verdict, opts)
    local problem = Options.problem("timeline", opts, OPTIONS)
    if problem then error(problem, 2) end
    opts = opts or {}
    local lanes = lanesOf(verdict.events)
    local head = { "<th>time</th>" }
    for _, lane in ipairs(lanes) do table.insert(head, "<th>" .. escape(lane) .. "</th>") end
    local rows = {}
    for _, event in ipairs(verdict.events) do
        local html = rowHtml(event, lanes)
        if html then table.insert(rows, html) end
    end
    local page = table.concat({
        "<!doctype html><html lang=\"en\"><meta charset=\"utf-8\"><title>TasteTest timeline</title><style>", STYLE, "</style>",
        "<h1>", if verdict.ok then "Green" else "Not green", "</h1><table><thead><tr>", table.concat(head), "</tr></thead><tbody>",
        table.concat(rows, "\n"), "</tbody></table></html>",
    })
    return Report.clean(page, opts.projectRoot)
end

return timeline
