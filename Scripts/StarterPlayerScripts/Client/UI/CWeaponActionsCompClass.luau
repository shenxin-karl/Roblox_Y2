-- 矿石赠送：处理发送、接收确认框与赠送协议。
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local FX, FC = _G.FX, _G.FC
local Text = FX.Text
local Fields = _G.PlayerDataConfig
local Welfare = FX.Loader:RequireShared("Scripts.Game.Shared.WelfareRules")
local Utility = FX.Loader:RequireShared("Scripts.Game.Shared.GameUtility")
local TranslationTexts = Text.Define("WeaponActions", {
    GiftItemChanged = "Your equipped ore changed. Open the gift again.",
})
local Comp = FX.Class("CWeaponActionsCompClass", "FCUICompClass")

--- 双方按同一道具编号展示矿石，沿用确认框的等级字段。
--- @param id number|string 接收方 UserId 或接收令牌。
--- @param playerName string 对方的显示名。
--- @param oreItemId number 矿石道具编号。
--- @return table? 完整的展示状态，属性无效时返回 nil。
local function GetGiftState(id, playerName, oreItemId)
    local ore = Welfare.GetGiftOre(oreItemId)
    if not ore then
        return nil
    end
    local display = _G.ItemConfig.Display[oreItemId]
    local mutation = _G.GameConfig.MiningRockData[ore.MutationGrade]
    return {
        id = id,
        playerName = playerName,
        itemName = _G.GameConfig.MineLevelOreData[ore.LevelId].OreName,
        mutationName = mutation.OreMutationName,
        luckLevel = ore.LevelId,
        icon = display.IconId,
    }
end

--- 返回玩家对象中的稳定组件名。
--- @return string 武器操作组件名。
function Comp:GetCompName()
    return "CWeaponActionsComp"
end

--- 初始化确认框并监听语言变化与服务器赠送请求。
function Comp:OnReady()
    local owner = self:GetOwner()
    self._common = owner:RequireComponent("CCommonUICompClass")
    self._send = owner:RequireComponent("SwordGiftSendUIComp")
    self._receive = owner:RequireComponent("SwordGiftReceiveUIComp")
    self._send:Hide()
    self._receive:Hide()
    FX.Network:RegServerMsgCallback("S2C_RawSwordOffer", function(token, name, oreItemId)
        -- 服务端仅发令牌时撤销对应请求，不能关闭后来收到的新请求。
        if name == nil then
            self:HandleReceiveAction("Expired", token)
            return
        end
        self:OpenReceive(token, name, oreItemId)
    end)
    self:TrackConnection(Players.PlayerRemoving:Connect(function(player)
        if self._send.State and self._send.State.id == player.UserId then
            self:HandleSendAction("Cancel", player.UserId)
        end
    end))
    self:TrackConnection(FC.Localization.Changed:Connect(function()
        if self._send.State then
            self._send:RefreshUI()
        end
        if self._receive.State then
            self._receive:RefreshUI()
        end
    end))
    self:TrackConnection(RunService.Heartbeat:Connect(function()
        if self._receive.State and os.clock() >= self._receiveExpiresAt then
            self:HandleReceiveAction("Expired", self._receive.State.id)
        end
    end))
end

--- 手持矿石时接管列表动作，避免弹窗忙碌时误发普通邀请。
--- @param target Player 已选定的接收玩家。
--- @return boolean 是否为矿石赠送。
--- @return boolean 是否已打开确认框。
function Comp:OpenSend(target)
    local tool = self:GetEquippedTool()
    local oreItemId = tool and tool:GetAttribute("FrameworkItemId")
    local state = GetGiftState(target.UserId, target.DisplayName, oreItemId)
    if not state then
        return false, false
    end
    if self._send.State or self._receive.State or self:GetNumber(Fields.ForgeStation) ~= 0 then
        return true, false
    end
    local day = Welfare.GetDay(workspace:GetServerTimeNow())
    local cost = Welfare.GetGiftCost(self:GetTable(Fields.WelfareTasks), day)
    if cost > 0 then
        state.formattedCost = Utility.NumberToText(cost)
    end
    self._sendOffer = {tool = tool, oreItemId = oreItemId, cost = cost}
    self._send.State = state
    self._send:RefreshUI()
    self._send:Show()
    return true, true
end

--- 消费本次确认，即使关闭动画尚未结束也不会再次提交。
--- @param action string 发送或取消。
--- @param targetId number 确认框展示的接收方 UserId。
function Comp:HandleSendAction(action, targetId)
    local state = self._send.State
    if not state or state.id ~= targetId then
        return
    end
    local offer = self._sendOffer
    self._sendOffer = nil
    self._send.State = nil
    self._send:RefreshUI()
    self._send:Hide()
    if action ~= "Send" then
        return
    end
    local tool = self:GetEquippedTool()
    if tool ~= offer.tool or tool:GetAttribute("FrameworkItemId") ~= offer.oreItemId then
        self._common:ShowLocalizedTips(TranslationTexts.GiftItemChanged)
        return
    end
    FX.Network:SendMsgToServer("C2S_OfferRawSword", targetId, {oreItemId = offer.oreItemId, cost = offer.cost})
end

--- 接收方始终确认服务端给出的赠送快照，来件优先于尚未发送的草稿。
--- @param token string 服务端赠送令牌。
--- @param name string 赠送方显示名。
--- @param oreItemId number 服务端确认的矿石道具编号。
function Comp:OpenReceive(token, name, oreItemId)
    local state = GetGiftState(token, name, oreItemId)
    if not state then
        return
    end
    if self._send.State then
        self:HandleSendAction("Cancel", self._send.State.id)
    end
    self._receiveExpiresAt = os.clock() + 30
    self._receive.State = state
    self._receive:RefreshUI()
    self._receive:Show()
end

--- 关闭接收框并提交一次回应，过期关闭由服务端自行清理。
--- @param action string 接受、拒绝或过期关闭。
--- @param token string 确认框对应的服务端令牌。
function Comp:HandleReceiveAction(action, token)
    local state = self._receive.State
    if not state or state.id ~= token then
        return
    end
    local expired = os.clock() >= self._receiveExpiresAt
    self._receive.State = nil
    self._receive:RefreshUI()
    self._receive:Hide()
    if action ~= "Expired" and not expired then
        FX.Network:SendMsgToServer("C2S_ReplyRawSword", token, action == "Accept")
    end
end

--- 只读取实际角色中原生背包创建的工具，不把背包选中态当作装备。
--- @return Tool? 当前手持的框架道具。
function Comp:GetEquippedTool()
    local character = self:GetPlayerNode().Character
    local tool = character and character:FindFirstChildOfClass("Tool")
    return tool and tool:GetAttribute("FrameworkItemId") and tool or nil
end

--- 注销服务端赠送通知，确认框由各自的组件管理。
function Comp:Dtor()
    FX.Network:UnRegServerMsgCallback("S2C_RawSwordOffer")
    Comp.Super.Dtor(self)
end

return Comp
