local FX = _G.FX
local Preview = FX.Class("CBaseInfoPreview", "CBaseInfoView")

-- 展示不同品质、倍率及空槽，不读取真实玩家数据。
-- @param owner table 编辑器宿主
function Preview:Ctor(owner)
    Preview.Super.Ctor(self, owner)
    self.State = {
        slots = {
            {Slot = 1, Quality = 6, name = "Militia Longsword", icon = "rbxassetid://114045323972770",
                Income = 211.2, incomeText = "211.2",
                TotalIncome = 2112, totalIncomeText = "2.11K", Mutation = 2, Size = 180, Bonus = 1.2, bonusText = "1.2"},
            {Slot = 2, Quality = 9, name = "Refined Steel Sword", icon = "rbxassetid://116034100288426",
                Income = 607.2, incomeText = "607.2",
                TotalIncome = 607.2, totalIncomeText = "607.2", Mutation = 3, Size = 140, Bonus = 1.1, bonusText = "1.1"},
            {Slot = 3, Quality = 3, name = "Novice Iron Sword", icon = "rbxassetid://72237625079956",
                Income = 42, incomeText = "42",
                TotalIncome = 42, totalIncomeText = "42", Mutation = 1, Size = 100, Bonus = 1, bonusText = "1"},
            {Slot = 4, Quality = 9, name = "Refined Steel Sword", icon = "rbxassetid://116034100288426",
                Income = 1150, incomeText = "1.15K",
                TotalIncome = 1150, totalIncomeText = "1.15K", Mutation = 5, Size = 200, Bonus = 1.25, bonusText = "1.25"},
            {Slot = 5},
            {Slot = 6, Quality = 6, name = "Militia Longsword", icon = "rbxassetid://114045323972770",
                Income = 138.6, incomeText = "138.6",
                TotalIncome = 138.6, totalIncomeText = "138.6", Mutation = 1.5, Size = 120, Bonus = 1.05, bonusText = "1.05"},
            {Slot = 7, Quality = 6, name = "Militia Longsword", icon = "rbxassetid://114045323972770",
                Income = 101.2, incomeText = "101.2",
                TotalIncome = 101.2, totalIncomeText = "101.2", Mutation = 1, Size = 160, Bonus = 1.15, bonusText = "1.15"},
            {Slot = 8, Quality = 3, name = "Novice Iron Sword", icon = "rbxassetid://72237625079956",
                Income = 92.4, incomeText = "92.4",
                TotalIncome = 92.4, totalIncomeText = "92.4", Mutation = 2, Size = 140, Bonus = 1.1, bonusText = "1.1"},
            {Slot = 9, Quality = 3, name = "Novice Iron Sword", icon = "rbxassetid://72237625079956",
                Income = 126, incomeText = "126",
                TotalIncome = 126, totalIncomeText = "126", Mutation = 3, Size = 100, Bonus = 1, bonusText = "1"},
            {Slot = 10},
        },
    }
end

-- 完成节点绑定后预览。
function Preview:OnReady()
    Preview.Super.OnReady(self)
    self:BindUIData()
    self:Show()
end

return Preview
