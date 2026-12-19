-- 货币商店展示由导出 View 管理；平台收据是 Robux 商品的到账依据。
local MarketplaceService = game:GetService("MarketplaceService")
local RunService = game:GetService("RunService")
local FX, FC = _G.FX, _G.FC
local Loader = FX.Loader
local Text = FX.Text
local Fields = _G.PlayerDataConfig
local Utility = Loader:RequireShared("Scripts.Game.Shared.GameUtility")
local Rules = Loader:RequireShared("Scripts.Game.Shared.MoneyMultiplierRules")
local ShopConfig = Loader:RequireShared("Scripts.Game.Configs.ShopConfig")
local DiamondPurchase = Loader:RequireFromParent(script, "CDiamondPurchase")
local MarketStall = Loader:RequireFromParent(script, "CMarketStall")
local Goods = _G.GoodsConfig.GoodsData
local CollectAll = DiamondPurchase.CollectAll
local CollectAllGoods = _G.GoodsConfig.GemGoodsData[CollectAll.GemGoodsId]
local CollectAllId = tostring(CollectAllGoods.GemGoodsId)
Loader:RequireFromParent(script, "Generated.CCurrencyShopView")
local Component = FX.Class("CCurrencyShopUICompClass", "CCurrencyShopView")
local TranslationTexts = Text.Define("Y2CurrencyShop", {
    Open = "Shop",
    Maxed = "Your money multiplier has reached ×256.",
    CollectAllCategory = "BASE PRIVILEGE",
    CollectAllReceived = "Collected {value} cash from your base.",
    CollectAllEmpty = "There are no base earnings to collect yet.",
    CollectAllFailed = "Couldn't collect base earnings. Please try again.",
})
local CardStyles = {[101] = "Cyan", [102] = "Orange", [103] = "Gold", [111] = "Green", [112] = "Purple"}

--- 绑定导出界面与权威档位，单独记录原生购买弹窗的生命周期。
function Component:OnReady()
    Component.Super.OnReady(self)
    self.Config = {products = {}}
    self.State = {tab = "Robux", open = false}
    self._collectAllRequestId = 0
    self._collectAllReceivedThrough = 0
    self:Hide()
    self._stall = MarketStall.Bind(self, "ShopStallPrompt", TranslationTexts.Open, function()
        self:OpenTab("Diamond")
    end)
    self:WatchDataChanged(Fields.Diamonds, function()
        self:UpdateStallAlert()
    end)
    self:WatchDataChanged(Fields.PaidMultiplierTier, function()
        self:UpdateProducts()
    end)
    self:WatchDataChanged(Fields.CollectAllIncomeUnlocked, function()
        self:UpdateProducts()
    end)
    self:TrackConnection(FC.Localization.Changed:Connect(function()
        self:UpdateProducts()
    end))
    self:TrackConnection(MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, productId, purchased)
        if userId == self:GetPlayerNode().UserId and productId == self._promptProductId then
            if not purchased then
                FX.Network:SendMsgToServer("C2S_CommerceAnalytics", "Canceled", productId, "CurrencyShop")
                self._seenProducts[productId] = nil
            end
            self._promptProductId = nil
        end
    end))
    self._seenProducts = {}
    local elapsed = 0
    --- 每次打开期间只记录实际进入可见列表的报价。
    --- @param dt number 距上一帧的秒数。
    self:TrackConnection(RunService.Heartbeat:Connect(function(dt)
        if not self.State.open or self.State.tab ~= "Robux" then
            return
        end
        elapsed += dt
        if elapsed >= 0.25 then
            elapsed = 0
            self:ObserveQuotes()
        end
    end))
end

--- 仅使用 View 已渲染的卡片位置统计曝光，不接管列表布局。
function Component:ObserveQuotes()
    local top = self.List.AbsolutePosition.Y
    local bottom = top + self.List.AbsoluteWindowSize.Y
    for index, product in ipairs(self.Config.products) do
        local card = self.Cards[product.id]
        local id = product.productId
        if product.currency == "Robux" and not product.unavailable and card and not self._seenProducts[id]
            and card.button.AbsolutePosition.Y < bottom
            and card.button.AbsolutePosition.Y + card.button.AbsoluteSize.Y > top then
            self._seenProducts[id] = true
            FX.Network:SendMsgToServer("C2S_CommerceAnalytics", "Seen", id, "CurrencyShop")
        end
    end
