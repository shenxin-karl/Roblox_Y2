-- 项目玩家扩展；持久化、同步和登录生命周期由框架负责。
local FX = _G.FX
local Player = FX.Class("SPlayerObjectClass", "FSPlayerObjectClass")

--- 挂载背包、图鉴、矿场、基地等玩法组件，存档和握手仍由框架负责。
--- @param id number Roblox UserId。
function Player:Ctor(id)
    Player.Super.Ctor(self, id)
    self:AddComponent("FSRewardCompClass")
    self:AddComponent("SInventoryCompClass")
    self:AddComponent("SWeaponCollectionCompClass")
    self:AddComponent("SMiningCompClass")
    self:AddComponent("SIdleRejoinCompClass")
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

--- 以成功事务前后的实际差额统计钻石，忽略回滚和未动用钻石的奖励。
--- @param transaction string 平台经济交易类型。
--- @param sku string 稳定的商品或玩法名称。
--- @param callback function 原有不让出执行权的结算回调。
--- @return boolean 仅返回业务事务的提交结果。
function Player:RunDiamondTransaction(transaction, sku, callback)
    local field = _G.PlayerDataConfig.Diamonds
    local before = self:GetNumber(field)
    if not self:RunDataTransaction(callback) then
        return false
    end
    local balance = self:GetNumber(field)
    if balance ~= before then
        self:RequireComponent("SAnalyticsComp"):DiamondsChanged(balance - before, balance, transaction, sku)
    end
    return true
end

--- 框架登录时要求实现此回调，当前无需迁移存档。
function Player:MigrateData(_version)
end

return Player
