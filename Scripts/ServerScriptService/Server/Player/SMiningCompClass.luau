-- 玩家矿场入口：校验矿区传送与私人工坊熔炼请求。
local HttpService = game:GetService("HttpService")
local FX = _G.FX
local Fields = _G.PlayerDataConfig
local Settings = FX.Loader:RequireShared("Scripts.Game.Shared.MiningSettings")
local Workshop = FX.Loader:RequireShared("Scripts.Game.Shared.UpgradeWorkshopRules")
local SmeltRules = FX.Loader:RequireShared("Scripts.Game.Shared.SmeltRules")
local Text = FX.Text
local TranslationTexts = Text.Define("MiningNavigation", {
    SafeZoneOnly = "Return to the safe zone to travel to the mine carts.",
    ShopSafeZoneOnly = "Return to the safe zone to travel to the shops.",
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
    self._ores = {}
    self._smeltSequence = 0
    self._smeltRandom = Random.new()
end

--- 返回协议转发使用的组件名。
--- @return string 组件协作名。
function Comp:GetCompName()
    return "SMiningComp"
end

--- 矿车与商店共用安全区、角色状态和冷却检查。
--- @param toShop boolean 由服务端协议处理器指定是否前往货币商店。
function Comp:TravelInCamp(toShop)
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
    local arrival = manager:GetArrival(humanoid.RootPart.Position, toShop)
    if not arrival then
        self:GetPlayerObject():ShowLocalizedTips(toShop and TranslationTexts.ShopSafeZoneOnly or TranslationTexts.SafeZoneOnly)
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

--- 限制本人在合成柜台附近操作，结算时再次核对角色。
--- @return Humanoid? 当前可操作的角色。
function Comp:GetFusionHumanoid()
    local humanoid = self:GetSmeltingHumanoid()
    local counter = FX.Loader:FindFromWorkspace("Decorations.OreFusionStall.Countertop")
    if counter and humanoid and humanoid.RootPart and (humanoid.RootPart.Position - counter.Position).Magnitude <= counter.OreFusion.MaxActivationDistance + 2 then
        return humanoid
    end
end

--- 各跳档结果互斥，分别在模拟消耗三块材料后的背包内试放一块。
--- @param id number 材料编号。
--- @return boolean 所有可达成品均可入包。
function Comp:CanFitFusion(id)
    local inventory = self:RequireComponent("FSInventoryComp")
    local ore = _G.ItemConfig.Data[id].KVTable
    local variants = Settings.OreItems[ore.LevelId]
    local removed = {_G.FS.ItemClass.New(id, Settings.FusionCost)}
    for grade = ore.MutationGrade + 1, math.min(ore.MutationGrade + 3, #variants) do
        if not inventory:CanAddItems({_G.FS.ItemClass.New(variants[grade], Settings.FusionOutput)}, removed) then
            return false
        end
    end
    return true
end

--- 只清理同一请求，迟到的取消不能影响下一轮。
--- @param requestId number 客户端请求编号。
function Comp:CancelFusion(requestId)
    if self._fusion and self._fusion.requestId == requestId then
        self._fusion = nil
    end
end

--- 每种等级和变异对应唯一物品，预选不锁库存。
--- @param id number 选中的矿石道具编号。
--- @param requestId number 客户端请求编号。
function Comp:StartFusion(id, requestId)
    if type(requestId) ~= "number" or requestId % 1 ~= 0 or requestId < 1 then
        return
    end
    if not self._active or os.clock() - self._lastRequest < Settings.RequestCooldown then
        FX.Network:SendMsgToClient(self:GetPlayerId(), "S2C_FusionStarted", requestId, false)
        return
    end
    self._lastRequest = os.clock()
    local item = type(id) == "number" and _G.ItemConfig.Data[id]
    local humanoid = self:GetFusionHumanoid()
    if not humanoid or not item or item.Type ~= "Ore"
        or item.KVTable.MutationGrade >= #Settings.OreItems[item.KVTable.LevelId]
        or not self:CanFitFusion(id) then
        FX.Network:SendMsgToClient(self:GetPlayerId(), "S2C_FusionStarted", requestId, false)
        return
    end

    local token = HttpService:GenerateGUID(false)
    local start = workspace:GetServerTimeNow()
    -- 新请求替换未结算的旧凭证，即使取消消息被限流也能重新开始。
    self._fusion = {requestId = requestId, token = token, start = start, id = id, humanoid = humanoid}
    FX.Network:SendMsgToClient(self:GetPlayerId(), "S2C_FusionStarted", requestId, token, start)
end

--- 每轮只接受一次确认，失效帧不抽奖也不扣矿。
--- @param token string 本轮凭证。
--- @param at number 玩家定格帧。
function Comp:FinishFusion(token, at)
    local round = self._fusion
    if not round or token ~= round.token then
        return
    end
    self._fusion = nil
    local now = workspace:GetServerTimeNow()
    -- 以单程延迟估计显示帧，抖动余量不超过半个中心区的通过时间。
    local rows = _G.GameConfig.OreFusionData
    local jitter = Settings.FusionDuration * rows[#rows].Radius / 100
    local ping = math.min(self:GetPlayerNode():GetNetworkPing(), 0.5)
    if not (type(at) == "number" and at >= round.start and at <= now + 0.03
        and math.abs(now - at - ping) <= jitter and self:GetFusionHumanoid() == round.humanoid
        and self:CanFitFusion(round.id)) then
        FX.Network:SendMsgToClient(self:GetPlayerId(), "S2C_FusionResult", token, false, false)
        return
    end

    local rating = Settings.GetFusionRating(round.start, at)
    local ore = _G.ItemConfig.Data[round.id].KVTable
    local roll = self._smeltRandom:NextNumber() * (rating.PlusOne + rating.PlusTwo + rating.PlusThree)
    local steps = if roll < rating.PlusOne then 1 elseif roll < rating.PlusOne + rating.PlusTwo then 2 else 3
    local grade = math.min(ore.MutationGrade + steps, #Settings.OreItems[ore.LevelId])
    local result = Settings.OreItems[ore.LevelId][grade]
    local inventory = self:RequireComponent("FSInventoryComp")
    local reward = self:RequireComponent("FSRewardComp")
    local items = {{Type = "Item", ItemId = result, Count = Settings.FusionOutput}}
    local success = self:GetPlayerObject():RunDataTransaction(function()
        return inventory:RemoveItemById(round.id, Settings.FusionCost)
            and reward:CanAddRewards(items) and reward:AddRewards(items)
    end)
    FX.Network:SendMsgToClient(self:GetPlayerId(), "S2C_FusionResult", token, rating.Id, success and result or false)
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
    local capacity = Workshop.GetLevel(self:GetTableView(Fields.UpgradeWorkshop).carry)
    if #self._ores >= capacity then
        self:GetPlayerObject():ShowLocalizedTips(TranslationTexts.CarryFull)
        return false
    end
    local player = self:GetPlayerObject()
    local item = {Type = "Item", ItemId = Settings.OreItems[grade][rockId], Count = 1}
    local items = {item}
    for _, ore in ipairs(self._ores) do
        table.insert(items, ore.Item)
    end
    if not player:RequireComponent("FSRewardComp"):CanAddRewards(items) then
        player:ShowLocalizedTips(TranslationTexts.BackpackFull)
        return false
    end
    table.insert(self._ores, {Grade = grade, RockId = rockId, Remaining = remaining, Item = item})
    if #self._ores == 1 then
        self:SetNumber(Fields.CarriedOreRockId, rockId)
        self:SetNumber(Fields.CarriedOreGrade, grade)
    end
    local analytics = self:RequireComponent("SAnalyticsComp")
    analytics:MiningAction("Pickup")
    if _G.GameConfig.MiningRockData[rockId].MutationId ~= "Normal" then
        analytics:Record("MutationPickup", "Mutation")
    end
    self:UpdateCarriedOre()
    return true
end

--- 死亡或最后一块矿石离手时结束本次搬运，离服后不再写玩家数据。
function Comp:ClearCarriedOre()
    self._oreCarrier = nil
    if self._oreDeathConnection then
        self._oreDeathConnection:Disconnect()
        self._oreDeathConnection = nil
    end
    if self._active then
        self:GetPlayerNode():SetAttribute("CarryingOreOutsideCamp", nil)
        self:SetNumber(Fields.CarriedOreGrade, 0)
        self:SetNumber(Fields.CarriedOreRockId, 0)
    end
    for _, ore in ipairs(self._ores) do
        if ore.Visual then
            ore.Visual:Destroy()
        end
    end
    table.clear(self._ores)
    self._bagFullTip = nil
end

--- 守卫命中时一次性移交当前角色的全部搬运矿石，不受手动放下冷却影响。
--- @param humanoid Humanoid 守卫实际命中的角色控制器。
--- @return table? 本次掉落的矿石列表，包含原矿层、变异和剩余时间。
function Comp:TakeGuardDrops(humanoid)
    if not self._active or self._oreCarrier ~= humanoid or #self._ores == 0 then
        return nil
    end
    local ores = table.clone(self._ores)
    self:ClearCarriedOre()
    return ores
end

--- 按原矿种移除已交付或放下的单块矿石，旧引导和放下按钮始终对应队首。
--- @param index number 携带列表中的位置。
function Comp:RemoveOre(index)
    local ore = table.remove(self._ores, index)
    if ore.Visual then
        ore.Visual:Destroy()
    end
    local first = self._ores[1]
    if not first then
        self:ClearCarriedOre()
    elseif index == 1 then
        self:SetNumber(Fields.CarriedOreRockId, first.RockId)
        self:SetNumber(Fields.CarriedOreGrade, first.Grade)
    end
end

--- 校验本次搬运的外观，避免延迟或重复请求放下后来拾取的矿石。
--- @param visual any 客户端点击时看到的矿石模型。
--- @return Vector3? 可放下时返回脚下的地面位置。
--- @return number? 原矿区编号。
--- @return number? 原矿种编号。
--- @return number? 继续计时的剩余秒数。
function Comp:DropCarriedOre(visual)
    local ore = self._ores[1]
    if not self._active or not visual or not ore or visual ~= ore.Visual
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
    self:RemoveOre(1)
    self:UpdateCarriedOre()
    return position, ore.Grade, ore.RockId, ore.Remaining
end

--- 抵达安全区后把原矿种交付入包，背包已满时保留本次会话的搬运状态。
function Comp:UpdateCarriedOre()
    if #self._ores == 0 then
        return
    end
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
    -- 进站即结束追逐音乐，首次接送和背包已满时交付可能晚于进站。
    local inSafeZone = _G.SMiningManager:IsInSafeZone(humanoid.RootPart.Position)
    self:GetPlayerNode():SetAttribute("CarryingOreOutsideCamp", not inSafeZone)
    local seat = humanoid.SeatPart
    if seat and seat:GetAttribute("TutorialReturn") then
        return
    end
    if inSafeZone then
        local reward = player:RequireComponent("FSRewardComp")
        -- 即使某种矿石需要新格子，其他矿种仍可能堆叠进背包。
        for index = #self._ores, 1, -1 do
            local items = {self._ores[index].Item}
            if reward:CanAddRewards(items) and player:RunDataTransaction(function()
                return reward:AddRewards(items)
            end) then
                self:RemoveOre(index)
                self:RequireComponent("SAnalyticsComp"):MiningAction("Ore")
            end
        end
        if #self._ores == 0 then
            return
        elseif not self._bagFullTip then
            self._bagFullTip = true
            local progress = self:GetTableView(Fields.TutorialProgress)
            if progress.Hidden or progress.Reached["11"] then
                player:ShowLocalizedTips(TranslationTexts.BackpackFull)
            end
        end
    else
        self._bagFullTip = nil
    end
    for index, ore in ipairs(self._ores) do
        local angle = (index - 1) * 2 * math.pi / #self._ores
        local name = index == 1 and "CarriedOre" or "ExtraCarriedOre"
        if ore.Visual and ore.Visual.Parent == character then
            ore.Visual.Name = name
            ore.Weld:SetAttribute("OrbitAngle", angle)
            continue
        elseif ore.Visual then
            ore.Visual:Destroy()
        end
        local grade, rockId = ore.Grade, ore.RockId
        local crystal = Settings.CreateCarriedOre(grade, rockId)
        crystal:SetAttribute("RockGrade", grade)
        crystal:SetAttribute("MutationId", _G.GameConfig.MiningRockData[rockId].MutationId)
        crystal.Name = name
        local root = crystal.PrimaryPart
        local weld = Instance.new("Weld")
        weld:SetAttribute("OrbitAngle", angle)
        weld.C0 = CFrame.Angles(0, angle, 0) * CFrame.new(3, 0.8, 0)
        crystal:PivotTo(humanoid.RootPart.CFrame * weld.C0)
        weld.Part0, weld.Part1 = humanoid.RootPart, root
        weld:AddTag("CarriedOreOrbit")
        weld.Parent = root
        crystal.Parent = character
        ore.Visual, ore.Weld = crystal, weld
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
    self._fusion = nil
    self._active = false
    self:ClearCarriedOre()
    self._smeltRound = nil
    self._smeltDelivery = nil
end

return Comp