end

--- 根据档位与商品映射构建稳定列表；没有平台 ID 的商品不可点击。
function Component:UpdateProducts()
    local tier = self:GetNumber(Fields.PaidMultiplierTier)
    local price = Rules.GetNextPrice(tier)
    local rate = Rules.GetMultiplier(price and tier + 1 or tier)
    local collectUnlocked = self:GetFlag(Fields.CollectAllIncomeUnlocked)
    local products = {}
    for _, entry in ipairs(ShopConfig.GemCoinData) do
        local product = {
            id = tostring(entry.GemGoodsId),
            currency = "Diamond",
            icon = entry.IconId,
            title = entry.NameTxt,
            description = entry.DescTxt,
        }
        if entry == DiamondPurchase.Multiplier then
            product.id = "money_multiplier"
            product.titleText = DiamondPurchase.MultiplierName(rate)
            product.price = price or 0
            product.soldOut = price == nil
            product.allowSoldOutAction = true
            product.unavailable = not table.find(_G.NetworkProtocol.ClientMsgID, "C2S_BuyMoneyMultiplier")
            product.cardStyle = "Orange"
        elseif entry == CollectAll then
            product.description = collectUnlocked and entry.UnlockedDesc or entry.DescTxt
            product.price = collectUnlocked and 0 or CollectAllGoods.Price
        else
            continue
        end
        table.insert(products, product)
    end
    for index, entry in ipairs(ShopConfig.MiniCoinData) do
        local goods = Goods[entry.DevGoodsId]
        local productId = goods.RobloxProductId
        table.insert(products, {
            id = tostring(entry.DevGoodsId),
            currency = "Robux",
            title = goods.Name,
            description = goods.Desc,
            icon = entry.IconId,
            price = goods.Price,
            unavailable = type(productId) ~= "number" or productId <= 0 or productId % 1 ~= 0,
            productId = productId,
            cardStyle = CardStyles[entry.DevGoodsId],
        })
    end
    self.Config.products = products
    self:UpdateStallAlert()
    self:RefreshUI()
end

--- 只提示当前钻石可购买的商品，排除已解锁的免费领取入口。
function Component:UpdateStallAlert()
    local diamonds = self:GetNumber(Fields.Diamonds)
    for index, product in ipairs(self.Config.products) do
        if product.currency == "Diamond" and not product.soldOut and not product.unavailable
            and product.price > 0 and diamonds >= product.price then
            self._stall:SetAlert(true)
            return
        end
    end
    self._stall:SetAlert(false)
end

--- 释放橙色摊位的交互和提示动画。
function Component:Dtor()
    if self._stall then
        self._stall:Detach()
    end
    Component.Super.Dtor(self)
end

--- 切换页签后，之前发起的 Robux 预检不能再打开购买窗口。
--- @param tab string View 定义的 Diamond 或 Robux。
function Component:_SelectTab(tab)
    if self.State.tab ~= tab then
        self._robuxPreflight = nil
    end
    self.State.tab = tab
    self.List.CanvasPosition = Vector2.zero
end

--- 按业务目标定位页签；缺钻统一打开包含钻石礼包的 Robux 页。
--- @param tab string View 定义的 Diamond 或 Robux。
--- @return boolean 界面是否就绪并已接受打开请求。
function Component:OpenTab(tab)
    if not self.State then
        return false
    end
    self:_SelectTab(tab)
    self.State.open = true
    self:Show()
    return true
end

--- 记录关闭状态并使旧预检失效，数据同步不会重新打开窗口。
function Component:OnHide()
    self.State.open = false
    self._robuxPreflight = nil
    self._seenProducts = {}
end

--- 复用项目统一价格格式。
--- @param amount number 未格式化价格。
--- @return string 格式化后的价格。
function Component:FormatNumber(amount)
    return Utility.NumberToText(amount)
end

