-- 熔炉专用本地镜头和出胚特效；不写入场景模板或武器数据。
local Lighting = game:GetService("Lighting")
local FX = _G.FX
local WeaponVisual = FX.Loader:RequireShared("Scripts.Game.Shared.WeaponVisual")
local SmeltRules = FX.Loader:RequireShared("Scripts.Game.Shared.SmeltRules")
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
local PreviewMaxScale = SmeltRules.MaxSizePercent / 100
local ResultIdleYaw = math.rad(16)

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
    folder.Parent = workspace
    return self
end

--- 重播前撤掉上一段的光环和档位颜色，等待新一轮定型。
function Scene:ResetImpact()
    self._idleStartedAt = nil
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

--- 结算时保留现有素材的贴身光晕和火星，停止补发遮住剑身的大面积闪光。
--- @param aura Model 本轮已按体型和档位配色的光环副本。
local function SetResultAura(aura)
    for index, node in ipairs(aura:GetDescendants()) do
        if node:IsA("ParticleEmitter") then
            local isGlow = node.Name == "aura" and node.Parent.Name == "Torso"
            node.Enabled = isGlow or node.Name == "Specs" or node.Name == "Embers1"
            if node.Enabled then
                node.Rate *= 0.16
                node.Speed = NumberRange.new(node.Speed.Min * 0.3, node.Speed.Max * 0.3)
                node.LockedToPart = true
                if isGlow then
                    node.Transparency = NumberSequence.new({
                        NumberSequenceKeypoint.new(0, 1),
                        NumberSequenceKeypoint.new(0.4, 0.68),
                        NumberSequenceKeypoint.new(1, 1),
                    })
                end
            end
        end
    end
end

--- 按包含整段待机动作的包围盒取景，使镜头在剑胚浮动时保持稳定。
--- @param camera Camera 当前被接管的镜头。
--- @param frame CFrame 原始取景，朝向剑胚中心。
--- @param restPose CFrame 剑胚待机动作的基准姿态。
--- @param half Vector3 包含待机运动余量的包围盒半尺寸。
--- @param safeArea Rect 避开结算区和顶部控件的屏幕像素范围。
--- @return CFrame 能完整显示剑胚的结果取景。
local function FitResultCamera(camera, frame, restPose, half, safeArea)
    local topLeft = camera.CFrame:VectorToObjectSpace(camera:ScreenPointToRay(safeArea.Min.X, safeArea.Min.Y).Direction)
    local bottomRight = camera.CFrame:VectorToObjectSpace(camera:ScreenPointToRay(safeArea.Max.X, safeArea.Max.Y).Direction)
    local left, top = topLeft.X / -topLeft.Z, topLeft.Y / -topLeft.Z
    local right, bottom = bottomRight.X / -bottomRight.Z, bottomRight.Y / -bottomRight.Z
    local centerX, centerY = (left + right) / 2, (top + bottom) / 2
    local halfWidth, halfHeight = (right - left) / 2, (top - bottom) / 2
    local bounds = frame:ToObjectSpace(restPose)
    local centerDepth = -bounds.Position.Z
    local pullback = 0
    for x = -1, 1, 2 do
        for y = -1, 1, 2 do
            for z = -1, 1, 2 do
                local corner = bounds:PointToWorldSpace(Vector3.new(x * half.X, y * half.Y, z * half.Z))
                local depth = -corner.Z
                local depthOffset = centerDepth - depth
                pullback = math.max(pullback,
                    math.abs(corner.X + centerX * depthOffset) / halfWidth - depth,
                    math.abs(corner.Y + centerY * depthOffset) / halfHeight - depth,
                    1 - depth)
            end
        end
    end
    local distance = centerDepth + pullback
    return frame * CFrame.new(-centerX * distance, -centerY * distance, pullback)
end

