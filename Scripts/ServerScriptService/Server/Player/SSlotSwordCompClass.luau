-- 基地武器：放置、卸下、在线积累和升级由服务端裁定，持久化沿用 BaseData。
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local FX, FS = _G.FX, _G.FS
local FXLoader = FX.Loader
local Fields = _G.PlayerDataConfig
local IncomeRanking = _G.Provider:GetRankingEnum()[1]
local Rules = FXLoader:RequireShared("Scripts.Game.Shared.SwordRules")
local WorkshopRules = FXLoader:RequireShared("Scripts.Game.Shared.UpgradeWorkshopRules")
local GameUtility = FXLoader:RequireShared("Scripts.Game.Shared.GameUtility")
local Text = FX.Text
local TranslationTexts = Text.Define("BaseWeapon", {
    FinishedRequired = "Equip a finished sword before placing it in an empty slot.",
    BackpackFull = "Not enough backpack space to remove this weapon.",
    Placed = "Weapon placed.",
    Replaced = "Weapons swapped.",
    ReplaceFailed = "Could not swap weapons. Check your equipped weapon and try again.",
    Removed = "Weapon returned to your backpack.",
    UpgradeSuccess = "Weapon upgraded to level {level:int}!",
    UpgradeFailed = "Weapon upgrade failed. Please try again.",
    MaxLevel = "This weapon is already at its maximum level.",
    NotEnoughCash = "Not enough cash to upgrade this weapon. You need ${value}.",
})
local WeaponVisual = FXLoader:RequireShared("Scripts.Game.Shared.WeaponVisual")
local MoneyMultiplier = FXLoader:RequireShared("Scripts.Game.Shared.MoneyMultiplierRules")
local Tutorial = FXLoader:RequireShared("Scripts.Game.Shared.TutorialGuideConfig")
local Numerical = FXLoader:RequireShared("Scripts.Game.Configs.NumericalConfig")
local WeaponSteal = FXLoader:Require(script.Parent.Parent, "Service.SWeaponSteal")
local Comp = FX.Class("SSlotSwordCompClass", "FSPlayerCompClass")

--- 持有本次会话的显示与节流；离线收益快照通过独立玩家字段保存。
--- @param owner table 当前服务端玩家对象。
function Comp:Ctor(owner)
    Comp.Super.Ctor(self, owner)
    self._lastUpgrade = -math.huge
    self._lastTransfer = -math.huge
    self._displays, self._prompts = {}, {}
    self._collectRayParams = RaycastParams.new()
    self._collectRayParams.FilterType = Enum.RaycastFilterType.Exclude
    self._collectRayParams.RespectCanCollide = true
end

--- 返回玩家组件协作名称。
--- @return string 槽位剑组件名。
function Comp:GetCompName()
    return "SSlotSwordComp"
end

--- 补发已摆放自制武器但未获赠钻石的旧档，发钻和去重记录必须一起提交。
function Comp:RestoreWelcomeDiamonds()
    local progress = self:GetTableView(Fields.TutorialProgress)
    if progress.WelcomeDiamonds then
        return
    end
    -- 早期单领发钻只写第 8 步。Collected 与 WelcomeDiamonds 同版引入，
    -- 两者中只有收款记录的玩家，曾在奖励改为摆放触发后单领过金币。
    if progress.Reached["8"] and not progress.Collected then
        return
    end
    if not (progress.Reached["7"] or progress.PlacedSelfMade or progress.FirstCollection) then
        return
    end
    local amount = Numerical.initialDiamonds
    local reward = self:RequireComponent("FSRewardComp")
    self:GetPlayerObject():RunDiamondTransaction("Onboarding", "FirstPlacement", function()
        return reward:AddRewards({{Type = "Money", Currency = "Diamonds", Count = amount}})
            and self:SetTableFields(Fields.TutorialProgress, {WelcomeDiamonds = amount})
    end)
end

