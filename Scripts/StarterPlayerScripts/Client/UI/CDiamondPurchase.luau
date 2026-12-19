-- 客户端统一钻石购买入口；钻石礼包在货币商店的 Robux 页。
local FC = _G.FC
local FX = _G.FX
local Utility = FX.Loader:RequireShared("Scripts.Game.Shared.GameUtility")
local ShopConfig = FX.Loader:RequireShared("Scripts.Game.Configs.ShopConfig")
local DiamondPurchase = {}

-- 基地和主界面也能打开确认页，按商品 ID 查找，不依赖商店排列顺序。
local entries = {}
for _, entry in ipairs(ShopConfig.GemCoinData) do
    entries[entry.GemGoodsId] = entry
end
DiamondPurchase.Multiplier = entries[205]
DiamondPurchase.CollectAll = entries[201]

--- 配置模板先按完整原文查找，旧翻译键仍可用于带参数的商品文案。
--- @param key string 已有的商品翻译键。
--- @param source string 含占位符的配置原文。
--- @param arguments table 当前报价的展示参数。
--- @return string 当前语言下已填入参数的文案。
function DiamondPurchase.FormatTemplate(key, source, arguments)
    local template = FX.Text.TrSource(source)
    if template ~= source then
        return FC.Localization:FormatSource(template, arguments)
    end
    return FX.Text.Tr({Key = key, Source = source}, arguments)
end

--- 列表与确认页共用配置模板。
--- @param rate number 当前报价对应的收益倍率。
--- @return string 当前语言的倍率商品名。
function DiamondPurchase.MultiplierName(rate)
    return DiamondPurchase.FormatTemplate("Y2MoneyMultiplier.Title", DiamondPurchase.Multiplier.NameTxt, {
        rate = Utility.NumberToText(rate),
    })
end

--- 打开购买钻石的商品页，可从任何钻石消费界面调用。
--- @return boolean 商店组件已就绪并接受打开请求。
function DiamondPurchase.Open()
    local player = FC.PlayerObject
    local shop = player and player:GetComponent("CCurrencyShopUICompClass")
    if not shop then
        return false
    end
    return shop:OpenTab("Robux")
end

--- 花费钻石前打开共用确认页；这里只展示报价，不扣钻。
--- @param config table 商品信息与钻石价格。
--- @param submit function 确认后的提交动作。
--- @param refreshQuote function? 仅当前确认页仍展示时，处理服务端返回的新报价。
--- @return boolean 是否已打开确认页。
function DiamondPurchase.Confirm(config, submit, refreshQuote)
    local confirmation = FC.PlayerObject:GetComponent("CMoneyMultiplierUICompClass")
    return confirmation ~= nil and confirmation:OpenDiamondPurchase(config, submit, refreshQuote)
end

--- 来源界面失效时，仅关闭仍在展示的对应商品报价。
--- @param itemId string 要关闭的商品标识。
function DiamondPurchase.CloseConfirmation(itemId)
    local player = FC.PlayerObject
    local confirmation = player and player:GetComponent("CMoneyMultiplierUICompClass")
    if confirmation then
        confirmation:CloseDiamondPurchase(itemId)
    end
end

return DiamondPurchase
