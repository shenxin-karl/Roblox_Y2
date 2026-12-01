-- 熔炉专用本地镜头和出胚特效；不写入场景模板或武器数据。
local Lighting = game:GetService("Lighting")
local FX = _G.FX
local WeaponVisual = FX.Loader:RequireShared("Scripts.Game.Shared.WeaponVisual")
local Scene = {}
Scene.__index = Scene
-- 对齐《锻剑成功音效》的入场、定型重拍和片尾，保留最后 0.4 秒淡出。
Scene.Movie = table.freeze({Enter = 0.44, Impact = 1.22, Fade = 2.5, Duration = 2.9})

local White = Color3.fromRGB(227, 231, 238)
local Blue = Color3.fromRGB(78, 179, 255)
local Purple = Color3.fromRGB(189, 105, 255)
local Gold = Color3.fromRGB(255, 197, 74)
local Warm = Color3.fromRGB(255, 148, 63)
local Black = Color3.new(0, 0, 0)
local HighlightWhite = Color3.new(1, 1, 1)
local BurstColors = {White, Blue, Purple, Gold}
local BlankHeight = 3.3

--- 生成不参与物理或拾取的本地特效部件。
--- @param parent Instance 本轮特效根节点。
--- @param color Color3 霓虹颜色。
--- @return Part 本地特效部件。
local function EffectPart(parent, color)
    local part = Instance.new("Part")
    part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = true, false, false, false
    part.CastShadow, part.Material, part.Color = false, Enum.Material.Neon, color
    part.Transparency = 1
    part.Parent = parent
    return part
end

--- 记录并隐藏角色外观和附属效果，避免遮住武器。
--- @param node Instance 角色的节点。
--- @param parts table 保存部件的原本地透明度。
--- @param effects table 保存效果的原启用状态。
local function HideCharacterNode(node, parts, effects)
    if node:IsA("BasePart") or node:IsA("Decal") then
        parts[node] = node.LocalTransparencyModifier
        node.LocalTransparencyModifier = 1
    elseif node:IsA("Light") or node:IsA("Fire") or node:IsA("Smoke") or node:IsA("ParticleEmitter")
        or node:IsA("Beam") or node:IsA("Trail") or node:IsA("Sparkles") or node:IsA("Highlight")
        or node:IsA("BillboardGui") or node:IsA("SurfaceGui") then
        effects[node] = node.Enabled
        node.Enabled = false
    end
end

