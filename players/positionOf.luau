local function positionOf(target)
    if typeof(target) == "Vector3" then return target end
    if target:IsA("PVInstance") then return target:GetPivot().Position end
    return target.WorldPosition
end

return positionOf
