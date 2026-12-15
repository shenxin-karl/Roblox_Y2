-- 工坊升级：只接受稳定 ID 与旧等级，扣费和等级提交复用奖励兑换。
local FX = _G.FX
local Fields = _G.PlayerDataConfig
local Tutorial = FX.Loader:RequireShared("Scripts.Game.Shared.TutorialGuideConfig")
local Rules = FX.Loader:RequireShared("Scripts.Game.Shared.UpgradeWorkshopRules")
local Comp = FX.Class("SUpgradeWorkshopCompClass", "FSPlayerCompClass")

--- 返回管理器转发使用的协作名。
--- @return string 工坊组件名。
function Comp:GetCompName()
    return "SUpgradeWorkshopComp"
end

--- 存档和握手完成后开放升级。
function Comp:OnPlayerLogin()
    -- 旧存档只补携带次数，保留其他工坊进度。
    if self:GetTableView(Fields.UpgradeWorkshop).carry == nil then
        self:SetTableFields(Fields.UpgradeWorkshop, {carry = Fields.UpgradeWorkshop.DefVal.carry})
    end
    self._active = true
    self._lastRequest = -math.huge
end

--- 退出后拒绝尚未处理的升级消息。
function Comp:OnPlayerLogout()
    self._active = false
end

--- 服务端先核对旧等级，再限流和原子兑换，便于识别已处理的档位。
--- @param upgradeId any 客户端提交的升级 ID。
--- @param expectedLevel any 客户端看到的旧等级。
--- @return boolean 是否完成本次扣费升级。
--- @return string? Stale 表示等级已变更，RateLimited 表示请求过于频繁。
function Comp:Upgrade(upgradeId, expectedLevel)
    if not self._active or type(upgradeId) ~= "string" or not Rules.BasePrices[upgradeId]
        or type(expectedLevel) ~= "number" or expectedLevel < 0
        or expectedLevel >= Rules.GetMaxLevel(upgradeId) or expectedLevel % 1 ~= 0 then
        return false
    end
    local levels = self:GetTableView(Fields.UpgradeWorkshop)
    if levels[upgradeId] ~= expectedLevel then
        return false, "Stale"
    end
    local now = os.clock()
    if now - self._lastRequest < 0.2 then
        return false, "RateLimited"
    end
    self._lastRequest = now
    -- 先结算升级前累计的在线收益，避免新倍率追溯放大旧收益。
    if upgradeId == "income" then
        self:RequireComponent("SSlotSwordComp"):Accrue()
    end
    local tutorialStrength = upgradeId == "strength" and expectedLevel == 0
        and Tutorial.NeedsStrengthUpgrade(self:GetTableView(Fields.TutorialProgress))
    local costs = {}
    if self:GetPlayerNode():GetAttribute("GMFreeUpgrades") ~= true then
        local price = Rules.GetPrice(upgradeId, expectedLevel)
        local charge = if tutorialStrength then math.min(price, self:GetNumber(Fields.Money)) else price
        if charge > 0 then
            costs = {{Type = "Money", Currency = "Money", Count = charge}}
        end
    end
    local success = self:RequireComponent("FSRewardComp"):ExchangeRewards(costs,
        {{Type = "UpgradeWorkshop", UpgradeId = upgradeId, ExpectedLevel = expectedLevel, TutorialStrength = tutorialStrength}}
    )
    if success then
        self:RequireComponent("SAnalyticsComp"):WorkshopUpgraded(upgradeId, expectedLevel)
    end
    return success
end

return Comp
