-- 服务端矿洞刷矿：按关卡配置在地面区域内生成带血条的矿石。
local FX = _G.FX
local FXLoader = FX.Loader
local GameConfig = _G.GameConfig
local Service = {}
local random = Random.new()

--- 沿用历史矿石血条样式，显示该矿石的剩余可挖次数。
--- @param model Model 当前矿石。
--- @param top Vector3 矿石包围盒的顶部中心。
--- @param maxHits number 本块矿石最多可挖次数。
local function AttachHealthBar(model, top, maxHits)
    local adornee = model.PrimaryPart
    local bar = Instance.new("BillboardGui")
    bar.Name = "RockHealthBar"
    bar.Adornee = adornee
    bar.Size = UDim2.fromScale(5, 0.6)
    bar.StudsOffsetWorldSpace = top - adornee.Position + Vector3.new(0, 1.2, 0)
    bar.AlwaysOnTop = true
    bar.LightInfluence = 0
    bar.MaxDistance = 80

    local background = Instance.new("Frame")
    background.Name = "Background"
    background.Size = UDim2.fromScale(1, 1)
    background.BackgroundColor3 = Color3.fromRGB(25, 29, 35)
    background.BorderSizePixel = 0
    background.Parent = bar
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = background

    local fill = Instance.new("Frame")
    fill.Name = "Fill"
    fill.Size = UDim2.fromScale(1, 1)
    fill.BackgroundColor3 = Color3.fromRGB(80, 220, 105)
    fill.BorderSizePixel = 0
    fill.Parent = background
    corner:Clone().Parent = fill

    model:GetAttributeChangedSignal("RemainingHits"):Connect(function()
        local remaining = model:GetAttribute("RemainingHits")
        bar.Enabled = remaining > 0
        fill.Size = UDim2.fromScale(remaining / maxHits, 1)
    end)
    bar.Parent = adornee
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
        model:ScaleTo(model:GetScale() * rock.Config.ModelScale)
        model:PivotTo(surface * CFrame.new(x, rock.Height / 2, z)
            * CFrame.Angles(0, random:NextNumber(0, math.pi * 2), 0) * rock.BoundsToPivot)
        for descendantIndex, node in ipairs(model:GetDescendants()) do
            if node:IsA("BasePart") then
                node.Anchored = true
                node.CanCollide = false
                node.CanTouch = false
            end
        end
        model:SetAttribute("RockGrade", rock.Config.Id)
        model:SetAttribute("MutationId", rock.Config.MutationId)
        model:SetAttribute("MaxHits", rock.Hits)
        model:SetAttribute("RemainingHits", rock.Hits)
        AttachHealthBar(model, surface:PointToWorldSpace(Vector3.new(x, rock.Height, z)), rock.Hits)
        model.Parent = folder
    end
end

--- 按导出的关卡记录启动刷矿，矿种沿用 MiningRockData 的模型和耐久配置。
function Service.Init()
    local root = Instance.new("Folder")
    root.Name = "MineLevelOres"
    root.Parent = FXLoader:Workspace("Decorations")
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
                assert(scale > 0 and hits > 0 and hits % 1 == 0, "Invalid scale or hit count: " .. rockConfig.ModelPath)
                rock = {
                    Config = rockConfig,
                    Template = template,
                    Height = size.Y * scale,
                    Diameter = Vector2.new(size.X, size.Z).Magnitude * scale,
                    BoundsToPivot = CFrame.new(boundsToPivot.Position * scale) * boundsToPivot.Rotation,
                    Hits = hits,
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
