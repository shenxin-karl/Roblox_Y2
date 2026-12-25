-- 服务端矿洞刷矿：按关卡配置生成矿石并结算每次有效挖掘。
local FX = _G.FX
local FXLoader = FX.Loader
local GameConfig = _G.GameConfig
local Fields = _G.PlayerDataConfig
local Settings = FXLoader:RequireShared("Scripts.Game.Shared.MiningSettings")
local Guard = FXLoader:RequireFromParent(script, "SMineZoneGuard")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Service = {}
local random = Random.new()
local lastHitAt = setmetatable({}, {__mode = "k"})
local pickaxes = {}
local zones = {}
local SwingSpeed = 1.25
local DropHoverHeight = 0.55
local DropBobDistance = Vector3.new(0, 0.65, 0)
local DropBobTween = TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
local DropSpacing = 0.75

--- 离开矿区或更换角色时释放矿镐和本次装备使用的动画轨道。
--- @param playerNode Player 矿镐的拥有者。
local function RemovePickaxe(playerNode)
    local state = pickaxes[playerNode]
    if not state then
        return
    end
    pickaxes[playerNode] = nil
    if state.Track then
        state.Track:Stop(0.08)
        state.Track:Destroy()
    end
    state.Tool:Destroy()
end

--- 配镐和拾矿追击共用角色所在矿区，掉落物的品级可能来自其他层。
--- @param position Vector3 角色根部的世界坐标。
--- @return BasePart? 角色所在的刷矿地面，区外返回 nil。
local function FindMineZone(position)
    for zoneIndex, zone in ipairs(zones) do
        if Settings.IsInMineZone(zone, position) then
            return zone
        end
    end
    return nil
end

--- 下车进入刷矿区时检查携矿追击并配镐，矿镐不占库存格。
--- @param playerNode Player 待检查的在线玩家。
--- @param template Tool Studio 中的矿镐模板。
local function RefreshPickaxe(playerNode, template)
    local player = _G.SPlayerObjectManager:GetPlayerObject(playerNode.UserId)
    local character, humanoid
    if player then
        character, humanoid = player:RequireComponent("SForgeComp"):GetLivingCharacter()
    end
    local currentZone
    if character and not humanoid.SeatPart and not humanoid.RootPart.Anchored then
        currentZone = FindMineZone(humanoid.RootPart.Position)
    end
    local state = pickaxes[playerNode]
    -- 装卸工具会重建角色的物理装配；飞行中只延后工具切换，离区与敲矿判定仍照常执行。
    if character and not humanoid.SeatPart and Guard.IsFlying(humanoid) then
        return
    end
    if state and (not currentZone or state.Humanoid ~= humanoid or not state.Tool.Parent) then
        RemovePickaxe(playerNode)
        state = nil
    end
    if not currentZone or Settings.IsKnockedDown(humanoid) then
        return
    end
    if player:GetNumber(Fields.CarriedOreGrade) > 0 then
        Guard.RegisterTarget(currentZone, humanoid)
    end
    if not state then
        local backpack = playerNode:FindFirstChildOfClass("Backpack")
        if not backpack then
            return
        end
        local tool = template:Clone()
        tool.ManualActivationOnly = true
        tool.Parent = backpack
        state = {Tool = tool, Humanoid = humanoid}
        pickaxes[playerNode] = state
    end
    if state.Tool.Parent ~= character then
        humanoid:EquipTool(state.Tool)
    end
end

--- 复用 Y1 的举镐与下砸帧，拖尾只在下砸时显示。
--- @param playerNode Player 正在挥镐的玩家。
--- @param state table 起手时的矿镐和角色控制器。
local function SwingPickaxe(playerNode, state)
    local track = state.Track
    if not track then
        local humanoid = state.Humanoid
        local animator = humanoid:FindFirstChildOfClass("Animator")
        if not animator then
            animator = Instance.new("Animator")
            animator.Parent = humanoid
        end
        track = animator:LoadAnimation(state.Tool.RockUpperBodySwing)
        track.Priority = Enum.AnimationPriority.Action
        track.Looped = false
        state.Track = track
    end
    track:Play(0.08, 1, SwingSpeed)
    task.wait(0.25 / SwingSpeed)
    if pickaxes[playerNode] ~= state then
        return
    end
    local trail = state.Tool.Handle.PickaxeSwingTrail
    trail.Enabled = true
    task.wait(0.25 / SwingSpeed)
    trail.Enabled = false
