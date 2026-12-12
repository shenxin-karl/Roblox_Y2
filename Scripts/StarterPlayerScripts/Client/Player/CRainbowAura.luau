-- 彩虹变异的常驻光带，控制点固定在同一个旋转挂点下。
local CollectionService = game:GetService("CollectionService")
local Rainbow = {}

--- 星光在光带上短暂亮起，错开大小和寿命以免同时闪烁。
--- @param point Attachment 光带经过的挂点。
--- @param height number 缩放后的武器高度。
local function AddStars(point, height)
    local stars = Instance.new("ParticleEmitter")
    stars.Name = "Glints"
    stars.Texture = "rbxasset://textures/particles/sparkles_main.dds"
    stars.LockedToPart, stars.LightEmission, stars.LightInfluence = true, 0.8, 0
    stars.Rate, stars.Lifetime = 1.4, NumberRange.new(0.32, 0.58)
    stars.Speed = NumberRange.new(0, height * 0.07)
    stars.SpreadAngle = Vector2.new(75, 75)
    stars.Size = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0),
        NumberSequenceKeypoint.new(0.35, height * 0.055, height * 0.018),
        NumberSequenceKeypoint.new(1, 0),
    })
    stars.Parent = point
end

--- 从护手到剑尖绕一圈又四分之一，按螺线切线连接各段，末端逐渐收窄。
--- @param aura Attachment 护手附近的变异挂点。
--- @param size Vector3 武器包围盒尺寸。
--- @param model Model 仅描边可见外观，避免描出透明根部件。
--- @return Highlight 随光带变色的外轮廓。
local function CreateRibbons(aura, size, model)
    local radius = math.max(size.X * 0.53, size.Z * 0.6, size.Y * 0.075)
    local step = size.Y * 0.71 / 5
    for side = 1, 2 do
        local previous
        for i = 0, 5 do
            local t = i / 5
            local angle = i * math.pi / 2 + (side - 1) * math.pi
            local radial = Vector3.new(math.cos(angle), 0, math.sin(angle))
            local r = radius * (1 - t ^ 3)
            local tangent = Vector3.yAxis * step + radial:Cross(Vector3.yAxis) * (r * math.pi / 2)
                - radial * (3 * radius * t ^ 2 / 5)
            local point = Instance.new("Attachment")
            point.Position = radial * r + Vector3.yAxis * (i * step)
            point.Axis = tangent.Unit
            point.Parent = aura
            local width = size.Y * (if side == 1 then 0.014 else 0.009) * math.sin(math.pi * t)
            local color = Color3.fromHSV((0.92 - t * 0.86 + (side - 1) * 0.46) % 1, 0.68, 1)
            if previous then
                local beam = Instance.new("Beam")
                beam.Attachment0, beam.Attachment1 = previous.Point, point
                beam.CurveSize0, beam.CurveSize1 = previous.Curve, tangent.Magnitude / 3
                beam.Width0, beam.Width1 = previous.Width, width
                beam.Color = ColorSequence.new(previous.Color, color)
                beam.FaceCamera, beam.LightEmission, beam.LightInfluence = true, 0.42, 0
                beam.Transparency = NumberSequence.new(if side == 1 then 0.23 else 0.4)
                beam.Segments, beam.Parent = 6, aura
            end
            if i == side or i == 4 then
                AddStars(point, size.Y)
            end
            previous = {Point = point, Curve = tangent.Magnitude / 3, Width = width, Color = color}
        end
    end
    local rim = Instance.new("Highlight")
    rim.Adornee, rim.DepthMode = model, Enum.HighlightDepthMode.Occluded
    rim.FillTransparency, rim.OutlineTransparency = 1, 0.66
    rim.Parent = aura
    return rim
end

--- 只更新场景内的彩虹武器，幸运锻造有自己的镜头光带，接管后撤下常驻层。
--- @param now number 客户端动画时间，单位秒。
function Rainbow.Update(now)
    for index, mist in ipairs(CollectionService:GetTagged("RainbowWeaponMist")) do
        if not mist:IsDescendantOf(workspace) then
            continue
        end
        local aura = mist.Parent
        local sword = aura.Parent
        if sword:FindFirstChild("FilmAura") then
            aura:Destroy()
            continue
        end
        local rim = aura:FindFirstChildOfClass("Highlight")
        if not mist.Enabled then
            if rim then
                rim.Enabled = false
            end
            continue
        end
        if not rim then
            local model = sword:FindFirstChildOfClass("Model")
            if not model then
                continue
            end
            rim = CreateRibbons(aura, sword.Size, model)
        end
        -- 升品质和受热时让锻造台的白光独占模型描边。
        local flash = sword.Name == "ForgeSword" and sword.Parent:FindFirstChild("ForgeUpgradeWhite")
        rim.Enabled = not (flash and flash.Enabled and flash.Adornee == rim.Adornee)
        aura.Orientation = Vector3.new(0, now * 65 % 360, 0)
        rim.OutlineColor = Color3.fromHSV(now / 7 % 1, 0.55, 1)
    end
end

return Rainbow
