-- 公共矿场的场景路径、矿石标记和刷新规则。
local FX = _G.FX
local FXLoader = FX.Loader

local Settings = {
    GroundPath = "Decorations.MiningAreaDecorations.QuarryGround.InnerMiningSurface",
    BeltPath = "Decorations.MiningAreaDecorations.OreRingConveyor",
    BeltLapTime = 42,
    RockTag = "PublicMiningRock",
    MineableAttribute = "MineableOre",
    OrePromptName = "MineOre",
    OreHitDistance = 9,
    RequestCooldown = 0.4,
    RefreshAttribute = "PublicOreRefreshAt",
    QuarryVerticalRange = 12,
    MineBlackHoleRadius = 5,
}

--- 倒地和起身期间禁止采矿、追击命中和传送。
--- @param humanoid Humanoid 当前角色控制器。
--- @return boolean 角色是否尚未起身。
function Settings.IsKnockedDown(humanoid)
    local state = humanoid:GetState()
    return humanoid.PlatformStand or state == Enum.HumanoidStateType.FallingDown
        or state == Enum.HumanoidStateType.Ragdoll or state == Enum.HumanoidStateType.GettingUp
end

--- 按矿种复制水晶外观，用于掉落和背负。
--- @param rockId number 对应矿种的配置编号。
--- @return BasePart 水晶部件。
function Settings.CreateOreCrystal(rockId)
    local template = FXLoader:Shared(_G.GameConfig.MiningRockData[rockId].ModelPath)
    local crystal = template:FindFirstChild("Crystals", true):FindFirstChildWhichIsA("BasePart"):Clone()
    for _, node in crystal:GetDescendants() do
        if node:IsA("JointInstance") or node:IsA("Constraint") then
            node:Destroy()
        end
    end
    crystal.Size *= 1.8 / math.max(crystal.Size.X, crystal.Size.Y, crystal.Size.Z)
    crystal.CanCollide, crystal.CanTouch, crystal.CanQuery = false, false, false
    crystal.Massless = true
    return crystal
end

--- 按横放的椭圆矿面判断刷新区，距地太远也不算在矿区内。
--- @param ground BasePart 横放的矿面。
--- @param position Vector3 角色根部位置。
--- @return boolean 是否在矿区内。
function Settings.IsInQuarry(ground, position)
    local offset = ground.CFrame:PointToObjectSpace(position)
    local size = ground.Size
    return math.abs(offset.X) <= Settings.QuarryVerticalRange
        and (offset.Y / (size.Y / 2)) ^ 2 + (offset.Z / (size.Z / 2)) ^ 2 <= 1
end

return Settings