--- 打开以剑胚为中心的本地镜头，隐藏当前角色和炉罩。
--- @param hearth BasePart 本人炉台的交互锚点。
--- @param humanoid Humanoid 当前角色，用于选取镜头侧面和临时隐藏角色。
--- @return table 本轮镜头及特效对象。
function Scene.New(hearth, humanoid)
    local camera = workspace.CurrentCamera
    local front = hearth.CFrame.LookVector
    local characterPosition = humanoid.RootPart.Position
    local side = if (characterPosition - hearth.Position):Dot(hearth.CFrame.RightVector) >= 0 then 1 else -1
    local folder = Instance.new("Folder")
    folder.Name = "LocalSmeltScene"
    local blank = Instance.new("Model")
    blank.Name = "SwordBlankPreview"
    local root = WeaponVisual.Create(1, BlankHeight)
    root.Parent = blank
    blank.PrimaryPart = root
    blank.Parent = folder

    -- 剑胚在炉台前沿上方，而不是炉罩内。
    local origin = hearth.Position + hearth.CFrame.UpVector * (hearth.Size.Y / 2 + 0.65) + front * (hearth.Size.Z * 0.48)
    local heat = EffectPart(folder, Warm)
    heat.Position = origin
    local light = Instance.new("PointLight")
    light.Color, light.Range, light.Brightness = Warm, 14, 0
    light.Parent = heat
    local edge = Instance.new("Highlight")
    edge.FillTransparency, edge.OutlineTransparency = 1, 0.72
    edge.OutlineColor = Warm
    edge.DepthMode = Enum.HighlightDepthMode.Occluded
    edge.Adornee = blank
    edge.Parent = folder
    local glint = EffectPart(folder, White)
    local glintLight = Instance.new("PointLight")
    glintLight.Range, glintLight.Brightness = 4, 0
    glintLight.Parent = glint
    local grade = Instance.new("ColorCorrectionEffect")
    grade.Name = "LocalSmeltGrade"
    grade.Parent = Lighting
    local motes = {}
    for index = 1, 10 do
        local mote = EffectPart(folder, Warm)
        mote.Shape, mote.Size = Enum.PartType.Ball, Vector3.one * 0.18
        motes[index] = mote
    end
    local self = setmetatable({
        _camera = camera, _cameraType = camera.CameraType, _originalCFrame = camera.CFrame,
        _originalFocus = camera.Focus, _fov = camera.FieldOfView, _fovMode = camera.FieldOfViewMode,
        _origin = origin, _direction = (front + hearth.CFrame.RightVector * side * 0.22).Unit,
        _folder = folder, _blank = blank, _grade = grade, _light = light,
        _edge = edge, _motes = motes, _glint = glint, _glintLight = glintLight,
        _furnaceParts = {}, _furnaceEffects = {},
        _characterParts = {}, _characterEffects = {},
        _humanoid = humanoid, _displayDistanceType = humanoid.DisplayDistanceType,
    }, Scene)
    for _, node in ipairs(hearth.Parent:GetDescendants()) do
        if node:IsA("BasePart") then
            self._furnaceParts[node] = node.LocalTransparencyModifier
            node.LocalTransparencyModifier = 1
        elseif node:IsA("Light") or node:IsA("Fire") or node:IsA("Smoke") or node:IsA("ParticleEmitter")
            or node:IsA("Beam") or node:IsA("Trail") or node:IsA("Sparkles") then
            self._furnaceEffects[node] = node.Enabled
            node.Enabled = false
        end
    end
    local character = humanoid.Parent
    for index, node in ipairs(character:GetDescendants()) do
        HideCharacterNode(node, self._characterParts, self._characterEffects)
    end
    self._characterAdded = character.DescendantAdded:Connect(function(node)
        HideCharacterNode(node, self._characterParts, self._characterEffects)
    end)
    self._characterRemoving = character.DescendantRemoving:Connect(function(node)
        local transparency, enabled = self._characterParts[node], self._characterEffects[node]
        if transparency ~= nil then
            node.LocalTransparencyModifier = transparency
            self._characterParts[node] = nil
        elseif enabled ~= nil then
            node.Enabled = enabled
            self._characterEffects[node] = nil
        end
    end)
    humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
    camera.CameraType = Enum.CameraType.Scriptable
    camera.FieldOfViewMode = Enum.FieldOfViewMode.Vertical
    camera.FieldOfView = 43
    self:Update(0, nil, 0.82, 0, nil)
    folder.Parent = workspace
    return self
end

--- 重播前撤掉上一段的光环和档位颜色，等待新一轮定型。
function Scene:ResetImpact()
    if self._aura then
        self._aura:Destroy()
        self._aura = nil
    end
    self._light.Color, self._edge.OutlineColor = Warm, Warm
end

--- 定型时复制原版光环；各档只替换粒子和灯光配色。
--- @param tier number 最终体型档位。
function Scene:Impact(tier)
    local color = BurstColors[tier]
    self._light.Color, self._edge.OutlineColor, self._edge.FillColor = color, color, color
    local aura = FX.Loader:Shared("Assets.Decorations.SmeltCinemaAura"):Clone()
    for _, node in ipairs(aura:GetDescendants()) do
        if node:IsA("ParticleEmitter") then
            local points = {}
            for index, point in ipairs(node.Color.Keypoints) do
                local value = point.Value
                local brightness = math.max(value.R, value.G, value.B)
                local tint = brightness * 0.4 * math.min(value.R, value.G, value.B)
                points[index] = ColorSequenceKeypoint.new(point.Time,
                    Black:Lerp(color:Lerp(HighlightWhite, tint), brightness))
            end
            node.Color = ColorSequence.new(points)
        elseif node:IsA("PointLight") then
            node.Color = color
        end
    end
    self._aura = aura
end

