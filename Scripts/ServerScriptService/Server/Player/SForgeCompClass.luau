-- 玩家锻造区会话：校验距离与角色，持有一个台位，并在死亡或离服时释放。
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local FX = _G.FX
local Fields = _G.PlayerDataConfig
local Settings = FX.Loader:RequireShared("Scripts.Game.Shared.ForgeSettings")
local Numerical = FX.Loader:RequireShared("Scripts.Game.Configs.NumericalConfig")
local Rules = FX.Loader:RequireShared("Scripts.Game.Shared.SwordRules")
local WorkshopRules = FX.Loader:RequireShared("Scripts.Game.Shared.UpgradeWorkshopRules")
local Text = FX.Text
local TranslationTexts = Text.Define("FinishSword", {
    Success = "Forged weapon added to your backpack.",
    Failed = "Couldn't collect your weapon. Check your backpack space and try again.",
    StationTooFar = "Move closer to a forge to start forging.",
    NeedBlank = "Equip a mold before using the forge.",
})
local Comp = FX.Class("SForgeCompClass", "FSPlayerCompClass")

-- 抽奖编号从 1 开始，首项对应配置的最小品质偏移。
local luckyOffsetWeights = {}
for offset = Numerical.luckyForgeMinQualityOffset, Numerical.luckyForgeMaxQualityOffset do
    table.insert(luckyOffsetWeights, FX.CurveSampler:SampleCurve(Numerical.luckyForgeOffsetWeightCurve, offset))
end

--- 每次登录重新分配会话，不将台位写入存档。
--- @param owner table 当前服务端玩家对象。
function Comp:Ctor(owner)
    Comp.Super.Ctor(self, owner)
    self._manager = _G.SForgeManager
    self._lastRequest = -math.huge
    self._lastForge = -math.huge
    self._lastRecovery = -math.huge
    self._random = Random.new()
end

--- 敲击与主动出炉共用服务端台位校验，离开台位或失去基地归属时拒绝操作。
--- @return boolean 是否仍有权在当前台位操作。
function Comp:CanUseStation()
    local character, humanoid = self:GetLivingCharacter()
    local station = self._station
    local userId = self:GetPlayerId()
    return character ~= nil and station ~= nil and station.OwnerUserId == userId
        and station.Base.OwnerUserId == userId
        and (humanoid.RootPart.Position - station.Arrival.Position).Magnitude <= 8
end

--- 空台只接收角色实际装备的剑胚，库存消耗和锻造进度一起提交。
--- @return boolean 是否成功将该剑胚放上锻造台。
function Comp:PlaceEquippedBlank()
    local inventory = self:RequireComponent("FSInventoryComp")
    local items = self:GetTable(Fields.Inventory)
    local grid = inventory:GetEquippedGrid()
    local item = grid and items[tostring(grid)]
    local traits = item and item.itemId == Rules.BlankItemId and item.stackCount == 1
        and Rules.GetTraits(item.extraData)
    if not traits then
        return false
    end
    local forgeLevel = WorkshopRules.GetLevel(self:GetTableView(Fields.UpgradeWorkshop).forge)
    local data = {Active = true, Finished = false, MutationId = traits.MutationId,
        blankLuckLevel = traits.blankLuckLevel, SizePercent = traits.SizePercent, forgeLevel = forgeLevel,
        Quality = Rules.StartingQuality, HammerCount = 0}
    data.RoundId = HttpService:GenerateGUID(false)
    data.BlankId = item.extraData.BlankId
    data.MakerUserId = item.extraData.BlankMakerUserId
    local analytics = self:RequireComponent("SAnalyticsComp")
    data.AfterTutorial = analytics:IsComplete()
    data.TutorialFirstWeapon = data.MakerUserId == self:GetPlayerId()
        and not self:GetTableView(Fields.TutorialProgress).Reached["6"] or nil
    items[tostring(grid)] = nil
    local success = self:GetPlayerObject():RunDataTransaction(function()
        return self:SetTable(Fields.Inventory, items) and self:SetTable(Fields.ForgeData, data)
    end)
    if success then
        analytics:ForgeStarted(data)
    end
    return success
end

