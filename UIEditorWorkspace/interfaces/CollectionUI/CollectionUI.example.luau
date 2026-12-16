local FX = _G.FX
local CCollectionPreview = FX.Class("CCollectionPreview", "CCollectionView")

-- 使用本项目武器素材和示例现金金额展示收集与领取状态。
-- @param owner table 编辑器组件宿主。
function CCollectionPreview:Ctor(owner)
    CCollectionPreview.Super.Ctor(self, owner)
    self.Config = {
        items = {
            { name = "Novice Iron Sword", icon = "rbxassetid://72237625079956", cashReward = 100 },
            { name = "Militia Longsword", icon = "rbxassetid://114045323972770", cashReward = 250 },
            { name = "Refined Steel Sword", icon = "rbxassetid://116034100288426", cashReward = 500 },
            { name = "Hunters Curved Blade", cashReward = 750 },
            { name = "Iron Fortress Siegebreaker", cashReward = 900 },
            { name = "Kingdom Standard Sword", cashReward = 1200 },
            { name = "Clockwork Sword", cashReward = 1500 },
            { name = "Knights Oath Sword", cashReward = 1800 },
            { name = "Silvermoon Rapier", cashReward = 2200 },
            { name = "Wooden Practice Sword", cashReward = 50 },
            { name = "Stone Shortsword", cashReward = 75 },
            { name = "Patched Blunt Sword", cashReward = 150 },
            { name = "Silverleaf Sword", cashReward = 200 },
            { name = "Clockwork Sword", cashReward = 300 },
            { name = "Forest Guardian Sword", cashReward = 400 },
            { name = "Crimson Sigil Sword", cashReward = 500 },
        },
    }
    local colors = {
        { "Common", "B5C9E9", "59698D" },
        { "Uncommon", "56F36B", "168536" },
        { "Rare", "39CAFF", "1251D9" },
        { "Epic", "D276FF", "7129CE" },
        { "Legendary", "FFD85C", "EF780A" },
        { "Mythic", "FF7272", "C51643" },
    }
    self.State = { entries = {} }
    for index, item in ipairs(self.Config.items) do
        -- 本地仅有三张预览图，未解锁示例借用其剪影。
        if not item.icon then
            item.icon = self.Config.items[(index - 1) % 3 + 1].icon
        end
        item.id = tostring(index)
        item.forgeLevel = math.max(1, math.ceil(index / 2) - 3)
        local color = colors[if index <= 4 then math.ceil(index / 2) else 3 + (index - 5) % 4]
        item.rarity = { Name = color[1], Top = Color3.fromHex(color[2]), Bottom = Color3.fromHex(color[3]) }
        self.State.entries[item.id] = { status = "Locked" }
    end
    self.State.entries["1"].status = "Claimed"
    self.State.entries["2"].status = "Claimed"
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