end

--- 按矿石的水平占地挑出矿区内最近的空位，避开原矿和已掉落的矿石。
--- @param zone BasePart 当前矿层的刷矿地面。
--- @param folder Folder 当前矿层的矿石和掉落物容器。
--- @param origin Vector3 被敲击矿石的中心位置。
--- @param diameter number 掉落矿石的水平占地直径。
--- @return table 按距离排列的空位及其地面坐标。
local function FindDropSpots(zone, folder, origin, diameter)
    local frame, size = zone.CFrame, zone.Size
    local pitch = diameter + DropSpacing
    local columns, rows = math.floor(size.X / pitch), math.floor(size.Z / pitch)
    local occupied = {}
    for index, node in ipairs(folder:GetChildren()) do
        local bounds, extents = node:GetBoundingBox()
        local center = frame:PointToObjectSpace(bounds.Position)
        occupied[index] = {
            Center = Vector2.new(center.X, center.Z),
            Clearance = (Vector2.new(extents.X, extents.Z).Magnitude + diameter) / 2 + DropSpacing,
        }
    end

    local localOrigin = frame:PointToObjectSpace(origin)
    local originOnFloor = Vector2.new(localOrigin.X, localOrigin.Z)
    local spots = {}
    for row = 1, rows do
        local z = ((row - 0.5) / rows - 0.5) * size.Z
        for column = 1, columns do
            local x = ((column - 0.5) / columns - 0.5) * size.X
            local point = Vector2.new(x, z)
            local clear = true
            for index, obstacle in ipairs(occupied) do
                if (point - obstacle.Center).Magnitude < obstacle.Clearance then
                    clear = false
                    break
                end
            end
            if clear then
                table.insert(spots, {
                    Position = frame:PointToWorldSpace(Vector3.new(x, size.Y / 2, z)),
                    Distance = (point - originOnFloor).Magnitude,
                })
            end
        end
    end
    table.sort(spots, function(left, right)
        return left.Distance < right.Distance
    end)
    return spots
end

