-- 项目协议接入；Ready 握手、玩家创建与销毁沿用框架。
local FX = _G.FX
local FXLoader = FX.Loader
local WorkshopRules = FXLoader:RequireShared("Scripts.Game.Shared.UpgradeWorkshopRules")
local SGMRecovery = FXLoader:Require(script.Parent.Parent, "Handlers.SGMRecovery")
local Fields = _G.PlayerDataConfig
local Manager = FX.Class("SPlayerObjectManagerClass", "FSPlayerObjectManagerClass")
_G.SPlayerObjectManagerClass = Manager

--- GM 注册与鉴权沿用框架，项目协议只注册一次并转发给所属组件。
function Manager:Ctor()
    Manager.Super.Ctor(self, "SPlayerObjectClass")
    self:RegSettingsMsg()
    self:RegBaseMsg()
    self:RegForgeMsg()
    self:RegSlotSwordMsg()
    self:RegMiningMsg()
    self:RegUpgradeWorkshopMsg()
    self:RegEconomyMsg()
    self:RegInventoryMsg()
    --- 空闲重进只作用于发送者。
    --- @param userId number 已认证玩家 ID。
    --- @param action any 请求或取消。
    FX.Network:RegClientMsgCallback("C2S_IdleRejoin", function(userId, action)
        local player = self:GetPlayerObject(userId)
        local rejoin = player and player:GetComponent("SIdleRejoinComp")
        if rejoin then
            rejoin:Request(action)
        end
    end)
    --- 只向已认证玩家的图鉴组件转发领取请求。
    --- @param userId number 引擎认证的玩家 ID。
    --- @param weaponId any 客户端提交的武器品质 ID。
    --- @return boolean 是否领取成功。
    FX.Network:RegClientMsgCallback("C2S_ClaimWeaponCollection", function(userId, weaponId)
        local player = self:GetPlayerObject(userId)
        local collection = player and player:GetComponent("SWeaponCollectionComp")
        return collection ~= nil and collection:Claim(weaponId)
    end)
    FX.Network:RegClientMsgCallback("C2S_TutorialHint", function(userId, action, step)
        local player = self:GetPlayerObject(userId)
        if player then
            player:RequireComponent("SAnalyticsComp"):HandleHint(action, step)
        end
    end)
end

--- 使用网络层认证的玩家身份路由背包操作。
function Manager:RegInventoryMsg()
    --- 路由现有 Tool 使用协议，服务端背包确认玩家当前手持物品。
    --- @param userId number 引擎认证的玩家 ID。
    --- @param tool any 点击的 Tool 实例。
    FX.Network:RegClientMsgCallback("C2S_ActivateTool", function(userId, tool)
        local player = self:GetPlayerObject(userId)
        local inventory = player and player:GetComponent("FSInventoryComp")
        if inventory then
            inventory:ActivateIncomeCard(tool)
        end
    end)
    FX.Network:RegClientMsgCallback("C2S_SelectInventoryGrid", function(userId, grid, tool)
        local player = self:GetPlayerObject(userId)
        local inventory = player and player:GetComponent("FSInventoryComp")
        if inventory then
            inventory:SelectGrid(grid, tool)
        end
    end)
    FX.Network:RegClientMsgCallback("C2S_SwapInventoryGrid", function(userId, sourceGrid, targetGrid, sourceTool, targetTool)
        local player = self:GetPlayerObject(userId)
        local inventory = player and player:GetComponent("FSInventoryComp")
        return inventory ~= nil and inventory:RequestSwapGrid(sourceGrid, targetGrid, sourceTool, targetTool)
    end)
    FX.Network:RegClientMsgCallback("C2S_MutateWeapon", function(userId, weaponGrid, stoneGrid, weaponTool, stoneTool)
        local player = self:GetPlayerObject(userId)
        local inventory = player and player:GetComponent("FSInventoryComp")
        if inventory then
            return inventory:MutateWeapon(weaponGrid, stoneGrid, weaponTool, stoneTool)
        end
        return nil
    end)
end

