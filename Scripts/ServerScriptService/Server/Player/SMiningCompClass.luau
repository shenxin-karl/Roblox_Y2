-- 玩家矿场入口：校验矿区传送与私人工坊熔炼请求。
local HttpService = game:GetService("HttpService")
local FX = _G.FX
local Fields = _G.PlayerDataConfig
local Settings = FX.Loader:RequireShared("Scripts.Game.Shared.MiningSettings")
local SmeltRules = FX.Loader:RequireShared("Scripts.Game.Shared.SmeltRules")
local Text = FX.Text
local TranslationTexts = Text.Define("MiningNavigation", {
    SafeZoneOnly = "Return to the safe zone to travel to the mine carts.",
    CarryFull = "Take your ore to the safe zone first.",
    BackpackFull = "Make room in your backpack to store your ore.",
})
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

--- 仅允许安全区内可活动的角色传送到矿车发车点。
function Comp:TeleportToMine()
    local manager = _G.SMiningManager
    if not self._active or os.clock() - self._lastRequest < Settings.RequestCooldown then
        return
    end
    local forge = self:RequireComponent("SForgeComp")
    local character, humanoid = forge:GetLivingCharacter()
    if not character or Settings.IsKnockedDown(humanoid) or humanoid.SeatPart then
        return
    end
    self._lastRequest = os.clock()
    local arrival = manager:GetArrival(humanoid.RootPart.Position)
    if not arrival then
        self:GetPlayerObject():ShowLocalizedTips(TranslationTexts.SafeZoneOnly)
        return
    end
    forge:Teleport(character, humanoid, arrival)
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
    local firstMold = not self:GetTableView(Fields.TutorialProgress).Reached["4"]
    FX.Network:SendMsgToClient(self:GetPlayerId(), "S2C_SmeltStarted", self._smeltSequence, token, origin, firstMold)
    self:RequireComponent("SAnalyticsComp"):MiningAction("Smelt")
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
            self:RequireComponent("SAnalyticsComp"):MiningAction("Judged")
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

--- 拾取前预检对应矿石能否入包，不预占格子，回营交付时再检查。
--- @param grade number 来源矿区等级。
--- @param rockId number 本块矿石抽中的矿种编号。
--- @param remaining number 拾取时剩余的地面保留秒数。
--- @return boolean 是否成功接手矿石。
function Comp:TryCarryOre(grade, rockId, remaining)
    if not self._active then
        return false
    end
    if self:GetNumber(Fields.CarriedOreGrade) ~= 0 then
        self:GetPlayerObject():ShowLocalizedTips(TranslationTexts.CarryFull)
        return false
    end
    local player = self:GetPlayerObject()
    local items = {{Type = "Item", ItemId = Settings.OreItems[grade][rockId], Count = 1}}
    if not player:RequireComponent("FSRewardComp"):CanAddRewards(items) then
        player:ShowLocalizedTips(TranslationTexts.BackpackFull)
        return false
    end
    self._oreRemaining = remaining
    self:SetNumber(Fields.CarriedOreRockId, rockId)
    self:SetNumber(Fields.CarriedOreGrade, grade)
    local analytics = self:RequireComponent("SAnalyticsComp")
    analytics:MiningAction("Pickup")
    if _G.GameConfig.MiningRockData[rockId].MutationId ~= "Normal" then
        analytics:Record("MutationPickup", "Mutation")
    end
    self:UpdateCarriedOre()
    return true
end

--- 死亡、放下和入包时结束本次搬运。
function Comp:ClearCarriedOre()
    self._oreRemaining = nil
    self._oreCarrier = nil
    if self._oreDeathConnection then
        self._oreDeathConnection:Disconnect()
        self._oreDeathConnection = nil
    end
    self:SetNumber(Fields.CarriedOreGrade, 0)
    self:SetNumber(Fields.CarriedOreRockId, 0)
    if self._oreVisual then
        self._oreVisual:Destroy()
        self._oreVisual = nil
    end
    self._bagFullTip = nil
end