--- 按统一外观倍率放大后计算悬浮高度，拾取仍按原矿种结算。
--- @param position Vector3 地面位置。
--- @param parent Folder 本批矿石容器。
--- @param grade number 矿区编号。
--- @param rock table 当前矿种的模型模板和配置。
--- @param remaining number 本次落地后剩余的保留秒数。
local function DropOre(position, parent, grade, rock, remaining)
    local drop = rock.Template:Clone()
    drop.Name = "DroppedOre"
    drop.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
    drop:SetAttribute("RockGrade", grade)
    drop:SetAttribute("MutationId", rock.Config.MutationId)
    local anchor = drop.PrimaryPart
    drop:ScaleTo(drop:GetScale() * rock.Config.ModelScale * Settings.OreVisualScale)
    local bounds, size = drop:GetBoundingBox()
    local center = position + Vector3.new(0, size.Y / 2 + DropHoverHeight, 0)
    drop:PivotTo(drop:GetPivot() + (center - bounds.Position))
    for nodeIndex, node in ipairs(drop:GetDescendants()) do
        if node:IsA("BasePart") then
            node.CanCollide = false
            node.CanTouch = false
            node.CanQuery = false
            node.Anchored = node == anchor
            if node ~= anchor then
                local weld = Instance.new("WeldConstraint")
                weld.Part0 = anchor
                weld.Part1 = node
                weld.Parent = anchor
            end
        elseif node:IsA("Light") then
            node.Enabled = false
        end
    end

    Settings.ApplyOreOverlay(drop, rock.Config)
    local deadline = workspace:GetServerTimeNow() + remaining
    drop:SetAttribute("OreExpiresAt", deadline)
    drop:AddTag("TimedOreDrop")

    local highlight = Instance.new("Highlight")
    highlight.Adornee = drop
    highlight.DepthMode = Enum.HighlightDepthMode.Occluded
    highlight.FillTransparency = 1
    highlight.OutlineColor = Color3.fromRGB(255, 220, 35)
    highlight.OutlineTransparency = 0
    highlight.Parent = drop

    local prompt = Instance.new("ProximityPrompt")
    prompt.AutoLocalize = false
    prompt.ActionText = Settings.PickUpText.Source
    prompt.ObjectText = GameConfig.MineLevelOreData[grade].OreName
    prompt.MaxActivationDistance = Settings.OreHitDistance
    prompt.Parent = anchor
    local claimed = false
    prompt.Triggered:Connect(function(playerNode)
        local player = _G.SPlayerObjectManager:GetPlayerObject(playerNode.UserId)
        if claimed or not player or not drop:IsDescendantOf(workspace) then
            return
        end
        local character, humanoid = player:RequireComponent("SForgeComp"):GetLivingCharacter()
        if not character or humanoid.RootPart.Anchored or humanoid.SeatPart or Settings.IsKnockedDown(humanoid) then
            return
        end
        local origin = humanoid.RootPart.Position
        local offset = anchor.Position - origin
        if offset.Magnitude > prompt.MaxActivationDistance then
            return
        end
        local ray = RaycastParams.new()
        ray.FilterType = Enum.RaycastFilterType.Exclude
        ray.FilterDescendantsInstances = {character, drop}
        ray.RespectCanCollide = true
        if workspace:Raycast(origin, offset, ray) then
            return
        end
        local secondsLeft = deadline - workspace:GetServerTimeNow()
        if secondsLeft <= 0 then
            return
        end
        claimed = true
        if player:RequireComponent("SMiningComp"):TryCarryOre(grade, rock.Config.Id, secondsLeft) then
            local zone = FindMineZone(origin)
            if zone then
                Guard.RegisterTarget(zone, humanoid)
            end
            drop:Destroy()
        else
            claimed = false
        end
    end)
    drop.Parent = parent
    task.delay(remaining, function()
        if drop.Parent then
            drop:Destroy()
        end
    end)
    local bob = TweenService:Create(anchor, DropBobTween, {CFrame = anchor.CFrame + DropBobDistance})
    drop.Destroying:Once(function()
        bob:Cancel()
        bob:Destroy()
    end)
    bob:Play()
end

--- 起手和下砸时都确认角色仍持镐，并且能在同一矿区内触及目标。
--- @param playerNode Player 尝试采矿的玩家。
--- @param state table 起手时的矿镐和角色控制器。
--- @param zone BasePart 目标所属的刷矿地面。
--- @param model Model 待敲击的矿石。
--- @param prompt ProximityPrompt 服务端创建的挖掘提示。
--- @return boolean 是否能命中该矿石。
local function CanHitRock(playerNode, state, zone, model, prompt)
    local character = playerNode.Character
    if pickaxes[playerNode] ~= state or not character or state.Tool.Parent ~= character
        or not prompt.Enabled or not model:IsDescendantOf(workspace) then
        return false
    end
    local humanoid = state.Humanoid
    local root = humanoid.RootPart
    if humanoid.Parent ~= character or humanoid.Health <= 0 or not root or root.Anchored or humanoid.SeatPart
        or Settings.IsKnockedDown(humanoid) or not Settings.IsInMineZone(zone, root.Position) then
        return false
    end
    local origin = root.Position
    local offset = model.PrimaryPart.Position - origin
    if offset.Magnitude > prompt.MaxActivationDistance then
        return false
    end
    local ray = RaycastParams.new()
    ray.FilterType = Enum.RaycastFilterType.Exclude
    ray.FilterDescendantsInstances = {character, model}
    ray.RespectCanCollide = true
    return workspace:Raycast(origin, offset, ray) == nil
