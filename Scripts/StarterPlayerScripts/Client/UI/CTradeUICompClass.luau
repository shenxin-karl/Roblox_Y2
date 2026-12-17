-- 将同服玩家和发起邀请动作接入 UIEditor 的交易 View。
local Players = game:GetService("Players")
local FX = _G.FX
local FXLoader = FX.Loader
FXLoader:RequireFromParent(script, "Generated.CTradeView")
local Component = FX.Class("CTradeUICompClass", "CTradeView")
local SEND_COOLDOWN = 5

--- 初始化交易列表，并监听玩家进出。
function Component:OnReady()
    Component.Super.OnReady(self)
    self.State = {players = {}, listVisible = false}
    self:TrackConnection(Players.PlayerAdded:Connect(function()
        self:RefreshPlayers()
    end))
    self:TrackConnection(Players.PlayerRemoving:Connect(function(player)
        self:RefreshPlayers(player)
    end))
    self:BindUIData()
    self:Show()
end

--- 在首次显示前提供完整列表，后续进出服沿用同一条刷新路径。
function Component:BindUIData()
    self:RefreshPlayers()
end

--- 重建同服玩家数据，头像由 View 根据 Roblox UserId 加载。
--- @param leaving Player? PlayerRemoving 已触发但仍可能留在 GetPlayers 返回值中的玩家。
function Component:RefreshPlayers(leaving)
    local entries = {}
    local localPlayer = self:GetPlayerNode()
    for index, player in ipairs(Players:GetPlayers()) do
        if player ~= localPlayer and player ~= leaving then
            table.insert(entries, {
                userId = player.UserId,
                displayName = player.DisplayName,
                canTrade = self._sendCooldown == nil,
            })
        end
    end
    table.sort(entries, function(left, right)
        if left.displayName == right.displayName then
            return left.userId < right.userId
        end
        return left.displayName < right.displayName
    end)
    self.State.players = entries
    self:RefreshUI()
end

--- 手持矿石时先确认赠送，其他情况沿用同服交易邀请。
--- @param action string View 发出的请求交易动作。
--- @param payload table 点击时 View 提供的 UserId。
function Component:OnUIAction(action, payload)
    if action ~= "RequestTrade" or self._sendCooldown then
        return
    end
    local target = Players:GetPlayerByUserId(payload.userId)
    if not target then
        return
    end
    local handled, opened = self:GetOwner():RequireComponent("CWeaponActionsComp"):OpenSend(target)
    if handled then
        if opened then
            self:SetListVisible(false)
        end
        return
    end
    self._sendCooldown = FX.Task:Delay(SEND_COOLDOWN, function()
        self._sendCooldown = nil
        self:RefreshPlayers()
    end)
    self:RefreshPlayers()
    FX.Network:SendMsgToServer("C2S_SendTradeInvite", payload.userId)
end

--- 释放冷却任务及 View 持有的连接和列表行。
function Component:Dtor()
    FX.Task:Cancel(self._sendCooldown)
    Component.Super.Dtor(self)
end

return Component