--- 校验本次搬运的外观，避免延迟或重复请求放下后来拾取的矿石。
--- @param visual any 客户端点击时看到的矿石模型。
--- @return Vector3? 可放下时返回脚下的地面位置。
--- @return number? 原矿区编号。
--- @return number? 原矿种编号。
--- @return number? 继续计时的剩余秒数。
function Comp:DropCarriedOre(visual)
    if not self._active or not visual or visual ~= self._oreVisual
        or os.clock() - self._lastRequest < Settings.RequestCooldown then
        return
    end
    local character, humanoid = self:RequireComponent("SForgeComp"):GetLivingCharacter()
    if not character or visual.Parent ~= character or humanoid.SeatPart or Settings.IsKnockedDown(humanoid) then
        return
    end
    self._lastRequest = os.clock()
    local position = Settings.GetOreDropPosition(character, humanoid.RootPart)
    if not position then
        return
    end
    local grade, rockId = self:GetNumber(Fields.CarriedOreGrade), self:GetNumber(Fields.CarriedOreRockId)
    local remaining = self._oreRemaining
    self:ClearCarriedOre()
    return position, grade, rockId, remaining
end

--- 抵达安全区后把原矿种交付入包，背包已满时保留本次会话的搬运状态。
function Comp:UpdateCarriedOre()
    local grade = self:GetNumber(Fields.CarriedOreGrade)
    if grade == 0 then
        return
    end
    local rockId = self:GetNumber(Fields.CarriedOreRockId)
    local character, humanoid = self:RequireComponent("SForgeComp"):GetLivingCharacter()
    local carrier = self._oreCarrier
    if carrier and (carrier.Health <= 0 or carrier.Parent ~= self:GetPlayerNode().Character) then
        self:ClearCarriedOre()
        return
    end
    if not character then
        return
    end
    if not carrier then
        self._oreCarrier = humanoid
        self._oreDeathConnection = humanoid.Died:Once(function()
            if self._oreCarrier == humanoid then
                self:ClearCarriedOre()
            end
        end)
    end
    local player = self:GetPlayerObject()
    if _G.SMiningManager:IsInSafeZone(humanoid.RootPart.Position) then
        local reward = player:RequireComponent("FSRewardComp")
        local items = {{Type = "Item", ItemId = Settings.OreItems[grade][rockId], Count = 1}}
        if reward:CanAddRewards(items) and player:RunDataTransaction(function()
            return reward:AddRewards(items)
        end) then
            self:ClearCarriedOre()
            self:RequireComponent("SAnalyticsComp"):MiningAction("Ore")
            return
        elseif not self._bagFullTip then
            self._bagFullTip = true
            player:ShowLocalizedTips(TranslationTexts.BackpackFull)
        end
    else
        self._bagFullTip = nil
    end
    if not self._oreVisual or self._oreVisual.Parent ~= character then
        if self._oreVisual then
            self._oreVisual:Destroy()
        end
        local crystal = Settings.CreateCarriedOre(grade, rockId)
        crystal:SetAttribute("RockGrade", grade)
        crystal:SetAttribute("MutationId", _G.GameConfig.MiningRockData[rockId].MutationId)
        crystal.Name = "CarriedOre"
        local root = crystal.PrimaryPart
        local weld = Instance.new("Weld")
        weld.C0 = CFrame.new(3, 0.8, 0)
        crystal:PivotTo(humanoid.RootPart.CFrame * weld.C0)
        weld.Part0, weld.Part1 = humanoid.RootPart, root
        weld:AddTag("CarriedOreOrbit")
        weld.Parent = root
        crystal.Parent = character
        self._oreVisual = crystal
    end
end

--- 营地交付因背包已满挂起时，暂停返程指引。
--- @return boolean 玩家当前是否等待腾出背包位置。
function Comp:IsOreDeliveryBlocked()
    return self._bagFullTip == true
end

--- 维护背负矿石、安全区交付及熔炼状态。
--- @param serverTime number 框架提供的秒级更新时间，当前仅使用更新节奏。
function Comp:OnUpdate(serverTime)
    if not self._active then
        return
    end
    self:UpdateCarriedOre()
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

--- 玩家登录后开放矿区交互。
function Comp:OnPlayerLogin()
    self._active = true
end

--- 离服后关闭矿场交互并清理背负外观，只有已入包物品和待领剑胚会保留。
function Comp:OnPlayerLogout()
    self._active = false
    self._oreCarrier = nil
    if self._oreDeathConnection then
        self._oreDeathConnection:Disconnect()
        self._oreDeathConnection = nil
    end
    if self._oreVisual then
        self._oreVisual:Destroy()
        self._oreVisual = nil
    end
    self._smeltRound = nil
    self._smeltDelivery = nil
end

return Comp