--- 登录时核对迎新奖励、结算离线收益并按存档同步现有槽位。
function Comp:OnPlayerLogin()
    self:RestoreWelcomeDiamonds()
    self._friendBonus = self:ReadFriendBonus()
    self._active = true
    local offline = self:GetTable(Fields.OfflineIncome)
    local now = os.time()
    if offline.Timestamp > 0 then
        local actualSeconds = math.max(now - offline.Timestamp, 0)
        local earnedSeconds = math.min(actualSeconds, _G.GameConfig.CommonConfig.OfflineMaxSeconds)
        local amount = offline.Rate * earnedSeconds * Numerical.offlineIncomeRate
        if amount > 0 then
            if offline.Pending <= 0 then
                offline.PendingActualSeconds = actualSeconds
                offline.PendingEarnedSeconds = earnedSeconds
            else
                offline.PendingActualSeconds += actualSeconds
                offline.PendingEarnedSeconds += earnedSeconds
            end
            offline.Pending += amount
        end
    end
    offline.Timestamp = now
    self:SetTable(Fields.OfflineIncome, offline)
    self:WatchDataChanged(Fields.BaseId, function()
        self:RefreshSlots()
    end)
    self:WatchDataChanged(Fields.BaseData, function()
        self:RefreshSlots()
    end)
    self:WatchDataChanged(Fields.UpgradeWorkshop, function()
        self:Publish()
    end)
    self:WatchDataChanged(Fields.PaidMultiplierTier, function()
        self:Publish()
    end)
    self:SnapshotIncome()
    self:TrackConnection(RunService.Heartbeat:Connect(function()
        self:UpdateCollectContact()
    end))
end

--- 为现有牌子和绿区创建透明展示锚点，不修改地图编辑器管理的实例。
--- @param source BasePart 已核对的地图显示面。
--- @param name string 运行时锚点名称。
--- @param display Model 本槽位的运行时容器。
--- @return Part 本组件拥有的透明锚点。
function Comp:CreateAnchor(source, name, display)
    local part = Instance.new("Part")
    part.Name, part.Size, part.CFrame = name, source.Size, source.CFrame
    part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = true, false, false, false
    part.Transparency = 1
    if name == "CollectArea" then
        local target = Instance.new("ObjectValue")
        target.Name, target.Value = "AnimationTarget", source
        target.Parent = part
    end
    part.Parent = display
    return part
end

--- 克隆成品剑外观和变异光环，并发布基地、槽位、收益和升级属性。
--- @param slotId number 已解锁且放有成品剑的槽位编号。
--- @param slot table 管理器持有的场景槽位。
--- @param base table 本次会话的基地。
--- @param floorPart BasePart 当前槽位所在楼层的地板。
function Comp:CreateDisplay(slotId, slot, base, floorPart)
    local standard = FXLoader:Here(slot.Model, "StandardDisplay")
    local top = FXLoader:Here(standard, "DisplayTop")
    local display = Instance.new("Model")
    display.Name = "SlotSword" .. slotId
    display.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
    display:SetAttribute("OwnerUserId", self:GetPlayerId())
    display:SetAttribute("BaseId", base.Id)
    display:SetAttribute("SlotId", slotId)
    local swordData = self:GetSword(slotId)
    display:SetAttribute("PlacementId", swordData.PlacementId)
    display:SetAttribute("MutationId", swordData.MutationId)
    local sword = WeaponVisual.Create(swordData.Quality, 4, swordData.MutationId, swordData.SizePercent)
    sword.Name = "Sword"
    sword.Anchored, sword.CanCollide, sword.CanTouch, sword.CanQuery = true, false, false, false
    WeaponVisual.SetCFrame(sword, top.CFrame * CFrame.new(0, top.Size.Y / 2 + sword.Size.Y / 2 + 0.1, 0))
    sword.Parent = display
    local signPanel, collectPanel = self:CreateSlotPanels(display, top, floorPart)
    local sign = self:CreateAnchor(signPanel, "UpgradeSign", display)
    -- SurfaceGui 按钮依赖可查询面；略微前移，避免原牌子挡住点击射线。
    sign.CanQuery = true
    sign.CFrame *= CFrame.new(0, 0, -0.03)
    local collect = self:CreateAnchor(collectPanel, "CollectArea", display)
    -- 有武器时由 SurfaceGui 绘制完整圆角外观，实体只保留点击和踩踏所需的几何。
    signPanel.Transparency, collectPanel.Transparency = 1, 1
    signPanel.CanQuery = false
    self._displays[slotId] = {Model = display, Sign = sign, Collect = collect, LastIncome = os.clock()}
    display.Parent = base.Runtime
    self:Publish()
    CollectionService:AddTag(display, "SlotSwordDisplay")
end

--- 只处理已配置的成品武器，剑胚不能产生基地收益。
--- @param slotId number 服务端槽位编号。
--- @return table? 当前槽位的成品剑存档副本。
function Comp:GetSword(slotId)
    local sword = self:GetTable(Fields.BaseData).SlotData[tostring(slotId)]
    if sword and sword.ItemId == Rules.ItemId then
        return sword
    end
    return nil
