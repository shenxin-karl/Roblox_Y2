-- 彩虹变异的常驻星尘，粒子沿剑身升起时依次变色。
local CollectionService = game:GetService("CollectionService")
local Rainbow = {}

--- 三股不同色相的星尘从护手飘向剑尖，错开大小和寿命，避免同时闪烁。
--- @param aura Attachment 护手附近的挂点。
--- @param height number 缩放后的武器高度。
local function CreateStars(aura, height)
    for index = 0, 2 do
        local hue = index / 3
        local angle = hue * math.pi * 2
        local point = Instance.new("Attachment")
        point.Position = Vector3.new(math.cos(angle), 0, math.sin(angle)) * height * 0.09
        point.Parent = aura
        local stars = Instance.new("ParticleEmitter")
        stars.Name = "Glints"
        stars.Texture = "rbxasset://textures/particles/sparkles_main.dds"
        stars.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromHSV(hue, 0.85, 1)),
            ColorSequenceKeypoint.new(0.5, Color3.fromHSV((hue + 0.16) % 1, 0.7, 1)),
            ColorSequenceKeypoint.new(1, Color3.fromHSV((hue + 0.33) % 1, 0.88, 1)),
        })
        stars.LockedToPart, stars.LightEmission, stars.LightInfluence = true, 0.72, 0
        stars.Brightness = 2.4
        stars.Rate, stars.Lifetime = 8, NumberRange.new(0.65, 1.1)
        stars.Speed = NumberRange.new(height * 0.52, height * 0.8)
        stars.SpreadAngle = Vector2.new(13, 13)
        stars.RotSpeed = NumberRange.new(-145, 145)
        stars.Size = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(0.26, height * 0.115, height * 0.045),
            NumberSequenceKeypoint.new(0.64, height * 0.045, height * 0.02),
            NumberSequenceKeypoint.new(0.8, height * 0.085, height * 0.03),
            NumberSequenceKeypoint.new(1, 0),
        })
        stars.Parent = point
    end
end

--- 幸运锻造有独立的过场特效，接管后撤下常驻星尘。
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
        if not mist.Enabled then
            continue
        end
        if not aura:FindFirstChildOfClass("Attachment") then
            CreateStars(aura, sword.Size.Y)
        end
        aura.Orientation = Vector3.new(0, now * 85 % 360, 0)
    end
end

return Rainbow
