-- 项目玩家扩展；持久化、同步和登录生命周期由框架负责。
local HttpService = game:GetService("HttpService")
local FX = _G.FX
local Fields = _G.PlayerDataConfig
local SwordRules = FX.Loader:RequireShared("Scripts.Game.Shared.SwordRules")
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

--- 只给旧成品补永久编号。未结偷取的双方使用同一笔流水的 GUID。
--- @param sword table? 背包成品属性、展示槽或交易快照。
--- @param transferId string? 旧偷取流水的唯一编号。
--- @return boolean 是否修改了这份存档副本。
local function AssignWeaponId(sword, transferId)
    if not sword or (type(sword.WeaponId) == "string" and #sword.WeaponId == 36) then
        return false
    end
    sword.WeaponId = transferId or HttpService:GenerateGUID(false)
    return true
end

--- 在组件加载库存前一次性迁移旧武器，保留原有锻造批次、摆放编号和锁定状态。
--- @param version number 框架读取的档案版本。
function Player:MigrateData(version)
    if version >= 1 then
        return
    end
    local items = self:GetTable(Fields.Inventory)
    local base = self:GetTable(Fields.BaseData)
    local transfer = self:GetTable(Fields.WeaponSteal)
    local itemsChanged, baseChanged, transferChanged = false, false, false
    for grid, item in pairs(items) do
        if item.itemId == SwordRules.ItemId and AssignWeaponId(item.extraData) then
            itemsChanged = true
        end
    end
    for slot, sword in pairs(base.SlotData) do
        if sword.ItemId == SwordRules.ItemId and AssignWeaponId(sword) then
            baseChanged = true
        end
    end
    for index, key in ipairs({"Escrow", "Purchase"}) do
        local record = transfer[key]
        if record and AssignWeaponId(record.Sword, record.Id) then
            transferChanged = true
        end
    end
    local success = self:RunDataTransaction(function()
        return (not itemsChanged or self:SetTable(Fields.Inventory, items))
            and (not baseChanged or self:SetTable(Fields.BaseData, base))
            and (not transferChanged or self:SetTable(Fields.WeaponSteal, transfer))
            and self:SetNumber(Fields.DataVersion, 1)
    end)
    assert(success, "Weapon ID migration failed")
end

return Player
