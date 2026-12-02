-- 玩家矿场入口：校验矿区传送与私人工坊熔炼请求。
local HttpService = game:GetService("HttpService")
local FX = _G.FX
local Fields = _G.PlayerDataConfig
local Settings = FX.Loader:RequireShared("Scripts.Game.Shared.MiningSettings")
local SmeltRules = FX.Loader:RequireShared("Scripts.Game.Shared.SmeltRules")
local Comp = FX.Class("SMiningCompClass", "FSPlayerCompClass")
local SmeltClockGraceSeconds = 0.08
local SmeltJitterGraceSeconds = 0.25
local SmeltMaxDelaySeconds = 1.25

--- 建立各类请求的服务端冷却。
--- @param owner table 服务端玩家对象。
function Comp:Ctor(owner)
    Comp.Super.Ctor(self, owner)
    self._lastRequest = -math.huge
    self._smeltSequence = 0
    self._smeltRandom = Random.new()
end

--- 返回协议转发使用的组件名。
--- @return string 组件协作名。
function Comp:GetCompName()
    return "SMiningComp"
end

--- 通过存活角色的服务端位置执行矿区传送。
function Comp:TeleportToMine()
    local manager = _G.SMiningManager
    if not self._active or os.clock() - self._lastRequest < Settings.RequestCooldown then
        return
    end
    local forge = self:RequireComponent("SForgeComp")
    local character, humanoid = forge:GetLivingCharacter()
    if not character or humanoid.PlatformStand or character:GetAttribute(Settings.CarryAttribute) then
        return
    end
    self._lastRequest = os.clock()
    forge:Teleport(character, humanoid, manager:GetArrival(humanoid.RootPart.Position))
    forge:Release()
end

--- 只有已登录、未倒地且未在锻造的存活角色才能请求熔炼。
--- @return Humanoid? 当前可操作炉台的角色。
function Comp:GetSmeltingHumanoid()
    if not self._active or self:GetNumber(_G.PlayerDataConfig.ForgeStation) > 0 then
        return nil
    end
    local character, humanoid = self:RequireComponent("SForgeComp"):GetLivingCharacter()
    return if character and not humanoid.PlatformStand then humanoid else nil
end

--- 选择矿石并下发扫条时钟和一次性轮次凭证，结算前矿石仍在背包。
function Comp:RequestSmelt()
    if self._smeltRound or (self._smeltDelivery and self._smeltDelivery.Hold)
        or os.clock() - self._lastRequest < Settings.RequestCooldown then
        return
    end
    local humanoid = self:GetSmeltingHumanoid()
    if not humanoid then
        return
    end
    self._lastRequest = os.clock()
    local manager = _G.SMiningManager
    local player = self:GetPlayerObject()
    if self:GetTableView(Fields.PendingSmelt).BlankId and not self:TryDeliverSmelt(false) then
        manager:ShowPendingSmeltTip(player)
        return
    end
    local ore, hearth = manager:PrepareSmelt(player, humanoid)
    if not ore then
        return
    end
    local now = workspace:GetServerTimeNow()
    self._smeltSequence += 1
    local origin = now - self._smeltRandom:NextNumber() * SmeltRules.SweepSeconds * 2
    local token = HttpService:GenerateGUID(false)
    self._smeltRound = {Id = self._smeltSequence, Token = token, StartedAt = now, Origin = origin,
        Ore = ore, Hearth = hearth, Humanoid = humanoid}
    FX.Network:SendMsgToClient(self:GetPlayerId(), "S2C_SmeltStarted", self._smeltSequence, token, origin)
end

--- 验证并消耗本人当前轮次凭证；仅结算成功才回传已保存的剑胚词条。
--- @param roundId any 客户端收到的轮次编号。
--- @param token any 客户端收到的一次性轮次凭证。
--- @param displayedAt any 定格帧的服务器同步时间。
function Comp:FinishSmelt(roundId, token, displayedAt)
    local round = self._smeltRound
    if not round or round.Id ~= roundId or round.Token ~= token then
        return
    end
    self._smeltRound = nil
    local now = workspace:GetServerTimeNow()
    local ping = self:GetPlayerNode():GetNetworkPing()
    -- 为弱网下的排队和抖动留出余量，同时限制可回溯的指针帧范围。
    local maxDelay = math.min(ping * 2 + SmeltJitterGraceSeconds, SmeltMaxDelaySeconds)
    local manager = _G.SMiningManager
    local humanoid = self:GetSmeltingHumanoid()
    local player = self:GetPlayerObject()
    local sizePercent, mutationId, blankLuckLevel
    if type(displayedAt) == "number" and displayedAt >= math.max(round.StartedAt, now - maxDelay)
        and displayedAt <= now + SmeltClockGraceSeconds
        and humanoid == round.Humanoid and manager:GetSmeltHearth(player, humanoid) == round.Hearth then
        local displayedProgress = SmeltRules.GetProgress(round.Origin, displayedAt)
        local zone = SmeltRules.Zones[SmeltRules.GetZoneIndex(displayedProgress)]
        local size = self._smeltRandom:NextInteger(zone.MinSize, zone.MaxSize)
        local blankId = manager:Smelt(player, round.Ore, size)
        if blankId then
            round.Ore = nil
            round.Hold = true
            round.BlankId = blankId
            self._smeltDelivery = round
            sizePercent = size
            local blank = self:GetTableView(Fields.PendingSmelt)
            mutationId, blankLuckLevel = blank.MutationId, blank.blankLuckLevel
        end
    end
    FX.Network:SendMsgToClient(self:GetPlayerId(), "S2C_SmeltResult", roundId, sizePercent, mutationId, blankLuckLevel)
