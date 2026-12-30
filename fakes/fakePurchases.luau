local RealTime = require("../running/realTime")

local FakePurchases = {}

local shopCount = 0

local function isGranted(decision)
    return string.find(tostring(decision), "PurchaseGranted", 1, true) ~= nil
end

function FakePurchases.new()
    local service = { receipts = {} }
    shopCount += 1
    local shopId = ("%d-%d"):format(RealTime.time(), shopCount)

    function service.deliver(receipt)
        if type(service.ProcessReceipt) ~= "function" then
            error("fakePurchases: nothing has set ProcessReceipt yet", 2)
        end
        receipt.deliveries += 1
        local ok, decision = pcall(service.ProcessReceipt, table.clone(receipt.info))
        receipt.granted = receipt.granted or (ok and isGranted(decision))
        receipt.problem = if ok then nil else tostring(decision)
        return decision
    end

    function service.create(player, productId, robux)
        local receipt = {
            deliveries = 0,
            granted = false,
            info = {
                PurchaseId = ("fake-purchase-%s-%d"):format(shopId, #service.receipts + 1),
                PlayerId = player.UserId,
                ProductId = productId,
                PlaceIdWherePurchased = 0,
                CurrencySpent = robux or 0,
            },
        }
        table.insert(service.receipts, receipt)
        return receipt
    end

    function service.buy(player, productId, robux)
        local receipt = service.create(player, productId, robux)
        service.deliver(receipt)
        return receipt
    end

    function service.playerJoined(player)
        for _, receipt in ipairs(service.receipts) do
            if receipt.info.PlayerId == player.UserId and not receipt.granted then service.deliver(receipt) end
        end
    end

    function service:PromptProductPurchase(player, productId) service.buy(player, productId) end

    return service
end

return FakePurchases
