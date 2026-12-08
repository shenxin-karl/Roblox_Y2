-- 项目玩家扩展；持久化、同步和登录生命周期由框架负责。
local FX = _G.FX
local Fields = _G.PlayerDataConfig
local Player = FX.Class("SPlayerObjectClass", "FSPlayerObjectClass")

--- 挂载背包、图鉴、矿场、基地等玩法组件，存档和握手仍由框架负责。
--- @param id number Roblox UserId。
function Player:Ctor(id)
    Player.Super.Ctor(self, id)
    self:AddComponent("FSRewardCompClass")
    self:AddComponent("SInventoryCompClass")
    self:AddComponent("SWeaponCollectionCompClass")
    self:AddComponent("SMiningCompClass")
    self:AddComponent("SBaseCompClass")
    self:AddComponent("SForgeCompClass")
    self:AddComponent("SSlotSwordCompClass")
    self:AddComponent("SUpgradeWorkshopCompClass")
    self:AddComponent("SWelfareCompClass")
    self:AddComponent("SEconomyCompClass")
    self:AddComponent("SMiscCompClass")
    self:AddComponent("SGMCompClass")
    self:AddComponent("SAnalyticsCompClass")
end

--- 在基地分配前识别首次到访，基地不足也计入漏斗入口。
function Player:OnPlayerLogin()
    self:RequireComponent("SAnalyticsComp"):StartSession()
    Player.Super.OnPlayerLogin(self)
end

--- 为旧工坊存档补齐矿车升级等级，保留已写入的所有等级。
--- @param version number 框架传入的历史版本；以字段是否缺失为准。
function Player:MigrateData(version)
    local field = Fields.UpgradeWorkshop
    local levels = self:GetTableView(field)
    if levels.strength == nil or levels.speed == nil then
        self:SetTableFields(field, {
            strength = levels.strength or field.DefVal.strength,
            speed = levels.speed or field.DefVal.speed,
        })
    end
end

return Player
