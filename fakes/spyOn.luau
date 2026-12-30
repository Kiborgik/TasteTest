local Context = require("../running/context")
local Swap = require("./swap")
local spy = require("./spy")

local function spyOn(target, key, impl)
	Context.running("spyOn")
	if type(target) ~= "table" then
		error("spyOn requires a table, got " .. typeof(target), 2)
	end
	local original = target[key]
	if type(original) ~= "function" then
		error(("spyOn: field %s is not a function, got %s"):format(tostring(key), typeof(original)), 2)
	end
	if table.isfrozen(target) then
		error(("spyOn: cannot replace %s on a frozen table"):format(tostring(key)), 2)
	end
	if impl ~= nil and type(impl) ~= "function" then
		error("spyOn: impl must be a function, got " .. typeof(impl), 2)
	end
	local spyTable, record = spy(impl or original)
	Swap.put(target, key, record)
	return spyTable
end

return spyOn