--- 未解锁时打开付费确认；免费领取时保留到账提示，避免被重叠请求的空结果覆盖。
function Component:OpenCollectAll()
    if not self.State then
        return
    end
    local commonUI = self:GetOwner():RequireComponent("CCommonUICompClass")
    if not self:GetFlag(Fields.CollectAllIncomeUnlocked) then
        DiamondPurchase.Confirm({
            itemId = CollectAllId,
            name = CollectAll.NameTxt,
            category = TranslationTexts.CollectAllCategory.Source,
            description = CollectAll.DescTxt,
            price = CollectAllGoods.Price,
            icon = CollectAll.IconId,
        }, function()
            local result, amount = FX.Network:InvokeServer("C2S_CollectAllIncome", true)
            if self:GetOwner() and result == "Purchased" and amount > 0 then
                commonUI:ShowLocalizedTips(TranslationTexts.CollectAllReceived, {value = Utility.NumberToText(amount)})
            end
            return result
        end)
        return
    end

    self._collectAllRequestId += 1
    local requestId = self._collectAllRequestId
    local ok, result, amount = pcall(FX.Network.InvokeServer, FX.Network, "C2S_CollectAllIncome", false)
    if not self:GetOwner() then
        return
    end
    if ok and result == "Claimed" then
        self._collectAllReceivedThrough = self._collectAllRequestId
        commonUI:ShowLocalizedTips(TranslationTexts.CollectAllReceived, {value = Utility.NumberToText(amount)})
    elseif ok and result == "Empty" then
        if requestId > self._collectAllReceivedThrough then
            commonUI:ShowLocalizedTips(TranslationTexts.CollectAllEmpty)
        end
    else
        commonUI:ShowLocalizedTips(TranslationTexts.CollectAllFailed)
    end
end

--- 转发界面动作，只有当前页签上最近一次预检可发起原生弹窗。
--- @param action string SelectTab、Close 或 Purchase。
--- @param payload table View 提供的页签或商品业务 ID。
function Component:OnUIAction(action, payload)
    if action == "Close" then
        self._robuxPreflight = nil
        self._seenProducts = {}
        self:Hide()
        return
    end
    if action == "SelectTab" then
        self:_SelectTab(payload.tab)
        self:RefreshUI()
        return
    end
    if action ~= "Purchase" then
        return
    end
    local commonUI = self:GetOwner():RequireComponent("CCommonUICompClass")
    for index, product in ipairs(self.Config.products) do
        if product.id ~= payload.productId or product.unavailable then
            continue
        end
        if product.currency == "Diamond" then
            if product.id == CollectAllId then
                self:OpenCollectAll()
            elseif product.soldOut then
                commonUI:ShowLocalizedTips(TranslationTexts.Maxed)
            else
                self:Hide()
                self:GetOwner():RequireComponent("CMoneyMultiplierUICompClass"):OpenPurchase("CurrencyShop")
            end
            return
        end
        if self._promptProductId then
            return
        end
        local productId = product.productId
        local preflight = {}
        self._robuxPreflight = preflight
        FX.Network:SendMsgToServer("C2S_CommerceAnalytics", "Seen", productId, "CurrencyShop")
        local ok, allowed = pcall(FX.Network.InvokeServer, FX.Network, "C2S_BuyCheck", productId)
        if not self:GetOwner() or self._robuxPreflight ~= preflight or not self.State.open or self.State.tab ~= "Robux"
            or self._promptProductId then
            return
        end
        self._robuxPreflight = nil
        if ok and allowed then
            self._promptProductId = productId
            FX.Network:SendMsgToServer("C2S_CommerceAnalytics", "Request", productId, "CurrencyShop")
            if pcall(MarketplaceService.PromptProductPurchase, MarketplaceService, self:GetPlayerNode(), productId) then
                return
            end
            self._promptProductId = nil
            FX.Network:SendMsgToServer("C2S_CommerceAnalytics", "PromptFailed", productId, "CurrencyShop")
        end
        self._seenProducts[productId] = nil
        commonUI:ShowLocalizedTips(self.BaseViewTranslationTexts.Unavailable)
        return
    end
end

return Component
