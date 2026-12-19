-- 服务端公共矿场：展示同服矿石并结算熔炼。
local FX, FS = _G.FX, _G.FS
local FXLoader = FX.Loader
local Numerical = FXLoader:RequireShared("Scripts.Game.Configs.NumericalConfig")
local Settings = FXLoader:RequireShared("Scripts.Game.Shared.MiningSettings")
local ForgeSettings = FXLoader:RequireShared("Scripts.Game.Shared.ForgeSettings")
local Config = _G.GameConfig.CommonConfig
local Fields = _G.PlayerDataConfig
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local BELT_LAP_TIME = Settings.BeltLapTime
local BELT_SPAWN_INTERVAL = 3.5
local PORTAL_EXIT_TIME = 1.6
local BELT_UPDATE_INTERVAL = 1 / 20
local Text = FX.Text
local TranslationTexts = Text.Define("FurnaceSmelt", {
    Success = "Smelting successful: you received a mold.",
    NeedOre = "You need one ore in your backpack to smelt a mold.",
    NeedOreCount = "Ore required to smelt a mold: {count:int}.",
    EquipOre = "Equip an ore before using the furnace.",
    BackpackFull = "Your backpack is full. Make room for the mold and try again.",
    TooFar = "Move closer to your furnace to smelt the ore.",
    Failed = "Smelting failed. Please try again.",
})
local NeedOreText = if Config.FurnaceOreCost == 1 then TranslationTexts.NeedOre else TranslationTexts.NeedOreCount
local Manager = FX.Class("SMiningManagerClass", "FXObjectBaseClass")

--- 发车位到停车线之间有轨道覆盖，单独判定站台，其余位置按脚下地形区分营地和矿洞。
--- @param position Vector3 玩家根部的服务器位置。
--- @return boolean 玩家是否位于安全区内。
function Manager:IsInSafeZone(position)
    if self._stationDock then
        local offset = self._stationDock:PointToObjectSpace(position)
        if math.abs(offset.X) <= self._stationHalfWidth and offset.Y >= -self._stationBelow
            and offset.Y <= self._stationAbove and offset.Z >= -self._stationFront and offset.Z <= self._stationBack then
            return true
        end
    end
    if not self._camp then
        return false
    end
    local campPosition = self._campBounds:PointToObjectSpace(position)
    local half = self._campSize / 2
    if math.abs(campPosition.X) > half.X or math.abs(campPosition.Z) > half.Z
        or campPosition.Y < -half.Y or campPosition.Y > half.Y + 10 then
        return false
    end
    local ground = workspace:Raycast(position, -Vector3.yAxis * (self._campSize.Y + 10), self._campGroundRay)
    return ground ~= nil and ground.Instance:IsDescendantOf(self._camp)
end

--- 只有安全区内的玩家能使用营地导航，商店落点随橙色柜台移动。
--- @param position Vector3 玩家根部的服务器位置。
--- @param toShop boolean 是否前往货币商店。
--- @return CFrame? 服务端确定的角色落点。
function Manager:GetArrival(position, toShop)
    if self:IsInSafeZone(position) then
        if toShop then
            return self._shopArrival.WorldCFrame
        end
        return self._cartArrival
    end
    return nil
end

--- 返回营地草坪上的公共落点，供矿车撞上炸弹后返回安全区使用。
--- @return CFrame? 角色在营地内的落点。
function Manager:GetSafeZoneReturn()
    return self._campReturn
end

