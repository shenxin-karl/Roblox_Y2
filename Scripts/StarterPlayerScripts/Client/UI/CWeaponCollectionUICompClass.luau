-- 武器图鉴业务接入：绑定 HUD 入口，向生成 View 提供武器配置和同步进度。
local FX, FC = _G.FX, _G.FC
local Loader = FX.Loader
local Fields = _G.PlayerDataConfig
local Weapons = _G.GameConfig.WeaponData
local Utility = Loader:RequireShared("Scripts.Game.Shared.GameUtility")
local SwordRules = Loader:RequireShared("Scripts.Game.Shared.SwordRules")
local WeaponRarity = Loader:RequireShared("Scripts.Game.Shared.WeaponRarity")
local NotificationBadge = Loader:RequireFromParent(script, "CNotificationBadge")
local MoneyRain = Loader:RequireFromParent(script, "CMoneyRain")
Loader:RequireFromParent(script, "Generated.CCollectionView")
local Component = FX.Class("CWeaponCollectionUICompClass", "CCollectionView")
local Text = FX.Text
local TranslationTexts = Text.Define("WeaponCollection", {
    RewardUnavailable = "This weapon's cash reward is not available yet.",
    ClaimFailed = "The cash reward could not be claimed. Please try again.",
})

--- 按品质顺序准备卡片，完成初次刷新后再绑定主界面入口。
function Component:OnReady()
    Component.Super.OnReady(self)
    self:Hide()
    local indexButton = Loader:PlayerGui("Main.HUD.SideNav.Index")
    self._rewardBadge = NotificationBadge.Create(indexButton)

    -- 图鉴覆盖全部配置，超过锻造等级上限可解锁范围的武器暂不标注开放等级。
    local items = {}
    local maxLevel = SwordRules.GetMaxForgeUpgrades() + 1
    local level = 1
    local cap = SwordRules.GetForgeQualityCap(level)
    for quality, weapon in ipairs(Weapons) do
        while quality > cap and level < maxLevel do
            level += 1
            cap = SwordRules.GetForgeQualityCap(level)
        end
        table.insert(items, {
            id = tostring(quality),
            name = weapon.Name,
            icon = weapon.IconId,
            cashReward = SwordRules.GetCollectionReward(quality),
            forgeLevel = if quality <= cap then level else nil,
            rarity = WeaponRarity.Get(quality),
        })
    end
    self.Config = {items = items}
    self:WatchDataChanged(Fields.WeaponCollection, function()
        self:UpdateCollection()
    end)
    self:WatchDataChanged(Fields.WeaponRecords, function()
        self:UpdateCollection()
    end)
    self:TrackConnection(FC.Localization.Changed:Connect(function()
        self:RefreshUI()
    end))
    self:TrackConnection(indexButton.Activated:Connect(function()
        self:Show()
    end))
end

--- 领取状态与历史纪录独立同步，变异使用配置中的英文 ID 作为图鉴原文。
function Component:UpdateCollection()
    local collection = self:GetTable(Fields.WeaponCollection)
    local records = self:GetTable(Fields.WeaponRecords)
    local entries = {}
    for index, item in ipairs(self.Config.items) do
        local claimed = collection[item.id]
        local status = if claimed == nil then "Locked" elseif claimed then "Claimed" else "Claimable"
        local record = records[item.id]
        entries[item.id] = {
            status = status,
            bestMutation = record and record.MutationId,
            maxSizePercent = record and record.SizePercent,
        }
    end
    self.State = {entries = entries}
    self:RefreshRewardBadge()
    self:RefreshUI()
end

--- 只提示已解锁、尚未领取且有有效金币奖励的图鉴条目。
function Component:RefreshRewardBadge()
    for index, item in ipairs(self.Config.items) do
        if item.cashReward > 0 and item.cashReward % 1 == 0 and self.State.entries[item.id].status == "Claimable" then
            self._rewardBadge.Visible = true
            return
        end
    end
    self._rewardBadge.Visible = false
end

--- 沿用游戏统一的金币显示单位。
--- @param amount number 配置中的原始金币数。
--- @return string 金币展示文案。
function Component:FormatNumber(amount)
    return Utility.NumberToText(amount)
end

--- 关窗完成后统一播放本次打开期间的领奖特效。
function Component:OnHide()
    local batch = self._claimBatch
    self._claimBatch = nil
    if batch and batch.claimed then
        MoneyRain.Play()
    end
end

--- 同一次打开的请求共享领奖记录，迟到的成功回执只为原窗口补播一次。
--- @param action string 关闭或领取动作。
--- @param payload table 领取动作附带武器品质 ID。
function Component:OnUIAction(action, payload)
    if action == "Close" then
        self:Hide()
        return
    end
    if action ~= "Claim" then
        return
    end
    local weaponId = payload.weaponId
    local commonUI = self:RequireComponent("CCommonUICompClass")
    if self.Config.items[tonumber(weaponId)].cashReward <= 0 then
        commonUI:ShowLocalizedTips(TranslationTexts.RewardUnavailable)
        return
    end

    local batch = self._claimBatch or {claimed = false}
    self._claimBatch = batch
    local ok, claimed = pcall(FX.Network.InvokeServer, FX.Network, "C2S_ClaimWeaponCollection", weaponId)
    if not self:GetOwner() then
        return
    end
    local entry = self.State.entries[weaponId]
    if ok and claimed then
        local playAfterClose = not batch.claimed and self._claimBatch ~= batch
        batch.claimed = true
        entry.status = "Claimed"
        self:RefreshRewardBadge()
        self:RefreshUI()
        if playAfterClose then
            MoneyRain.Play()
        end
    elseif entry.status == "Claimable" then
        commonUI:ShowLocalizedTips(TranslationTexts.ClaimFailed)
    end
end

--- 释放图鉴入口的徽标，界面订阅由父类清理。
function Component:Dtor()
    if self._rewardBadge then
        self._rewardBadge:Destroy()
    end
    Component.Super.Dtor(self)
end

return Component
