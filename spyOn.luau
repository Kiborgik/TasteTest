local Context = require("./context")
local Executor = require("./executor")
local spy = require("./spy")

local function spyOn(target, key, impl)
	if not Context.current() then
		error("spyOn can only be called inside a test or a per-test hook", 2)
	end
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
	local ownOriginal = rawget(target, key)
	local spyTable, record = spy(impl or original)
	rawset(target, key, record)
	Executor.onTestFinished(function()
		if rawget(target, key) == record then rawset(target, key, ownOriginal) end
	end)
	return spyTable
end

return spyOn
