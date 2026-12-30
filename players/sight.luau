local placeName = require("../checks/placeName")

local Sight = { OPTIONS = { "atLeast" } }

local SEE_THROUGH = 0.9
local INSET = 0.8
local CORNERS = {
    { 0, 0, 0 },
    { 1, 1, 1 }, { 1, 1, -1 }, { 1, -1, 1 }, { 1, -1, -1 },
    { -1, 1, 1 }, { -1, 1, -1 }, { -1, -1, 1 }, { -1, -1, -1 },
}

local function boxOf(object)
    if object:IsA("Model") then return object:GetBoundingBox() end
    return object.CFrame, object.Size
end

local function blockerOf(camera, point, object)
    for _, part in ipairs(camera:GetPartsObscuringTarget({ point }, { object })) do
        if part.Transparency < SEE_THROUGH and part.LocalTransparencyModifier < SEE_THROUGH then return part end
    end
    return nil
end

function Sight.problem(object, camera, opts)
    local atLeast = opts and opts.atLeast or 0.5
    local center, size = boxOf(object)
    local clear, blocker, offScreen = 0, nil, 0
    for _, corner in ipairs(CORNERS) do
        local point = center:PointToWorldSpace(size / 2 * INSET * Vector3.new(table.unpack(corner)))
        local _, onScreen = camera:WorldToViewportPoint(point)
        local inTheWay = if onScreen then blockerOf(camera, point, object) else nil
        if not onScreen then
            offScreen += 1
        elseif inTheWay then
            blocker = inTheWay
        else
            clear += 1
        end
    end
    if clear >= #CORNERS * atLeast then return nil end
    local reasons = {}
    if offScreen > 0 then table.insert(reasons, ("%d of %d points are off screen"):format(offScreen, #CORNERS)) end
    local blocked = #CORNERS - clear - offScreen
    if blocked > 0 then
        table.insert(reasons, ("%d of %d points are blocked by %s"):format(blocked, #CORNERS, placeName(blocker)))
    end
    return table.concat(reasons, ", ")
end

return Sight