--- 经济操作只转发引擎认证的请求者，不允许指定扣款方或奖励金额。
function Manager:RegEconomyMsg()
    local routes = {C2S_SellSword = "Sell",
        C2S_OfferRawSword = "OfferGift", C2S_ReplyRawSword = "ReplyGift"}
    for message, method in pairs(routes) do
        FX.Network:RegClientMsgCallback(message, function(userId, first, second)
            local player = self:GetPlayerObject(userId)
            local economy = player and player:GetComponent("SEconomyComp")
            if economy then
                return economy[method](economy, first, second)
            end
        end)
    end
    --- 离线领取只提交请求编号与单双倍选择，所有有效请求均回执以解除界面等待。
    --- @param userId number 引擎认证的玩家身份。
    --- @param requestId any 客户端递增请求编号，仅用于对应回执。
    --- @param boosted any 是否选择消耗钻石的双倍领取。
    FX.Network:RegClientMsgCallback("C2S_ClaimOfflineIncome", function(userId, requestId, boosted)
        if type(requestId) ~= "number" or requestId < 1 or requestId > 2147483647 or requestId % 1 ~= 0
            or type(boosted) ~= "boolean" then
            return
        end
        local player = self:GetPlayerObject(userId)
        local economy = player and player:GetComponent("SEconomyComp")
        local success, insufficientDiamonds = false, false
        if economy then
            success, insufficientDiamonds = economy:ClaimOffline(boosted)
            if success then
                local analytics = player:RequireComponent("SAnalyticsComp")
                analytics:AdvanceOffline("离线收益已到账", 3, boosted and "Boosted" or "Free")
            end
        end
        FX.Network:SendMsgToClient(userId, "S2C_OfflineIncomeResult", requestId, success, insufficientDiamonds == true)
    end)
end

--- 工坊升级只路由到认证请求者，回执携带原档位和拒绝原因。
function Manager:RegUpgradeWorkshopMsg()
    --- 不接受客户端传入价格或新等级，未登录和已离服请求由组件拒绝。
    --- @param userId number 引擎认证的请求者 ID。
    --- @param upgradeId any 固定升级 ID，由服务端组件检查。
    --- @param expectedLevel any 客户端当前等级，由服务端与存档比较。
    --- @param count number? 本次申请购买的等级数。
    --- @param quotedPrice number 客户端实际展示的本次总价。
    FX.Network:RegClientMsgCallback("C2S_UpgradeWorkshop", function(userId, upgradeId, expectedLevel, count, quotedPrice)
        local player = self:GetPlayerObject(userId)
        local workshop = player and player:GetComponent("SUpgradeWorkshopComp")
        if type(upgradeId) ~= "string" or not WorkshopRules.BasePrices[upgradeId]
            or type(expectedLevel) ~= "number" or expectedLevel % 1 ~= 0 then
            return
        end
        local success, reason = false, nil
        if workshop then
            success, reason = workshop:Upgrade(upgradeId, expectedLevel, count, quotedPrice)
        end
        FX.Network:SendMsgToClient(userId, "S2C_UpgradeWorkshopResult", upgradeId, success, expectedLevel, reason)
    end)
end

--- 矿场请求只作用于认证玩家，抓取和熔炼结果由服务端决定。
function Manager:RegMiningMsg()
    --- 请求开始矿石合成。
    --- @param userId number 认证玩家。
    --- @param id number 矿石编号。
    --- @param requestId number 本次请求编号。
    FX.Network:RegClientMsgCallback("C2S_StartFusion", function(userId, id, requestId)
        local player = self:GetPlayerObject(userId)
        local mining = player and player:GetComponent("SMiningComp")
        if mining then
            mining:StartFusion(id, requestId)
        end
    end)
    --- 仅撤销本人尚未结算的匹配请求。
    FX.Network:RegClientMsgCallback("C2S_CancelFusion", function(userId, requestId)
        local player = self:GetPlayerObject(userId)
        local mining = player and player:GetComponent("SMiningComp")
        if mining then
            mining:CancelFusion(requestId)
        end
    end)
    --- 定格当前合成轮次。
    --- @param userId number 认证玩家。
    --- @param token string 轮次凭证。
    --- @param at number 定格时刻。
    FX.Network:RegClientMsgCallback("C2S_FinishFusion", function(userId, token, at)
        local player = self:GetPlayerObject(userId)
        local mining = player and player:GetComponent("SMiningComp")
        if mining then
            mining:FinishFusion(token, at)
        end
    end)
    --- 自家熔炉从玩家背包选择待熔炼的矿石。
    --- @param userId number 引擎认证的请求者 ID。
    FX.Network:RegClientMsgCallback("C2S_SmeltSword", function(userId)
        local player = self:GetPlayerObject(userId)
        local mining = player and player:GetComponent("SMiningComp")
        if mining then
            mining:RequestSmelt()
        end
    end)
    --- 将轮次凭证和定格帧时间转发给认证玩家的矿场组件校验。
    --- @param userId number 引擎认证的请求者 ID。
    --- @param roundId any 待结算的熔炼轮次编号。
    --- @param token any 客户端收到的一次性轮次凭证。
    --- @param displayedAt any 定格帧的服务器同步时间。
    FX.Network:RegClientMsgCallback("C2S_FinishSmelt", function(userId, roundId, token, displayedAt)
        local player = self:GetPlayerObject(userId)
        local mining = player and player:GetComponent("SMiningComp")
        if mining then
            mining:FinishSmelt(roundId, token, displayedAt)
        end
    end)
    --- 仅转发本人轮次；不接收体型、道具或收益数据。
    --- @param userId number 引擎认证的请求者 ID。
    --- @param roundId any 当前轮次编号。
    --- @param token any 当前轮次凭证。
    --- @param claim any 主动收下或关闭。
    FX.Network:RegClientMsgCallback("C2S_ResolveSmelt", function(userId, roundId, token, claim)
        local player = self:GetPlayerObject(userId)
        local mining = player and player:GetComponent("SMiningComp")
        if mining then
            mining:ResolveSmelt(roundId, token, claim)
        end
    end)
    --- 仅转发本人本轮的满倍率请求，价格与倍率由服务端决定。
    --- @param userId number 引擎认证的请求者 ID。
    --- @param roundId any 当前轮次编号。
    --- @param token any 当前轮次凭证。
    FX.Network:RegClientMsgCallback("C2S_MaxSmeltSize", function(userId, roundId, token)
        local player = self:GetPlayerObject(userId)
        local mining = player and player:GetComponent("SMiningComp")
        if mining then
            mining:MaxSmeltSize(roundId, token)
        end
    end)