--- 记录三条发车道和返程停车线，初始化营地、矿车落点和熔炼数据。
function Manager:Ctor()
    Manager.Super.Ctor(self)
    assert(Numerical.miningRefreshInterval > 0, "miningRefreshInterval must be positive")
    assert(Numerical.miningSpawnCount > 0 and Numerical.miningSpawnCount % 1 == 0, "Invalid miningSpawnCount")
    local decorations = FXLoader:Workspace("Decorations")
    self._shopArrival = FXLoader:Here(decorations, "MineEntranceStalls.OrangeStall.Countertop.ShopArrival")
    local camp = FXLoader:FindFromWorkspace("BlockMeshs.ground")
    local mine = FXLoader:FindFromWorkspace("BlockMeshs.mine")
    if camp then
        self._camp = camp
        self._campBounds, self._campSize = camp:GetBoundingBox()
        local ray = RaycastParams.new()
        ray.FilterType = Enum.RaycastFilterType.Include
        ray.FilterDescendantsInstances = {camp, mine}
        ray.RespectCanCollide = true
        self._campGroundRay = ray
        local above = self._campBounds.Position + Vector3.yAxis * (self._campSize.Y / 2 + 1)
        local ground = workspace:Raycast(above, -Vector3.yAxis * (self._campSize.Y + 1), ray)
        if ground and ground.Instance:IsDescendantOf(camp) then
            self._campReturn = CFrame.new(ground.Position + Vector3.yAxis * 3.5)
        end
    end
    local centerSeat = FXLoader:Find(decorations, "MineRailRide.Lanes.Lane2.Cart.Seat")
    local rightSeat = FXLoader:Find(decorations, "MineRailRide.Lanes.Lane3.Cart.Seat")
    if centerSeat and rightSeat then
        -- 在矿车开始移动前记录两个车位之间的空地。
        local forward = centerSeat.CFrame.LookVector
        local arrival = (centerSeat.Position + rightSeat.Position) / 2
            - forward * 2.5 + Vector3.yAxis
        self._cartArrival = CFrame.lookAlong(arrival, forward)
        local laneSpacing = (rightSeat.Position - centerSeat.Position).Magnitude
        local cartSize = centerSeat.Parent:GetExtentsSize()
        self._stationDock = centerSeat.CFrame
        self._stationHalfWidth = laneSpacing * 1.5
        self._stationBelow = centerSeat.Size.Z / 2
        self._stationAbove = cartSize.Y + centerSeat.Size.Y
        self._stationBack = cartSize.Z / 2
        self._stationFront = cartSize.Z + Settings.MineStationGap + centerSeat.Size.Z / 2
    end
    self._ground = FXLoader:FindFromWorkspace(Settings.GroundPath)
    self._belt = self._ground and FXLoader:FindFromWorkspace(Settings.BeltPath)
    if self._belt then
        self._beltEntry = FXLoader:Here(self._belt, "BeltEntry").Position
        self._portalExit = FXLoader:Here(self._belt, "PortalExit").Position
        -- 相邻底板保留搭接以免出现碰撞缝，但错开相同高度的可见表面。
        local decks = FXLoader:Here(self._belt, "Decks")
        for index, deck in ipairs(decks:GetChildren()) do
            local number = tonumber(deck.Name:match("^Deck(%d+)$"))
            if deck:IsA("Model") and number and number % 2 == 0 then
                deck:PivotTo(deck:GetPivot() - Vector3.new(0, 0.05, 0))
            end
        end
        local ramp = FXLoader:Here(self._belt, "FeedRamp")
        ramp.CFrame += Vector3.new(0, 0.06, 0)
        local center = self._ground.Position
        self._beltRadius = (self._beltEntry - Vector3.new(center.X, self._beltEntry.Y, center.Z)).Magnitude
        local elapsed = 0
        RunService.Heartbeat:Connect(function(deltaTime)
            elapsed += deltaTime
            if elapsed >= BELT_UPDATE_INTERVAL then
                elapsed %= BELT_UPDATE_INTERVAL
                local now = workspace:GetServerTimeNow()
                self:UpdateBeltRocks(now)
            end
        end)
    end
    self._folder = Instance.new("Folder")
    self._folder.Name = "PublicMiningRocks"
    self._folder.Parent = decorations
    self._rocks = {}
    self._batchId = 0
    self._rockTemplates = {}
    local rockTypes = _G.GameConfig.MiningRockData
    -- 按列名读取变异抽奖权重，曲线组调整列顺序时不会影响刷矿。
    for index, column in ipairs(Numerical.mutationCurves.columns) do
        if column.key == "probability" then
            self._mutationLottery = column.formula
            break
        end
    end
    assert(self._mutationLottery and self._mutationLottery.weights, "Missing mining mutation lottery weights")
    for id in ipairs(self._mutationLottery.weights) do
        assert(rockTypes[id], "Missing spawnable mining rock ID: " .. id)
    end
    for levelId, level in pairs(_G.GameConfig.MineLevelOreData) do
        self._rockTemplates[levelId] = FXLoader:Shared(level.OreModelPath)
    end
    self._random = Random.new()
    if self._ground then
        self:Refresh()
    end