--- 每帧将镜头对准剑胚中心；后拉幅度小于模型成长幅度，保留体积变化。
--- @param opened number 自打开起经过的秒数。
--- @param movie number? 自收到成功回执起经过的秒数。
--- @param scale number 当前剑胚相对基准的实际倍率。
--- @param cinema number 黑边入退场强度，同时控制环境压暗。
--- @param tier number? 最终档，只有成功段会传入。
function Scene:Update(opened, movie, scale, cinema, tier)
    local camera = self._camera
    for node in pairs(self._characterParts) do
        if node.LocalTransparencyModifier ~= 1 then
            node.LocalTransparencyModifier = 1
        end
    end
    local lift = math.clamp(opened / 0.8, 0, 1)
    local rise = math.clamp((movie or 0) / Scene.Movie.Enter, 0, 1)
    local center = self._origin + Vector3.yAxis * (BlankHeight * scale / 2 + 0.06 + 0.48 * lift + 0.6 * rise)
    if self._blank:GetScale() ~= scale then
        self._blank:ScaleTo(scale)
    end
    self._blank:PivotTo(CFrame.lookAt(center, center + self._direction) * CFrame.Angles(0, math.rad(23), 0))
    if self._aura and not self._aura.Parent then
        self._aura:ScaleTo(self._blank.PrimaryPart.Size.Y / 5)
        self._aura:PivotTo(self._blank:GetPivot())
        self._aura.Parent = self._blank
    end
    local viewport = camera.ViewportSize
    local aspect = viewport.X / math.max(viewport.Y, 1)
    local distance = (10.6 + math.max(0, scale - 1) * 6.5 + 0.6 * (1 - rise))
        * (1 + math.max(0, 0.72 - aspect) * 0.55)
    local right = Vector3.yAxis:Cross(self._direction)
    local eye = center + self._direction * distance + Vector3.yAxis * (1.55 + scale * 0.3)
    local impactTime = (movie or 0) - Scene.Movie.Impact
    if tier and tier >= 3 and impactTime >= 0 and impactTime < 0.21 then
        local shake = (tier - 2) * 0.085 * (1 - impactTime / 0.21)
        eye += right * math.sin(impactTime * 92) * shake
    end
    camera.CFrame = CFrame.lookAt(eye, center)
    camera.Focus = CFrame.new(center)
    self._grade.Brightness, self._grade.Saturation = -0.09 * cinema, -0.12 * cinema

    local attracting = not movie or movie < Scene.Movie.Impact
    for index, mote in ipairs(self._motes) do
        local phase = (opened * (if movie then 1.6 else 0.75) + index / #self._motes) % 1
        local angle = index * 2.4 + opened * 1.4
        local approachColor = if tier == 2 then Blue else Warm
        mote.Color = approachColor
        local offset = Vector3.new(math.cos(angle), -0.45, math.sin(angle)) * (2.6 * (1 - phase))
        mote.Position = self._origin:Lerp(center, phase) + offset
        mote.Transparency = if attracting then 1 - 0.62 * math.sin(phase * math.pi) else 1
    end
    if self._aura and impactTime < Scene.Movie.Fade - Scene.Movie.Impact then
        local glow = math.clamp(1 - impactTime / 0.68, 0, 1)
        self._light.Brightness, self._edge.OutlineTransparency = 0.8 + glow * (tier + 2), 0.72 - glow * 0.58
        self._edge.FillTransparency = 1 - glow * 0.16
        -- 扫光峰值对齐音效约 1.89 秒的第二个重拍。
        local sweep = math.clamp((impactTime - 0.38) / 0.57, 0, 1)
        self._glint.Position = center + Vector3.yAxis * ((sweep - 0.5) * BlankHeight * scale)
        self._glintLight.Brightness = 2 * math.sin(sweep * math.pi)
    else
        self._edge.FillTransparency, self._edge.OutlineTransparency, self._glintLight.Brightness = 1, 0.72, 0
        self._light.Brightness = if attracting then 0.8 + 1.6 * lift else 0.8
    end
end

--- 相机对象被替换后放弃旧镜头，交还当前引擎镜头控制。
--- @return boolean 当前相机仍属于本轮场景。
function Scene:HasCamera()
    return self._camera == workspace.CurrentCamera and self._camera.CameraType == Enum.CameraType.Scriptable
end

--- 还原角色和炉台并释放本地演出；不覆盖已接管的其他镜头。
function Scene:Destroy()
    self._characterAdded:Disconnect()
    self._characterRemoving:Disconnect()
    for node, transparency in pairs(self._characterParts) do
        node.LocalTransparencyModifier = transparency
    end
    for node, enabled in pairs(self._characterEffects) do
        node.Enabled = enabled
    end
    self._humanoid.DisplayDistanceType = self._displayDistanceType
    if self:HasCamera() then
        local camera = self._camera
        camera.CFrame, camera.Focus = self._originalCFrame, self._originalFocus
        camera.FieldOfViewMode, camera.FieldOfView = self._fovMode, self._fov
        camera.CameraType = self._cameraType
    end
    for node, transparency in pairs(self._furnaceParts) do
        node.LocalTransparencyModifier = transparency
    end
    for node, enabled in pairs(self._furnaceEffects) do
        node.Enabled = enabled
    end
    self._grade:Destroy()
    self._folder:Destroy()
end

return Scene