--- 与 Demo 共用抽样顺序，升品区间内先判幸运再判多重，其后依次为不变、消失和破损。
--- @param data table 待提交的本轮锻造数据。
--- @param probabilities table 界面与服务端共用的单锤概率。
--- @param luckyPercent number 升品区间内幸运一锤占用的百分点。
--- @param roll number 本锤的服务端百分比抽样。
local function ResolveStrikeOutcome(data, probabilities, luckyPercent, roll)
    data.LuckyStrike = (luckyPercent == 100 or roll < luckyPercent) or nil
    if probabilities.success == 100 or roll < probabilities.success then
        if data.LuckyStrike then
            local index = FX.CurveSampler:SampleLotteryPrize(luckyOffsetWeights)
            local offset = Numerical.luckyForgeMinQualityOffset + index - 1
            -- 锻造等级较低时 GM 可从冲档起点触发，零偏移也至少完成一次普通升品。
            data.Quality = math.max(data.Quality + 1, Rules.GetForgeThreshold(data) + offset)
        else
            data.Quality += Rules.GetForgeGain(data, roll, luckyPercent)
        end
        data.Outcome = "Success"
        data.Finished = data.Quality >= Rules.GetForgeQualityCap(data.forgeLevel)
    elseif roll < probabilities.success + probabilities.unchanged then
        data.Outcome = "Unchanged"
    -- 锻造等级较低时将彻底损坏转为保留品质的普通破损，不改变界面概率或其他抽样区间。
    elseif data.forgeLevel >= 3 and roll < probabilities.success + probabilities.unchanged + probabilities.destroy then
        data.Outcome, data.Active, data.Finished = "Destroyed", false, true
        data.RecoveryId = HttpService:GenerateGUID(false)
    else
        data.Outcome, data.Finished = "Broken", true
        data.RecoveryId = HttpService:GenerateGUID(false)
    end
end

--- 只敲台上未完成的武器，品质达到本轮锻造等级对应的上限时自动出炉。
--- @return table? 本锤提交的武器快照；未敲击则不返回结果。
function Comp:ResolveStrike()
    if os.clock() - self._lastForge < Settings.RequestCooldown then
        return
    end
    self._lastForge = os.clock()
    if self:CanUseStation() then
        local data = self:GetTable(Fields.ForgeData)
        if not data.Active or data.Finished then
            return
        end
        local forceLucky = self:GetPlayerNode():GetAttribute("GMLuckyForgeMode") ~= nil
        local guaranteed = ((data.TutorialFirstWeapon or forceLucky) and data.HammerCount == 0)
            or self:GetPlayerNode():GetAttribute("GMGuaranteedForge") == true
        local probabilities = Rules.GetForgeProbabilities(data, guaranteed)
        if not probabilities then
            return
        end
        local luckyPercent = Rules.GetLuckyStrikePercent(data, forceLucky)
        ResolveStrikeOutcome(data, probabilities, luckyPercent, self._random:NextNumber(0, 100))
        data.HammerCount += 1
        if not self:SetTable(Fields.ForgeData, data) then
            return
        end
        if data.TutorialFirstWeapon and data.HammerCount == 1 then
            self:RequireComponent("SAnalyticsComp"):Record("FirstStrike", "FirstStrike")
        end
        self:RequireComponent("SWelfareComp"):AdvanceTask("hammer")
        return data
    end
end

--- 回执仅提交给发起者，附上武器轮次及锤序以排除旧结果。
function Comp:ForgeSword()
    local station = self._station
    if not station then
        return
    end
    local data = self:ResolveStrike()
    if data then
        FX.Network:SendMsgToClient(self:GetPlayerId(), "S2C_ForgeSwordResult", station.Id, true,
            data.Outcome, data.RoundId, data.HammerCount)
        if data.Finished and data.Outcome == "Success" then
            self:FinishSword(true)
        end
    else
        FX.Network:SendMsgToClient(self:GetPlayerId(), "S2C_ForgeSwordResult", station.Id, false, "Rejected")
    end
end

--- 主动关闭即放弃本次彻底损毁的恢复资格，迟到的请求不会影响新一轮锻造。
--- @param failureId any 客户端提供的损毁标识。
function Comp:DismissDestroyedResult(failureId)
    if type(failureId) ~= "string" then
        return
    end
    local data = self:GetTable(Fields.ForgeData)
    if data.Outcome == "Destroyed" and data.RecoveryId == failureId then
        data.RecoveryId, data.DismissedRecoveryId = nil, nil
        self:SetTable(Fields.ForgeData, data)
    end
end