end

--- 生成仅用于展示的场景矿石，不阻挡玩家或其他矿石。
--- @param rock table 当前批次的一块矿石。
function Manager:PlaceRock(rock)
    local model = self._rockTemplates[rock.LevelId]:Clone()
    model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
    local config = _G.GameConfig.MiningRockData[rock.Grade]
    model.Name = "Rock_" .. rock.Id
    model:ScaleTo(model:GetScale() * config.ModelScale)
    model:PivotTo(rock.Origin)
    for index, part in ipairs(model:GetDescendants()) do
        if part:IsA("BasePart") then
            part.Anchored = true
            part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
        end
    end
    model:SetAttribute("RockGrade", rock.Grade)
    model:SetAttribute("MutationId", config.MutationId)
    model:SetAttribute("MaxHits", 1)
    model:SetAttribute("RemainingHits", 1)
    model:AddTag(Settings.RockTag)
    rock.Model = model
    model.Parent = self._folder
end

--- 按服务端时间让展示矿从传送门进入带面并循环。
--- @param now number 当前服务器时间。
function Manager:UpdateBeltRocks(now)
    local center = self._ground.Position
    local entry = self._beltEntry
    local entryAngle = math.atan2(entry.Z - center.Z, entry.X - center.X)
    for id, rock in pairs(self._rocks) do
        if now >= rock.SpawnAt then
            local age = now - rock.SpawnAt
            local position
            if age < PORTAL_EXIT_TIME then
                position = self._portalExit:Lerp(entry, age / PORTAL_EXIT_TIME)
            else
                local angle = entryAngle + (age - PORTAL_EXIT_TIME) % BELT_LAP_TIME * math.pi * 2 / BELT_LAP_TIME
                position = Vector3.new(center.X + math.cos(angle) * self._beltRadius, entry.Y,
                    center.Z + math.sin(angle) * self._beltRadius)
            end
            rock.Origin = CFrame.new(position + Vector3.new(0, rock.Height, 0)) * rock.Rotation
            if rock.Model then
                rock.Model:PivotTo(rock.Origin)
            else
                self:PlaceRock(rock)
            end
        end
    end
end

--- 当前地图有公共矿面时替换上一批展示矿石，兼容后台手动刷新。
--- @param includeAllGrades boolean 是否给当前刷新池的每个品类保留一个位置。
function Manager:ReplaceGroundRocks(includeAllGrades)
    if not self._ground then
        return
    end
    for id, rock in pairs(self._rocks) do
        if rock.Model then
            rock.Model:Destroy()
        end
    end
    table.clear(self._rocks)
    self._batchId += 1
    local radius = math.min(self._ground.Size.Y, self._ground.Size.Z) / 2 - 4
    local center = self._ground.Position + Vector3.new(0, self._ground.Size.X / 2, 0)
    local phase = self._random:NextNumber(0, math.pi * 2)
    local curve = self._mutationLottery
    local guaranteedCount = includeAllGrades and #curve.weights or 0
    local spawnCount = math.max(Numerical.miningSpawnCount, guaranteedCount)
    -- 每圈只使用一组独立时隙。
    local beltSlots = math.floor(BELT_LAP_TIME / BELT_SPAWN_INTERVAL)
    local now = workspace:GetServerTimeNow()
    for slot = 1, spawnCount do
        local angle = phase + (slot - 1) * math.pi * 2 / spawnCount
        local distance = self._random:NextNumber(radius * 0.35, radius)
        local grade = if slot <= guaranteedCount then slot else FX.CurveSampler:SampleLotteryPrize(curve)
        local config = _G.GameConfig.MiningRockData[grade]
        local id = tostring(self._batchId) .. "_" .. slot
        local levelId = (slot - 1) % #self._rockTemplates + 1
        local height = self._rockTemplates[levelId].PrimaryPart.Size.Y * config.ModelScale / 2
        local rotation = CFrame.Angles(0, self._random:NextNumber(0, math.pi * 2), 0)
        local rock = {Id = id, Grade = grade, LevelId = levelId}
        if self._belt then
            rock.Height = height
            rock.Rotation = rotation
            if slot <= beltSlots then
                rock.SpawnAt = now + (slot - 1) * BELT_SPAWN_INTERVAL
                self._rocks[id] = rock
            end
        else
            local position = center + Vector3.new(math.cos(angle) * distance, height, math.sin(angle) * distance)
            rock.Origin = CFrame.new(position) * rotation
            self._rocks[id] = rock
            self:PlaceRock(rock)
        end
    end
    if self._belt then
        self:UpdateBeltRocks(now)
    end
