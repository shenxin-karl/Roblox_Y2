-- 三处武器展示共用模型映射；只克隆模板，不修改导入资源。
local FX = _G.FX
local FXLoader = FX.Loader
local GameEnum = FXLoader:RequireFromParent(script, "GameEnum")
local SwordRules = FXLoader:RequireFromParent(script, "SwordRules")
local Templates = {}
for quality, weapon in pairs(_G.GameConfig.WeaponData) do
    Templates[quality] = FXLoader:Shared(weapon.ModelPath)
end
local MutationTemplates = {}
for grade, mutation in pairs(_G.GameConfig.MiningRockData) do
    if mutation.OreEffectPath then
        MutationTemplates[mutation.MutationId] = FXLoader:Shared(mutation.OreEffectPath)
    end
end
local Visual = {}

-- 以剑长为单位描述粒子的起点、平均终点和峰值直径。只取矿石的局部粒子，跳过整圈光环。
local BladeLayers = {
    Poison = {
        {Path = "Base1.CoilingVenom", From = Vector3.new(-0.07, -0.23, 0), To = Vector3.new(0.06, 0.25, 0), Size = 0.24},
        {Path = "Base1.AcidBubbles", From = Vector3.new(0.08, -0.18, 0), To = Vector3.new(0.13, 0.35, 0), Size = 0.08},
        {Path = "Base3.AcidBubbles", From = Vector3.new(-0.09, 0.04, 0), To = Vector3.new(-0.13, 0.49, 0), Size = 0.055},
    },
    Flame = {
        {Path = "Base1.RisingFlame", From = Vector3.new(-0.065, -0.24, 0), To = Vector3.new(-0.04, 0.26, 0), Size = 0.28},
        {Path = "Base2.AmberTongues", From = Vector3.new(0.07, -0.13, 0), To = Vector3.new(0.03, 0.45, 0), Size = 0.22},
        {Path = "Base1.Cinders", From = Vector3.new(0, -0.1, 0), To = Vector3.new(0, 0.62, 0), Size = 0.09},
    },
    Frostbite = {
        {Path = "Base1.ColdMist", From = Vector3.new(0, -0.19, 0), To = Vector3.new(-0.12, -0.05, 0), Size = 0.26},
        {Path = "Perimeter1.FrostBloom", From = Vector3.new(0.07, 0.12, 0), To = Vector3.new(0.12, 0.19, 0), Size = 0.21},
        {Path = "High1.DriftingSnow", From = Vector3.new(-0.04, 0.48, 0), To = Vector3.new(-0.09, -0.25, 0), Size = 0.11},
    },
    Thunderstorm = {
        {Path = "Perimeter1.ChargedAir", From = Vector3.new(0, 0.04, 0), To = Vector3.new(0, 0.16, 0), Size = 0.25},
        {Path = "High1.ForkLightning", From = Vector3.new(-0.09, 0.33, 0), To = Vector3.new(0.02, 0.14, 0), Size = 0.39},
        {Path = "High2.ForkLightning", From = Vector3.new(0.08, 0.04, 0), To = Vector3.new(-0.04, -0.17, 0), Size = 0.32},
    },
    Starlight = {
        {Path = "Perimeter1.ShootingStar", From = Vector3.new(-0.19, -0.14, 0), To = Vector3.new(0.16, 0.39, 0), Size = 0.17},
        {Path = "Perimeter2.FineStarTrail", From = Vector3.new(-0.16, -0.21, 0), To = Vector3.new(0.19, 0.32, 0), Size = 0.08},
        {Path = "Perimeter3.FineStarTrail", From = Vector3.new(-0.07, 0.29, 0), To = Vector3.new(-0.12, 0.51, 0), Size = 0.06},
    },
    DarkCorrosion = {
        {Path = "Base1.ShadowFog", From = Vector3.new(-0.07, 0.32, 0), To = Vector3.new(-0.12, -0.27, 0), Size = 0.27},
        {Path = "Perimeter1.VioletFractures", From = Vector3.new(0.04, -0.14, 0.055), To = Vector3.new(0.09, 0.26, 0), Size = 0.29},
        {Path = "Perimeter2.VioletFractures", From = Vector3.new(-0.16, -0.22, -0.055), To = Vector3.new(-0.06, 0.08, 0), Size = 0.19},
    },
}

-- 亮点从浅色闪光过渡到元素色，柔光降低不透明度，避免叠成一片白。
local LightColors = {
    Flame = ColorSequence.new(Color3.fromRGB(255, 246, 139), Color3.fromRGB(255, 67, 9)),
    Frostbite = ColorSequence.new(Color3.fromRGB(221, 255, 255), Color3.fromRGB(34, 145, 255)),
    Thunderstorm = ColorSequence.new(Color3.fromRGB(192, 243, 255), Color3.fromRGB(97, 76, 255)),
    Starlight = ColorSequence.new(Color3.fromRGB(255, 254, 211), Color3.fromRGB(255, 163, 23)),
    Poison = ColorSequence.new(Color3.fromRGB(211, 255, 92), Color3.fromRGB(12, 220, 97)),
    DarkCorrosion = ColorSequence.new(Color3.fromRGB(255, 119, 247), Color3.fromRGB(114, 22, 255)),
}