--- 仅恢复当前破损或损毁的剑；扣款和恢复进度一起提交。
--- @param failureId any 客户端看到的损毁标识，不能指定剑、品质或费用。
function Comp:RecoverSword(failureId)
    if type(failureId) ~= "string" or #failureId ~= 36
        or os.clock() - self._lastRecovery < Settings.RequestCooldown or not self:CanUseStation() then
        return
    end
    local data = self:GetTable(Fields.ForgeData)
    if not data.Finished or (data.Outcome ~= "Broken" and data.Outcome ~= "Destroyed")
        or data.RecoveryId ~= failureId or data.DismissedRecoveryId == failureId then
        return
    end
    self._lastRecovery = os.clock()
    if self:GetNumber(Fields.Diamonds) < Settings.RecoveryDiamondCost then
        FX.Network:SendMsgToClient(self:GetPlayerId(), "S2C_ForgeRecoveryInsufficientDiamonds", failureId)
        return
    end
    local rewards = self:RequireComponent("FSRewardComp")
    self:GetPlayerObject():RunDiamondTransaction("ContextualPurchase", "ForgeRecovery", function()
        if not rewards:ConsumeRewards({{Type = "Money", Currency = "Diamonds", Count = Settings.RecoveryDiamondCost}}) then
            return false
        end
        data.RecoveryId = nil
        data.FinishMode, data.DeliveryAttempted = nil, nil
        data.Active, data.Finished, data.Outcome = true, false, "Recovered"
        return self:SetTable(Fields.ForgeData, data)
    end)
end

--- 调试入口沿用自然破损的恢复和主动出炉流程。
--- @return boolean 是否已将进行中的锻造标记为破损。
function Comp:BreakCurrentSword()
    if not self:CanUseStation() then
        return false
    end
    local data = self:GetTable(Fields.ForgeData)
    if not data.Active or data.Finished then
        return false
    end
    data.Outcome = "Broken"
    data.Finished = true
    data.RecoveryId = HttpService:GenerateGUID(false)
    return self:SetTable(Fields.ForgeData, data)
end

--- 主动出炉与离台共用结算，发放失败时锁定品质并保留待领取结果。
--- @param self table 当前玩家的锻造组件。
--- @param data table 本轮尚未交付的锻造数据副本。
--- @param showResult boolean? 是否显示出炉成功或失败的提示。
--- @return boolean 是否成功领取一把成品。
local function DeliverSword(self, data, showResult)
    data.FinishMode = data.FinishMode or (data.Outcome == "Broken" and "Broken"
        or (data.Finished and "MaxQuality" or "Manual"))
    local firstAttempt = not data.DeliveryAttempted
    data.DeliveryAttempted = true
    data.Finished = true
    self:SetTable(Fields.ForgeData, data)
    local player = self:GetPlayerObject()
    local weaponId = HttpService:GenerateGUID(false)
    local success = player:RunDataTransaction(function()
        if not self:RequireComponent("FSRewardComp"):AddRewards({
            {Type = "Item", ItemId = Rules.ItemId, Count = 1,
                ExtraData = {WeaponId = weaponId, MutationId = data.MutationId, blankLuckLevel = data.blankLuckLevel,
                    SizePercent = data.SizePercent,
                    Quality = data.Quality, Level = 1, StoredMoney = 0, MakerUserId = data.MakerUserId,
                    ForgeRoundId = data.RoundId, AfterTutorial = data.AfterTutorial}},
            {Type = "UnlockWeaponCollection", Quality = data.Quality},
        }) then
            return false
        end
        data.Active = false
        data.RecoveryId = nil
        data.Outcome = data.Outcome == "Broken" and "Broken" or "Finished"
        return self:SetTable(Fields.ForgeData, data)
    end)
    if success then
        local character, humanoid = self:GetLivingCharacter()
        if character then
            self:RequireComponent("FSInventoryComp"):EquipReceivedItem(Rules.ItemId, humanoid, "WeaponId", weaponId)
        end
        if data.Outcome == "Broken" then
            self:Release()
        end
    end
    local analytics = self:RequireComponent("SAnalyticsComp")
    local guideFeedback
    if success then
        guideFeedback = analytics:ForgeDelivered(data)
    elseif firstAttempt then
        analytics:Record("WeaponPending", nil, data.FinishMode)
    end
    if showResult and not success then
        analytics:OnUpdate(os.time())
        local target = self:GetTableView(Fields.Guide).target
        guideFeedback = target.type == "Pending" and target.bagFull
    end
    if showResult and not guideFeedback then
        player:ShowLocalizedTips(success and TranslationTexts.Success or TranslationTexts.Failed)
    end
    return success
end

