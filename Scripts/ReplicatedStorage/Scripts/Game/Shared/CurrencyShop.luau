-- 商店、基地与服务端共用同一份钻石商品定义，报价和扣款不依赖上架顺序。
local Shop = {}
local GemGoods = _G.GoodsConfig.GemGoodsData
local ShopConfig = _G.FX.Loader:RequireShared("Scripts.Game.Configs.ShopConfig")

for id, goods in pairs(GemGoods) do
    if goods.BuyHandler ~= "MoneyMultiplier" then
        assert(goods.Price and goods.Price > 0 and goods.Price % 1 == 0, "Invalid diamond price for " .. id)
    end
end

-- 两个独立购买协议各对应一个上架商品，不允许同一操作展示与结算不同的商品。
for _, entry in ipairs(ShopConfig.GemCoinData) do
    local goods = assert(GemGoods[entry.GemGoodsId], "Unknown diamond product " .. entry.GemGoodsId)
    local handler = goods.BuyHandler
    if handler == "CollectAllIncome" or handler == "MoneyMultiplier" then
        assert(not Shop[handler], "Duplicate diamond offer for " .. handler)
        Shop[handler] = {Entry = entry, Goods = goods}
    end
end

return Shop