--- 用短寿命亮点和扩散后淡出的柔光衬托元素粒子，两层共用剑身上的发射点。
--- @param point Attachment 朝向粒子运动方向的挂点。
--- @param height number 剑长。
--- @param kind string 变异模板名。
--- @param spark boolean 亮点使用更短的寿命和更大的发散角。
local function AddLightParticles(point, height, kind, spark)
    local light = Instance.new("ParticleEmitter")
    light.Name = if spark then "Glints" else "Radiance"
    light.Texture = if spark then "rbxasset://textures/particles/sparkles_main.dds"
        else "rbxasset://textures/particles/forcefield_glow_main.dds"
    light.Color = LightColors[kind]
    light.LightInfluence = 0
    light.LightEmission = if spark then 1 else 0.72
    light.Brightness = if spark then 3 else 1.55
    light.LockedToPart = true
    light.EmissionDirection = Enum.NormalId.Front
    light.Rate = if spark then 13 else 7
    light.Lifetime = if spark then NumberRange.new(0.24, 0.56) else NumberRange.new(0.48, 0.75)
    light.Speed = if spark then NumberRange.new(height * 0.37, height * 0.85)
        else NumberRange.new(height * 0.24, height * 0.48)
    light.SpreadAngle = if spark then Vector2.new(42, 42) else Vector2.new(18, 18)
    light.Rotation = NumberRange.new(-180, 180)
    light.RotSpeed = NumberRange.new(-115, 115)
    local size = height * (if spark then 0.082 else 0.34)
    light.Size = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0),
        NumberSequenceKeypoint.new(if spark then 0.16 else 0.42, size, size * 0.35),
        NumberSequenceKeypoint.new(1, if spark then 0 else size * 1.3),
    })
    light.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 1),
        NumberSequenceKeypoint.new(0.18, if spark then 0.04 else 0.65),
        NumberSequenceKeypoint.new(1, 1),
    })
    if spark then
        if kind == "Flame" then
            light.Texture = "rbxasset://textures/particles/fire_sparks_main.dds"
            light.Speed = NumberRange.new(height * 0.68, height * 1.15)
            light.SpreadAngle = Vector2.new(20, 20)
        elseif kind == "Thunderstorm" then
            light.Lifetime = NumberRange.new(0.09, 0.2)
            light.SpreadAngle = Vector2.new(85, 85)
            light.Rate = 22
        elseif kind == "Frostbite" or kind == "Poison" then
            light.Speed = NumberRange.new(height * 0.12, height * 0.35)
            light.Lifetime = NumberRange.new(0.5, 0.95)
            light.Rate = 8
        elseif kind == "Starlight" then
            light.SpreadAngle = Vector2.new(12, 12)
            light.Lifetime = NumberRange.new(0.46, 0.82)
        end
    end
    light.Parent = point
end

--- 保留模板的贴图和淡入淡出曲线，按寿命换算速度，让不同体型的剑拥有相同的粒子行程比例。
--- @param root Part 已缩放的武器根部件。
--- @param template BasePart 对应变异的矿石特效模板。
local function ApplyBladeLayers(root, template)
    local height = root.Size.Y
    local aura = Instance.new("Attachment")
    aura.Name = "MutationAura"
    for index, layer in ipairs(BladeLayers[template.Name]) do
        local point = Instance.new("Attachment")
        point.CFrame = CFrame.lookAt(layer.From * height, layer.To * height, Vector3.zAxis)
        point.Parent = aura
        if index == 1 then
            AddLightParticles(point, height, template.Name, false)
        elseif index == 2 then
            AddLightParticles(point, height, template.Name, true)
        end
        local emitter = FXLoader:Here(template, "Overlay." .. layer.Path):Clone()
        emitter.LockedToPart = true
        emitter.EmissionDirection = Enum.NormalId.Front
        emitter.Acceleration, emitter.Drag = Vector3.zero, 0
        if emitter.Name == "VioletFractures" then
            -- 暗雾下沉时，裂光逆向跳动，短促亮起后立即消散。
            emitter.Lifetime = NumberRange.new(0.28, 0.52)
            emitter.Rate = 7
            emitter.Color = LightColors.DarkCorrosion
            emitter.Brightness, emitter.LightEmission = 2.4, 0.78
            emitter.Rotation = NumberRange.new(-180, 180)
            emitter.SpreadAngle = Vector2.new(26, 26)
        elseif emitter.Name == "ForkLightning" then
            emitter.Lifetime = NumberRange.new(0.12, 0.24)
            emitter.Brightness, emitter.LightEmission = 3, 0.9
        elseif emitter.Name == "FrostBloom" then
            emitter.Lifetime = NumberRange.new(0.35, 0.72)
            emitter.Rotation = NumberRange.new(-180, 180)
            emitter.Brightness, emitter.LightEmission = 2.2, 0.74
        elseif emitter.Name == "DriftingSnow" then
            emitter.SpreadAngle = Vector2.new(19, 19)
            emitter.RotSpeed = NumberRange.new(-95, 95)
        elseif emitter.Name == "AcidBubbles" then
            emitter.SpreadAngle = Vector2.new(18, 18)
            emitter.Brightness, emitter.LightEmission = 2, 0.63
        elseif emitter.Name == "ShootingStar" then
            emitter.Lifetime = NumberRange.new(0.38, 0.68)
            emitter.Brightness, emitter.LightEmission = 2.6, 0.85
        elseif emitter.Name == "AmberTongues" then
            emitter.Lifetime = NumberRange.new(0.42, 0.73)
            emitter.Brightness, emitter.LightEmission = 2, 0.69
        end
        local lifetime = (emitter.Lifetime.Min + emitter.Lifetime.Max) / 2
        local speed = (layer.To - layer.From).Magnitude * height / lifetime
        emitter.Speed = NumberRange.new(speed * 0.85, speed * 1.15)
        local points = table.clone(emitter.Size.Keypoints)
        local peak = 0
        for pointIndex, key in ipairs(points) do
            peak = math.max(peak, key.Value + key.Envelope)
        end
        local scale = height * layer.Size / peak
        for pointIndex, key in ipairs(points) do
            points[pointIndex] = NumberSequenceKeypoint.new(key.Time, key.Value * scale, key.Envelope * scale)
        end
        emitter.Size = NumberSequence.new(points)
        emitter.Parent = point
    end
    aura.Parent = root
