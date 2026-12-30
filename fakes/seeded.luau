local MODULUS = 2147483647
local MULTIPLIER = 48271

local function seeded(seed)
    local state = seed % MODULUS
    if state == 0 then state = 1 end
    return function(count)
        state = state * MULTIPLIER % MODULUS
        return state % count + 1
    end
end

return seeded
