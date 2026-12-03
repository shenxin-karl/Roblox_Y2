-- 同服交易邀请：服务端校验玩家和答复，邀请仅存在于当前服务器。
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local FX, FS = _G.FX, _G.FS
local Text = FX.Text
local TranslationTexts = Text.Define("TradeInvite", {
    Sent = "Trade invitation sent to {name}.",
    Busy = "A trade invitation is already pending.",
    Unavailable = "This player is unavailable for trade.",
    Expired = "The trade invitation expired.",
    Accepted = "{name} accepted your trade invitation.",
    Declined = "{name} declined your trade invitation.",
})
local Service = {}
local INVITE_LIFETIME = 30
local SEND_COOLDOWN = 5
local pendingByPlayer = {}
local nextSendByPlayer = {}

--- 清除双方的待确认状态，并关闭接收者的对应弹窗。
--- @param invite table 服务端保存的邀请。
local function CloseInvite(invite)
    pendingByPlayer[invite.Sender] = nil
    pendingByPlayer[invite.Receiver] = nil
    if invite.Receiver.Parent == Players then
        FX.Network:SendMsgToClient(invite.Receiver.UserId, "S2C_TradeInviteClosed", invite.Token)
    end
end

--- 校验双方仍在同一服务器并限制邀请频率，避免覆盖正在显示的邀请。
--- @param userId number 网络层认证的发起者。
--- @param targetId any 发起者所选玩家的 UserId。
local function SendInvite(userId, targetId)
    if type(targetId) ~= "number" or targetId % 1 ~= 0 or userId == targetId then
        return
    end
    local sender = Players:GetPlayerByUserId(userId)
    local senderObject = FS.PlayerManager:GetPlayerObject(userId)
    local now = os.clock()
    if not senderObject or not sender or now < (nextSendByPlayer[sender] or 0) then
        return
    end
    nextSendByPlayer[sender] = now + SEND_COOLDOWN

    local receiverObject = FS.PlayerManager:GetPlayerObject(targetId)
    local receiver = receiverObject and Players:GetPlayerByUserId(targetId)
    if not receiver then
        senderObject:ShowLocalizedTips(TranslationTexts.Unavailable)
        return
    end
    if pendingByPlayer[sender] or pendingByPlayer[receiver] then
        senderObject:ShowLocalizedTips(TranslationTexts.Busy)
        return
    end

    local invite = {
        Sender = sender,
        Receiver = receiver,
        Token = HttpService:GenerateGUID(false),
        ExpiresAt = now + INVITE_LIFETIME,
    }
    pendingByPlayer[sender] = invite
    pendingByPlayer[receiver] = invite
    FX.Task:Delay(INVITE_LIFETIME, function()
        if pendingByPlayer[sender] == invite then
            CloseInvite(invite)
            senderObject:ShowLocalizedTips(TranslationTexts.Expired)
        end
    end)
    FX.Network:SendMsgToClient(targetId, "S2C_TradeInviteReceived", invite.Token, sender.DisplayName)
    senderObject:ShowLocalizedTips(TranslationTexts.Sent, {name = receiver.DisplayName})
end

--- 只接受指定接收者对当前邀请的一次答复。
--- @param userId number 网络层认证的答复者。
--- @param token any 客户端收到的服务端邀请令牌。
--- @param accepted any 接受为 true，拒绝为 false。
local function ReplyInvite(userId, token, accepted)
    if type(token) ~= "string" or #token ~= 36 or type(accepted) ~= "boolean" then
        return
    end
    local receiver = Players:GetPlayerByUserId(userId)
    local invite = receiver and pendingByPlayer[receiver]
    if not invite or invite.Receiver ~= receiver or invite.Token ~= token then
        return
    end
    CloseInvite(invite)
    local sender = FS.PlayerManager:GetPlayerObject(invite.Sender.UserId)
    if sender then
        if os.clock() >= invite.ExpiresAt then
            sender:ShowLocalizedTips(TranslationTexts.Expired)
        else
            sender:ShowLocalizedTips(accepted and TranslationTexts.Accepted or TranslationTexts.Declined,
                {name = receiver.DisplayName})
        end
    end
end

--- 注册邀请协议，并在玩家离服时清理双方状态。
function Service.Init()
    FX.Network:RegClientMsgCallback("C2S_SendTradeInvite", SendInvite)
    FX.Network:RegClientMsgCallback("C2S_ReplyTradeInvite", ReplyInvite)
    Players.PlayerRemoving:Connect(function(player)
        nextSendByPlayer[player] = nil
        local invite = pendingByPlayer[player]
        if invite then
            CloseInvite(invite)
            if invite.Receiver == player then
                local sender = FS.PlayerManager:GetPlayerObject(invite.Sender.UserId)
                if sender then
                    sender:ShowLocalizedTips(TranslationTexts.Unavailable)
                end
            end
        end
    end)
end

return Service