end

--- 自动换批负责更新时间和安排下一次；GM 强刷只替换矿石。
function Manager:Refresh()
    self._nextRefresh = workspace:GetServerTimeNow() + Numerical.miningRefreshInterval
    self:ReplaceGroundRocks(false)
    workspace:SetAttribute(Settings.RefreshAttribute, self._nextRefresh)
    task.delay(Numerical.miningRefreshInterval, function()
        self:Refresh()
    end)
end

--- 只返回本人基地内、当前角色触及的炉台。
--- @param player table 当前服务端玩家对象。
--- @param humanoid Humanoid 已校验存活的当前角色。
--- @return BasePart? 当前可操作的炉台。
function Manager:GetSmeltHearth(player, humanoid)
    local base = player:RequireComponent("SBaseComp"):GetBase()
    local workshop = base and base.OwnerUserId == player:GetPlayerId() and ForgeSettings.FindPersonalWorkshop(base.Id)
    local hearth = workshop and FXLoader:Find(workshop, ForgeSettings.PersonalFurnacePart)
    if hearth and (hearth.Position - humanoid.RootPart.Position).Magnitude <= ForgeSettings.PersonalInteractDistance then
        return hearth
    end
    return nil
end

--- 背包仅占一格且装有矿石时自动装备，仍以实际手持的矿石开启熔炼。
--- @param player table 当前服务端玩家对象。
--- @param humanoid Humanoid 已校验存活的当前角色。
--- @return table? 选定的矿石配置。
--- @return BasePart? 本轮绑定的炉台。
function Manager:PrepareSmelt(player, humanoid)
    local hearth = self:GetSmeltHearth(player, humanoid)
    if not hearth then
        player:ShowLocalizedTips(TranslationTexts.TooFar)
        return
    end
    local inventory = player:RequireComponent("FSInventoryComp")
    local items = inventory:GetData()
    local equippedGrid = inventory:GetEquippedGrid()
    if not equippedGrid then
        -- 背包格号可能不连续，按实际占用格数判断，整叠矿石也只占一格。
        local grid, entry = next(items)
        local candidate = grid and not next(items, grid) and _G.ItemConfig.Data[entry.itemId]
        if candidate and candidate.Type == "Ore" then
            inventory:EquipReceivedItem(entry.itemId, humanoid)
            equippedGrid = inventory:GetEquippedGrid()
        end
    end
    local held = items[equippedGrid]
    local item = held and _G.ItemConfig.Data[held.itemId]
    if not item or item.Type ~= "Ore" then
        player:RequireComponent("SAnalyticsComp"):Record("MissingOre")
        player:ShowLocalizedTips(TranslationTexts.EquipOre)
        return
    end
    if not inventory:CanRemoveItemById(held.itemId, Config.FurnaceOreCost) then
        player:ShowLocalizedTips(NeedOreText, {count = Config.FurnaceOreCost})
        return
    end
    return {OreItemId = held.itemId, MutationId = _G.GameConfig.MiningRockData[item.KVTable.MutationGrade].MutationId}, hearth