end

--- 将目标绑定到武器本次入槽的标识。
--- @param slotId number 服务端校验过的槽位编号。
--- @return table? 当前有效的武器副本。
--- @return string? 本次入槽标识。
--- @return BasePart? 供买家作服务端距离校验的锚点。
function Comp:GetWeaponTarget(slotId)
    local view = self._active and self._displays[slotId]
    local sword = view and self:GetSword(slotId)
    if not Rules.IsValid(sword) then
        return nil
    end
    return sword, sword.PlacementId, view.Sign
end

--- 以所在楼层地板顶面定位交互板，展台变矮时也不会把板子埋进地板。
--- @param parent Model 本组件创建的武器展示容器，取走武器时一并回收板子。
--- @param top BasePart 原展台顶面，仅用来计算朝向和位置。
--- @param floorPart BasePart 本槽位所在楼层的地板，不能使用底层地板替代上层。
--- @return Part 升级牌显示面。
--- @return Part 领取板碰撞面。
function Comp:CreateSlotPanels(parent, top, floorPart)
    local floorY = floorPart.Position.Y + floorPart.Size.Y / 2
    local sign = Instance.new("Part")
    sign.Name = "UpgradePanel"
    sign.Size = Vector3.new(5.1, 1.7, 0.12)
    local signPosition = top.CFrame:PointToWorldSpace(Vector3.new(0, 0, -top.Size.Z / 2 - 0.85))
    sign.CFrame = CFrame.new(signPosition.X, floorY + 1.16, signPosition.Z)
        * top.CFrame.Rotation * CFrame.Angles(math.rad(40), 0, 0)
    sign.Anchored, sign.CanCollide, sign.CanTouch, sign.CanQuery = true, false, false, true
    sign.Material = Enum.Material.SmoothPlastic
    sign.Color = Color3.fromRGB(255, 185, 40)
    sign.CastShadow = false
    sign.Parent = parent
    local collect = Instance.new("Part")
    collect.Name = "CollectPanel"
    collect.Size = Vector3.new(6.4, 0.2, 3.2)
    -- 固定靠近升级牌的边缘，增加的踩踏深度全部延伸到过道一侧。
    local collectOffset = top.Size.Z / 2 + 1.625 + collect.Size.Z / 2
    local collectPosition = top.CFrame:PointToWorldSpace(Vector3.new(0, 0, -collectOffset))
    collect.CFrame = CFrame.new(collectPosition.X, floorY + collect.Size.Y / 2 + 0.04, collectPosition.Z)
        * top.CFrame.Rotation
    collect.Anchored, collect.CanCollide, collect.CanTouch, collect.CanQuery = true, true, false, true
    collect.Material = Enum.Material.SmoothPlastic
    collect.Color = Color3.fromRGB(35, 245, 85)
    collect.CastShadow = false
    collect.Parent = parent
    return sign, collect
end

--- 为解锁槽位创建原生范围标记，按基地和槽位与客户端说明按钮归组。
--- @param slotId number 场景槽位编号。
--- @param slot table 已解锁的场景槽位。
--- @param base table 本人的基地会话。
function Comp:CreatePrompt(slotId, slot, base)
    local standard = FXLoader:Here(slot.Model, "StandardDisplay")
    local anchor = Instance.new("Part")
    anchor.Name = "WeaponPoint" .. slotId
    anchor.Anchored, anchor.CanCollide, anchor.CanTouch, anchor.CanQuery = true, false, false, false
    anchor.Size, anchor.Transparency = Vector3.one, 1
    local top = FXLoader:Here(standard, "DisplayTop")
    anchor.CFrame = top.CFrame
    anchor.Parent = base.Runtime
    local prompt = Instance.new("ProximityPrompt")
    prompt.Name = "SlotWeapon"
    prompt.ActionText, prompt.ObjectText, prompt.AutoLocalize = "", "", false
    prompt.Style = Enum.ProximityPromptStyle.Custom
    prompt.Exclusivity = Enum.ProximityPromptExclusivity.AlwaysShow
    prompt.ClickablePrompt = false
    prompt.KeyboardKeyCode, prompt.GamepadKeyCode = Enum.KeyCode.F13, Enum.KeyCode.ButtonL3
    prompt.MaxActivationDistance, prompt.RequiresLineOfSight = 5, false
    prompt:SetAttribute("ScreenInteraction", true)
    prompt:SetAttribute("OwnerUserId", self:GetPlayerId())
    prompt:SetAttribute("BaseId", base.Id)
    prompt:SetAttribute("SlotId", slotId)
    prompt.Parent = anchor
    self._prompts[slotId] = {Prompt = prompt, Anchor = anchor}
    CollectionService:AddTag(prompt, "BaseWeaponPrompt")
