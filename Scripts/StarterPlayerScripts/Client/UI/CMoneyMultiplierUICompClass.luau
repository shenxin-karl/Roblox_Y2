-- 钻石付款共用一个确认页，金币倍率在此提供档位报价和提交动作。
local FX = _G.FX
local Loader = FX.Loader
local Text = FX.Text
local Fields = _G.PlayerDataConfig
local Rules = Loader:RequireShared("Scripts.Game.Shared.MoneyMultiplierRules")
local Utility = Loader:RequireShared("Scripts.Game.Shared.GameUtility")
local DiamondPurchase = Loader:RequireFromParent(script, "CDiamondPurchase")
local Multiplier = DiamondPurchase.Multiplier
Loader:RequireFromParent(script, "Generated.CShopPurchaseView")
local Component = FX.Class("CMoneyMultiplierUICompClass", "CShopPurchaseView")
local TranslationTexts = Text.Define("Y2MoneyMultiplier", {
    Category = "MONEY MULTIPLIER",
    Maxed = "Your money multiplier has reached ×256.",
    PurchaseSuccess = "Purchase successful!",
    Unavailable = "This purchase is currently unavailable.",
    OfferChanged = "This offer has changed. Open it again to continue.",
})

--- 切换语言时只刷新正在展示的商品，不重新请求报价或改变购买状态。
function Component:OnReady()
    Component.Super.OnReady(self)
    self:Hide()
    self:TrackConnection(_G.FC.Localization.Changed:Connect(function()
        if self._submit then
            self:RefreshUI()
        end
    end))
end

--- 保留报价中的原始参数，每次渲染时按当前语言格式化倍率和赠钻提示。
--- @return table 购买界面使用的商品快照。
function Component:GetUIConfig()
    local config = self.Config
    if not config or not config.multiplierRate then
        return config
    end
    local view = table.clone(config)
    view.nameText = DiamondPurchase.MultiplierName(config.multiplierRate)
    if config.giftAmount then
        view.descriptionText = DiamondPurchase.FormatTemplate("Y2MoneyMultiplier.Gift", Multiplier.GiftDesc,
            {amount = Utility.NumberToText(config.giftAmount)})
    end
    return view
end

--- 用当前存档档位打开购买确认页，已达上限只提示。
--- @param entry string? 商店入口，未传时来自主界面。
function Component:OpenPurchase(entry)
    local commonUI = self:GetOwner():RequireComponent("CCommonUICompClass")
    if not table.find(_G.NetworkProtocol.ClientMsgID, "C2S_BuyMoneyMultiplier") then
        commonUI:ShowLocalizedTips(TranslationTexts.Unavailable)
        return
    end
    local tier = self:GetNumber(Fields.PaidMultiplierTier)
    local price = Rules.GetNextPrice(tier)
    if not price then
        commonUI:ShowLocalizedTips(TranslationTexts.Maxed)
        return
    end
    local gift = self:GetTable(Fields.Guide).target.welcomeDiamonds
    local showGift = tier == 0 and gift and gift > 0 and self:GetNumber(Fields.Diamonds) >= price
    local opened = self:OpenDiamondPurchase({
        itemId = tostring(tier),
        name = Multiplier.NameTxt,
        multiplierRate = Rules.GetMultiplier(tier + 1),
        category = TranslationTexts.Category.Source,
        description = Multiplier.ConfirmDesc,
        giftAmount = if showGift then gift else nil,
        price = price,
        icon = "rbxassetid://88523199655864",
    }, function()
        local result = FX.Network:InvokeServer("C2S_BuyMoneyMultiplier", tier)
        return result, TranslationTexts.PurchaseSuccess
    end, function()
        self:OpenPurchase(entry)
    end)
    if opened then
        FX.Network:SendMsgToServer("C2S_CommerceAnalytics", "Seen", -tier, entry or "HUD")
    end
end

--- 每次打开都替换报价快照，旧回执只对提交时的快照有效。
--- @param config table 购买 View 所需的商品信息和钻石价格。
--- @param submit function 返回业务结果字符串，可附带购买成功后提示并关窗的文案定义。
--- @param refreshQuote function? 报价失效时重新打开当前商品。
--- @return boolean 是否已打开确认页。
function Component:OpenDiamondPurchase(config, submit, refreshQuote)
    self.Config = config
    self._submit = submit
    self._refreshQuote = refreshQuote
    self.State = {status = "Ready"}
    self:Show()
    return true
end

--- 失效报价按商品标识关闭；关闭按钮省略标识以关闭当前报价。
--- @param itemId string? 来源界面持有的商品标识。
function Component:CloseDiamondPurchase(itemId)
    if itemId and (not self._submit or self.Config.itemId ~= itemId) then
        return
    end
    self._submit = nil
    self._refreshQuote = nil
    self:Hide()
end

--- 复用统一数值格式显示价格。
--- @param amount number 购买费用。
--- @return string 格式化后的价格。
function Component:FormatNumber(amount)
    return Utility.NumberToText(amount)
end

--- 仅处理当前报价的回执，避免旧购买成功时误关新窗口。
--- @param action string Buy 或 Close。
--- @param payload table View 提供的商品 ID。
function Component:OnUIAction(action, payload)
    if action == "Close" then
        self:CloseDiamondPurchase()
        return
    end
    if action ~= "Buy" or not self._submit or self.State.status ~= "Ready"
        or payload.itemId ~= self.Config.itemId then
        return
    end
    local submit = self._submit
    local state = self.State
    if state.error then
        state.error = nil
        self:RefreshUI()
    end
    local ok, result, successTip = pcall(submit)
    local owner = self:GetOwner()
    if not owner or self._submit ~= submit or self.State ~= state or state.status ~= "Ready" then
        return
    end
    if ok and result == "InsufficientDiamonds" then
        self:CloseDiamondPurchase()
        DiamondPurchase.Open()
    elseif ok and result == "Purchased" and successTip then
        owner:RequireComponent("CCommonUICompClass"):ShowLocalizedTips(successTip)
        self:CloseDiamondPurchase()
    elseif ok and (result == "Purchased" or result == "AlreadyOwned") then
        state.status = "Purchased"
        state.error = nil
        self:RefreshUI()
    elseif ok and result == "Submitted" then
        self:CloseDiamondPurchase()
    elseif ok and (result == "Stale" or result == "Maxed") then
        local refreshQuote = self._refreshQuote
        self:CloseDiamondPurchase()
        if refreshQuote then
            refreshQuote()
        else
            owner:RequireComponent("CCommonUICompClass"):ShowLocalizedTips(TranslationTexts.OfferChanged)
        end
    else
        state.error = "PurchaseFailed"
        self:RefreshUI()
    end
end

return Component
