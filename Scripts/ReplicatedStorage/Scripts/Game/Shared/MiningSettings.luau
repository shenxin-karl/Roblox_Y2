-- 公共矿场的场景路径、矿石标记和刷新规则。
local Settings = {
    GroundPath = "Decorations.MiningAreaDecorations.QuarryGround.InnerMiningSurface",
    BeltPath = "Decorations.MiningAreaDecorations.OreRingConveyor",
    BeltLapTime = 42,
    RockTag = "PublicMiningRock",
    MineableAttribute = "MineableOre",
    OrePromptName = "MineOre",
    PickaxeName = "MiningPickaxe",
    OreHitDistance = 9,
    RequestCooldown = 0.4,
    RefreshAttribute = "PublicOreRefreshAt",
    QuarryVerticalRange = 12,
}

--- 倒地和起身期间禁止采矿、追击命中和传送。
--- @param humanoid Humanoid 当前角色控制器。
--- @return boolean 角色是否尚未起身。
function Settings.IsKnockedDown(humanoid)
    local state = humanoid:GetState()
    return humanoid.PlatformStand or state == Enum.HumanoidStateType.FallingDown
        or state == Enum.HumanoidStateType.Ragdoll or state == Enum.HumanoidStateType.GettingUp
end

--- 只识别角色手里或背包里的原生矿镐。
--- @param container Instance? 角色或背包。
--- @return Tool? 容器内的矿镐。
function Settings.FindPickaxe(container)
    local pickaxe = container and container:FindFirstChild(Settings.PickaxeName)
    return if pickaxe and pickaxe:IsA("Tool") then pickaxe else nil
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