end

--- 进度变化时同步所有已解锁槽位的交互与武器，清除已失效楼层的显示。
function Comp:RefreshSlots()
    local base = self:RequireComponent("SBaseComp"):GetBase()
    if not self._active or not base then
        return
    end
    if not self._collectAllDisplay then
        local display = Instance.new("Model")
        display.Name = "BaseCollectAll"
        display.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
        display:SetAttribute("OwnerUserId", self:GetPlayerId())
        display:SetAttribute("CollectAll", true)
        self:CreateAnchor(base.CollectAll, "CollectArea", display)
        display.Parent = base.Runtime
        self._collectAllDisplay = display
        self:Publish()
        CollectionService:AddTag(display, "SlotSwordDisplay")
    end
    local data = self:GetTable(Fields.BaseData)
    for slotId, entry in pairs(self._prompts) do
        if not data.UnlockedSlots[tostring(slotId)] then
            entry.Anchor:Destroy()
            self._prompts[slotId] = nil
        end
    end
    for slotId, view in pairs(self._displays) do
        local sword = data.SlotData[tostring(slotId)]
        -- 替换时槽位不会经历空置，按入槽标识重建外观并重新计时。
        if not data.UnlockedSlots[tostring(slotId)] or not sword or sword.ItemId ~= Rules.ItemId
            or view.Model:GetAttribute("PlacementId") ~= sword.PlacementId then
            view.Model:Destroy()
            self._displays[slotId] = nil
        end
    end
    for floorIndex, floor in pairs(base.Floors) do
        for slotId, slot in pairs(floor.Slots) do
            if data.UnlockedSlots[tostring(slotId)] then
                if not self._prompts[slotId] then
                    self:CreatePrompt(slotId, slot, base)
                end
                if self:GetSword(slotId) and not self._displays[slotId] then
                    self:CreateDisplay(slotId, slot, base, floor.Part)
                end
            end
        end
    end
    self:Publish()
end

--- 空槽摆放只要求角色存活，避免长按结束时的位置同步误差导致摆放失败。
--- @param comp table 本人的武器槽位组件。
--- @return BasePart? 当前活动角色的根节点。
local function GetLivingRoot(comp)
    local player = comp:GetPlayerNode()
    local character = player and player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if not comp._active or not humanoid or humanoid.Health <= 0 then
        return nil
    end
    return humanoid.RootPart
end

--- 空槽和替换共用迎新奖励计划，旧档已单领过自制武器收益时不重复赠送。
--- @param placement table 服务端构造的入槽操作。
--- @param remove table? 替换时先执行的原武器移除操作。
--- @return boolean 入槽和相关奖励是否一起提交成功。
function Comp:CommitPlacement(placement, remove)
    local reward = self:RequireComponent("FSRewardComp")
    local rewards = if remove then {remove, placement} else {placement}
    local progress = self:GetTableView(Fields.TutorialProgress)
    local item = self:GetTableView(Fields.Inventory)[tostring(placement.Grid)]
    if progress.WelcomeDiamonds or progress.Reached["8"] or not item
        or not Tutorial.IsSelfMade(item.extraData, self:GetPlayerId()) then
        return reward:AddRewards(rewards)
    end
    placement.WelcomeDiamonds = Numerical.initialDiamonds
    table.insert(rewards, {Type = "Money", Currency = "Diamonds", Count = placement.WelcomeDiamonds})
    return self:GetPlayerObject():RunDiamondTransaction("Onboarding", "FirstPlacement", function()
        return reward:AddRewards(rewards)
    end)
end

