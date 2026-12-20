-- 基地升级牌的只读武器比较面板，排序与选中状态由图鉴式 View 管理。
local FX, FC = _G.FX, _G.FC
local FXLoader = FX.Loader
local Fields = _G.PlayerDataConfig
local Rules = FXLoader:RequireShared("Scripts.Game.Shared.SwordRules")
local GameUtility = FXLoader:RequireShared("Scripts.Game.Shared.GameUtility")
FXLoader:RequireFromParent(script, "Generated.CBaseInfoView")
local Comp = FX.Class("CBaseInfoUICompClass", "CBaseInfoView")

--- 先绑定卡片和排序按钮，靠近升级牌交互时才显示。
function Comp:OnReady()
    Comp.Super.OnReady(self)
    self:Hide()
    self:BindUIData()
end

--- 隐藏期间跳过收款和累积收益引起的刷新，重开由父类读取最新快照。
function Comp:BindUIData()
    local function RefreshVisible()
        if self:GetRootNode().Enabled then
            self:RefreshUI()
        end
    end
    self:WatchDataChanged(Fields.BaseData, RefreshVisible)
    self:TrackConnection(FC.Localization.Changed:Connect(RefreshVisible))
end

--- 基础收益包含品质、变异和体型，总收益另计武器等级。排序使用未缩写的秒收益。
--- @return table 以原槽号标识的已解锁槽位快照。
function Comp:GetUIState()
    local data = self:GetTable(Fields.BaseData)
    local slots = {}
    for key, unlocked in pairs(data.UnlockedSlots) do
        if unlocked then
            local item = {Slot = tonumber(key)}
            local sword = data.SlotData[key]
            if sword and sword.ItemId == Rules.ItemId then
                local weapon = _G.GameConfig.WeaponData[sword.Quality]
                local qualityIncome, mutation, sizeBonus = Rules.GetIncomeFactors(sword)
                item.Quality = sword.Quality
                item.name = weapon.Name
                item.icon = weapon.IconId
                item.Mutation = mutation
                item.Size = sword.SizePercent
                item.Bonus = sizeBonus
                item.bonusText = GameUtility.NumberToText(sizeBonus)
                item.Income = qualityIncome * mutation * sizeBonus
                item.incomeText = GameUtility.NumberToText(item.Income)
                item.TotalIncome = Rules.GetIncome(sword)
                item.totalIncomeText = GameUtility.NumberToText(item.TotalIncome)
            end
            table.insert(slots, item)
        end
    end
    return {slots = slots}
end

return Comp
