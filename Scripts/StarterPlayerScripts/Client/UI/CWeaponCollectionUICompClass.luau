-- 武器图鉴业务接入：绑定 HUD 入口，向生成 View 提供武器配置和同步进度。
local FX, FC = _G.FX, _G.FC
local Loader = FX.Loader
local Fields = _G.PlayerDataConfig
local Weapons = _G.GameConfig.WeaponData
local Utility = Loader:RequireShared("Scripts.Game.Shared.GameUtility")
Loader:RequireFromParent(script, "Generated.CCollectionView")
local Component = FX.Class("CWeaponCollectionUICompClass", "CCollectionView")
local TranslationTexts = FX.Text.Define("WeaponCollection", {
    RewardUnavailable = "This weapon's cash reward is not available yet.",
    ClaimFailed = "The cash reward could not be claimed. Please try again.",
})

--- 按品质顺序准备卡片，完成初次刷新后再绑定主界面入口。
function Component:OnReady()
    Component.Super.OnReady(self)
    self:Hide()

    local qualities = {}
    for quality, weapon in pairs(Weapons) do
        table.insert(qualities, quality)
    end
    table.sort(qualities)
    local items = {}
    for index, quality in ipairs(qualities) do
        local weapon = Weapons[quality]
        items[index] = {id = tostring(quality), name = weapon.Name, icon = weapon.IconId,
            cashReward = weapon.CollectionCashReward}
    end
    self.Config = {items = items}
    self:WatchDataChanged(Fields.WeaponCollection, function()
        self:UpdateCollection()
    end)
    self:TrackConnection(FC.Localization.Changed:Connect(function()
        self:RefreshUI()
    end))
    self:TrackConnection(Loader:PlayerGui("Main.HUD.SideNav.Index").Activated:Connect(function()
        self:Show()
    end))
end

--- 把同步档案转换为生成 View 所需的完整卡片状态。
function Component:UpdateCollection()
    local collection = self:GetTable(Fields.WeaponCollection)
    local entries = {}
    for index, item in ipairs(self.Config.items) do
        local claimed = collection[item.id]
        local status = if claimed == nil then "Locked" elseif claimed then "Claimed" else "Claimable"
        entries[item.id] = {status = status}
    end
    self.State = {entries = entries}
    self:RefreshUI()
end

--- 沿用游戏统一的金币显示单位。
--- @param amount number 配置中的原始金币数。
--- @return string 金币展示文案。
function Component:FormatNumber(amount)
    return Utility.NumberToText(amount)
end

--- 接收生成 View 的关闭和领取动作；领取期间只发出一次请求。
--- @param action string 关闭或领取动作。
--- @param payload table 领取动作附带武器品质 ID。
function Component:OnUIAction(action, payload)
    if action == "Close" then
        self:Hide()
        return
    end
    if action ~= "Claim" or self._claimTask then
        return
    end
    local weaponId = payload.weaponId
    local commonUI = self:RequireComponent("CCommonUICompClass")
    if Weapons[tonumber(weaponId)].CollectionCashReward <= 0 then
        commonUI:ShowLocalizedTips(TranslationTexts.RewardUnavailable)
        return
    end

    self._claimTask = task.defer(function()
        local ok, claimed = pcall(function()
            return FX.Network:InvokeServer("C2S_ClaimWeaponCollection", weaponId)
        end)
        self._claimTask = nil
        if ok and claimed then
            self.State.entries[weaponId].status = "Claimed"
            self:RefreshUI()
        else
            self:UpdateCollection()
            commonUI:ShowLocalizedTips(TranslationTexts.ClaimFailed)
        end
    end)
end

--- 停止待处理的领取请求，父类释放卡片和订阅。
function Component:Dtor()
    if self._claimTask then
        task.cancel(self._claimTask)
    end
    Component.Super.Dtor(self)
end

return Component
