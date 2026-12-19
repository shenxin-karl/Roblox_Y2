-- 商店与福利协议共用框架认证身份；共享白名单合入后启用对应动作。
local FX, FS = _G.FX, _G.FS
local PurchaseReceiptService = FX.Loader:RequireFromParent(script, "SPurchaseReceiptService")
local Shop = FX.Loader:RequireShared("Scripts.Game.Shared.CurrencyShop")
local CollectAllGoods = Shop.CollectAllIncome.Goods
local MultiplierGoods = Shop.MoneyMultiplier.Goods
local Service = {}

--- 只接收客户端可见的入槽标识和正整数，后续仍由武器处理器核验会话与距离。
--- @param slotId any 槽位编号。
--- @param placementId any 目标入槽标识。
--- @return boolean 参数形状是否有效。
local function IsWeaponTarget(slotId, placementId)
    return type(slotId) == "number" and slotId > 0 and slotId % 1 == 0
        and type(placementId) == "string" and #placementId == 36
end

--- 只注册项目白名单中已声明的 RPC，避免与并行修改的共享路由重复注册。
--- @param name string 项目 C2S 协议名。
--- @param handler function 接收已认证 UserId 的回调。
local function Register(name, handler)
    if table.find(_G.NetworkProtocol.ClientMsgID, name) then
        FX.Network:RegClientMsgCallback(name, handler)
    end
end

--- 注册钻石购买、福利领取和营地导航，保留福利组件返回的领取结果及原因。
function Service.Init()
    FX.Network:RegClientMsgCallback("C2S_TransferSlotSword", function(userId, slotId, hadSword, placementId, heldId)
        if type(slotId) ~= "number" or slotId <= 0 or slotId % 1 ~= 0 or type(hadSword) ~= "boolean"
            or (heldId ~= nil and (not hadSword or not placementId or type(heldId) ~= "string" or #heldId ~= 36))
            or (placementId ~= nil and not IsWeaponTarget(slotId, placementId)) then
            return
        end
        local player = FS.PlayerManager:GetPlayerObject(userId)
        local slots = player and player:GetComponent("SSlotSwordComp")
        if slots then
            slots:Transfer(slotId, hadSword, placementId, heldId)
        end
    end)
    Register("C2S_WeaponStealQuote", function(userId, ownerId, slotId, placementId)
        local player = FS.PlayerManager:GetPlayerObject(userId)
        if player and type(ownerId) == "number" and ownerId % 1 == 0 and IsWeaponTarget(slotId, placementId) then
            return _G.Provider:GetBuyHandler("WeaponSteal").Quote(player, ownerId, slotId, placementId)
        end
        return "Unavailable"
    end)
    Register("C2S_WeaponStealConfirm", function(userId, token)
        local player = FS.PlayerManager:GetPlayerObject(userId)
        if player and type(token) == "string" and #token == 36 then
            return _G.Provider:GetBuyHandler("WeaponSteal").Confirm(player, token)
        end
        return "Unavailable"
    end)
    Register("C2S_WeaponLock", function(userId, action, slotId, placementId, token)
        local player = FS.PlayerManager:GetPlayerObject(userId)
        if player and (action == "Quote" or action == "Lock" or action == "Unlock")
            and IsWeaponTarget(slotId, placementId)
            and (action ~= "Lock" or (type(token) == "string" and #token == 36)) then
            return _G.Provider:GetBuyHandler("WeaponLock"):Execute(player, action, slotId, placementId, token)
        end
        return "Unavailable"
    end)
    Register("C2S_CollectAllIncome", function(userId, purchase)
        local player = FS.PlayerManager:GetPlayerObject(userId)
        if not player or type(purchase) ~= "boolean" then
            return "Failed"
        end
        local handler = _G.Provider:GetBuyHandler(CollectAllGoods.BuyHandler)
        return handler:Collect(player, purchase, CollectAllGoods.Price)
    end)
    Register("C2S_BuyMoneyMultiplier", function(userId, expectedTier)
        local player = FS.PlayerManager:GetPlayerObject(userId)
        if not player or type(expectedTier) ~= "number" or expectedTier % 1 ~= 0 then
            return "Failed"
        end
        local attempt = PurchaseReceiptService.GetMultiplierAttempt(player, expectedTier)
        local handler = _G.Provider:GetBuyHandler(MultiplierGoods.BuyHandler)
        local result = handler.Buy(player, expectedTier)
        PurchaseReceiptService.ReportMultiplier(player, expectedTier, result, attempt)
        return result
    end)
    Register("C2S_ClaimWelfare", function(userId, kind, rewardId)
        local player = FS.PlayerManager:GetPlayerObject(userId)
        local component = player and player:GetComponent("SWelfareComp")
        if component then
            return component:Claim(kind, rewardId)
        end
        return false
    end)
    Register("C2S_TeleportToMine", function(userId)
        local player = FS.PlayerManager:GetPlayerObject(userId)
        local mining = player and player:GetComponent("SMiningComp")
        if mining then
            mining:TravelInCamp(false)
        end
    end)
    Register("C2S_TeleportToShop", function(userId)
        local player = FS.PlayerManager:GetPlayerObject(userId)
        local mining = player and player:GetComponent("SMiningComp")
        if mining then
            mining:TravelInCamp(true)
        end
    end)
end

return Service
