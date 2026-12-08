-- 服务端矿洞刷矿：按关卡配置生成矿石并结算每次有效挖掘。
local FX = _G.FX
local FXLoader = FX.Loader
local Text = FX.Text
local GameConfig = _G.GameConfig
local Settings = FXLoader:RequireShared("Scripts.Game.Shared.MiningSettings")
local Guard = FXLoader:RequireFromParent(script, "SMineZoneGuard")
local TranslationTexts = Text.Define("MineOreReward", {
    BackpackFull = "Make room in your backpack to keep mining.",
    Failed = "The ore could not be added. Try mining again.",
})
local Service = {}
local random = Random.new()
local lastHitAt = setmetatable({}, {__mode = "k"})

--- 服务端核对角色、距离与视线。首次交互可装备矿镐，只有持镐命中并入包才扣耐久。
--- @param model Model 本轮可挖矿石。
--- @param rock table 已验证的矿石生成数据和每击奖励。
local function AttachMiningPrompt(model, rock)
    local prompt = Instance.new("ProximityPrompt")
    prompt.Name = Settings.OrePromptName
    prompt.MaxActivationDistance = Settings.OreHitDistance
    prompt.UIOffset = Vector2.new(0, 28)
    prompt.Parent = model.PrimaryPart

    local applying = false
    prompt.Triggered:Connect(function(playerNode)
        local now = os.clock()
        if applying or not prompt.Enabled or not model:IsDescendantOf(workspace)
            or (lastHitAt[playerNode] and now - lastHitAt[playerNode] < Settings.RequestCooldown) then
            return
        end
        local player = _G.SPlayerObjectManager:GetPlayerObject(playerNode.UserId)
        if not player then
            return
        end
        local character, humanoid = player:RequireComponent("SForgeComp"):GetLivingCharacter()
        if not character or humanoid.RootPart.Anchored or Settings.IsKnockedDown(humanoid) or humanoid.SeatPart then
            return
        end
        local origin = humanoid.RootPart.Position
        local offset = model.PrimaryPart.Position - origin
        if offset.Magnitude > prompt.MaxActivationDistance then
            return
        end
        local ray = RaycastParams.new()
        ray.FilterType = Enum.RaycastFilterType.Exclude
        ray.FilterDescendantsInstances = {character, model}
        ray.RespectCanCollide = true
        if workspace:Raycast(origin, offset, ray) then
            return
        end

        if not Settings.FindPickaxe(character) then
            local pickaxe = Settings.FindPickaxe(playerNode:FindFirstChildOfClass("Backpack"))
            if pickaxe then
                humanoid:EquipTool(pickaxe)
            end
            return
        end

        local remaining = model:GetAttribute("RemainingHits")
        if remaining <= 0 then
            return
        end
        lastHitAt[playerNode] = now
        local reward = player:RequireComponent("FSRewardComp")
        applying = true
        local added = reward:AddRewards(rock.Rewards)
        applying = false
        if not added then
            player:ShowLocalizedTips(reward:CanAddRewards(rock.Rewards)
                and TranslationTexts.Failed or TranslationTexts.BackpackFull)
            return
        end
        model:SetAttribute("RemainingHits", remaining - 1)
        if remaining == 1 then
            prompt.Enabled = false
            -- 留出复制时间，让客户端收到最终一击并播放击碎效果。
            task.delay(0.4, function()
                model:Destroy()
            end)
        end
    end)
end

