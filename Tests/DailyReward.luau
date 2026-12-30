local DailyReward = { DAY = 86400 }

function DailyReward.new()
    local reward = { ready = true, claimedAt = nil }

    function reward.claim()
        if not reward.ready then return false end
        reward.ready, reward.claimedAt = false, os.time()
        task.delay(DailyReward.DAY, function() reward.ready = true end)
        return true
    end

    return reward
end

return DailyReward