end

--- 关闭仅取消未确认的轮次；已确认的剑胚切到自动发放。
--- @param roundId any 客户端关闭或领取的轮次。
--- @param token any 该轮服务端颁发的凭证。
--- @param claim any true 为主动领取，false 为离开。
function Comp:ResolveSmelt(roundId, token, claim)
    if not self._active or type(claim) ~= "boolean" then
        return
    end
    local round = self._smeltRound
    if not claim and round and round.Id == roundId and round.Token == token then
        self._smeltRound = nil
        return
    end
    local delivery = self._smeltDelivery
    if not delivery or delivery.Id ~= roundId or delivery.Token ~= token then
        return
    end
    if not claim then
        delivery.Hold = false
    end
    self:TryDeliverSmelt(claim)
end

--- 仅升级本轮尚未领取的剑胚；扣钻和写入体型同批提交，已满时不再扣款。
--- @param roundId any 客户端收到的轮次编号。
--- @param token any 该轮服务端颁发的凭证。
function Comp:MaxSmeltSize(roundId, token)
    local delivery = self._smeltDelivery
    if not self._active or not delivery or delivery.Id ~= roundId or delivery.Token ~= token then
        return
    end
    local player = self:GetPlayerObject()
    local humanoid = self:GetSmeltingHumanoid()
    local sizePercent, insufficientDiamonds
    if delivery.Hold and humanoid == delivery.Humanoid
        and _G.SMiningManager:GetSmeltHearth(player, humanoid) == delivery.Hearth then
        local blank = self:GetTableView(Fields.PendingSmelt)
        local cost = SmeltRules.MaxSizeDiamondCost
        if blank.BlankId == delivery.BlankId and blank.SizePercent < SmeltRules.MaxSizePercent then
            if self:GetNumber(Fields.Diamonds) < cost then
                insufficientDiamonds = true
            elseif player:RunDataTransaction(function()
                return player:RequireComponent("FSRewardComp"):ConsumeRewards({
                    {Type = "Money", Currency = "Diamonds", Count = cost},
                }) and self:SetTableFields(Fields.PendingSmelt, {SizePercent = SmeltRules.MaxSizePercent})
            end) then
                sizePercent = SmeltRules.MaxSizePercent
            end
        end
    end
    FX.Network:SendMsgToClient(self:GetPlayerId(), "S2C_MaxSmeltSizeResult", roundId, sizePercent, insufficientDiamonds)
end

--- 仅在手动收下、离开或会话恢复后尝试兑现已保存的剑胚。
--- @param manual boolean 主动领取时向本轮回传未入包结果。
--- @return boolean 是否已实际入包。
function Comp:TryDeliverSmelt(manual)
    local player = self:GetPlayerObject()
    local manager = _G.SMiningManager
    local delivery = self._smeltDelivery
    local blank = manager:DeliverSmelt(player, manual)
    local blankId = blank and blank.BlankId
    if blankId then
        self._smeltDelivery = nil
        self:SetTable(Fields.SmeltDelivery, {BlankId = blankId})
    end
    if blankId or manual then
        FX.Network:SendMsgToClient(self:GetPlayerId(), "S2C_SmeltDelivery", delivery and delivery.Id or 0, blankId)
    end
    if blankId then
        manager:ReportSmeltDelivery(player, blank)
    end
    return blankId ~= nil
end

--- 角色死亡、离炉或进入锻造时服务端独立结束占用；背包满时保留待领并在后续更新重试。
--- @param serverTime number 框架提供的秒级更新时间，当前仅使用更新节奏。
function Comp:OnUpdate(serverTime)
    if not self._active then
        return
    end
    local delivery = self._smeltDelivery
    local round = self._smeltRound or (delivery and delivery.Hold and delivery)
    if round then
        local humanoid = self:GetSmeltingHumanoid()
        if humanoid ~= round.Humanoid or _G.SMiningManager:GetSmeltHearth(self:GetPlayerObject(), humanoid) ~= round.Hearth then
            self._smeltRound = nil
            round.Hold = false
        end
    end
    if not (delivery and delivery.Hold) and self:GetTableView(Fields.PendingSmelt).BlankId then
        self:TryDeliverSmelt(false)
    end
end

--- 按当前角色和会话校验发射；矿场服务只接受实际坐在操作椅上的玩家。
--- @param target any 客户端点击的世界 XZ 坐标。
function Comp:RequestClaw(target)
    local now = os.clock()
    if not self._active or now - self._lastRequest < Settings.RequestCooldown then
        return
    end
    self._lastRequest = now
    local character, humanoid = self:RequireComponent("SForgeComp"):GetLivingCharacter()
    if character and not humanoid.PlatformStand and self:GetNumber(_G.PlayerDataConfig.ForgeStation) <= 0 then
        _G.SMiningManager:CastClaw(self, humanoid, target)
    end
end

--- 只允许仍在原会话里的抓取结算。
--- @return boolean 会话是否仍允许矿场操作。
function Comp:IsMiningActive()
    return self._active == true
end

--- 玩家登录后开放矿区交互。
function Comp:OnPlayerLogin()
    self._active = true
end

--- 离服后拒绝后续交互，待领随玩家存档保存，由下一次会话自动发放。
function Comp:OnPlayerLogout()
    self._active = false
    self._smeltRound = nil
    self._smeltDelivery = nil
end

return Comp