--- 本人空槽摆放不复查距离，收回和替换仍须靠近剑台。
--- @param slotId number 本人基地的目标槽位。
--- @param hadSword boolean 玩家执行操作时目标槽位是否已有武器。
--- @param placementId string? 玩家看到的入槽标识，空槽时为 nil。
--- @param heldId string? 仅替换时传入点击时的手持武器标识。
function Comp:Transfer(slotId, hadSword, placementId, heldId)
    local entry = self._prompts[slotId]
    if not entry or os.clock() - self._lastTransfer < 0.5 then
        return
    end
    local sword = self:GetSword(slotId)
    if (sword ~= nil) ~= hadSword or (sword and sword.PlacementId or nil) ~= placementId then
        return
    end
    if sword then
        if not self:IsNear(entry.Anchor, 6, entry.Prompt.MaxActivationDistance) then
            return
        end
    elseif not GetLivingRoot(self) then
        return
    end
    self._lastTransfer = os.clock()
    self:Accrue()
    sword = self:GetSword(slotId)
    if sword then
        local traits = Rules.GetTraits(sword)
        if not traits then
            return
        end
        traits.Level, traits.StoredMoney = sword.Level, sword.StoredMoney
        traits.Locked = sword.Locked == true or nil
        local remove = {Type = "SlotSwordRemove", SlotId = slotId, Level = sword.Level, StoredMoney = sword.StoredMoney}
        if heldId then
            local inventory = self:RequireComponent("FSInventoryComp")
            local grid = inventory:GetEquippedGrid()
            local humanoid = self:GetPlayerNode().Character:FindFirstChildOfClass("Humanoid")
            local success = grid and Rules.IsValid(sword) and self:CommitPlacement({
                Type = "SlotSwordPlace", SlotId = slotId, Grid = grid, HeldId = heldId, ReturnSword = traits,
            }, remove)
            if success then
                inventory:EquipReceivedItem(sword.ItemId, humanoid, "WeaponId", sword.WeaponId)
            end
            self:GetPlayerObject():ShowLocalizedTips(success and TranslationTexts.Replaced or TranslationTexts.ReplaceFailed)
            return
        end
        local reward = self:RequireComponent("FSRewardComp")
        local success = reward:AddRewards({remove, {Type = "Item", ItemId = sword.ItemId, Count = 1, ExtraData = traits}})
        self:GetPlayerObject():ShowLocalizedTips(success and TranslationTexts.Removed or TranslationTexts.BackpackFull)
    else
        local grid = self:RequireComponent("FSInventoryComp"):GetEquippedGrid()
        local success = grid and self:CommitPlacement({Type = "SlotSwordPlace", SlotId = slotId, Grid = grid})
        local target = self:GetTableView(Fields.Guide).target
        if not success or target.type ~= "Place" then
            self:GetPlayerObject():ShowLocalizedTips(success and TranslationTexts.Placed or TranslationTexts.FinishedRequired)
        end
    end
end

--- 平时按完整在线秒结算；发现好友倍率变化时按旧倍率结清到本次观察时刻。
function Comp:Accrue()
    if not self._active then
        return
    end
    local now = os.clock()
    local nextFriendBonus = self:ReadFriendBonus()
    local friendBonusChanged = nextFriendBonus ~= self._friendBonus
    local data = self:GetTable(Fields.BaseData)
    local incomeMultiplier = self:GetOnlineIncomeMultiplier()
    local changed = false
    for slotId, view in pairs(self._displays) do
        local elapsed = now - view.LastIncome
        local seconds = if friendBonusChanged then elapsed else math.floor(elapsed)
        local sword = data.SlotData[tostring(slotId)]
        if seconds > 0 and sword and sword.ItemId == Rules.ItemId then
            view.LastIncome += seconds
            sword.StoredMoney += Rules.GetIncome(sword) * incomeMultiplier * seconds
            changed = true
        end
    end
    self._friendBonus = nextFriendBonus
    if changed then
        self:SetTable(Fields.BaseData, data)
    end
end

--- 按实际根节点距离判定，不能靠客户端提交位置或替其他玩家触发。
--- @param part BasePart 服务端持有的交互锚点。
--- @param horizontalMargin number 交互面的水平扩展距离。
--- @param radius number? 场景交互额外要求的球形距离。
--- @return boolean 本人存活角色是否靠近该面。
function Comp:IsNear(part, horizontalMargin, radius)
    local root = GetLivingRoot(self)
    if not part or not root then
        return false
    end
    local offset = part.CFrame:PointToObjectSpace(root.Position)
    return math.abs(offset.X) <= part.Size.X / 2 + horizontalMargin
        and math.abs(offset.Z) <= part.Size.Z / 2 + horizontalMargin
        and math.abs(offset.Y) <= 5
        and (radius == nil or offset.Magnitude <= radius)
end

