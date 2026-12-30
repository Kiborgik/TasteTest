local positionOf = require("./positionOf")

local Walk = { OPTIONS = { "within" } }

local REACH_STUDS = 3
local ROOT_ABOVE_WAYPOINT = { least = 0.5, most = 4.5 }
local DEFAULT_WITHIN_SEC = 30

local function placeText(position) return ("%.0f, %.0f, %.0f"):format(position.X, position.Y, position.Z) end

local function flatDistance(a, b) return ((a - b) * Vector3.new(1, 0, 1)).Magnitude end

local function isAt(position, waypoint, isGoal)
    local above = position.Y - waypoint.Y
    return flatDistance(position, waypoint) <= REACH_STUDS and above >= ROOT_ABOVE_WAYPOINT.least
        and (not isGoal or above <= ROOT_ABOVE_WAYPOINT.most)
end

function Walk.along(humanoid, root, waypoints, within)
    local startedAt = os.clock()
    for index, waypoint in ipairs(waypoints) do
        while not isAt(root.Position, waypoint.Position, index == #waypoints) do
            if waypoint.Action == Enum.PathWaypointAction.Jump then humanoid.Jump = true end
            local seconds = os.clock() - startedAt
            if seconds > within then
                return ("got as far as %s in %.0f s"):format(placeText(root.Position), within), seconds
            end
            humanoid:MoveTo(waypoint.Position)
            task.wait()
        end
    end
    return nil, os.clock() - startedAt
end

function Walk.to(character, target, opts)
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    local root = character:FindFirstChild("HumanoidRootPart")
    if not humanoid or not root then return "the character has no Humanoid or HumanoidRootPart", 0 end
    local goal = positionOf(target)
    local path = game:GetService("PathfindingService"):CreatePath()
    path:ComputeAsync(root.Position, goal)
    if path.Status ~= Enum.PathStatus.Success then
        return ("there is no way from %s to %s"):format(placeText(root.Position), placeText(goal)), 0
    end
    return Walk.along(humanoid, root, path:GetWaypoints(), opts and opts.within or DEFAULT_WITHIN_SEC)
end

return Walk
