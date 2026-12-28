-- 升级工坊入口：复用导出 View 的展示、关闭按钮与弹窗动画。
local FX = _G.FX
local FXLoader = FX.Loader
local Fields = _G.PlayerDataConfig
local Rules = FXLoader:RequireShared("Scripts.Game.Shared.UpgradeWorkshopRules")
local GameUtility = FXLoader:RequireShared("Scripts.Game.Shared.GameUtility")
local NotificationBadge = FXLoader:RequireFromParent(script, "CNotificationBadge")
local MarketStall = FXLoader:RequireFromParent(script, "CMarketStall")
FXLoader:RequireFromParent(script, "Generated.CUpgradeWorkshopView")
local Text = FX.Text
local TranslationTexts = Text.Define("UpgradeWorkshopFeedback", {
    Open = "Upgrade",
    Success = "Workshop upgrade complete!",
    MineProgress = "Upgrade minecart strength by {levels:int} more levels to unlock Mine Zone {zone:int}!",
    MineOneLevel = "Upgrade minecart strength by 1 more level to unlock Mine Zone {zone:int}!",
    MineUnlocked = "Congratulations! You can now enter Mine Zone {zone:int}!",
    AllMinesUnlocked = "All mine zones unlocked!",
    Failed = "Upgrade failed. Please try again.",
    MaxLevel = "This workshop upgrade is already at its maximum level.",
    Locked = "Reach Strength Lv. {strength:int}, Forge Lv. {tier:int} and Income Lv. {tier:int} to unlock the next round.",
    InsufficientCash = "Not enough cash to upgrade.",
})
local Component = FX.Class("CUpgradeWorkshopUICompClass", "CUpgradeWorkshopView")

--- 把各条目当前或下一级的效果转换成工坊显示值。
--- @param upgradeId string 固定升级 ID。
--- @param level number 存档中的整数等级。
--- @return string 纯数值效果文本。
local function FormatEffect(upgradeId, level)
    if upgradeId == "income" then
        return "×" .. GameUtility.NumberToText(Rules.GetMultiplier(level))
    elseif upgradeId == "strength" then
        return "×" .. GameUtility.NumberToText(Rules.GetCartSpeedMultiplier(level))
    end
    return tostring(Rules.GetLevel(level))
end

--- 初始化升级条目，等级与余额来自同步存档。
--- @param owner table 所属客户端玩家对象。
function Component:Ctor(owner)
    Component.Super.Ctor(self, owner)
    self.State = { entries = {} }
    self._pending = {}
end

--- 侧栏和蓝色摊位共享同一升级界面和提示资格。
function Component:OnReady()
    Component.Super.OnReady(self)
    self._reminder = self:GetOwner():RequireComponent("CUpgradeReminderUICompClass")
    self._upgradeBadge = NotificationBadge.Create(FXLoader:PlayerGui("Main.HUD.SideNav.Upgrade"))
    self._stall = MarketStall.Bind(self, "UpgradeStallPrompt", TranslationTexts.Open, function()
        self:Show()
    end)
    self:BindUIData()
    self:Hide()
end

--- 订阅权威等级和金币，跳过重复档位和限流回执的通用失败提示。
function Component:BindUIData()
    FX.Network:RegServerMsgCallback("S2C_UpgradeWorkshopResult", function(upgradeId, success, expectedLevel, reason)
        -- 动力升级由等级同步触发矿区提示，跳过重复的成功回执。
        if not Rules.BasePrices[upgradeId] or (success and upgradeId == "strength") then
            return
        end
        if not success and self._pending[upgradeId] == expectedLevel then
            self._pending[upgradeId] = nil
            if upgradeId == "strength" and self:GetTable(Fields.Guide).target.type == "Strength" then
                self._rejectedPrice = if reason == "RateLimited" then nil else self._submittedStrengthPrice
                self:UpdateState()
                return
            end
        end
        if not success and (reason == "Stale" or reason == "RateLimited"
            or (expectedLevel ~= nil and self:GetTable(Fields.UpgradeWorkshop)[upgradeId] > expectedLevel)) then
            return
        end
        local commonUI = self:GetOwner():RequireComponent("CCommonUICompClass")
        commonUI:ShowLocalizedTips(success and TranslationTexts.Success or TranslationTexts.Failed)
    end)
    self:WatchDataChanged(Fields.UpgradeWorkshop, function()
        self:UpdateState()
    end)
    self:WatchDataChanged(Fields.Guide, function()
        self:UpdateState()
    end)
    self:WatchDataChanged(Fields.Money, function()
        self:UpdateState()
    end)
    local player = self:GetPlayerNode()
    self:TrackConnection(player:GetAttributeChangedSignal("GMFreeUpgrades"):Connect(function()
        self:UpdateState()
    end))
end

--- 跨过门槛时祝贺玩家解锁最高可达矿区，否则提示剩余等级。
--- @param previousStrength number 升级前的动力升级次数。
--- @param strength number 升级后的动力升级次数。
function Component:_ShowMineProgress(previousStrength, strength)
    local mining = self:GetOwner():RequireComponent("CMiningCompClass")
    local reachable = Rules.GetMaxReachableMineLevel(strength)
    if reachable > Rules.GetMaxReachableMineLevel(previousStrength) then
        mining:ShowMineProgress(TranslationTexts.MineUnlocked, {zone = reachable})
        return
    end
    local zone = reachable + 1
    if zone > #_G.GameConfig.MineLevelData then
        mining:ClearMineProgress()
        self:GetOwner():RequireComponent("CCommonUICompClass"):ShowBottomNotice(TranslationTexts.AllMinesUnlocked)
        return
    end
    local levels = Rules.GetMineRequiredStrength(zone) - Rules.GetLevel(strength)
    if levels == 1 then
        mining:ShowMineProgress(TranslationTexts.MineOneLevel, {zone = zone})
    else
        mining:ShowMineProgress(TranslationTexts.MineProgress, {zone = zone, levels = levels})
    end