end

--- 单击或按键立即挥镐，服务端统一校验命中，只有最后一击生成可拾取矿石。
--- @param model Model 本轮可挖矿石。
--- @param rock table 已验证的矿石生成数据和采完后的掉落数量。
--- @param zone BasePart 当前矿石所在的刷矿地面。
local function AttachMiningPrompt(model, rock, zone)
    local prompt = Instance.new("ProximityPrompt")
    prompt.Name = Settings.OrePromptName
    prompt.HoldDuration = 0
    prompt.ClickablePrompt = true
    prompt.MaxActivationDistance = Settings.OreHitDistance
    prompt.UIOffset = Vector2.new(0, 28)
    prompt.Parent = model.PrimaryPart

    local applying = false
    prompt.Triggered:Connect(function(playerNode)
        local now = os.clock()
        local state = pickaxes[playerNode]
        if applying or not state or (lastHitAt[playerNode] and now - lastHitAt[playerNode] < Settings.RequestCooldown)
            or not CanHitRock(playerNode, state, zone, model, prompt) then
            return
        end
        lastHitAt[playerNode] = now
        SwingPickaxe(playerNode, state)
        if applying or not CanHitRock(playerNode, state, zone, model, prompt) then
            return
        end

        local remaining = model:GetAttribute("RemainingHits")
        if remaining <= 0 then
            return
        end
        Guard.RegisterTarget(zone, state.Humanoid)
        if remaining > 1 then
            model:SetAttribute("RemainingHits", remaining - 1)
            return
        end
        local bounds = model:GetBoundingBox()
        local spots = FindDropSpots(zone, model.Parent, bounds.Position, rock.DropDiameter)
        if #spots < rock.Count then
            return
        end
        applying = true
        for index = 1, rock.Count do
            DropOre(spots[index].Position, model.Parent, model:GetAttribute("RockGrade"), rock,
                GameConfig.CommonConfig.MiningDropSeconds)
        end
        applying = false
        model:SetAttribute("RemainingHits", 0)
        local player = _G.SPlayerObjectManager:GetPlayerObject(playerNode.UserId)
        if player then
            player:RequireComponent("SAnalyticsComp"):MiningAction("Break")
        end
        prompt.Enabled = false
        -- 留出复制时间，让客户端收到最终一击并播放击碎效果。
        task.delay(0.4, function()
            model:Destroy()
        end)
    end)
end