end

--- 槽位剑请求按认证身份转发，不允许客户端提交升级价格或剑的等级。
function Manager:RegSlotSwordMsg()
    --- 未登录玩家由组件的会话检查拒绝，不接收目标玩家参数。
    --- @param userId number 引擎认证的请求者 ID。
    --- @param slotId any 客户端提交的目标槽位，由玩家组件复核。
    --- @param placementId any 客户端展示的入槽标识，由玩家组件复核。
    FX.Network:RegClientMsgCallback("C2S_UpgradeSlotSword", function(userId, slotId, placementId)
        local player = self:GetPlayerObject(userId)
        local sword = player and player:GetComponent("SSlotSwordComp")
        if sword then
            sword:Upgrade(slotId, 1, placementId)
        end
    end)
    --- 只转发认证请求者的十级升级，由组件核验目标与费用。
    --- @param userId number 引擎认证的请求者 ID。
    --- @param slotId any 客户端提交的目标槽位，由玩家组件复核。
    --- @param placementId any 客户端展示的入槽标识，由玩家组件复核。
    FX.Network:RegClientMsgCallback("C2S_UpgradeSlotSwordTen", function(userId, slotId, placementId)
        local player = self:GetPlayerObject(userId)
        local sword = player and player:GetComponent("SSlotSwordComp")
        if sword then
            sword:Upgrade(slotId, 10, placementId)
        end
    end)
end

