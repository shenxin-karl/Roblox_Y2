-- 在本地显示服务器为轨道生成的永久黑洞。
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local FX = _G.FX
local FXLoader = FX.Loader
local Settings = FXLoader:RequireShared("Scripts.Game.Shared.MiningSettings")
local DISC_ROTATION = CFrame.Angles(0, 0, math.pi / 2)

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
    part.CastShadow = false
    part.Parent = parent
    return part
end

--- 将黑洞贴在轨面上，用亮边和向内旋转的光束标明洞口。
--- @param pose CFrame 黑洞在轨面上的位置与轨道朝向。
--- @return Folder 洞口的本地特效容器。
--- @return Part 旋转光束和粒子的中心。
local function CreateTrap(pose)
    local trap = Instance.new("Folder")
    trap.Name = "LocalMineRideTrap"
    local disc = pose * DISC_ROTATION
    local aura = CreatePart(trap, Enum.PartType.Cylinder, Vector3.new(0.06, 12, 12),
        Color3.fromRGB(118, 35, 232), Enum.Material.Neon, disc)
    aura.Transparency = 0.55
    CreatePart(trap, Enum.PartType.Cylinder, Vector3.new(0.06, 11.2, 11.2),
        Color3.fromRGB(218, 113, 255), Enum.Material.Neon, disc + Vector3.yAxis * 0.03)
    local diameter = 2 * Settings.MineBlackHoleRadius
    local core = CreatePart(trap, Enum.PartType.Cylinder, Vector3.new(0.08, diameter, diameter),
        Color3.fromRGB(7, 2, 16), Enum.Material.SmoothPlastic, disc + Vector3.yAxis * 0.08)

    for side = -1, 1, 2 do
        local outer = Instance.new("Attachment", core)
        outer.CFrame = CFrame.fromMatrix(Vector3.new(3.2, 5.1 * side, 0),
            Vector3.new(-0.2, 0, side).Unit, Vector3.yAxis)
        local inner = Instance.new("Attachment", core)
        inner.CFrame = CFrame.fromMatrix(Vector3.new(0.25, 0, 1.25 * side),
            Vector3.new(-0.3, -side, 0).Unit, Vector3.zAxis)
        local arc = Instance.new("Beam")
        arc.Attachment0, arc.Attachment1 = outer, inner
        arc.CurveSize0, arc.CurveSize1 = 4.5, 2.6
        arc.Width0, arc.Width1 = 0.75, 0.15
        arc.Segments = 16
        arc.FaceCamera = true
        arc.LightInfluence = 0
        arc.LightEmission = 1
        arc.Color = ColorSequence.new(Color3.fromRGB(158, 60, 255), Color3.fromRGB(243, 173, 255))
        arc.Transparency = NumberSequence.new(0.18, 0.4)
        arc.Parent = core
    end

    local motes = Instance.new("ParticleEmitter")
    motes.Texture = "rbxasset://textures/particles/sparkles_main.dds"
    motes.Color = ColorSequence.new(Color3.fromRGB(210, 158, 255), Color3.fromRGB(92, 28, 182))
    motes.Lifetime = NumberRange.new(0.5, 0.85)
    motes.Speed = NumberRange.new(4, 8)
    motes.Rate = 44
    motes.SpreadAngle = Vector2.new(38, 38)
    motes.EmissionDirection = Enum.NormalId.Right
    motes.Size = NumberSequence.new(0.48, 0)
    motes.LightEmission = 1
    motes.Parent = core

    trap.Parent = workspace
    return trap, core
end

--- 监听轨道上的洞口，后来加入的玩家也能看到已生成的黑洞。
function CMineRideTrapEffects.Init()
    local cores = {}
    --- @param marker CFrameValue 服务端同步的轨道黑洞位置。
    local function AddTrap(marker)
        if not cores[marker] then
            local trap, core = CreateTrap(marker.Value)
            cores[marker] = core
        end
    end
    CollectionService:GetInstanceAddedSignal("MineRailBlackHole"):Connect(AddTrap)
    for index, marker in CollectionService:GetTagged("MineRailBlackHole") do
        AddTrap(marker)
    end
    RunService.PreRender:Connect(function()
        local rotation = CFrame.Angles(0, os.clock() * 2.8, 0) * DISC_ROTATION
        for marker, core in cores do
            core.CFrame = marker.Value * rotation + Vector3.yAxis * 0.08
        end
    end)
end

return CMineRideTrapEffects
