local PackageTree = {}

function PackageTree.collect(inst, prefix, out, path)
    for _, child in inst:GetChildren() do
        local key = prefix .. child.Name
        if child.ClassName == "ModuleScript" then
            assert(out[key] == nil, ("%s: duplicate module path %s"):format(path, key))
            assert(#child:GetChildren() == 0, ("%s: unexpected children under module %s"):format(path, key))
            out[key] = child.Source
        elseif child.ClassName == "Folder" then
            PackageTree.collect(child, key .. "/", out, path)
        else
            error(("%s: unexpected %s at %s"):format(path, child.ClassName, key))
        end
    end
    return out
end

return PackageTree