--- 锻造请求只转发给认证请求者，不接收目标玩家、台位或坐标。
function Manager:RegForgeMsg()
    --- 只记录认证请求者关闭自己的彻底损毁结果。
    --- @param userId number 引擎认证的玩家身份。
    --- @param failureId any 客户端回传的损毁标识，由组件复核。
    FX.Network:RegClientMsgCallback("C2S_DismissForgeDestroyedResult", function(userId, failureId)
        local player = self:GetPlayerObject(userId)
        local forge = player and player:GetComponent("SForgeComp")
        if forge then
            forge:DismissDestroyedResult(failureId)
        end
    end)
    --- 只允许认证请求者恢复自己的当前损毁进度。
    --- @param userId number 引擎认证的玩家身份。
    --- @param failureId any 客户端回传的损毁标识，由组件复核。
    FX.Network:RegClientMsgCallback("C2S_RecoverForgeSword", function(userId, failureId)
        local player = self:GetPlayerObject(userId)
        local forge = player and player:GetComponent("SForgeComp")
        if forge then
            forge:RecoverSword(failureId)
        end
    end)
    --- 主动出炉只处理请求者持久化的锻造进度，不接受客户端品质。
    --- @param userId number 引擎认证的玩家身份。
    FX.Network:RegClientMsgCallback("C2S_FinishSword", function(userId)
        local player = self:GetPlayerObject(userId)
        local forge = player and player:GetComponent("SForgeComp")
        if forge then
            forge:FinishSword(true)
        end
    end)
    --- 只对请求者的台位和背包进行锻造，不接受客户端配方或成品参数。
    --- @param userId number 引擎认证的请求者 ID。
    FX.Network:RegClientMsgCallback("C2S_ForgeSword", function(userId)
        local player = self:GetPlayerObject(userId)
        local forge = player and player:GetComponent("SForgeComp")
        if forge then
            forge:ForgeSword()
        end
    end)
    --- 未完成登录的玩家由组件的会话状态拒绝。
    --- @param userId number 引擎认证的请求者 ID。
    FX.Network:RegClientMsgCallback("C2S_EnterForge", function(userId)
        local player = self:GetPlayerObject(userId)
        local forge = player and player:GetComponent("SForgeComp")
        if forge then
            forge:Enter()
        end
    end)
    --- 离开动作与进入分开，重复请求不会将玩家重新分配到另一个台位。
    --- @param userId number 引擎认证的请求者 ID。
    FX.Network:RegClientMsgCallback("C2S_LeaveForge", function(userId)
        local player = self:GetPlayerObject(userId)
        local forge = player and player:GetComponent("SForgeComp")
        if forge then
            forge:Leave()
        end
    end)
end

--- 回家和升级牌请求只按引擎认证身份查找本人的基地组件。
function Manager:RegBaseMsg()
    --- 仅转交点击时的槽位编号，组件按当前牌面复核。
    --- @param userId number 引擎认证的请求者 ID。
    --- @param slotId any 客户端点击的槽位编号。
    FX.Network:RegClientMsgCallback("C2S_UpgradeBase", function(userId, slotId)
        local player = self:GetPlayerObject(userId)
        local base = player and player:GetComponent("SBaseComp")
        if base then
            base:UnlockSlot(slotId, true)
        end
    end)
    --- 未登录或尚未挂载基地组件的请求不进入传送流程。
    --- @param userId number 引擎认证的请求者 ID。
    FX.Network:RegClientMsgCallback("C2S_ReturnHome", function(userId)
        local player = self:GetPlayerObject(userId)
        local base = player and player:GetComponent("SBaseComp")
        if base then
            base:ReturnHome()
        end
    end)
end

--- 项目命令转发；框架已校验开发者身份，组件仍负责具体动作与会话校验。
--- @param userId number 引擎认证的请求者 ID。
--- @param action string 调试命令名。
--- @param payload any 玩法命令参数。
--- @return table 权威操作结果。
function Manager:HandleGMCommand(userId, action, payload)
    local player = self:GetPlayerObject(userId)
    local gm = player and player:GetComponent("SGMComp")
    if gm then
        return gm:Request(action, payload)
    end
    return SGMRecovery.Request(userId, action)
end

--- 音量和矿车触屏偏好只保存到认证请求者的存档。
function Manager:RegSettingsMsg()
    --- 只允许本人将驾驶提示标为已读，后续偏好更新保留该标记。
    --- @param userId number 引擎认证的玩家 ID。
    FX.Network:RegClientMsgCallback("C2S_MineRideHintSeen", function(userId)
        local player = self:GetPlayerObject(userId)
        if player and not player:GetTableView(Fields.Settings).mineRideHintCompleted then
            player:SetTableFields(Fields.Settings, {mineRideHintCompleted = true})
        end
    end)

    --- 校验音量和触屏方式，仅写入约定字段。
    --- @param userId number 引擎认证的玩家 ID。
    --- @param settings any 客户端提交的设置快照。
    FX.Network:RegClientMsgCallback("C2S_SaveSettings", function(userId, settings)
        local player = self:GetPlayerObject(userId)
        if not player or type(settings) ~= "table" then
            return
        end
        for index, key in ipairs({"musicVolume", "soundEffectsVolume"}) do
            local value = settings[key]
            if type(value) ~= "number" or value ~= value or value < 0 or value > 100 or value % 1 ~= 0 then
                return
            end
        end
        local mode = settings.mineRideTouchMode
        if mode ~= "Buttons" and mode ~= "Joystick" then
            return
        end
        player:SetTableFields(Fields.Settings, {
            musicVolume = settings.musicVolume,
            soundEffectsVolume = settings.soundEffectsVolume,
            mineRideTouchMode = mode,
        })
    end)
end

return Manager