--- 在区域表面替换整批矿石，网格单元为矿石旋转和位置随机偏移留出空间。
--- @param zone BasePart 关卡的刷矿地面。
--- @param folder Folder 当前关卡生成的矿石容器。
--- @param config table 关卡的刷新配置。
--- @param rocks table 按矿池顺序排列的模板与尺寸。
--- @param lottery table 与模板顺序对应的抽取权重。
--- @param diameter number 矿池内最大矿石的旋转占地直径。
local function RefreshZone(zone, folder, config, rocks, lottery, diameter)
    local size = zone.Size
    local count = config.SpawnCount
    local maxColumns = math.floor(size.X / diameter)
    local maxRows = math.floor(size.Z / diameter)
    assert(count <= maxColumns * maxRows, "Too many rocks for " .. config.ZonePath)
    local columns = math.clamp(math.ceil(math.sqrt(count * size.X / size.Z)),
        math.ceil(count / maxRows), math.min(count, maxColumns))
    local rows = math.ceil(count / columns)
    local cellWidth, cellDepth = size.X / columns, size.Z / rows
    local jitterX, jitterZ = (cellWidth - diameter) / 2, (cellDepth - diameter) / 2
    local surface = zone.CFrame * CFrame.new(0, size.Y / 2, 0)

    folder:ClearAllChildren()
    for index = 1, count do
        local rock = rocks[FX.CurveSampler:SampleLotteryPrize(lottery)]
        local x = ((index - 1) % columns + 0.5) * cellWidth - size.X / 2 + random:NextNumber(-jitterX, jitterX)
        local z = (math.floor((index - 1) / columns) + 0.5) * cellDepth - size.Z / 2
            + random:NextNumber(-jitterZ, jitterZ)
        local model = rock.Template:Clone()
        model.Name = "Rock_" .. index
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
        model:SetAttribute("RockGrade", rock.Config.Id)
        model:SetAttribute("MutationId", rock.Config.MutationId)
        model:SetAttribute("MaxHits", rock.Hits)
        model:SetAttribute("RemainingHits", rock.Hits)
        model:SetAttribute(Settings.MineableAttribute, true)
        AttachMiningPrompt(model, rock)
        model:AddTag(Settings.RockTag)
        model.Parent = folder
    end
end

--- 按导出的关卡记录启动刷矿，矿种沿用 MiningRockData 的模型和耐久配置。
function Service.Init()
    local root = Instance.new("Folder")
    root.Name = "MineLevelOres"
    local decorations = FXLoader:Workspace("Decorations")
    root.Parent = decorations
    local guards = Instance.new("Folder")
    guards.Name = "MineGuards"
    guards.Parent = decorations
    local templates = {}
    for levelId, config in pairs(GameConfig.MineLevelOreData) do
        local zone = FXLoader:FindFromWorkspace(config.ZonePath)
        if not zone or not zone:IsA("BasePart") then
            warn("Missing ore spawn zone: " .. config.ZonePath)
            continue
        end
        assert(config.RefreshSeconds > 0 and config.SpawnCount > 0 and config.SpawnCount % 1 == 0,
            "Invalid ore refresh settings for " .. config.ZonePath)
        local rocks, weights = {}, {}
        local diameter = 0
        for index, entry in ipairs(config.RockPool) do
            local rock = templates[entry.RockId]
            if not rock then
                local rockConfig = assert(GameConfig.MiningRockData[entry.RockId], "Unknown rock in " .. config.ZonePath)
                local template = FXLoader:Shared(rockConfig.ModelPath)
                assert(template:IsA("Model") and template.PrimaryPart, "Invalid rock model: " .. rockConfig.ModelPath)
                local bounds, size = template:GetBoundingBox()
                local scale = rockConfig.ModelScale
                local boundsToPivot = bounds:ToObjectSpace(template:GetPivot())
                local hits = GameConfig.CommonConfig.MiningRockHits * rockConfig.HitsMultiplier
                local count = GameConfig.CommonConfig.MiningOrePerHit * rockConfig.OreCountMultiplier
                assert(scale > 0 and hits > 0 and hits % 1 == 0, "Invalid scale or hit count: " .. rockConfig.ModelPath)
                assert(count > 0 and count % 1 == 0, "Invalid mining reward: " .. rockConfig.ModelPath)
                rock = {
                    Config = rockConfig,
                    Template = template,
                    Height = size.Y * scale,
                    Diameter = Vector2.new(size.X, size.Z).Magnitude * scale,
                    BoundsToPivot = CFrame.new(boundsToPivot.Position * scale) * boundsToPivot.Rotation,
                    Hits = hits,
                    Rewards = {{Type = "Item", ItemId = rockConfig.OreItemId, Count = count}},
                }
                templates[entry.RockId] = rock
            end
            rocks[index], weights[index] = rock, entry.Weight
            diameter = math.max(diameter, rock.Diameter)
        end
        local lottery = {weights = weights}
        -- 在创建矿石前验证配置并预编译抽取权重。
        FX.CurveSampler:SampleLotteryProbability(lottery, 1)

        local folder = Instance.new("Folder")
        folder.Name = "Level" .. levelId
        folder.Parent = root
        Guard.Start(zone, guards, levelId)
        task.spawn(function()
            while zone:IsDescendantOf(workspace) do
                RefreshZone(zone, folder, config, rocks, lottery, diameter)
                task.wait(config.RefreshSeconds)
            end
            folder:Destroy()
        end)
    end
end

return Service