--- 主动出炉必须仍在本人台位范围内。
--- @param showResult boolean? 是否显示出炉成功或失败的提示。
--- @return boolean 是否成功领取一把成品。
function Comp:FinishSword(showResult)
    if not self:CanUseStation() then
        return false
    end
    local data = self:GetTable(Fields.ForgeData)
    return data.Active and DeliverSword(self, data, showResult) or false
end

--- 返回玩家组件协作名。
--- @return string 锻造组件名称。
function Comp:GetCompName()
    return "SForgeComp"
end

--- 握手完成后才接受交互，换角色时释放旧角色的台位。
function Comp:OnPlayerLogin()
    self._active = true
    self:TrackConnection(self:GetPlayerNode().CharacterRemoving:Connect(function()
        self:Release()
    end))
end

--- 只允许当前会话的存活角色发起传送，不等待或复用旧角色节点。
--- @return Model? 当前有效角色。
--- @return Humanoid? 当前存活角色控制器。
function Comp:GetLivingCharacter()
    local player = self:GetPlayerNode()
    local character = player and player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if self._active and humanoid and humanoid.Health > 0 and humanoid.RootPart then
        return character, humanoid
    end
    return nil
end

--- 传送后清除原角色速度，避免高速进入时撞上台面或滑出通道。
--- @param character Model 服务端校验过的当前角色。
--- @param humanoid Humanoid 当前角色控制器。
--- @param target CFrame 服务端固定的目标落点。
function Comp:Teleport(character, humanoid, target)
    humanoid.Sit = false
    character:PivotTo(target)
    humanoid.RootPart.AssemblyLinearVelocity = Vector3.zero
    humanoid.RootPart.AssemblyAngularVelocity = Vector3.zero
end

--- 先确认台位再放入手持模具；已有进度或待修复武器可以直接进入。
function Comp:Enter()
    local character, humanoid = self:GetLivingCharacter()
    if not character or os.clock() - self._lastRequest < Settings.RequestCooldown then
        return
    end
    self._lastRequest = os.clock()
    local data = self:GetTableView(Fields.ForgeData)
    if self._station then
        if not data.Active and self:CanUseStation() and not self:PlaceEquippedBlank() then
            FX.Network:SendMsgToClient(self:GetPlayerId(), "S2C_ForgeSwordResult", self._station.Id, false)
        end
        return
    end
    local position = humanoid.RootPart.Position
    local base = self:RequireComponent("SBaseComp"):GetBase()
    local station = self._manager:GetPersonalStation(base, self:GetPlayerId(), position)
    if not station then
        self:GetPlayerObject():ShowLocalizedTips(TranslationTexts.StationTooFar)
        return
    end
    if data.Outcome == "Destroyed" and data.RecoveryId and data.DismissedRecoveryId == data.RecoveryId then
        self:DismissDestroyedResult(data.RecoveryId)
    end
    if not data.Active and not data.RecoveryId and not self:PlaceEquippedBlank() then
        self:GetPlayerObject():ShowLocalizedTips(TranslationTexts.NeedBlank)
        return
    end
    self._station = station
    self._deathConnection = humanoid.Died:Connect(function()
        self:Release()
    end)
    self:Teleport(character, humanoid, station.Arrival)
    self:SetNumber(Fields.ForgeStation, station.Id)
    -- 只在占用台位期间检查，复用敲击校验的范围，避免短暂越界后又走回时漏判。
    self._rangeConnection = RunService.Heartbeat:Connect(function()
        if not self:CanUseStation() then
            self:Leave()
        end
    end)
end

--- 离台时按当前品质直接出炉，已结算或等待修复的结果不重复处理。
function Comp:Leave()
    local character = self:GetLivingCharacter()
    if not character or not self._station then
        return
    end
    self._lastRequest = os.clock()
    self:Release()
    local data = self:GetTable(Fields.ForgeData)
    if data.Active and not data.Finished then
        DeliverSword(self, data, true)
    end
end

--- 清理本人台位、范围与死亡监听以及同步状态。
function Comp:Release()
    if self._rangeConnection then
        self._rangeConnection:Disconnect()
        self._rangeConnection = nil
    end
    if self._deathConnection then
        self._deathConnection:Disconnect()
        self._deathConnection = nil
    end
    if self._station then
        self._station = nil
        self:SetNumber(Fields.ForgeStation, 0)
    end
end

--- 停止交互并释放台位，不在离服时传送角色。
function Comp:OnPlayerLogout()
    self._active = false
    self:Release()
end

--- 覆盖异常销毁路径，仍由基类清理其余连接。
function Comp:Dtor()
    self:OnPlayerLogout()
    Comp.Super.Dtor(self)
end

return Comp