--- 踩绿键仅结算槽位金币并记录实际领取。
--- @param slotId number 当前检查的收益槽位。
function Comp:Collect(slotId)
    local sword = self:GetSword(slotId)
    local view = self._displays[slotId]
    if not sword or not view or sword.StoredMoney <= 0 or not self:IsNear(view.Collect, 2) then
        return
    end
    local rewards = {
        {Type = "SlotSwordCollect", SlotId = slotId, Amount = sword.StoredMoney, Individual = true},
        {Type = "Money", Currency = "Money", Count = sword.StoredMoney},
    }
    local success = self:RequireComponent("FSRewardComp"):AddRewards(rewards)
    if success then
        view.Model:SetAttribute("CollectSequence", (view.Model:GetAttribute("CollectSequence") or 0) + 1)
    end
end

--- 汇总本人所有楼层的待领在线收益，供基地领取区和特权领取共用。
--- @return table, number 清零各槽位并发放金币的奖励计划，以及金币总额。
function Comp:BuildCollectAllRewards()
    local rewards, total = {}, 0
    local data = self:GetTable(Fields.BaseData)
    for slotId, sword in pairs(data.SlotData) do
        if sword.ItemId == Rules.ItemId and sword.StoredMoney > 0 then
            table.insert(rewards, {Type = "SlotSwordCollect", SlotId = slotId, Amount = sword.StoredMoney})
            total += sword.StoredMoney
        end
    end
    if total > 0 then
        table.insert(rewards, {Type = "Money", Currency = "Money", Count = total})
    end
    return rewards, total
end

--- 永久解锁后，本人踩入基地绿块才能免费领取所有楼层的累计收益。
function Comp:CollectAll()
    if not self:GetFlag(Fields.CollectAllIncomeUnlocked) then
        return
    end
    local base = self:RequireComponent("SBaseComp"):GetBase()
    if not base or not self:IsNear(base.CollectAll, 0) then
        return
    end
    local rewards, total = self:BuildCollectAllRewards()
    if total > 0 then
        local success = self:RequireComponent("FSRewardComp"):AddRewards(rewards)
        if success then
            local display = self._collectAllDisplay
            display:SetAttribute("CollectSequence", (display:GetAttribute("CollectSequence") or 0) + 1)
        end
    end
end

--- 取得附近最近一把已放置剑的正常价格，供 GM 补齐这次升级所需金币。
--- @return number? 可升级剑的原价。
function Comp:GetNearbyUpgradePrice()
    local closestDistance = math.huge
    local price
    for slotId, display in pairs(self._displays) do
        if self:IsNear(display.Sign, 6) then
            local sword = self:GetSword(slotId)
            if Rules.IsValid(sword) and Rules.GetUpgradePrice(sword.Level + 1, sword.Quality) < math.huge then
                local position = self:GetPlayerNode().Character:GetPivot().Position
                local distance = (display.Sign.Position - position).Magnitude
                if distance < closestDistance then
                    closestDistance = distance
                    price = Rules.GetUpgradePrice(sword.Level, sword.Quality)
                end
            end
        end
    end
    return price
end

