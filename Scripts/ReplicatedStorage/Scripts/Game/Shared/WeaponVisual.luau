-- 三处武器展示共用模型映射；只克隆模板，不修改导入资源。
local FX = _G.FX
local FXLoader = FX.Loader
local GameEnum = FXLoader:RequireFromParent(script, "GameEnum")
local Overlay = FXLoader:RequireFromParent(script, "OreVisualOverlay")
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

--- 彩虹武器只沿用矿石的薄雾，客户端以它的显隐状态控制光带和星光。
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
        local aura = Overlay.Apply(root, template, "MutationAura")
        for index, node in ipairs(aura:GetDescendants()) do
            if node:IsA("ParticleEmitter") then
                node.LockedToPart = true
                -- 毒雾的四个发射点在细长模型上会重叠，保留气泡亮度，用薄雾衬托轮廓。
                if node.Name == "CoilingVenom" or node.Name == "ToxicVapour" then
                    node.Rate *= 0.6
                    local points = {}
                    for pointIndex, point in ipairs(node.Transparency.Keypoints) do
                        points[pointIndex] = NumberSequenceKeypoint.new(
                            point.Time, 1 - (1 - point.Value) * 0.4, point.Envelope * 0.4
                        )
                    end
                    node.Transparency = NumberSequence.new(points)
                end
            end
        end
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
