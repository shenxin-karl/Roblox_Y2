local FX = _G.FX
local CUpgradeWorkshopPreview = FX.Class("CUpgradeWorkshopPreview", "CUpgradeWorkshopView")

-- 准备独立演示数据，数值不代表正式游戏平衡。
-- @param owner table 编辑器宿主
function CUpgradeWorkshopPreview:Ctor(owner)
    CUpgradeWorkshopPreview.Super.Ctor(self, owner)
    self._balance = 2000
    self._maxLevel = 5
    self.State = {
        entries = {
            forge = {
                level = 3,
                currentValue = "3",
                nextValue = "4",
                price = 250,
                canUpgrade = true,
            },
            income = {
                level = 3,
                currentValue = "×1.20",
                nextValue = "×1.30",
                price = 500,
                canUpgrade = true,
            },
            carry = {
                level = 1,
                currentValue = "1",
                nextValue = "2",
                price = 200,
                canUpgrade = true,
            },
            strength = {
                level = 3,
                currentValue = "×1.20",
                nextValue = "×1.30",
                price = 320,
                canUpgrade = true,
            },
        },
    }
end

-- 父绑定完成后刷新并显示。
function CUpgradeWorkshopPreview:OnReady()
    CUpgradeWorkshopPreview.Super.OnReady(self)
    self:UpdateOffers()
    self:BindUIData()
    self:Show()
end

-- 演示价格每级翻倍，统一刷新可购买级数。
function CUpgradeWorkshopPreview:UpdateOffers()
    for id, entry in pairs(self.State.entries) do
        local price = entry.price
        entry.maxCount, entry.maxPrice = 0, 0
        local limit = id == "carry" and 4 or self._maxLevel
        while entry.level + entry.maxCount < limit and entry.maxPrice + price <= self._balance do
            entry.maxCount += 1
            entry.maxPrice += price
            price *= 2
        end
        entry.canUpgrade = entry.maxCount > 0
    end
end

-- 模拟扣款与升级，刷新其他行的余额资格，不执行真实业务。
-- @param action string Upgrade
-- @param payload table 含稳定 upgradeId
function CUpgradeWorkshopPreview:OnUIAction(action, payload)
    assert(action == "Upgrade" or action == "UpgradeMax", "Unknown upgrade action")
    local entry = self.State.entries[payload.upgradeId]
    assert(entry, "Unknown upgrade ID")
    if entry.maxed or not entry.canUpgrade then
        if entry.maxed then
            print("Max level", payload.upgradeId)
        else
            print("Not enough cash", payload.upgradeId)
        end
        return
    end
    local count = action == "UpgradeMax" and entry.maxCount or 1
    self._balance -= action == "UpgradeMax" and entry.maxPrice or entry.price
    entry.level += count
    local numeric = payload.upgradeId == "forge" or payload.upgradeId == "carry"
    entry.currentValue = numeric and tostring(entry.level) or string.format("×%.2f", 1 + (entry.level - 1) * 0.1)
    entry.nextValue = numeric and tostring(entry.level + 1) or string.format("×%.2f", 1 + entry.level * 0.1)
    entry.price *= 2 ^ count
    entry.maxed = entry.level >= (payload.upgradeId == "carry" and 4 or self._maxLevel)
    self:UpdateOffers()
    self:RefreshUI()
end

return CUpgradeWorkshopPreview