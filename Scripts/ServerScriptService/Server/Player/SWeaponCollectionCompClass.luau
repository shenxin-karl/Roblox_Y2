-- 武器图鉴按成品品质永久记录领取状态，每种品质可领取一次基础收益。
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

--- 只跟踪成品入包和变异石带来的新纪录。
function Component:OnPlayerLogin()
    self._active = true
    self:WatchDataChanged(Fields.Inventory, function()
        self:RecordOwnedWeapons()
    end)
end

--- 同一批次的多把同品质成品也要分开比较，两项纪录可以来自不同武器。
function Component:RecordOwnedWeapons()
    local collection = self:GetTableView(Fields.WeaponCollection)
    local records = self:GetTableView(Fields.WeaponRecords)
    local discovered = {}
    local updates = {}

    --- 仅记录有效成品，同品质再次入包不重置领取状态。
    --- @param sword table 背包中的成品属性。
    local function Record(sword)
        if not Weapons[sword.Quality] or not SwordRules.GetTraits(sword) then
            return
        end
        local weaponId = tostring(sword.Quality)
        if collection[weaponId] == nil then
            discovered[weaponId] = false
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
    local amount = SwordRules.GetCollectionReward(quality)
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
