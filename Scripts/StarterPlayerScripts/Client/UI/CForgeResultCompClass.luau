-- 锻造成品结果：把服务端确认的武器属性交给结果页展示。
local FX, FC = _G.FX, _G.FC
local FXLoader = FX.Loader
local Rules = FXLoader:RequireShared("Scripts.Game.Shared.SwordRules")
local WeaponVisual = FXLoader:RequireShared("Scripts.Game.Shared.WeaponVisual")
local GameUtility = FXLoader:RequireShared("Scripts.Game.Shared.GameUtility")
FXLoader:RequireFromParent(script, "Generated.CForgeResultView")

local Comp = FX.Class("CForgeResultCompClass", "CForgeResultView")
-- 锻造台已接管世界相机，结果页不再改变相机视野。
Comp.OpenAnimation = false

--- @return string 锻造组件查找结果页时使用的协作名。
function Comp:GetCompName()
    return "CForgeResultComp"
end

--- 绑定结果页，收到本次实际出炉结果前保持隐藏。
function Comp:OnReady()
    Comp.Super.OnReady(self)
    self:Hide()
    self:TrackConnection(FC.Localization.Changed:Connect(function()
        if self:IsOpen() then
            self:RefreshUI()
        end
    end))
end

--- @return boolean 当前是否正在展示出炉结果。
function Comp:IsOpen()
    return self:GetRootNode().Enabled
end

--- 展示已发放的成品，收益按背包内一级武器的计算规则显示。
--- @param data table 当前轮次已完成发放的服务端锻造记录。
function Comp:Open(data)
    local weapon = _G.GameConfig.WeaponData[data.Quality]
    local mutation = Rules.GetMutation(data.MutationId)
    self._quality = data.Quality
    self._mutationId = data.MutationId
    self.Config = {
        resultId = data.RoundId,
        weaponName = weapon.Name,
        qualityName = mutation.MutationName,
        weaponImage = weapon.IconId,
        weaponModelKey = data.RoundId,
    }
    self.State = {
        level = data.Quality,
        furnaceMaxLevel = data.forgeLevel + 4,
        incomePerSecond = Rules.GetIncome({Quality = data.Quality, Level = 1, MutationId = data.MutationId}),
    }
    self:Show()
end

--- 复用装备时的武器模型及变异材质，交由 View 统一取景。
--- @return Model 以透明武器根部件为主部件的展示模型。
function Comp:CreateWeaponModel()
    local root = WeaponVisual.Create(self._quality, 4, self._mutationId)
    local weapon = Instance.new("Model")
    weapon.Name = "ForgedWeapon"
    root.Parent = weapon
    weapon.PrimaryPart = root
    return weapon
end

--- 使用项目金额缩写显示每秒收益。
--- @param incomePerSecond number 单把武器的每秒收益。
--- @return string 格式化的每秒收益。
function Comp:FormatIncome(incomePerSecond)
    return "$" .. GameUtility.NumberToText(incomePerSecond) .. "/s"
end

--- 收下按钮关闭已发放成品的结果页，不重复提交发奖请求。
--- @param action string 结果页传来的操作名称。
--- @param payload table 操作关联的锻造轮次。
function Comp:OnUIAction(action, payload)
    if action == "CollectWeapon" and payload.resultId == self.Config.resultId then
        self:Hide()
    end
end

--- 先收起结果，再交给父类释放镜头和连接。
function Comp:Dtor()
    if self._rootNode then
        self:Hide()
    end
    Comp.Super.Dtor(self)
end

return Comp
