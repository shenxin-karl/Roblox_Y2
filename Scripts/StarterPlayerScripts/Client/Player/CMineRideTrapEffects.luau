-- 在本地显示服务端标记的轨道炸弹。
local CollectionService = game:GetService("CollectionService")
local FXLoader = _G.FX.Loader
local Settings = FXLoader:RequireShared("Scripts.Game.Shared.MiningSettings")
local CMineRideTrapEffects = {}

--- 创建只用于显示的部件，避免影响矿车、玩家和场景查询。
--- @param parent Folder 本地陷阱容器。
--- @param shape Enum.PartType 部件形状。
--- @param size Vector3 部件尺寸。
--- @param color Color3 部件颜色。
--- @param material Enum.Material 部件材质。
--- @param pose CFrame 部件初始位置和朝向。
--- @return Part 本地显示部件。
local function CreatePart(parent, shape, size, color, material, pose)
    local part = Instance.new("Part")
    part.Shape, part.Size, part.Color, part.Material, part.CFrame = shape, size, color, material, pose
    part.Anchored = true
    part.CanCollide = false
    part.CanTouch = false
    part.CanQuery = false
    part.CastShadow = true
    part.Parent = parent
    return part
end

--- 在轨道陷阱上方显示朝向镜头的警示，方便玩家提前判断换轨方向。
--- @param pose CFrame 轨道陷阱的定位。
--- @return Folder 包含警示标记的本地显示容器。
local function CreateBomb(pose)
    local bomb = Instance.new("Folder")
    bomb.Name = "LocalMineRideBomb"
    local width = Settings.MineBombRadius
    local upright = CFrame.Angles(0, 0, math.pi / 2)
    for index = 0, 6 do
        local angle = index * math.pi / 3
        local offset = if index == 0 then Vector3.zero
            else Vector3.new(math.cos(angle), 0, math.sin(angle)) * width / 3
        local height = width * (if index == 0 then 0.98 else 0.87)
        CreatePart(bomb, Enum.PartType.Cylinder, Vector3.new(height, width / 3, width / 3),
            if index % 2 == 0 then Color3.fromRGB(205, 48, 38) else Color3.fromRGB(173, 33, 29),
            Enum.Material.SmoothPlastic, pose * CFrame.new(offset + Vector3.yAxis * height / 2) * upright)
    end
    for _, level in {0.19, 0.67} do
        CreatePart(bomb, Enum.PartType.Cylinder, Vector3.new(width * 0.09, width, width),
            Color3.fromRGB(65, 69, 75), Enum.Material.DiamondPlate, pose * CFrame.new(0, width * level, 0) * upright)
    end
    for _, side in {-1, 1} do
        local platePose = pose * CFrame.new(0, width * 0.43, side * width * 0.47)
        local plate = CreatePart(bomb, Enum.PartType.Block, Vector3.new(width * 0.66, width * 0.32, 0.1),
            Color3.fromRGB(246, 213, 143), Enum.Material.SmoothPlastic, platePose)
        local sign = Instance.new("SurfaceGui")
        sign.Face = if side == -1 then Enum.NormalId.Front else Enum.NormalId.Back
        sign.CanvasSize = Vector2.new(256, 124)
        sign.Parent = plate
        local label = Instance.new("TextLabel")
        label.AutoLocalize = false
        label.Size = UDim2.fromScale(1, 1)
        label.BackgroundTransparency = 1
        label.Font = Enum.Font.GothamBlack
        label.TextColor3 = Color3.fromRGB(63, 23, 17)
        label.TextScaled = true
        label.Text = "TNT"
        label.Parent = sign
    end
    local fusePose = pose * CFrame.new(0, width * 0.97, 0) * CFrame.Angles(0, 0, math.rad(-32))
    CreatePart(bomb, Enum.PartType.Cylinder, Vector3.new(1.15, 0.23, 0.23),
        Color3.fromRGB(190, 144, 89), Enum.Material.Fabric, fusePose * CFrame.new(0, 0.55, 0) * upright)
    local tip = CreatePart(bomb, Enum.PartType.Ball, Vector3.one * 0.28,
        Color3.fromRGB(255, 180, 52), Enum.Material.Neon, fusePose * CFrame.new(0, 1.13, 0))
    local sparks = Instance.new("ParticleEmitter")
    sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
    sparks.Color = ColorSequence.new(tip.Color, Color3.fromRGB(240, 67, 18))
    sparks.LightEmission = 1
    sparks.Size = NumberSequence.new(0.22, 0)
    sparks.Rate = 14
    sparks.Speed = NumberRange.new(2, 4)
    sparks.Lifetime = NumberRange.new(0.15, 0.3)
    sparks.SpreadAngle = Vector2.new(55, 55)
    sparks.Parent = tip

    local warning = Instance.new("BillboardGui")
    warning.Name = "TrackWarning"
    warning.Size = UDim2.fromOffset(42, 42)
    warning.StudsOffsetWorldSpace = Vector3.new(0, 2.5, 0)
    warning.MaxDistance = 150
    warning.AlwaysOnTop = true
    warning.Parent = tip
    local icon = Instance.new("TextLabel")
    icon.AutoLocalize = false
    icon.Size = UDim2.fromScale(1, 1)
    icon.BackgroundColor3 = Color3.fromRGB(215, 25, 34)
    icon.BorderSizePixel = 0
    icon.Font = Enum.Font.GothamBlack
    icon.Text = "!"
    icon.TextScaled = true
    icon.TextColor3 = Color3.new(1, 1, 1)
    icon.Parent = warning
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0.5, 0)
    corner.Parent = icon
    local border = Instance.new("UIStroke")
    border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    border.Color = Color3.fromRGB(255, 225, 65)
    border.Thickness = 3
    border.Parent = icon
    bomb.Parent = workspace
    return bomb
end

function CMineRideTrapEffects.Init()
    local bombs = {}
    local function AddBomb(marker)
        if not bombs[marker] then
            bombs[marker] = CreateBomb(marker.Value)
        end
    end
    CollectionService:GetInstanceAddedSignal("MineRailBomb"):Connect(AddBomb)
    CollectionService:GetInstanceRemovedSignal("MineRailBomb"):Connect(function(marker)
        local bomb = bombs[marker]
        if bomb then
            bomb:Destroy()
            bombs[marker] = nil
        end
    end)
    for index, marker in CollectionService:GetTagged("MineRailBomb") do
        AddBomb(marker)
    end
end

return CMineRideTrapEffects
