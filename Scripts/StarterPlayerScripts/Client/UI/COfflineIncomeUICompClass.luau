-- 离线收益业务接入：复用UIEditor展示，真实金额、钻石与领取结果由服务端决定。
local FX = _G.FX
local FXLoader = FX.Loader
local Fields = _G.PlayerDataConfig
local Common = _G.GameConfig.CommonConfig
local Numerical = FXLoader:RequireShared("Scripts.Game.Configs.NumericalConfig")
local Utility = FXLoader:RequireShared("Scripts.Game.Shared.GameUtility")
local DiamondPurchase = FXLoader:RequireFromParent(script, "CDiamondPurchase")
local MoneyRain = FXLoader:RequireFromParent(script, "CMoneyRain")
FXLoader:RequireFromParent(script, "Generated.COfflineIncomeView")
local Component = FX.Class("COfflineIncomeUICompClass", "COfflineIncomeView")
local DoubleClaimItemId = "offline_income_double"
local Text = FX.Text
local TranslationTexts = Text.Define("OfflineIncomePurchase", {
    Title = "Double Offline Earnings",
    MultiplierTitle = "{multiplier}× Offline Earnings",
    Category = "OFFLINE EARNINGS",
    Description = "Spend diamonds to claim twice the pending offline cash.",
    MultiplierDescription = "Spend diamonds to claim {multiplier}× your pending offline cash.",
    ClaimFailed = "Could not claim offline earnings. Please try again.",
})

--- 父构造后准备静态价格与回执序号，待领取金额由存档提供。
--- @param owner table 当前客户端玩家对象。
function Component:Ctor(owner)
    Component.Super.Ctor(self, owner)
    self.Config = {
        diamondCost = Common.OfflineDoubleClaimDiamondCost,
        claimMultiplier = Common.OfflineClaimMultiplier,
        maxHours = Common.OfflineMaxSeconds / 3600,
        incomePercent = Numerical.offlineIncomeRate * 100,
    }
    self._requestId, self._settledThrough = 0, 0
    self._failed, self._autoOpened = false, false
end

--- 先绑定生成节点，再订阅真实数据；只有登录后存在待领收益才自动弹出。
function Component:OnReady()
    Component.Super.OnReady(self)
    self:Hide()
    self:BindUIData()
end

--- 成功结算后关闭失效报价，失败反馈只对应最近一次点击。
function Component:BindUIData()
    FX.Network:RegServerMsgCallback("S2C_OfflineIncomeResult", function(requestId, success, insufficientDiamonds)
        if self._destroyed or requestId <= self._settledThrough then
            return
        end
        if success then
            self._settledThrough = self._requestId
            self._failed = false
            DiamondPurchase.CloseConfirmation(DoubleClaimItemId)
            self:Hide()
            MoneyRain.Play()
            return
        end
        if requestId ~= self._requestId or self:GetTable(Fields.OfflineIncome).Pending <= 0 then
            return
        end
        self._failed = not insufficientDiamonds
        self:UpdateState()
        if insufficientDiamonds == true then
            DiamondPurchase.Open()
        elseif not self:GetRootNode().Enabled then
            self:RequireComponent("CCommonUICompClass"):ShowLocalizedTips(TranslationTexts.ClaimFailed)
        end
    end)
    self:WatchDataChanged(Fields.OfflineIncome, function()
        self:UpdateState()
    end)
    self:WatchDataChanged(Fields.Diamonds, function()
        self:UpdateState()
    end)
end

--- 以同步收益填充快照，待领金额归零时清除失败提示和失效报价。
function Component:UpdateState()
    local offline = self:GetTable(Fields.OfflineIncome)
    local amount = offline.Pending
    if amount <= 0 then
        self._failed = false
        if self.State and self.State.amount > 0 then
            DiamondPurchase.CloseConfirmation(DoubleClaimItemId)
        end
    end
    self.State = {
        amount = amount,
        actualSeconds = offline.PendingActualSeconds,
        earnedSeconds = offline.PendingEarnedSeconds,
        diamonds = self:GetNumber(Fields.Diamonds),
        failed = self._failed,
    }
    self:RefreshUI()
    if amount > 0 and not self._autoOpened then
        self._autoOpened = true
        self:Show()
        FX.Network:SendMsgToServer("C2S_TutorialHint", "OfflineShown")
    end
end

--- 仅覆写契约允许的金额格式化，文案和按钮仍由生成View负责。
--- @param amount number 未格式化金币数。
--- @return string 项目统一的数量缩写。
function Component:FormatAmount(amount)
    return Utility.NumberToText(amount)
end

--- 免费领取直接提交，钻石报价与领取按钮使用相同倍率。
--- @param action string 生成View发出的Claim。
--- @param payload table Claim含boosted:boolean。
function Component:OnUIAction(action, payload)
    if action ~= "Claim" or not self.State or self.State.amount <= 0 then
        return
    end
    if payload.boosted then
        local double = self.Config.claimMultiplier == 2
        local title = if double then TranslationTexts.Title else TranslationTexts.MultiplierTitle
        local description = if double then TranslationTexts.Description else TranslationTexts.MultiplierDescription
        local params = if double then nil else {multiplier = tostring(self.Config.claimMultiplier)}
        DiamondPurchase.Confirm({
            itemId = DoubleClaimItemId,
            name = title.Source,
            nameText = Text.Tr(title, params),
            category = TranslationTexts.Category.Source,
            description = description.Source,
            descriptionText = Text.Tr(description, params),
            price = self.Config.diamondCost,
            icon = "rbxassetid://120242712923291",
        }, function()
            return self:SubmitClaim(true)
        end)
        return
    end
    self:SubmitClaim(false)
end

--- 确认后重查待领金额和余额，回执由现有领取窗口处理。
--- @param boosted boolean 是否以钻石按配置倍率领取。
--- @return string 请求已提交或当前不可领取的原因。
function Component:SubmitClaim(boosted)
    if self:GetTable(Fields.OfflineIncome).Pending <= 0 then
        return "Stale"
    end
    if boosted and self:GetNumber(Fields.Diamonds) < self.Config.diamondCost then
        return "InsufficientDiamonds"
    end
    self._requestId += 1
    if self._failed then
        self._failed = false
        self:UpdateState()
    end
    FX.Network:SendMsgToServer("C2S_ClaimOfflineIncome", self._requestId, boosted)
    return "Submitted"
end

--- 解除结果回调，订阅与展示资源由父类清理。
function Component:Dtor()
    self._destroyed = true
    FX.Network:UnRegServerMsgCallback("S2C_OfflineIncomeResult")
    Component.Super.Dtor(self)
end

return Component