end

--- 彩虹武器沿用矿石的薄雾，客户端以它的显隐状态控制彩色星尘。
--- @param root Part 已按品质和体型缩放的武器根部件。
--- @param template BasePart 配置指定的彩虹矿石特效模板。
local function ApplyRainbow(root, template)
    local height = root.Size.Y
    local aura = Instance.new("Attachment")
    aura.Name = "MutationAura"
    aura.Position = Vector3.new(0, -height * 0.23, 0)
    local mist = FXLoader:Here(template, "Overlay.PrismMist1.PrismMist1"):Clone()
    mist.Rate = 3
    mist.LockedToPart = true
    mist.Speed = NumberRange.new(height * 0.22, height * 0.4)
    mist.Size = NumberSequence.new(height * 0.16, height * 0.28)
    mist.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 1),
        NumberSequenceKeypoint.new(0.28, 0.85),
        NumberSequenceKeypoint.new(1, 1),
    })
    mist:AddTag("RainbowWeaponMist")
    mist.Parent = aura
    aura.Parent = root
end

--- 按品质和体型缩放模型；有长度限制的展示场景可在缩放前封顶。
--- @param quality number 配置中存在的武器品质。
--- @param height number 基础展示高度，单位 stud。
--- @param mutationId string? 武器的变异 ID，用于挂载对应的新版粒子层。
--- @param sizePercent number? 武器体型百分数。
--- @param maxHeight number? 直立时的展示高度上限，单位 stud。
--- @return Part 包含外观模型的可定位根部件，调用方负责挂载和销毁。
function Visual.Create(quality, height, mutationId, sizePercent, maxHeight)
    local sizeTier = math.floor((quality - 1) / GameEnum.WeaponQualitiesPerSizeTier)
    height *= 1 + sizeTier * GameEnum.WeaponSizeGrowthPerTier
    if sizePercent then
        height *= sizePercent / 100
    end
    if maxHeight then
        height = math.min(height, maxHeight)
    end
    local model = Templates[quality]:Clone()
    for index, node in ipairs(model:GetDescendants()) do
        if node:IsA("BaseScript") or node:IsA("ModuleScript") then
            node:Destroy()
        end
    end
    local frame, size = model:GetBoundingBox()
    model:ScaleTo(model:GetScale() * height / size.Y)
    frame, size = model:GetBoundingBox()
    model:PivotTo(frame:Inverse() * model:GetPivot())
    local root = Instance.new("Part")
    root.Name, root.Size, root.Transparency = "Sword", size, 1
    root.Anchored, root.CanCollide, root.CanTouch, root.CanQuery = true, false, false, false
    root.Massless = true
    for index, node in ipairs(model:GetDescendants()) do
        if node:IsA("BasePart") then
            node.Anchored, node.CanCollide, node.CanTouch, node.CanQuery = false, false, false, false
            node.Massless = true
            local weld = Instance.new("WeldConstraint")
            weld.Part0, weld.Part1, weld.Parent = root, node, node
        end
    end
    model.Parent = root
    local mutation = mutationId and SwordRules.GetMutation(mutationId)
    local template = mutation and MutationTemplates[mutation.MutationId]
    if template and template.Name == "Rainbow" then
        ApplyRainbow(root, template)
    elseif template then
        ApplyBladeLayers(root, template)
    end
    return root
end

--- 挂入场景前同时定位透明根和外观；此时焊接尚未激活，不能只移动根部件。
--- @param root Part Create返回的、尚未挂入场景的武器根部件。
--- @param target CFrame 武器根部件的目标位置和朝向。
function Visual.SetCFrame(root, target)
    local model = root:FindFirstChildOfClass("Model")
    model:PivotTo(target * root.CFrame:Inverse() * model:GetPivot())
    root.CFrame = target
end

return Visual