--- 过场沿用定型演出，结算时播放剑胚待机并为汇总保留屏幕空间。
--- @param opened number 自打开起经过的秒数。
--- @param movie number? 自收到成功回执起经过的秒数。
--- @param scale number 当前剑胚相对基准的实际倍率。
--- @param cinema number 黑边入退场强度，同时控制环境压暗。
--- @param tier number? 最终档，只有成功段会传入。
--- @param safeArea Rect? 结果页保留给剑胚的屏幕范围；过场和判定阶段不传。
function Scene:Update(opened, movie, scale, cinema, tier, safeArea)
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
    local restPose = CFrame.lookAt(center, center + self._direction) * CFrame.Angles(0, math.rad(23), 0)
    local idleLift = 0.10 * scale
    local idleBlend = 0
    local idleTime = 0
    local pose = restPose
    if safeArea then
        if not self._idleStartedAt then
            self._idleStartedAt = opened
            if self._aura then
                SetResultAura(self._aura)
            end
        end
        idleTime = opened - self._idleStartedAt
        idleBlend = math.clamp(idleTime / 0.45, 0, 1)
        local bob = math.sin(idleTime * math.pi / 1.8) * idleLift * idleBlend
        local yaw = math.sin(idleTime * math.pi / 2.8) * ResultIdleYaw * idleBlend
        pose = (restPose + Vector3.yAxis * bob) * CFrame.Angles(0, yaw, 0)
    end
    self._blank:PivotTo(pose)
    if self._aura and not self._aura.Parent then
        self._aura:ScaleTo(self._blank.PrimaryPart.Size.Y / 5)
        self._aura:PivotTo(self._blank:GetPivot())
        self._aura.Parent = self._blank
    end
    local viewport = camera.ViewportSize
    local aspect = viewport.X / math.max(viewport.Y, 1)
    -- 判定时按最大剑胚固定镜头，剑底留在指针上方；出炉后再推近到实际体型。
    local framingScale = PreviewMaxScale + (scale - PreviewMaxScale) * rise
    local focus = center + Vector3.yAxis * (BlankHeight * (0.29 * PreviewMaxScale - scale / 2) * (1 - rise))
    local distance = (10.6 + math.max(0, framingScale - 1) * 6.5 + 0.6 * (1 - rise))
        * (1 + math.max(0, 0.72 - aspect) * 0.55)
    local right = Vector3.yAxis:Cross(self._direction)
    local eye = focus + self._direction * distance + Vector3.yAxis * (1.55 + framingScale * 0.3)
    local impactTime = (movie or 0) - Scene.Movie.Impact
    if tier and tier >= 3 and impactTime >= 0 and impactTime < 0.21 then
        local shake = (tier - 2) * 0.085 * (1 - impactTime / 0.21)
        eye += right * math.sin(impactTime * 92) * shake
    end
    local frame = CFrame.lookAt(eye, focus)
    if safeArea then
        local half = self._blank.PrimaryPart.Size / 2
        local horizontalReach = Vector2.new(half.X, half.Z).Magnitude
        local turnAllowance = 2 * math.sin(ResultIdleYaw / 2) * horizontalReach
        local localLift = restPose:VectorToObjectSpace(Vector3.yAxis * idleLift)
        half += Vector3.new(turnAllowance + math.abs(localLift.X), math.abs(localLift.Y),
            turnAllowance + math.abs(localLift.Z))
        frame = FitResultCamera(camera, frame, restPose, half, safeArea)
    end
    camera.CFrame = frame
    camera.Focus = CFrame.new(focus)
    local shade = cinema + 0.65 * (1 - rise)
    self._grade.Brightness, self._grade.Saturation = -0.09 * shade, -0.12 * shade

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
    if safeArea then
        self._edge.FillTransparency, self._glintLight.Brightness = 1, 0
        self._edge.OutlineTransparency = 0.65
        self._light.Brightness = 0.8 + idleBlend * (0.35 + 0.18 * math.sin(idleTime * 2))
    elseif self._aura and impactTime < Scene.Movie.Fade - Scene.Movie.Impact then
        local glow = math.clamp(1 - impactTime / 0.68, 0, 1)
        self._light.Brightness, self._edge.OutlineTransparency = 0.8 + glow * (tier + 2), 0.72 - glow * 0.58
        self._edge.FillTransparency = 1 - glow * 0.16
        -- 扫光峰值对齐音效约 1.89 秒的第二个重拍。
        local sweep = math.clamp((impactTime - 0.38) / 0.57, 0, 1)
        self._glint.Position = center + Vector3.yAxis * ((sweep - 0.5) * BlankHeight * scale)
        self._glintLight.Brightness = 2 * math.sin(sweep * math.pi)
    else
        self._edge.FillTransparency, self._edge.OutlineTransparency, self._glintLight.Brightness = 1, 0.36 + 0.36 * rise, 0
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