--- 校验单级或十级升级费用并原子提交，达成引导里程碑时使用成功反馈。
--- @param slotId any 客户端请求的槽位编号。
--- @param upgradeCount number 服务端协议限定的升级级数，允许1级或最多10级。
--- @param placementId any 发起升级时的入槽标识，避免替换后旧请求扣费。
function Comp:Upgrade(slotId, upgradeCount, placementId)
    if type(slotId) ~= "number" or slotId % 1 ~= 0 or type(placementId) ~= "string" then
        return
    end
    if upgradeCount ~= 1 and upgradeCount ~= 10 then
        return
    end
    local view = self._active and self._displays[slotId]
    if not view or view.Model:GetAttribute("PlacementId") ~= placementId or os.clock() - self._lastUpgrade < 0.4 then
        return
    end
    local playerNode = self:GetPlayerNode()
    local character = playerNode and playerNode.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if not humanoid or not humanoid.RootPart or humanoid.Health <= 0 then
        return
    end
    self._lastUpgrade = os.clock()
    self:Accrue()
    local sword = self:GetSword(slotId)
    if not sword or sword.PlacementId ~= placementId then
        return
    end
    local player = self:GetPlayerObject()
    if not Rules.IsValid(sword) then
        player:ShowLocalizedTips(TranslationTexts.UpgradeFailed)
        return
    end
    local targetLevel, total = Rules.GetUpgradeTarget(sword.Level, sword.Quality, upgradeCount)
    if targetLevel == sword.Level then
        player:ShowLocalizedTips(TranslationTexts.MaxLevel)
        return
    end
    local balance = self:GetNumber(Fields.Money)
    if playerNode:GetAttribute("GMFreeUpgrades") == true then
        total = 0
    end
    if total > balance then
        player:ShowLocalizedTips(TranslationTexts.NotEnoughCash,
            {value = GameUtility.NumberToText(total)})
        return
    end
    local costs = if total > 0 then {{Type = "Money", Currency = "Money", Count = total}} else {}
    local before = self:GetTableView(Fields.TutorialProgress)
    local firstUpgrade = not Tutorial.HasUpgraded(before)
    local multiplier = self:GetOnlineIncomeMultiplier()
    local incomeBefore = Rules.GetIncome(sword) * multiplier
    local upgraded = table.clone(sword)
    upgraded.Level = targetLevel
    local success = self:RequireComponent("FSRewardComp"):ExchangeRewards(costs,
        {{Type = "SlotSwordUpgrade", SlotId = slotId, ExpectedLevel = sword.Level, TargetLevel = targetLevel,
            IncomeBefore = incomeBefore, IncomeAfter = Rules.GetIncome(upgraded) * multiplier}})
    if success then
        self:Publish()
        local progress = self:GetTableView(Fields.TutorialProgress)
        local guideFeedback = not progress.Hidden and firstUpgrade and Tutorial.HasUpgraded(progress)
            and not progress.Reached["11"]
        if not guideFeedback then
            player:ShowLocalizedTips(TranslationTexts.UpgradeSuccess, {level = targetLevel})
        end
    else
        player:ShowLocalizedTips(TranslationTexts.UpgradeFailed)
    end
end

--- 发布公开展示值；离服结算触发数据通知时仍从公开副本读取倍率，不依赖已失效的 View。
function Comp:Publish()
    local incomeMultiplier = self:GetOnlineIncomeMultiplier()
    if self._collectAllDisplay then
        local total = 0
        for slotId, sword in pairs(self:GetTable(Fields.BaseData).SlotData) do
            if sword.ItemId == Rules.ItemId then
                total += sword.StoredMoney
            end
        end
        self._collectAllDisplay:SetAttribute("StoredMoney", total)
    end
    for slotId, view in pairs(self._displays) do
        local sword = self:GetSword(slotId)
        local display = view.Model
        display:SetAttribute("HasSword", sword ~= nil)
        if sword then
            local targetLevel, upgradeTenPrice = Rules.GetUpgradeTarget(sword.Level, sword.Quality, 10)
            display:SetAttribute("PlacementId", sword.PlacementId)
            display:SetAttribute("Locked", sword.Locked == true)
            display:SetAttribute("Level", sword.Level)
            display:SetAttribute("Income", Rules.GetIncome(sword) * incomeMultiplier)
            display:SetAttribute("UpgradePrice", Rules.GetUpgradePrice(sword.Level, sword.Quality))
            display:SetAttribute("UpgradeTenPrice", if targetLevel > sword.Level then upgradeTenPrice else nil)
            display:SetAttribute("StoredMoney", sword.StoredMoney)
            display:SetAttribute("Quality", sword.Quality)
        end
    end
end

--- 付费档位表示最终倍率，历史档位不重复连乘。
--- @return number 当前有效付费金币倍率。
function Comp:GetPaidMultiplier()
    return MoneyMultiplier.GetMultiplier(self:GetNumber(Fields.PaidMultiplierTier))
end

--- @return number 服务端当前已验证的同服好友加成。
function Comp:ReadFriendBonus()
    local friendCount = FS.FriendService:GetFriendCountInRoom(self:GetPlayerId())
    return MoneyMultiplier.GetFriendBonus(friendCount)
end

--- 跟随 Y1 把好友加成加到付费倍率上；离线快照仍使用原有倍率。
--- @return number 最近一次结算区间的在线收益倍率。
function Comp:GetOnlineIncomeMultiplier()
    return WorkshopRules.GetMultiplier(self:GetTable(Fields.UpgradeWorkshop).income)
        * (self:GetPaidMultiplier() + self._friendBonus)
end