--- 按档位归集随机落点，按从低到高的顺序用超额矿石补缺，保留其他矿石的原位置。
--- @param rocks table 从低到高排列的矿石模板。
--- @param lottery table 与矿池顺序对应的抽取权重。
--- @param count number 本矿区本轮生成数量。
--- @return table 按生成位置排列的矿石模板。
local function RollZoneBatch(rocks, lottery, count)
    local slots = {}
    for grade = 1, #rocks do
        slots[grade] = {}
    end
    local batch = table.create(count)
    for index = 1, count do
        local grade = FX.CurveSampler:SampleLotteryPrize(lottery)
        batch[index] = rocks[grade]
        table.insert(slots[grade], index)
    end

    local donor = 1
    for grade, rock in ipairs(rocks) do
        local missing = rock.Config.MinSpawnCount - #slots[grade]
        for replacement = 1, missing do
            while #slots[donor] <= rocks[donor].Config.MinSpawnCount do
                donor += 1
            end
            local indices = slots[donor]
            local index = table.remove(indices, random:NextInteger(1, #indices))
            batch[index] = rock
        end
    end
    return batch
end

--- 按水平包围圆避开尚未拾取的掉落物。
--- @param drops table 当前矿区的掉落物占地。
--- @param point Vector2 网格内的候选中心。
--- @param diameter number 待生成矿石的水平直径。
--- @return boolean 落点是否可用。
local function IsSpawnClear(drops, point, diameter)
    for index, drop in ipairs(drops) do
        if (point - drop.Center).Magnitude < (diameter + drop.Diameter) / 2 + DropSpacing then
            return false
        end
    end
    return true
end

--- 只消耗本批成功生成的槽位，被占用的槽位等待掉落物移除后重试。
--- @param zone BasePart 关卡的刷矿地面。
--- @param folder Folder 当前关卡生成的矿石容器。
--- @param config table 关卡的刷新配置。
--- @param batch table 按原网格编号保存的待生成矿石。
--- @param diameter number 矿池内最大矿石的旋转占地直径。
local function SpawnBatch(zone, folder, config, batch, diameter)
    local size = zone.Size
    local count = config.SpawnCount
    local maxColumns = math.floor(size.X / diameter)
    local maxRows = math.floor(size.Z / diameter)
    assert(count <= maxColumns * maxRows, "Too many rocks for " .. zone:GetFullName())
    local columns = math.clamp(math.ceil(math.sqrt(count * size.X / size.Z)),
        math.ceil(count / maxRows), math.min(count, maxColumns))
    local rows = math.ceil(count / columns)
    local cellWidth, cellDepth = size.X / columns, size.Z / rows
    local jitterX, jitterZ = (cellWidth - diameter) / 2, (cellDepth - diameter) / 2
    local surface = zone.CFrame * CFrame.new(0, size.Y / 2, 0)

    local drops = {}
    for childIndex, child in ipairs(folder:GetChildren()) do
        if child:HasTag("TimedOreDrop") then
            local bounds, extents = child:GetBoundingBox()
            local center = surface:PointToObjectSpace(bounds.Position)
            table.insert(drops, {
                Center = Vector2.new(center.X, center.Z),
                Diameter = Vector2.new(extents.X, extents.Z).Magnitude,
            })
        end
    end
    for index, rock in pairs(batch) do
        local slotName = "Rock_" .. index
        local x = ((index - 1) % columns + 0.5) * cellWidth - size.X / 2 + random:NextNumber(-jitterX, jitterX)
        local z = (math.floor((index - 1) / columns) + 0.5) * cellDepth - size.Z / 2
            + random:NextNumber(-jitterZ, jitterZ)
        if not IsSpawnClear(drops, Vector2.new(x, z), rock.Diameter) then
            continue
        end
        batch[index] = nil
        local model = rock.Template:Clone()
        model.Name = slotName
        model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
        model:ScaleTo(model:GetScale() * rock.Config.ModelScale)
        model:PivotTo(surface * CFrame.new(x, rock.Height / 2, z)
            * CFrame.Angles(0, random:NextNumber(0, math.pi * 2), 0) * rock.BoundsToPivot)
        for descendantIndex, node in ipairs(model:GetDescendants()) do
            if node:IsA("BasePart") then
                node.Anchored = true
                node.CanCollide = false
                node.CanTouch = false
                node.CanQuery = false
            end
        end
        model:SetAttribute("RockGrade", config.LevelId)
        model:SetAttribute("RockId", rock.Config.Id)
        model:SetAttribute("MutationId", rock.Config.MutationId)
        model:SetAttribute("MaxHits", rock.Hits)
        model:SetAttribute("RemainingHits", rock.Hits)
        model:SetAttribute(Settings.MineableAttribute, true)
        AttachMiningPrompt(model, rock, zone)
        model:AddTag(Settings.RockTag)
        model.Parent = folder
    end
end

--- 相同周期的矿区同时刷矿，按矿区同步下次刷新时间。
function Service.Init()
    local pickaxe = FXLoader:Shared("Assets.Decorations.MiningPickaxe")
    local root = Instance.new("Folder")
    root.Name = "MineLevelOres"
    local decorations = FXLoader:Workspace("Decorations")
    root.Parent = decorations
    local guards = Instance.new("Folder")
    guards.Name = "MineGuards"
    guards.Parent = decorations
    local refreshGroups = {}
    local rocksByLevel = {}
    local foldersByZone = {}
    for levelId, config in pairs(GameConfig.MineLevelOreData) do
        local zone = FXLoader:FindFromWorkspace(config.ZonePath)
        if not zone or not zone:IsA("BasePart") then
            warn("Missing ore spawn zone: " .. config.ZonePath)
            continue
        end
        local refreshSeconds = config.RefreshSeconds
        assert(refreshSeconds > 0 and config.SpawnCount > 0 and config.SpawnCount % 1 == 0,
            "Invalid ore refresh settings for " .. config.ZonePath)
        local rocks, weights = {}, {}
        local threshold = config.RefillThreshold
        assert(threshold >= 0 and threshold < config.SpawnCount and threshold % 1 == 0,
            "Invalid refill threshold for " .. config.ZonePath)
        rocksByLevel[levelId] = {}
        local diameter = 0
        local template = FXLoader:Shared(config.OreModelPath)
        assert(template:IsA("Model") and template.PrimaryPart, "Invalid ore model: " .. config.OreModelPath)
        local bounds, size = template:GetBoundingBox()
        local boundsToPivot = bounds:ToObjectSpace(template:GetPivot())
        local minimumTotal = 0
        local normalRock = nil
        for index, entry in ipairs(config.RockPool) do
            local rockConfig = assert(GameConfig.MiningRockData[entry.RockId], "Unknown mutation in " .. config.ZonePath)
            assert(index == 1 or entry.RockId > config.RockPool[index - 1].RockId,
                "Rock pool must be ordered by grade: " .. config.ZonePath)
            local minimum = rockConfig.MinSpawnCount
            assert(minimum >= 0 and minimum % 1 == 0, "Invalid ore minimum: " .. config.ZonePath)
            minimumTotal += minimum
            local scale = rockConfig.ModelScale
            local hits = GameConfig.CommonConfig.MiningRockHits * rockConfig.HitsMultiplier
            local count = GameConfig.CommonConfig.MiningOrePerHit * rockConfig.OreCountMultiplier
            local rockDiameter = Vector2.new(size.X, size.Z).Magnitude * scale
            assert(scale > 0 and hits > 0 and hits % 1 == 0 and count > 0 and count % 1 == 0, config.ZonePath)
            rocks[index] = {
                Config = rockConfig,
                Template = template,
                Height = size.Y * scale,
                Diameter = rockDiameter,
                DropDiameter = rockDiameter * Settings.OreVisualScale,
                BoundsToPivot = CFrame.new(boundsToPivot.Position * scale) * boundsToPivot.Rotation,
                Hits = hits,
                Count = count,
            }
            rocksByLevel[levelId][entry.RockId] = rocks[index]
            if rockConfig.MutationId == "Normal" then
                normalRock = rocks[index]
            end
            weights[index] = entry.Weight
            diameter = math.max(diameter, rockDiameter)
        end
        assert(minimumTotal <= config.SpawnCount, "Ore minimum exceeds spawn count: " .. config.ZonePath)
        local lottery = {weights = weights}
        -- 在创建矿石前验证配置并预编译抽取权重。
        FX.CurveSampler:SampleLotteryProbability(lottery, 1)

        local folder = Instance.new("Folder")
        folder.Name = "Level" .. levelId
        folder.Parent = root
        foldersByZone[zone] = folder
        zone:AddTag("MineOreFloor")
        table.insert(zones, zone)
        --- 在命中层就近散落原矿种，地面没有空位时仍保留脚下的掉落物。
        --- @param humanoid Humanoid 被守卫命中的角色控制器。
        --- @param origin Vector3 击飞前的角色位置。
        --- @return boolean 是否击落矿石并结束本次追击。
        Guard.Start(zone, guards, levelId, function(humanoid, origin)
            local node = Players:GetPlayerFromCharacter(humanoid.Parent)
            local player = node and _G.SPlayerObjectManager:GetPlayerObject(node.UserId)
            local ores = player and player:RequireComponent("SMiningComp"):TakeGuardDrops(humanoid)
            if not ores then
                return false
            end
            local point = zone.CFrame:PointToObjectSpace(origin)
            local floor = zone.CFrame:PointToWorldSpace(Vector3.new(point.X, zone.Size.Y / 2, point.Z))
            for index, ore in ipairs(ores) do
                local rock = rocksByLevel[ore.Grade][ore.RockId]
                local spots = FindDropSpots(zone, folder, origin, rock.DropDiameter)
                DropOre(if spots[1] then spots[1].Position else floor, folder, ore.Grade, rock, ore.Remaining)
            end
            return true
        end)
        assert(normalRock, "Missing normal rock for " .. config.ZonePath)
        local pending = {}
        local refreshing = false
        --- 低余量时补普通矿，保留尚未生成的定时抽取结果。
        --- @param child Instance 本次移出的矿石或掉落物。
        folder.ChildRemoved:Connect(function(child)
            if refreshing or not zone:IsDescendantOf(workspace) then
                return
            end
            if child:GetAttribute("RemainingHits") ~= 0 then
                if next(pending) then
                    SpawnBatch(zone, folder, config, pending, diameter)
                end
                return
            end
            local remaining = 0
            for index, node in ipairs(folder:GetChildren()) do
                if not node:HasTag("TimedOreDrop") then
                    remaining += 1
                    if remaining > threshold then
                        return
                    end
                end
            end
            for index = 1, config.SpawnCount do
                if not folder:FindFirstChild("Rock_" .. index) and not pending[index] then
                    pending[index] = normalRock
                end
            end
            SpawnBatch(zone, folder, config, pending, diameter)
        end)
        local group = refreshGroups[refreshSeconds] or {}
        refreshGroups[refreshSeconds] = group
        group[levelId] = function()
            if zone:IsDescendantOf(workspace) then
                refreshing = true
                for index, child in ipairs(folder:GetChildren()) do
                    if not child:HasTag("TimedOreDrop") then
                        child:Destroy()
                    end
                end
                pending = RollZoneBatch(rocks, lottery, config.SpawnCount)
                SpawnBatch(zone, folder, config, pending, diameter)
                refreshing = false
            else
                folder:Destroy()
                group[levelId] = nil
                workspace:SetAttribute(Settings.MineLevelRefreshAttribute .. levelId, nil)
            end
        end
    end

    for seconds, group in pairs(refreshGroups) do
        task.spawn(function()
            if #Players:GetPlayers() == 0 then
                Players.PlayerAdded:Wait()
            end
            while next(group) do
                local deadline = workspace:GetServerTimeNow() + seconds
                for levelId, refresh in pairs(group) do
                    workspace:SetAttribute(Settings.MineLevelRefreshAttribute .. levelId, deadline)
                    task.spawn(refresh)
                end
                task.wait(math.max(0, deadline - workspace:GetServerTimeNow()))
            end
        end)
    end

    --- 手动放下沿用拾取时的剩余时间，防止反复拾取重置倒计时。
    --- @param userId number 网络层认证的玩家编号。
    --- @param visual any 客户端点击时的搬运模型。
    FX.Network:RegClientMsgCallback("C2S_DropCarriedOre", function(userId, visual)
        local player = _G.SPlayerObjectManager:GetPlayerObject(userId)
        if not player then
            return
        end
        local position, grade, rockId, remaining = player:RequireComponent("SMiningComp"):DropCarriedOre(visual)
        if position then
            local zone = FindMineZone(position + Vector3.yAxis * DropHoverHeight)
            DropOre(position, foldersByZone[zone] or root, grade, rocksByLevel[grade][rockId], remaining)
        end
    end)
    Players.PlayerRemoving:Connect(RemovePickaxe)
    task.spawn(function()
        while task.wait(0.1) do
            for playerIndex, playerNode in ipairs(Players:GetPlayers()) do
                RefreshPickaxe(playerNode, pickaxe)
            end
        end
    end)
end

return Service
