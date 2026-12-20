-- 公共矿场的场景路径、矿石标记和刷新规则。
local FX = _G.FX
local FXLoader = FX.Loader
local Text = FX.Text
local Mine = FXLoader:RequireFromParent(script, "GameEnum")
local Overlay = FXLoader:RequireFromParent(script, "OreVisualOverlay")
local TranslationTexts = Text.Define("MineOreReward", {
    PickUp = "Pick up ore",
})

local Common = _G.GameConfig.CommonConfig
assert(Common.OreFusionCost > 0 and Common.OreFusionCost % 1 == 0, "Invalid OreFusionCost")
assert(Common.OreFusionOutput > 0 and Common.OreFusionOutput % 1 == 0, "Invalid OreFusionOutput")
assert(Common.OreFusionDuration > 0, "Invalid OreFusionDuration")

local Settings = {
    GroundPath = "Decorations.MiningAreaDecorations.QuarryGround.InnerMiningSurface",
    BeltPath = "Decorations.MiningAreaDecorations.OreRingConveyor",
    BeltLapTime = 42,
    RockTag = "PublicMiningRock",
    MineableAttribute = "MineableOre",
    OrePromptName = "MineOre",
    PickUpText = TranslationTexts.PickUp,
    OreHitDistance = 9,
    OreVisualScale = 1.3,
    FusionCost = Common.OreFusionCost,
    FusionOutput = Common.OreFusionOutput,
    FusionDuration = Common.OreFusionDuration,
    RequestCooldown = 0.4,
    RefreshAttribute = "PublicOreRefreshAt",
    MineLevelRefreshAttribute = "MineLevelOreRefreshAt",
    ZoneHeight = 10,
    MineBombRadius = Mine.MineBombRadius,
    MineRideHoldSeconds = Mine.MineRideHoldSeconds,
    MineRideSwitchSeconds = Mine.MineRideSwitchSeconds,
    MineRideAccelSeconds = Mine.MineRideAccelSeconds,
    MineGateSpeedRetained = Mine.MineGateSpeedRetained,
    MineImpactReferenceSpeed = Mine.MineImpactReferenceSpeed,
    MineImpactSpeedCap = Mine.MineImpactSpeedCap,
    MineGateRetreatSpeed = Mine.MineGateRetreatSpeed,
    MineGateRetreatMinSeconds = Mine.MineGateRetreatMinSeconds,
    MineStationGap = Mine.MineStationGap,
    MineGuideStartGap = Mine.MineGuideStartGap,
}

-- 每个矿区、变异组合对应一个可独立堆叠的道具。编号由道具源表维护。
Settings.OreItems = {}
for itemId, item in pairs(_G.ItemConfig.Data) do
    if item.Type == "Ore" then
        local levelId, grade = item.KVTable.LevelId, item.KVTable.MutationGrade
        local variants = Settings.OreItems[levelId]
        if not variants then
            variants = {}
            Settings.OreItems[levelId] = variants
        end
        assert(not variants[grade], "Duplicate ore item for level and mutation")
        variants[grade] = itemId
    end
end

--- 合成指针到端点后折返，确认时两端使用同一显示帧。
--- @param start number 本轮起始时间。
--- @param at number 服务器同步时间。
--- @return number 指针横向比例。
function Settings.GetFusionProgress(start, at)
    local phase = ((at - start) / Settings.FusionDuration) % 2
    return 1 - math.abs(1 - phase)
end

--- 嵌套色段的边界归入更靠中心的一档。
--- @param start number 本轮起始时间。
--- @param at number 定格帧时间。
--- @return table 命中的评价配置。
function Settings.GetFusionRating(start, at)
    local distance = math.abs(Settings.GetFusionProgress(start, at) - 0.5) * 100
    local rows = _G.GameConfig.OreFusionData
    for i = #rows, 2, -1 do
        if distance <= rows[i].Radius then
            return rows[i]
        end
    end
    return rows[1]
end

--- 放下按钮与服务端都只认脚下实际命中的刷矿地面。
--- @param character Model 搬运矿石的角色。
--- @param root BasePart 角色根部件。
--- @return Vector3? 矿区内允许放下的位置。
function Settings.GetOreDropPosition(character, root)
    local ray = RaycastParams.new()
    ray.FilterDescendantsInstances = {character}
    ray.RespectCanCollide = true
    local floor = workspace:Raycast(root.Position, Vector3.new(0, -Settings.OreHitDistance, 0), ray)
    if floor and floor.Instance:HasTag("MineOreFloor") then
        return floor.Position
    end
    return nil
end

--- 倒地和起身期间禁止采矿、追击命中和传送。
--- @param humanoid Humanoid 当前角色控制器。
--- @return boolean 角色是否尚未起身。
function Settings.IsKnockedDown(humanoid)
    local state = humanoid:GetState()
    return humanoid.PlatformStand or state == Enum.HumanoidStateType.FallingDown
        or state == Enum.HumanoidStateType.Ragdoll or state == Enum.HumanoidStateType.GettingUp
end

--- 按变异配置挂上可独立移除的矿石粒子层。
--- @param model Model 已完成尺寸调整的矿石副本。
--- @param mutation table 当前矿石的变异档位。
function Settings.ApplyOreOverlay(model, mutation)
    local template = mutation.OreEffectPath and FXLoader:Shared(mutation.OreEffectPath)
    Overlay.Apply(model.PrimaryPart, template, "OreMutationOverlay")
end

--- 按统一外观倍率放大搬运晶簇，焊接后保留各个切面。
--- @param grade number 原矿区编号。
--- @param rockId number 矿石变异档位。
--- @return Model 可焊到角色上的矿石副本。
function Settings.CreateCarriedOre(grade, rockId)
    local mutation = _G.GameConfig.MiningRockData[rockId]
    local level = _G.GameConfig.MineLevelOreData[grade]
    local model = FXLoader:Shared(level.OreModelPath):Clone()
    local root = model.PrimaryPart
    model:ScaleTo(model:GetScale() * 1.8 * Settings.OreVisualScale / math.max(root.Size.X, root.Size.Y, root.Size.Z))
    for index, part in ipairs(model:GetDescendants()) do
        if part:IsA("BasePart") then
            part.Anchored = false
            part.Massless = true
            part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
            if part ~= root then
                local weld = Instance.new("WeldConstraint")
                weld.Part0, weld.Part1 = root, part
                weld.Parent = root
            end
        end
    end
    Settings.ApplyOreOverlay(model, mutation)
    return model
end

--- 采矿与回家方向标按同一刷矿地面判定，区分相邻和上下层矿区。
--- @param zone BasePart 刷矿地面。
--- @param position Vector3 角色根部位置。
--- @return boolean 是否在矿区内。
function Settings.IsInMineZone(zone, position)
    local point = zone.CFrame:PointToObjectSpace(position)
    local half = zone.Size / 2
    return zone:IsDescendantOf(workspace) and math.abs(point.X) <= half.X and math.abs(point.Z) <= half.Z
        and point.Y >= half.Y and point.Y <= half.Y + Settings.ZoneHeight
end

return Settings
