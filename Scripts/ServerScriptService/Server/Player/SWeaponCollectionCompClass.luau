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

--- 档案载入后补录现有成品；本次会话新获得的武器随发放记录。
function Component:OnPlayerLogin()
    self._active = true
    self:RecordOwnedWeapons()
end

--- 记录背包和基地里的成品。武器离开这两个位置后仍保留图鉴记录。
function Component:RecordOwnedWeapons()
    local collection = self:GetTableView(Fields.WeaponCollection)
    local discovered = {}

    --- 同品质的武器共用一个条目，已有的领取记录不重复写入。
    --- @param quality number? 服务端武器档案中的成品品质。
    local function Record(quality)
        if type(quality) == "number" and Weapons[quality] then
            local weaponId = tostring(quality)
            if collection[weaponId] == nil then
                discovered[weaponId] = false
            end
        end
    end

    for grid, item in self:GetTableView(Fields.Inventory) do
        if item.itemId == SwordRules.ItemId and item.extraData then
            Record(item.extraData.Quality)
        end
    end
    for slotId, sword in self:GetTableView(Fields.BaseData).SlotData do
        if sword.ItemId == SwordRules.ItemId then
            Record(sword.Quality)
        end
    end
    if next(discovered) then
        self:SetTableFields(Fields.WeaponCollection, discovered)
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