end

--- 将权威等级与余额转换为完整快照，仅在已有快照的动力上升时提示。
function Component:UpdateState()
    local levels = self:GetTable(Fields.UpgradeWorkshop)
    local money = self:GetNumber(Fields.Money)
    local free = self:GetPlayerNode():GetAttribute("GMFreeUpgrades") == true
    local target = self:GetTable(Fields.Guide).target
    local subsidized = target.strengthSubsidized
    local teaching = target.type ~= "Complete" and target.type ~= "Hidden"
    local entries = {}
    local hasUpgrade = false
    for upgradeId in pairs(Rules.BasePrices) do
        local level = levels[upgradeId]
        local maxed = level >= Rules.GetMaxLevel(upgradeId)
        local limit, targetTier = Rules.GetRoundLimit(upgradeId, levels)
        local offer = if upgradeId == "forge" then target.forgeFree else subsidized
        local maxCount, maxPrice, price = Rules.GetOffer(upgradeId, level, money, free, offer, limit - level)
        if self._pending[upgradeId] ~= level then
            self._pending[upgradeId] = nil
        end
        local canUpgrade = maxCount > 0
        hasUpgrade = hasUpgrade or canUpgrade
        entries[upgradeId] = {
            expectedLevel = level,
            level = Rules.GetLevel(level),
            currentValue = FormatEffect(upgradeId, level),
            nextValue = maxed and "" or FormatEffect(upgradeId, level + 1),
            price = price,
            maxCount = maxCount,
            maxPrice = maxPrice,
            canUpgrade = canUpgrade,
            locked = not maxed and level >= limit,
            targetTier = targetTier,
            maxed = maxed,
        }
    end
    local previous = self.State.entries
    self.State = {entries = entries}
    if self._rejectedPrice ~= entries.strength.price or not subsidized then
        self._rejectedPrice = nil
    end
    if previous.strength and levels.strength > previous.strength.expectedLevel and not teaching
        and not self._wasGuidingStrength then
        self:_ShowMineProgress(previous.strength.expectedLevel, levels.strength)
    end
    self._wasGuidingStrength = target.type == "Strength"
    if teaching then
        self._reminder:Hide()
    else
        self._reminder:UpdateOffers(previous, entries)
    end
    self._upgradeBadge.Visible = hasUpgrade
    self._stall:SetAlert(hasUpgrade)
    self:RefreshUI()
end

--- 等待工坊首级报价同步，避免升级后仍指向下一档付费按钮。
--- @param target table 服务端下发的锻造或动力教学目标。
--- @return boolean 当前报价是否可用于教学。
function Component:CanGuideUpgrade(target)
    local id = if target.type == "ForgeUpgrade" then "forge" else "strength"
    local entry = self.State.entries[id]
    return entry ~= nil and entry.expectedLevel == 0 and entry.canUpgrade and entry.price == target.price
        and not self._pending[id] and (id ~= "strength" or self._rejectedPrice ~= target.price)
end


--- 金币价格沿用项目统一数量格式化，不覆盖 View 的展示逻辑。
--- @param amount number 未格式化的金币数量。
--- @return string 格式化后的数量。
function Component:FormatAmount(amount)
    return GameUtility.NumberToText(amount)
end

--- 提交报价时的升级次数，服务端按该次数校验并扣款。
--- @param action string View 发出的动作名称。
--- @param payload table View 提供的稳定升级 ID。
function Component:OnUIAction(action, payload)
    local upgradeId = payload.upgradeId
    local entry = self.State.entries[upgradeId]
    if (action ~= "Upgrade" and action ~= "UpgradeMax") or not entry or self._pending[upgradeId] then
        return
    end
    if entry.maxed then
        self:GetOwner():RequireComponent("CCommonUICompClass"):ShowLocalizedTips(TranslationTexts.MaxLevel)
        return
    end
    if entry.locked then
        self:GetOwner():RequireComponent("CCommonUICompClass"):ShowLocalizedTips(TranslationTexts.Locked, {
            strength = Rules.GetMineRequiredStrength(entry.targetTier),
            tier = entry.targetTier,
        })
        return
    end
    if not entry.canUpgrade then
        self:GetOwner():RequireComponent("CCommonUICompClass"):ShowLocalizedTips(TranslationTexts.InsufficientCash)
        return
    end
    if action == "UpgradeMax" and entry.maxCount < 2 then
        return
    end
    local count = action == "UpgradeMax" and entry.maxCount or 1
    self._pending[upgradeId] = entry.expectedLevel
    if upgradeId == "strength" then
        self._submittedStrengthPrice = entry.price
    end
    local price = count > 1 and entry.maxPrice or entry.price
    FX.Network:SendMsgToServer("C2S_UpgradeWorkshop", upgradeId, entry.expectedLevel, count, price)
end

--- 移除主界面徽标和升级结果回调，其余订阅由父类释放。
function Component:Dtor()
    if self._stall then
        self._stall:Detach()
    end
    if self._upgradeBadge then
        self._upgradeBadge:Destroy()
    end
    FX.Network:UnRegServerMsgCallback("S2C_UpgradeWorkshopResult")
    Component.Super.Dtor(self)
end

return Component
