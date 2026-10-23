--[[
  VerifyRelease — compares a downloaded release artifact against a local
  build, module by module and byte by byte.

  Usage: lune run Tools/VerifyRelease.luau <path-to-released.rbxm>
  Run from the repo root after Tools/BuildRbxm.luau has produced the
  local TasteTest.rbxm.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local releasedPath = process.args[1]
assert(releasedPath, "pass the path to the downloaded rbxm as the first argument")

local function loadRoot(path)
    local roots = roblox.deserializeModel(fs.readFile(path))
    assert(#roots == 1, ("%s: expected exactly one top-level instance, found %d"):format(path, #roots))
    local root = roots[1]
    assert(root.ClassName == "Folder" and root.Name == "TasteTest",
        ("%s: the top-level instance must be the Folder TasteTest, found %s %s"):format(path, root.ClassName, root.Name))
    return root
end

local function collect(inst, prefix, out, path)
    for _, child in inst:GetChildren() do
        local key = prefix .. child.Name
        if child.ClassName == "ModuleScript" then
            assert(out[key] == nil, ("%s: duplicate module path %s"):format(path, key))
            out[key] = child.Source
        elseif child.ClassName == "Folder" then
            collect(child, key .. "/", out, path)
        else
            error(("%s: unexpected %s at %s"):format(path, child.ClassName, key))
        end
    end
    return out
end

local releasedSources = collect(loadRoot(releasedPath), "", {}, releasedPath)
local localSources = collect(loadRoot("TasteTest.rbxm"), "", {}, "TasteTest.rbxm")

local count = 0
for name, source in releasedSources do
    assert(localSources[name] == source, "mismatch: " .. name)
    count += 1
end
for name in localSources do
    assert(releasedSources[name] ~= nil, "missing in release: " .. name)
end

print(("released artifact verified: %d modules identical to the local build"):format(count))
