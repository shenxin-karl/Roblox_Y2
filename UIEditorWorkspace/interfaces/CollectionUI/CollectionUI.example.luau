local FX = _G.FX
local CCollectionPreview = FX.Class("CCollectionPreview", "CCollectionView")

-- 使用本项目武器素材和示例现金金额展示收集与领取状态。
-- @param owner table 编辑器组件宿主。
function CCollectionPreview:Ctor(owner)
    CCollectionPreview.Super.Ctor(self, owner)
    self.Config = {
        items = {
            { id = "3", name = "Novice Iron Sword", icon = "rbxassetid://72237625079956", cashReward = 100 },
            { id = "5", name = "Militia Longsword", icon = "rbxassetid://114045323972770", cashReward = 250 },
            { id = "8", name = "Refined Steel Sword", icon = "rbxassetid://116034100288426", cashReward = 500 },
            { id = "9", name = "Hunters Curved Blade", cashReward = 750 },
            { id = "10", name = "Rangers Sword", cashReward = 900 },
            { id = "11", name = "Kingdom Standard Sword", cashReward = 1200 },
            { id = "12", name = "Clockwork Sword", cashReward = 1500 },
            { id = "13", name = "Knights Oath Sword", cashReward = 1800 },
            { id = "14", name = "Silvermoon Rapier", cashReward = 2200 },
            { id = "1", name = "Wooden Practice Sword", cashReward = 50 },
            { id = "2", name = "Stone Shortsword", cashReward = 75 },
            { id = "4", name = "Patched Blunt Sword", cashReward = 150 },
        },
    }
    self.State = { entries = {} }
    for index, item in ipairs(self.Config.items) do
        -- 本地仅有三张预览图，未解锁示例借用其剪影。
        if not item.icon then
            item.icon = self.Config.items[(index - 1) % 3 + 1].icon
        end
        self.State.entries[item.id] = { status = "Locked" }
    end
    self.State.entries["3"].status = "Claimed"
    self.State.entries["5"].status = "Claimable"
    self.State.entries["8"].status = "Claimable"
    self.State.entries["5"].bestMutation = "Flame"
    self.State.entries["5"].maxSizePercent = 280
    self.State.entries["8"].bestMutation = "Frost"
    self.State.entries["8"].maxSizePercent = 145
    self._cashBalance = 0
end

-- 父类绑定节点后，加载示例数据并显示窗口。
function CCollectionPreview:OnReady()
    CCollectionPreview.Super.OnReady(self)
    self:BindUIData()
    self:Show()
end

-- 模拟一次性到账并刷新卡片。
-- @param action string Close 或 Claim。
-- @param payload table Claim 携带 weaponId。
function CCollectionPreview:OnUIAction(action, payload)
    if action == "Close" then
        self:Hide()
        return
    end

    assert(action == "Claim", "Unsupported collection action: " .. tostring(action))
    local entry = self.State.entries[payload.weaponId]
    if not entry or entry.status ~= "Claimable" then
        return
    end

    for index, item in ipairs(self.Config.items) do
        if item.id == payload.weaponId then
            self._cashBalance += item.cashReward
            entry.status = "Claimed"
            print("Claimed", item.id, item.cashReward, "Cash balance", self._cashBalance)
            self:RefreshUI()
            return
        end
    end
end

return CCollectionPreview
