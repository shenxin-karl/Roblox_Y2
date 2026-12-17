-- 锻造成品结果：把服务端确认的武器属性交给结果页展示。
local FX, FC = _G.FX, _G.FC
local FXLoader = FX.Loader
local Rules = FXLoader:RequireShared("Scripts.Game.Shared.SwordRules")
local Settings = FXLoader:RequireShared("Scripts.Game.Shared.ForgeSettings")
local WeaponVisual = FXLoader:RequireShared("Scripts.Game.Shared.WeaponVisual")
local GameUtility = FXLoader:RequireShared("Scripts.Game.Shared.GameUtility")
local ForgeCelebration = FXLoader:RequireFromParent(script, "CForgeCelebration")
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

--- 展示已发放的成品或可恢复的损毁武器，收益按一级武器计算。
--- @param data table 当前轮次的服务端锻造记录。
--- @param recoveryAvailable boolean 锤击动画和冷却结束后允许点击恢复。
function Comp:Open(data, recoveryAvailable)
    local recoveryId = data.RecoveryId
    if recoveryId and (recoveryId == self._dismissedDestroyedId or recoveryId == data.DismissedRecoveryId) then
        return
    end
    local weapon = _G.GameConfig.WeaponData[data.Quality]
    local mutation = Rules.GetMutation(data.MutationId)
    local furnaceMaxLevel = Rules.GetForgeQualityCap(data.forgeLevel)
    self._quality = data.Quality
    self._mutationId = data.MutationId
    self._sizePercent = data.SizePercent
    self._recoveryId = recoveryId
    self.Config = {
        resultId = data.RoundId,
        weaponName = weapon.Name,
        qualityName = mutation.MutationName,
        weaponImage = weapon.IconId,
        weaponModelKey = data.RoundId,
        baseIncomePerSecond = Rules.GetIncome({
            Quality = Rules.StartingQuality,
            Level = 1,
            MutationId = data.MutationId,
            SizePercent = data.SizePercent,
        }),
    }
    self.State = {
        level = data.Quality,
        furnaceMaxLevel = furnaceMaxLevel,
        incomePerSecond = Rules.GetIncome({
            Quality = data.Quality, Level = 1, MutationId = data.MutationId, SizePercent = data.SizePercent,
        }),
    }
    if recoveryId then
        local nextLevel = Rules.GetNextForgeQuality(data)
        self.State.resume = {
            nextLevel = nextLevel,
            nextIncomePerSecond = Rules.GetIncome({
                Quality = nextLevel, Level = 1, MutationId = data.MutationId, SizePercent = data.SizePercent,
            }),
            gemCost = Settings.RecoveryDiamondCost,
            available = recoveryAvailable,
            canFinish = data.Active,
        }
    end
    self:Show()
end

--- 成品到账后等玩家退出结果页；破损武器到账时页面可能已经收起。
function Comp:CelebrateDelivery()
    if self:IsOpen() then
        self._celebrateOnHide = true
    else
        ForgeCelebration.Play()
    end
end

--- 结果页隐藏并释放武器模型后，只播放一次本次领取的礼炮。
function Comp:OnHide()
    Comp.Super.OnHide(self)
    if self._celebrateOnHide then
        self._celebrateOnHide = nil
        ForgeCelebration.Play()
    end
end

--- 立即关闭当前结果，并通知服务端放弃彻底损毁武器的恢复资格。
function Comp:Dismiss()
    if self._recoveryId and not self.State.resume.canFinish then
        self._dismissedDestroyedId = self._recoveryId
        FX.Network:SendMsgToServer("C2S_DismissForgeDestroyedResult", self._recoveryId)
    end
    self:Hide()
end

--- 只在恢复操作的可用性变化时刷新结果页。
--- @param available boolean 当前是否可以打开恢复确认。
function Comp:SetRecoveryAvailable(available)
    local resume = self._recoveryId and self.State.resume
    if resume and resume.available ~= available and self:IsOpen() then
        resume.available = available
        self:RefreshUI()
    end
end

--- 服务端离开该损毁状态时收起过期的结果页。
--- @param recoveryId string? 当前服务端记录中的损毁标识。
function Comp:CloseStaleRecovery(recoveryId)
    if self._recoveryId and self._recoveryId ~= recoveryId then
        self._recoveryId = nil
        if self:IsOpen() then
            self:Hide()
        end
    end
end

--- 延续锻造台的武器模型，交由 View 统一取景。
--- @return Model 以透明武器根部件为主部件的展示模型。
function Comp:CreateWeaponModel()
    local root = WeaponVisual.Create(self._quality, 4, self._mutationId, self._sizePercent)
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

--- 收下已发放的武器时离开锻造台；损毁结果的关闭只收起结果页。
--- @param action string 结果页传来的操作名称。
--- @param payload table 操作关联的锻造轮次。
function Comp:OnUIAction(action, payload)
    if payload.resultId ~= self.Config.resultId then
        return
    end
    if action == "CloseResult" and self._recoveryId then
        self:Hide()
    elseif action == "CollectWeapon" then
        if self._recoveryId then
            self:Dismiss()
        else
            self:RequireComponent("CForgeComp"):RequestLeave()
        end
    elseif action == "ResumeForge" and self._recoveryId then
        self:RequireComponent("CForgeComp"):RequestRecovery(self._recoveryId)
    elseif action == "FinishForge" and self._recoveryId then
        self:RequireComponent("CForgeComp"):FinishSword(self._recoveryId)
    end
end

--- 先收起结果，再交给父类释放镜头和连接。
function Comp:Dtor()
    self._celebrateOnHide = nil
    if self._rootNode then
        self:Hide()
    end
    Comp.Super.Dtor(self)
end

return Comp