end

--- 判定确认时原子扣料并保存唯一剑胚；不提前占用库存格。
--- @param player table 当前服务端玩家对象。
--- @param ore table 本轮选定的矿石配置。
--- @param sizePercent number 服务端从命中区抽出的体型百分数。
--- @return string? 已保存的剑胚标识。
function Manager:Smelt(player, ore, sizePercent)
    if player:GetTableView(Fields.PendingSmelt).BlankId then
        return nil
    end
    local inventory = player:RequireComponent("FSInventoryComp")
    if not inventory:CanRemoveItemById(ore.OreItemId, Config.FurnaceOreCost) then
        player:ShowLocalizedTips(NeedOreText, {count = Config.FurnaceOreCost})
        return nil
    end
    local oreLevel = _G.ItemConfig.Data[ore.OreItemId].KVTable.LevelId
    local blankId = HttpService:GenerateGUID(false)
    local blank = {MutationId = ore.MutationId, BlankMakerUserId = player:GetPlayerId(), BlankId = blankId,
        SizePercent = sizePercent, blankLuckLevel = oreLevel}
    if not player:RunDataTransaction(function()
        return inventory:RemoveItemById(ore.OreItemId, Config.FurnaceOreCost)
            and player:SetTable(Fields.PendingSmelt, blank)
    end) then
        player:ShowLocalizedTips(TranslationTexts.Failed)
        return nil
    end
    return blankId
end

--- 快捷栏已满时用新模具换下最后一格道具，入包和换位成功后才装备。
--- @param player table 当前服务端玩家对象。
--- @param manual boolean 主动领取失败时需要提示。
--- @return table? 实际提交到背包的模具数据。
function Manager:DeliverSmelt(player, manual)
    local blank = player:GetTable(Fields.PendingSmelt)
    if not blank.BlankId then
        return nil
    end
    local inventory = player:RequireComponent("FSInventoryComp")
    local item = FS.ItemClass.New(Config.SwordBlankItemId, 1, blank)
    if not inventory:CanAddItem(item) then
        if manual then
            self:ShowPendingSmeltTip(player)
        end
        return nil
    end
    if not player:RunDataTransaction(function()
        if not inventory:AddItem(item) then
            return false
        end
        local lastShortcut = inventory:GetShortcutCapacity()
        if lastShortcut > 0 then
            for grid, entry in pairs(inventory:GetData()) do
                if grid > lastShortcut and entry.extraData and entry.extraData.BlankId == blank.BlankId then
                    if not inventory:SwapGridData(lastShortcut, grid) then
                        return false
                    end
                    break
                end
            end
        end
        return player:SetTable(Fields.PendingSmelt, {})
    end) then
        if manual then
            player:ShowLocalizedTips(TranslationTexts.Failed)
        end
        return nil
    end
    local character, humanoid = player:RequireComponent("SForgeComp"):GetLivingCharacter()
    if character then
        inventory:EquipReceivedItem(Config.SwordBlankItemId, humanoid, "BlankId", blank.BlankId)
    end
    return blank
end

--- 模具实际入包后推进任务，首两个模具优先使用引导反馈。
--- @param player table 当前服务端玩家对象。
--- @param blank table 实际入包的模具数据。
function Manager:ReportSmeltDelivery(player, blank)
    player:RequireComponent("SWelfareComp"):AdvanceTask("smelt")
    if not player:RequireComponent("SAnalyticsComp"):MoldDelivered(blank) then
        player:ShowLocalizedTips(TranslationTexts.Success)
    end
end

--- 有上一把待入包时，不发起新的耗料判定。
--- @param player table 当前服务端玩家对象。
function Manager:ShowPendingSmeltTip(player)
    local progress = player:GetTableView(Fields.TutorialProgress)
    if progress.Hidden or progress.Reached["11"] then
        player:ShowLocalizedTips(TranslationTexts.BackpackFull)
    end
end

return Manager
