-- 武器图鉴记录首次拥有的成品品质，并按配置发放一次性金币。
local FX = _G.FX
local Fields = _G.PlayerDataConfig
local Weapons = _G.GameConfig.WeaponData
local SwordRules = FX.Loader:RequireShared("Scripts.Game.Shared.SwordRules")
local Component = FX.Class("SWeaponCollectionCompClass", "FSPlayerCompClass")

--- 返回图鉴组件的玩家内协作名。
--- @return string 组件名称。
function Component:GetCompName()
    return "SWeaponCollectionComp"
end

--- 服务端订阅不回放，登录先补录现有成品，后续跟踪入包和变异石带来的新纪录。
function Component:OnPlayerLogin()
    self._active = true
    self:RecordOwnedWeapons(true)
    self:WatchDataChanged(Fields.Inventory, function()
        self:RecordOwnedWeapons(false)
    end)
end

--- 同一批次的多把同品质成品也要分开比较，两项纪录可以来自不同武器。
--- @param includeBase boolean 登录时同时补录基地中的成品。
function Component:RecordOwnedWeapons(includeBase)
    local collection = self:GetTableView(Fields.WeaponCollection)
    local records = self:GetTableView(Fields.WeaponRecords)
    local discovered = {}
    local updates = {}

    --- 旧档缺少有效词条时只保留原有解锁行为。
    --- @param sword table 背包或基地中的成品属性。
    local function Record(sword)
        if not Weapons[sword.Quality] then
            return
        end
        local weaponId = tostring(sword.Quality)
        if collection[weaponId] == nil then
            discovered[weaponId] = false
        end
        if not SwordRules.GetTraits(sword) then
            return
        end
        local previous = updates[weaponId] or records[weaponId]
        local best = previous and SwordRules.GetMutation(previous.MutationId)
        local mutation = SwordRules.GetMutation(sword.MutationId)
        local stronger = not best or mutation.mutationMultiplier > best.mutationMultiplier
        if stronger or sword.SizePercent > previous.SizePercent then
            updates[weaponId] = {
                MutationId = if stronger then mutation.MutationId else best.MutationId,
                SizePercent = if previous then math.max(previous.SizePercent, sword.SizePercent) else sword.SizePercent,
            }
        end
    end

    for grid, item in self:GetTableView(Fields.Inventory) do
        if item.itemId == SwordRules.ItemId and item.extraData then
            Record(item.extraData)
        end
    end
    if includeBase then
        for slotId, sword in self:GetTableView(Fields.BaseData).SlotData do
            if sword.ItemId == SwordRules.ItemId then
                Record(sword)
            end
        end
    end
    if next(discovered) then
        self:SetTableFields(Fields.WeaponCollection, discovered)
    end
    if next(updates) then
        self:SetTableFields(Fields.WeaponRecords, updates)
    end
end

--- 在开启事务前核验领取资格，发放金币与登记领取一起提交。
--- @param weaponId any 客户端传来的字符串品质 ID。
--- @return boolean 是否成功领取本品质的金币。
function Component:Claim(weaponId)
    if not self._active or type(weaponId) ~= "string" then
        return false
    end
    local quality = tonumber(weaponId)
    local weapon = quality and Weapons[quality]
    if not weapon or weaponId ~= tostring(quality) then
        return false
    end
    local amount = weapon.CollectionCashReward
    if amount <= 0 or amount % 1 ~= 0 then
        return false
    end
    if self:GetTableView(Fields.WeaponCollection)[weaponId] ~= false then
        return false
    end

    return self:GetPlayerObject():RunDataTransaction(function()
        return self:SetTableFields(Fields.WeaponCollection, {[weaponId] = true})
            and self:RequireComponent("FSRewardComp"):AddRewards({
                {Type = "Money", Currency = "Money", Count = amount},
            })
    end)
end

--- 停止接受离服玩家的领取请求。
function Component:OnPlayerLogout()
    self._active = false
end

return Component
