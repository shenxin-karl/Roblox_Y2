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
local GemGoods = _G.GoodsConfig.GemGoodsData
local CollectAll = DiamondPurchase.CollectAll
local CollectAllGoods = GemGoods[CollectAll.GemGoodsId]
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
local CardStyles = {[101] = "Cyan", [102] = "Orange", [103] = "Gold"}
local PassStyles = {"Green", "Purple"}
for index, id in ipairs(Loader:RequireShared("Scripts.Game.Shared.WelfareRules").PassIds) do
    CardStyles[id] = PassStyles[index]
end

--- 绑定导出界面与权威档位，单独记录原生购买弹窗的生命周期。
function Component:OnReady()
    Component.Super.OnReady(self)
    self.Config = {products = {}}
    self.State = {tab = "Robux", open = false}
    self._collectAllRequestId = 0
    self._collectAllReceivedThrough = 0
    self._shopVisit = 1
    self._seenProducts = {}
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
            FX.Network:SendMsgToServer("C2S_CommerceAnalytics", purchased and "Confirmed" or "Canceled",
                productId, "CurrencyShop", self._promptVisit)
            self._promptProductId = nil
            self._promptVisit = nil
        end
    end))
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
            self:MarkQuoteSeen(id)
        end
    end
end

--- 同一次打开商店只记一次曝光，提前点击时补记尚未扫描到的商品。
--- @param productId number 平台商品编号。
function Component:MarkQuoteSeen(productId)
    if not self._seenProducts[productId] then
        self._seenProducts[productId] = true
        FX.Network:SendMsgToServer("C2S_CommerceAnalytics", "Seen", productId, "CurrencyShop", self._shopVisit)
    end
end

-- 固定价格和上架文案由配置提供，特殊报价和购买动作按 BuyHandler 配对。
local GemHandlers = {}

function GemHandlers.MoneyMultiplier(self, product)
    local tier = self:GetNumber(Fields.PaidMultiplierTier)
    local price = Rules.GetNextPrice(tier)
    local rate = Rules.GetMultiplier(price and tier + 1 or tier)
    product.titleText = DiamondPurchase.MultiplierName(rate)
    product.price = price or 0
    product.soldOut = price == nil
    product.allowSoldOutAction = true
    product.unavailable = not table.find(_G.NetworkProtocol.ClientMsgID, "C2S_BuyMoneyMultiplier")
    product.cardStyle = "Orange"
    product.purchase = function()
        if product.soldOut then
            self:GetOwner():RequireComponent("CCommonUICompClass"):ShowLocalizedTips(TranslationTexts.Maxed)
            return
        end
        self:Hide()
        self:GetOwner():RequireComponent("CMoneyMultiplierUICompClass"):OpenPurchase("CurrencyShop")
    end
end

function GemHandlers.CollectAllIncome(self, product, entry)
    if self:GetFlag(Fields.CollectAllIncomeUnlocked) then
        product.description = entry.UnlockedDesc
        product.price = 0
    end
    product.purchase = function()
        self:OpenCollectAll()
    end
end

--- 根据上架顺序构建列表，未接入购买动作的商品不可点击。
function Component:UpdateProducts()
    local products = {}
    for _, entry in ipairs(ShopConfig.GemCoinData) do
        local goods = GemGoods[entry.GemGoodsId]
        local product = {
            id = tostring(entry.GemGoodsId),
            currency = "Diamond",
            icon = entry.IconId,
            title = entry.NameTxt,
            description = entry.DescTxt or goods.Desc,
            price = goods.Price,
        }
        local configure = GemHandlers[goods.BuyHandler]
        if configure then
            configure(self, product, entry)
        else
            product.unavailable = true
        end
        table.insert(products, product)
    end
    for index, entry in ipairs(ShopConfig.MiniCoinData) do
        local goods = Goods[entry.DevGoodsId]
        local productId = goods.RobloxProductId
        table.insert(products, {
            id = tostring(entry.DevGoodsId),
            currency = "Robux",
            title = entry.NameTxt or goods.Name,
            description = entry.DescTxt or goods.Desc,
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

--- 仅取消等待框架预检的任务，已打开的原生弹窗仍由完成事件释放。
function Component:_CancelPreflight()
    if self._robuxPreflight then
        task.cancel(self._robuxPreflight)
        self._robuxPreflight = nil
    end
end

--- 释放橙色摊位的交互和提示动画。
function Component:Dtor()
    self:_CancelPreflight()
    if self._stall then
        self._stall:Detach()
    end
    Component.Super.Dtor(self)
end

--- 切换页签后，之前发起的 Robux 预检不能再打开购买窗口。
--- @param tab string View 定义的 Diamond 或 Robux。
function Component:_SelectTab(tab)
    if self.State.tab ~= tab then
        self:_CancelPreflight()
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
    self:_CancelPreflight()
    self._shopVisit += 1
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
            description = CollectAll.DescTxt or CollectAllGoods.Desc,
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
        self.State.open = false
        self:_CancelPreflight()
        self:Hide()
        return
    end
    if action == "SelectTab" then
        self:_SelectTab(payload.tab)
        self:RefreshUI()
        return
    end
    if action ~= "Purchase" or not self.State.open then
        return
    end
    for index, product in ipairs(self.Config.products) do
        if product.id ~= payload.productId or product.currency ~= self.State.tab or product.unavailable then
            continue
        end
        if product.currency == "Diamond" then
            product.purchase()
            return
        end
        if self._promptProductId or self._robuxPreflight then
            return
        end
        local commonUI = self:GetOwner():RequireComponent("CCommonUICompClass")
        local productId = product.productId
        self:MarkQuoteSeen(productId)
        local visit = self._shopVisit
        self._robuxPreflight = task.defer(function()
            local ok, prompted = pcall(commonUI.ShowDeveloperBuyUI, commonUI, productId)
            self._robuxPreflight = nil
            if ok and prompted then
                self._promptProductId = productId
                self._promptVisit = visit
                FX.Network:SendMsgToServer("C2S_CommerceAnalytics", "Request", productId, "CurrencyShop", visit)
                return
            end
            FX.Network:SendMsgToServer("C2S_CommerceAnalytics", ok and "PreflightRejected" or "CallFailed",
                productId, "CurrencyShop", visit)
            commonUI:ShowLocalizedTips(self.BaseViewTranslationTexts.Unavailable)
        end)
        return
    end
end

return Component
