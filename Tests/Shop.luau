local Shop = {}

function Shop.buy(wallet, item, price)
    if wallet.coins < price then error("not enough coins") end
    wallet.coins -= price
    table.insert(wallet.items, item)
end

return Shop
