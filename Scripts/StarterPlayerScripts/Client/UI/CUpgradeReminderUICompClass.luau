-- 工坊顶部提醒共享工坊报价，不单独计算价格或订阅存档。
local RunService = game:GetService("RunService")
local FX = _G.FX
local FXLoader = FX.Loader
FXLoader:RequireFromParent(script, "Generated.CUpgradeReminderView")
local Component = FX.Class("CUpgradeReminderUICompClass", "CUpgradeReminderView")
local Duration = 6
local UpgradeOrder = {"forge", "income", "strength", "carry"}

--- 打开工坊即收起提醒，避免两处按钮同时可操作。
function Component:OnReady()
    Component.Super.OnReady(self)
    self._workshop = self:GetOwner():RequireComponent("CUpgradeWorkshopUICompClass")
    local screen = self._workshop:GetRootNode()
    self:Hide()
    self:TrackConnection(screen:GetPropertyChangedSignal("Enabled"):Connect(function()
        if screen.Enabled then
            self:Hide()
        end
    end))
    self:TrackConnection(RunService.Heartbeat:Connect(function(dt)
        if not self._remaining then
            return
        end
        self._remaining -= dt
        if self._remaining <= 0 then
            self:Hide()
        else
            self:SetRemaining(self._remaining / Duration)
        end
    end))
end

--- 关闭时丢弃本次报价，工坊仍持续记录各项资格。
function Component:OnHide()
    self._remaining = nil
    self.State = nil
end

--- 只消费由不可升变为可升的项目，首次数据回放、同时出现的其他项目均不排队。
--- @param previous table 上次工坊快照。
--- @param entries table 当前工坊快照。
function Component:UpdateOffers(previous, entries)
    if not self._workshop or self._workshop:GetRootNode().Enabled then
        return
    end
    local id = self.State and self.State.upgradeId
    if id then
        local entry = entries[id]
        if not entry.canUpgrade then
            self:Hide()
            return
        end
        local old = previous[id]
        if entry.level == old.level and entry.price == old.price and entry.maxCount == old.maxCount
            and entry.maxPrice == old.maxPrice then
            return
        end
    else
        for _, candidate in ipairs(UpgradeOrder) do
            local old = previous[candidate]
            if old and not old.canUpgrade and entries[candidate].canUpgrade then
                id = candidate
                break
            end
        end
        if not id then
            return
        end
    end

    local entry = entries[id]
    self.State = {
        upgradeId = id,
        level = entry.level,
        price = self._workshop:FormatAmount(entry.price),
        maxCount = entry.maxCount,
        maxPrice = self._workshop:FormatAmount(entry.maxPrice),
    }
    if self._remaining then
        self:RefreshUI()
    else
        self._remaining = Duration
        self:SetRemaining(1)
        self:Show()
    end
end

--- @param action string Upgrade、UpgradeMax 或 Close。
--- @param payload table 升级动作携带当前项目 ID。
function Component:OnUIAction(action, payload)
    if action == "Close" then
        self:Hide()
    elseif self.State and self.State.upgradeId == payload.upgradeId then
        self._workshop:OnUIAction(action, payload)
    end
end

return Component