--- 写入离线收益快照；暂存武器时与槽位同档提交，避免重登按已移除武器发放收益。
--- @return boolean 快照是否写入本会话。
--- @return number 当前基地秒收益。
function Comp:WriteIncomeSnapshot()
    local rate = 0
    local data = self:GetTable(Fields.BaseData)
    for slotId, sword in pairs(data.SlotData) do
        if data.UnlockedSlots[slotId] and Rules.IsValid(sword) then
            rate += Rules.GetIncome(sword)
        end
    end
    rate *= WorkshopRules.GetMultiplier(self:GetTable(Fields.UpgradeWorkshop).income) * self:GetPaidMultiplier()
    local offline = self:GetTable(Fields.OfflineIncome)
    offline.Timestamp, offline.Rate = os.time(), rate
    return self:SetTable(Fields.OfflineIncome, offline), rate
end

--- 保存基地秒收益，并将同一数值用于当月最高秒收益。
function Comp:SnapshotIncome()
    local saved, rate = self:WriteIncomeSnapshot()
    if not saved then
        return
    end
    local ranking = FS.RankingManager:GetRanking(IncomeRanking)
    ranking:EnsureCurrentPeriod()
    if rate > (ranking:GetPlayerScore(self:GetPlayerId()) or IncomeRanking.DefaultValue) then
        self:UpdateRankingScore(IncomeRanking, rate)
    end
end

--- 仅未决交易需要后端访问；每个会话只运行一个恢复任务。
function Comp:ResumeWeaponSteal()
    if self._stealWorker or os.clock() < (self._nextStealPoll or 0) then
        return
    end
    local player = self:GetPlayerObject()
    local session = FS.PlayerKVDataManager:GetSessionToken(self:GetPlayerId())
    if not session then
        return
    end
    local data = self:GetTableView(Fields.WeaponSteal)
    if not data.Purchase and not data.Escrow then
        return
    end
    self._stealWorker = true
    self._nextStealPoll = os.clock() + 5
    task.defer(function()
        local ok, err = pcall(WeaponSteal.Resume, player, session)
        self._stealWorker = nil
        if not ok then
            warn("[WeaponSteal] Recovery will retry", err)
        end
    end)
end

--- 每个物理帧检查实际脚下碰撞面，每次踩入领取一次。
function Comp:UpdateCollectContact()
    if not self._active then
        return
    end
    local player = self:GetPlayerNode()
    local character = player and player.Character
    local params = self._collectRayParams
    if character ~= self._collectCharacter then
        params.FilterDescendantsInstances = if character then {character} else {}
    end
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = humanoid and humanoid.RootPart
    local contact
    if root and humanoid.Health > 0 and not humanoid.Sit and humanoid.FloorMaterial ~= Enum.Material.Air then
        local length = humanoid.HipHeight + root.Size.Y / 2 + 1
        if humanoid.RigType == Enum.HumanoidRigType.R6 then
            length += 2
        end
        local hit = workspace:Raycast(root.Position, Vector3.new(0, -length, 0), params)
        contact = hit and hit.Instance
    end
    if self._collectCharacter == character and self._collectContact == contact then
        return
    end
    self._collectCharacter, self._collectContact = character, contact
    if not contact then
        return
    end
    local base = self:RequireComponent("SBaseComp"):GetBase()
    if base and contact == base.CollectAll then
        self:Accrue()
        self:CollectAll()
        return
    end
    for slotId, view in pairs(self._displays) do
        local target = view.Collect:FindFirstChild("AnimationTarget")
        if target and target.Value == contact then
            self:Accrue()
            self:Collect(slotId)
            return
        end
    end
end

--- 复用框架每秒更新积累收益和离线快照，领取由踩入检测单独触发。
--- @param serverTime number 框架秒更新时戳，在线间隔使用单调时钟计算。
function Comp:OnUpdate(serverTime)
    if self._active then
        self:Accrue()
        self:RefreshSlots()
        self:SnapshotIncome()
        self:ResumeWeaponSteal()
    end
end

--- 离服结算最后完整在线秒并清理本组件的展示，未领金额仍由框架保存。
function Comp:OnPlayerLogout()
    if not self._active then
        return
    end
    self:Accrue()
    self:SnapshotIncome()
    self._active = false
    self._collectContact, self._collectCharacter = nil, nil
    if self._collectAllDisplay then
        self._collectAllDisplay:Destroy()
        self._collectAllDisplay = nil
    end
    for slotId, view in pairs(self._displays) do
        view.Model:Destroy()
    end
    for slotId, entry in pairs(self._prompts) do
        entry.Anchor:Destroy()
    end
    table.clear(self._displays)
    table.clear(self._prompts)
end

--- 覆盖非正常销毁路径，基类负责释放数据订阅。
function Comp:Dtor()
    self:OnPlayerLogout()
    Comp.Super.Dtor(self)
end

return Comp
