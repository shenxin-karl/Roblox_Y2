local FX = _G.FX
local CUpgradeReminderPreview = FX.Class("CUpgradeReminderPreview", "CUpgradeReminderView")

-- 固定半程，便于检查进度条和连续点击。
function CUpgradeReminderPreview:OnReady()
    CUpgradeReminderPreview.Super.OnReady(self)
    self.State = {upgradeId = "strength", level = 5, price = "15K", maxCount = 2, maxPrice = "39K"}
    self:Show()
    self:SetRemaining(0.57)
end

-- 第二次升级后模拟余额不足。
function CUpgradeReminderPreview:OnUIAction(action, payload)
    if action == "UpgradeMax" or action == "Close" or self.State.level == 6 then
        self:Hide()
        return
    end
    self.State = {upgradeId = payload.upgradeId, level = 6, price = "24K"}
    self:RefreshUI()
end

return CUpgradeReminderPreview