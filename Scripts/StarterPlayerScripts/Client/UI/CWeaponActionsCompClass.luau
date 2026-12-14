-- 剑胚赠送入口：人物旁动作按钮与发送、接收确认框共用现有赠送协议。
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local FX, FC = _G.FX, _G.FC
local Text = FX.Text
local Fields = _G.PlayerDataConfig
local Rules = FX.Loader:RequireShared("Scripts.Game.Shared.SwordRules")
local Welfare = FX.Loader:RequireShared("Scripts.Game.Shared.WelfareRules")
local Utility = FX.Loader:RequireShared("Scripts.Game.Shared.GameUtility")
local ActionButton = FX.Loader:RequireFromParent(script, "CActionButton")
local TranslationTexts = Text.Define("WeaponActions", {
    Gift = "Gift Mold",
    GiftTarget = "Give to {name}",
    GiftItemChanged = "Your equipped mold changed. Open the gift again.",
})
local Comp = FX.Class("CWeaponActionsCompClass", "FCUICompClass")

--- 将复制或服务端提供的剑胚属性转换成两个 View 共用的展示字段。
--- @param id number|string 接收方 UserId 或接收令牌。
--- @param playerName string 对方的显示名。
--- @param mutationId string 剑胚变异 ID。
--- @param luckLevel number 剑胚幸运等级。
--- @return table? 完整的展示状态，属性无效时返回 nil。
local function GetGiftState(id, playerName, mutationId, luckLevel)
    local mutation = Rules.GetMutation(mutationId)
    if not mutation or type(luckLevel) ~= "number" or luckLevel < 1 or luckLevel >= math.huge or luckLevel % 1 ~= 0 then
        return nil
    end
    local icon = _G.GameConfig.WeaponData[math.clamp(luckLevel, 1, 40)].BlankIconId
    return {
        id = id,
        playerName = playerName,
        itemName = _G.ItemConfig.Display[Rules.BlankItemId].Name,
        mutationName = mutation.MutationName,
        luckLevel = luckLevel,
        icon = if icon and icon ~= "rbxassetid://0" then icon else "",
    }
end

--- 返回玩家对象中的稳定组件名。
--- @return string 武器操作组件名。
function Comp:GetCompName()
    return "CWeaponActionsComp"
end

--- 构造赠送入口并监听语言变化与服务器赠送请求。
function Comp:OnReady()
    local owner = self:GetOwner()
    self._common = owner:RequireComponent("CCommonUICompClass")
    self._send = owner:RequireComponent("SwordGiftSendUIComp")
    self._receive = owner:RequireComponent("SwordGiftReceiveUIComp")
    self._send:Hide()
    self._receive:Hide()
    self._gift, self._giftTitle, self._giftDetail = ActionButton.New("GiftRawWeapon")
    self:TrackConnection(self._gift.Activated:Connect(function()
        self:OpenSend()
    end))
    FX.Network:RegServerMsgCallback("S2C_RawSwordOffer", function(token, name, mutation, blankLuckLevel)
        self:OpenReceive(token, name, mutation, blankLuckLevel)
    end)
    self:TrackConnection(FC.Localization.Changed:Connect(function()
        self:Refresh()
        if self._send.State then
            self._send:RefreshUI()
        end
        if self._receive.State then
            self._receive:RefreshUI()
        end
    end))
    local elapsed = 0
    self:TrackConnection(RunService.Heartbeat:Connect(function(deltaTime)
        elapsed += deltaTime
        if elapsed >= 0.25 then
            elapsed = 0
            self:Refresh()
        end
    end))
end

--- 锁定本次确认所见的目标、剑胚与费用。
function Comp:OpenSend()
    if self._send.State or self._receive.State or self:GetNumber(Fields.ForgeStation) ~= 0 then
        return
    end
    local tool = self:GetEquippedTool()
    local target = self:GetNearestPlayer()
    if not target or not tool or tool:GetAttribute("FrameworkItemId") ~= Rules.BlankItemId then
        return
    end
    local mutation = tool:GetAttribute("MutationId")
    local state = GetGiftState(target.UserId, target.DisplayName, mutation, tool:GetAttribute("blankLuckLevel"))
    if not state then
        return
    end
    local day = Welfare.GetDay(workspace:GetServerTimeNow())
    local cost = Welfare.GetGiftCost(self:GetTable(Fields.WelfareTasks), day)
    if cost > 0 then
        state.formattedCost = Utility.NumberToText(cost)
    end
    self._sendOffer = {tool = tool, blankId = tool:GetAttribute("BlankId"), mutation = mutation, cost = cost}
    self._send.State = state
    self._send:RefreshUI()
    self._send:Show()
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
    if tool ~= offer.tool or not offer.blankId or tool:GetAttribute("BlankId") ~= offer.blankId
        or tool:GetAttribute("MutationId") ~= offer.mutation
        or tool:GetAttribute("blankLuckLevel") ~= state.luckLevel then
        self._common:ShowLocalizedTips(TranslationTexts.GiftItemChanged)
        return
    end
    FX.Network:SendMsgToServer("C2S_OfferRawSword", targetId, {blankId = offer.blankId, cost = offer.cost})
end

--- 接收方始终确认服务端给出的赠送快照，来件优先于尚未发送的草稿。
--- @param token string 服务端赠送令牌。
--- @param name string 赠送方显示名。
--- @param mutation string 剑胚变异 ID。
--- @param luckLevel number 剑胚幸运等级。
function Comp:OpenReceive(token, name, mutation, luckLevel)
    local state = GetGiftState(token, name, mutation, luckLevel)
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
    if not expired then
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

--- 使用身旁最近的玩家作为候选，发送前在确认框明确显示接收者姓名。
--- @return Player? 赠送距离内最近的其他玩家。
function Comp:GetNearestPlayer()
    local character = self:GetPlayerNode().Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not root then
        return nil
    end
    local nearest, distance = nil, _G.GameConfig.CommonConfig.GiftDistance
    for index, player in ipairs(Players:GetPlayers()) do
        local targetRoot = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        if player ~= self:GetPlayerNode() and targetRoot then
            local offset = (root.Position - targetRoot.Position).Magnitude
            if offset <= distance then
                nearest, distance = player, offset
            end
        end
    end
    return nearest
end

--- 赠送入口随手持物品变化，锻造近景隐藏人物操作。
function Comp:Refresh()
    if self._receive.State and os.clock() >= self._receiveExpiresAt then
        self:HandleReceiveAction("Expired", self._receive.State.id)
    end
    local tool = self:GetEquippedTool()
    local target = self:GetNearestPlayer()
    local visible = self:GetNumber(Fields.ForgeStation) == 0
    self._gift.Visible = visible and tool ~= nil and tool:GetAttribute("FrameworkItemId") == Rules.BlankItemId and target ~= nil
    self._giftTitle.Text = Text.Tr(TranslationTexts.Gift)
    self._giftDetail.Text = target and Text.Tr(TranslationTexts.GiftTarget, {name = target.DisplayName}) or ""
end

--- 清理自有入口与网络回调；共用确认框和画布由通用组件负责。
function Comp:Dtor()
    FX.Network:UnRegServerMsgCallback("S2C_RawSwordOffer")
    Comp.Super.Dtor(self)
    if self._gift then
        self._gift:Destroy()
    end
end

return Comp
