-- 幸运多重锻造短片。只驱动本地镜头和模型，品质与锤数来自同一份服务端快照。
local FX = _G.FX
local Text = FX.Text
local TranslationTexts = Text.Define("MultiForgeFilm", {
    Trigger = "LUCKY FORGE TRIGGERED!",
    Reveal = "{name}  +{gain:int}",
})
local Film = {}
Film.__index = Film
local Gold = Color3.fromRGB(255, 194, 44)
local Light = Color3.fromRGB(255, 249, 192)
local Hit = 0.54

--- 创建只存在于本次镜头的几何光效。
--- @param parent Instance 镜头容器。
--- @param color Color3 发光颜色。
--- @return Part 无物理交互的部件。
local function Part(parent, color)
    local part = Instance.new("Part")
    part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
    part.CastShadow, part.Material, part.Color = false, Enum.Material.Neon, color
    part.Parent = parent
    return part
end

--- 用两端定位一道电弧或虚影手臂。
--- @param part Part 待定位的部件。
--- @param a Vector3 起点。
--- @param b Vector3 终点。
--- @param width number 截面宽度。
local function Segment(part, a, b, width)
    part.Size = Vector3.new(width, width, (a - b).Magnitude)
    part.CFrame = CFrame.lookAt((a + b) / 2, b)
end

--- 锤头底面为旋转基准，锤柄末端同时作为神像握点。
--- @param parent Instance 本次演出的容器。
--- @param tier table 当前档的表现配置。
--- @param color Color3 主色。
--- @return Model 附带发光包边与菱形锤印的幻影锤。
local function Hammer(parent, tier, color)
    local hammer = Instance.new("Model")
    hammer.Name = "SpectralHammer"
    local scale = tier.HammerScale
    for index, spec in ipairs({
        {Vector3.new(3.5, 0.32, 0.32), 1.9, 0.9, 0, color},
        {Vector3.new(1.18, 1.62, 0.94), 0, 0.9, 0, color},
        {Vector3.new(1.36, 0.18, 1.05), 0, 0.1, 0, Light},
        {Vector3.new(1.36, 0.18, 1.05), 0, 1.7, 0, Light},
        {Vector3.new(0.5, 0.5, 0.06), 0, 0.9, 0.49, Light},
        {Vector3.new(0.22, 0.53, 0.53), 3.5, 0.9, 0, Light},
    }) do
        local part = Part(hammer, spec[5])
        part.Size = spec[1] * scale
        part.CFrame = CFrame.new(Vector3.new(spec[2], spec[3], spec[4]) * scale)
        if index == 5 then
            part.CFrame *= CFrame.Angles(0, 0, math.pi / 4)
        elseif index <= 2 then
            part.Material = Enum.Material.SmoothPlastic
        end
    end
    hammer.WorldPivot, hammer.Parent = CFrame.identity, parent
    return hammer
end

--- 金色铁匠虚影由面甲、冠冕、肩甲和胸甲组成，右臂随实际握点运动。
function Film:CreateDeity()
    local body = Instance.new("Model")
    body.Name = "ForgeDeity"
    --- 在神像的局部坐标中排布甲片和明亮轮廓。
    --- @param size Vector3 部件尺寸。
    --- @param position Vector3 相对位置。
    --- @param angle number 画面内倾角。
    --- @param lit boolean 是否自发光。
    local function armor(size, position, angle, lit)
        local part = Part(body, if lit then Light else Gold)
        part.Size = size
        part.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(angle))
        if not lit then
            part.Material = Enum.Material.SmoothPlastic
        end
    end
    armor(Vector3.new(4.5, 4.6, 2), Vector3.new(0, 1.65, 0), 0, false)
    armor(Vector3.new(2.45, 2.32, 2.1), Vector3.new(0, 5.12, 0), 0, false)
    armor(Vector3.new(2.75, 0.28, 2.35), Vector3.new(0, 6.1, 0), 0, true)
    armor(Vector3.new(0.87, 0.87, 0.24), Vector3.new(0, 2.6, 1.15), 45, true)
    armor(Vector3.new(0.62, 0.62, 0.25), Vector3.new(0, 6.45, 1.1), 45, false)
    for side = -1, 1, 2 do
        armor(Vector3.new(0.75, 0.14, 0.12), Vector3.new(side * 0.6, 5.2, 1.07), side * 14, true)
        armor(Vector3.new(0.42, 1.5, 0.7), Vector3.new(side * 1.17, 6.52, 0.55), -side * 24, false)
        armor(Vector3.new(1.85, 1.54, 2.35), Vector3.new(side * 2.63, 3.44, 0), -side * 19, false)
        armor(Vector3.new(1.88, 0.12, 2.4), Vector3.new(side * 2.8, 2.93, 0), -side * 19, true)
        armor(Vector3.new(1.95, 0.12, 0.11), Vector3.new(side * 1.26, 3.06, 1.12), side * 23, true)
    end
    armor(Vector3.new(1.35, 3.6, 1.4), Vector3.new(-3.6, 1.95, 0.5), -31, false)
    armor(Vector3.new(1.52, 1.45, 1.65), Vector3.new(-4.67, 0.35, 1.1), -24, false)
    body.WorldPivot, body.Parent = CFrame.identity, self._scene
    self._body = body
    self._glints = {}
    for i = 1, 26 do
        self._glints[i] = Part(self._scene, Light)
    end
    self._arm = {Part(self._scene, Gold), Part(self._scene, Gold), Part(self._scene, Gold)}
    for index, part in ipairs(self._arm) do
        part.Material = Enum.Material.SmoothPlastic
    end
end

--- 在桌面生成法阵或在金身背后展开光轮。
--- @param frame CFrame 光轮中心，局部 XY 为圆面。
--- @param halo boolean 神像背光带放射线，桌面法阵带刻度。
function Film:CreateCircle(frame, halo)
    local circle = Instance.new("Model")
    local radius = if halo then 4.2 else 3.3
    for i = 1, 36 do
        local pose = CFrame.Angles(0, 0, i * math.pi / 18)
        local arc = Part(circle, Light)
        arc.Size = Vector3.new(radius * 0.18, 0.056, 0.056)
        arc.CFrame = pose * CFrame.new(0, radius, 0)
        local ray = Part(circle, self._color)
        local length = if halo then (if i % 2 == 0 then 10 else 5) else (if i % 3 == 0 then 0.86 else 0.34)
        ray.Size = Vector3.new(if i % 2 == 0 then 0.19 else 0.07, length, 0.055)
        ray.CFrame = pose * CFrame.new(0, if halo then 2 + length / 2 else radius - 0.18, 0)
    end
    circle.WorldPivot, circle.Parent = CFrame.identity, self._scene
    self._circle, self._circleFrame = circle, frame
end

--- 使用镜头内的局部天幕，避免替换全局天空，也避免透明背景遮住放射线。
--- @param scene Folder 短片独占的容器。
--- @param base CFrame 台面命中点。
--- @param divine boolean 高档演出使用紫金天幕。
--- @return Frame 随镜头淡入淡出的渐变背景。
local function Backdrop(scene, base, divine)
    local plane = Part(scene, Light)
    plane.Size, plane.Transparency = Vector3.new(90, 64, 0.1), 1
    plane.CFrame = base * CFrame.new(0, 0, if divine then -10.6 else -3)
    local sky = Instance.new("SurfaceGui")
    sky.Face, sky.LightInfluence, sky.Parent = Enum.NormalId.Back, 0, plane
    local panel = Instance.new("Frame")
    panel.Size, panel.BackgroundColor3, panel.Parent = UDim2.fromScale(1, 1), Color3.new(1, 1, 1), sky
    local gradient = Instance.new("UIGradient")
    gradient.Rotation = 90
    gradient.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(46, 21, 98)),
        ColorSequenceKeypoint.new(0.23, Color3.fromRGB(61, 42, 135)),
        ColorSequenceKeypoint.new(0.4, Color3.fromRGB(144, 76, 178)),
        ColorSequenceKeypoint.new(0.51, if divine then Color3.fromRGB(245, 159, 112) else Color3.fromRGB(62, 46, 107)),
        ColorSequenceKeypoint.new(0.56, Color3.fromRGB(64, 33, 126)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(11, 7, 48)),
    })
    gradient.Parent = panel
    return panel
end

--- 接管镜头后利用蓄力时间预备本次实际跨档的成品。
--- @param station Model 当前锻造台，沿用首锤电影入口。
--- @param effects table 当前台位的本地表现。
--- @param sound table 当前玩家的音效组件。
--- @param before table 起锤前的快照。
--- @param result table 服务端已结算的快照。
--- @return table 按配置时长自动结束的短片。
function Film.New(station, effects, sound, before, result)
    local self = setmetatable({}, Film)
    local tier = _G.GameConfig.MultiForgeData[result.Quality - before.Quality]
    local camera = workspace.CurrentCamera
    self.RoundId, self._result, self._tier = result.RoundId, result, tier
    self._fromQuality = if before.HammerCount == 0 then 1 else before.Quality
    self._effects, self._sound = effects, sound
    effects:PrepareNext(result.Quality, result.MutationId, result.SizePercent)
    self._normal, self._fov, self._focus = camera.CFrame, camera.FieldOfView, camera.Focus
    self._color = Color3.fromRGB(tier.Color.x, tier.Color.y, tier.Color.z)
    local base = effects:SetMultiFilm(true)
    self._base = base
    self._scene = Instance.new("Folder")
    self._scene.Name, self._scene.Parent = "MultiForgeShot", camera
    self._back = Backdrop(self._scene, base, tier.Style == "Deity" or tier.Style == "Divine")
    self._grade = Instance.new("ColorCorrectionEffect")
    self._grade.Name, self._grade.Parent = "MultiForgeLight", camera
    self._screen = Instance.new("ScreenGui")
    self._screen.Name, self._screen.DisplayOrder = "MultiForgeFilm", 150
    self._screen.IgnoreGuiInset, self._screen.ResetOnSpawn = true, false
    self._screen.Parent = FX.Loader:Player("PlayerGui")
    self._bars = {}
    for i = 0, 1 do
        local bar = Instance.new("Frame")
        bar.BorderSizePixel, bar.BackgroundColor3 = 0, Color3.new()
        bar.AnchorPoint, bar.Position = Vector2.new(0, i), UDim2.fromScale(0, i)
        bar.Parent = self._screen
        table.insert(self._bars, bar)
    end
    local caption = Instance.new("TextLabel")
    caption.Name, caption.AutoLocalize, caption.BackgroundTransparency = "LuckyForge", false, 1
    caption.AnchorPoint, caption.Font, caption.TextScaled = Vector2.new(0.5, 0.5), Enum.Font.GothamBlack, true
    caption.Text, caption.Parent = "", self._screen
    local stroke = Instance.new("UIStroke")
    stroke.Color, stroke.Thickness, stroke.Parent = Color3.fromRGB(53, 24, 10), 3, caption
    self._title = caption
    self._caption = caption:Clone()
    self._caption.Name, self._caption.Parent = "ForgeGain", self._screen
    self._star = {Part(self._scene, Light), Part(self._scene, Gold)}
    self._hammers = {}
    if tier.HammerScale > 0 then
        for i = 1, if tier.Style == "Twin" then 2 else 1 do
            self._hammers[i] = Hammer(self._scene, tier, self._color)
        end
    end
    if tier.Style == "Deity" then
        self:CreateDeity()
        self:CreateCircle(base * CFrame.new(0.7, 5.15, -7), true)
    elseif tier.Style == "Divine" then
        self:CreateCircle(base * CFrame.new(0, 0.08, 0) * CFrame.Angles(math.pi / 2, 0, 0), false)
    end
    self._bolts = {}
    if tier.Style ~= "Echo" then
        for i = 1, 2 do
            local bolt = {}
            for j = 1, 10 do
                bolt[j] = Part(self._scene, if i == 1 then self._color else Light)
            end
            self._bolts[i] = bolt
        end
    end
    self._wave = {}
    for i = 1, 28 do
        self._wave[i] = Part(self._scene, self._color)
    end
    sound:PlayUpgradeClick()
    return self
end

--- 以同一时间轴控制神锤的加速下落、手臂和光轮。
--- @param t number 短片归一化时间。
--- @param fade number 入场与退场的可见度。
function Film:Swing(t, fade)
    local base, tier = self._base, self._tier
    local appear = math.clamp((t - 0.1) * 7, 0, 1) * math.clamp((0.79 - t) * 5, 0, 1)
    for index, hammer in ipairs(self._hammers) do
        local first = tier.Style == "Twin" and index == 1
        local hit = if first then 0.34 else Hit
        local windup = if first then 0.2 elseif tier.Style == "Twin" then 0.24 else 0.38
        local swing = math.clamp(1 - (hit - t) / windup, 0, 1)
        local raised = 1 - swing ^ 3
        local rebound = math.clamp((t - hit) * 6, 0, 1)
        local side = if first then -1 else 1
        local height = if self._body then 3.01 elseif self._circle then 2.18 else 1.35
        local offset = if self._body then -3.96 else -side * 0.65
        local pose = base * CFrame.new(offset * raised, height * raised + rebound * 0.92, 0)
            * CFrame.Angles(0, if first then math.pi else 0, (if self._body then -0.63 else -0.42) * raised - 0.25 * rebound)
        hammer:PivotTo(pose)
        local opacity = appear * math.clamp(swing * 4, 0, 1) * (1 - rebound)
        for partIndex, part in ipairs(hammer:GetChildren()) do
            part.Transparency = 1 - opacity * 0.87
        end
        if self._body then
            local body = base * CFrame.new(0.64, 0.52 * raised - 0.32, -5.1)
                * CFrame.Angles(0.11 * (1 - raised), 0, -0.065 * raised)
            self._body:PivotTo(body)
            for i, glint in ipairs(self._glints) do
                local phase = (i * 0.618 + t * 1.45) % 1
                local shine = math.sin(phase * math.pi) ^ 3
                glint.Size = Vector3.new(0.04 + 0.37 * shine, 0.055, 0.045)
                glint.CFrame = body * CFrame.new(3.45 * math.sin(i * 13 + t), phase * 6.7, 1.8 + math.sin(i) * 0.4)
                    * CFrame.Angles(0, 0, 0.45)
                glint.Transparency = 1 - appear * shine
            end
            local grip = (pose * CFrame.new(2.72 * tier.HammerScale, 0.9 * tier.HammerScale, 0)).Position
            local elbow = (body * CFrame.new(4.6 - 2.1 * raised, 2.25 + raised, 2.05)).Position
            Segment(self._arm[1], (body * CFrame.new(2.85, 3.4, 0)).Position, elbow, 1.32)
            Segment(self._arm[2], elbow, grip, 1.15)
            self._arm[3].Size, self._arm[3].CFrame = Vector3.new(1.35, 1.42, 1.37), CFrame.new(grip) * pose.Rotation
            for i, part in ipairs(self._arm) do
                part.Transparency = 1 - 0.69 * appear
            end
            for i, part in ipairs(self._body:GetChildren()) do
                part.Transparency = 1 - appear * (if part.Material == Enum.Material.Neon then 0.95 else 0.72)
            end
        end
    end
    if self._circle then
        self._circle:PivotTo(self._circleFrame * CFrame.Angles(0, 0, 1.1 * t))
        for i, part in ipairs(self._circle:GetChildren()) do
            part.Transparency = 1 - appear * (if self._body and i % 2 == 0 then 0.34 else 0.8)
        end
    end
    for i, part in ipairs(self._star) do
        local shine = math.clamp(1 - math.abs(t - 0.12) / 0.18, 0, 1)
        part.CFrame = base * CFrame.new(0, 0.67, 0.8) * CFrame.Angles(0, 0, i * math.pi / 2 + t * 2)
        part.Size = Vector3.new(0.1, 1.88 * shine + 0.01, 0.1)
        part.Transparency = 1 - shine
    end
    local burst = math.clamp((t - Hit) / 0.28, 0, 1)
    local radius = 0.1 + 6 * (1 - (1 - burst) ^ 2)
    for i, part in ipairs(self._wave) do
        part.CFrame = base * CFrame.Angles(0, i * math.pi / 14, 0) * CFrame.new(0, 0.12, radius)
        part.Size = Vector3.new(0.23 * radius, 0.045, 0.24 - burst * 0.21)
        part.Transparency = if t < Hit then 1 else burst
    end
    for i, bolt in ipairs(self._bolts) do
        local sky = tier.Style == "Thunder" or self._body
        local point = base.Position
        local side = i * 2 - 3
        for j, part in ipairs(bolt) do
            local phase = math.floor(t * 26) + i * 38 + j * 71
            local x = side * j * (if sky then 0.18 else 0.34) + math.sin(phase) * 0.29
            local y = (if sky then j * 0.92 else 0.32) + math.cos(phase * 3) * 0.25
            local target = base:PointToWorldSpace(Vector3.new(x, y, math.sin(phase * 8) * 0.43))
            Segment(part, point, target, if sky and i == 1 then 0.14 else 0.054)
            part.Transparency = if t < (if sky then 0.39 else 0.18) then 1 else 1 - fade * (1 - burst)
            point = target
        end
    end
end

--- 命中帧揭晓增量，沿用锻造台的白热换剑，让旧剑先随镜头抬起。
--- @param camera Camera 当前锻造镜头。
--- @return boolean 本次短片是否仍在播放。
function Film:Update(camera)
    local now = os.clock()
    self._started = self._started or now
    local tier = self._tier
    local t = (now - self._started) / math.max(1, tier.Duration)
    local fade = math.clamp(math.min(t / 0.16, (1 - t) / 0.16), 0, 1)
    local pulse = if t >= Hit then math.max(0, 1 - (t - Hit) * 6) ^ 2 else 0
    if tier.Style == "Twin" and t >= 0.34 and not self._first then
        self._first = true
        self._effects:EmitImpact()
        self._sound:PlayForgeHit("Success")
    end
    if t >= Hit and not self._hit then
        self._hit = true
        local data = self._result
        self._effects:ApplyWeapon(data.Quality, true, self._fromQuality, data.MutationId, data.SizePercent)
        self._effects:EmitImpact()
        self._sound:PlayForgeHit("Success")
        self._sound:PlayForgeResult("Success", data.HammerCount == 1)
    end
    if t >= 1 then
        return false
    end
    self:Swing(t, fade)
    -- 成品随镜头自动落回台面，不额外延长配置时长。
    local lift = math.sin(math.pi / 2 * math.max(0, (t - Hit) / (1 - Hit)))
    self._effects:LiftWeapon(lift * 0.84 * fade)
    self._back.BackgroundTransparency = 1 - fade * (if self._circle then 1 else 0.79)
    self._grade.Brightness = -0.16 * fade + 0.34 * pulse
    self._grade.Contrast, self._grade.Saturation = 0.23 * fade, -0.22 * fade
    local wide = self._circle ~= nil
    local focus = Vector3.new(0, if self._body then 2.2 elseif wide then 1.55 else 0.94, 0)
    local distance = if self._body then 10.85 elseif wide then 9.9 else 8.35
    local aspect = camera.ViewportSize.X / math.max(camera.ViewportSize.Y, 1)
    distance = math.max(distance, (if wide then 6.4 else 4.4) / (aspect * math.tan(math.rad(tier.Fov / 2))))
    local eye = Vector3.new((t - 0.44) * 2.3, if self._body then 0.97 elseif wide then 3.55 else 4.85, distance - t * 0.65)
    -- 大锤退场后把悬浮成品移到标题与增量之间，保留窄屏的取景距离。
    if wide then
        focus = focus:Lerp(Vector3.new(0.35, 0.78, 0), lift)
        eye = eye:Lerp(Vector3.new(0.35, 3.4, math.max(7, distance - 3)), lift)
    end
    local frame = self._base * CFrame.lookAt(eye, focus)
    camera.CFrame = self._normal:Lerp(frame, fade)
        * CFrame.new(0.13 * pulse * math.sin(t * 171), 0.17 * pulse * math.cos(t * 137), 0)
        * CFrame.Angles(0, 0, -0.038 * math.sin(t * math.pi) + 0.045 * pulse)
    camera.FieldOfView = self._fov + (tier.Fov - self._fov) * fade - pulse * 3
    camera.Focus = self._focus:Lerp(self._base * CFrame.new(focus), fade)
    for i, bar in ipairs(self._bars) do
        bar.Size = UDim2.fromScale(1, fade * 0.07)
    end
    -- 幸运提示始终独立于档位名，落锤后保留到镜头淡出。
    local title = self._title
    title.Text = Text.Tr(TranslationTexts.Trigger)
    title.TextColor3 = Gold
    title.Position = UDim2.fromScale(0.5, 0.15)
    title.Size = UDim2.fromScale(0.86, 0.083 + 0.018 * pulse)
    title.TextTransparency, title.UIStroke.Transparency = 1 - fade, 1 - fade
    if self._hit then
        local caption = self._caption
        caption.Text = Text.Tr(TranslationTexts.Reveal, {
            name = Text.TrSource(tier.Name), gain = tier.Gain,
        })
        caption.Position = UDim2.fromScale(0.5, 0.852 - 0.062 * lift)
        caption.Size = UDim2.fromScale(0.84, 0.078 + 0.036 * pulse)
        caption.TextColor3 = self._color:Lerp(Light, 0.35)
        caption.TextTransparency, caption.UIStroke.Transparency = 1 - fade, 1 - fade
    end
    return true
end

--- 收回本地调色与道具；正常结束和中途离台走同一清理路径。
function Film:Destroy()
    self._effects:LiftWeapon(0)
    self._effects:SetMultiFilm(false)
    self._screen:Destroy()
    self._grade:Destroy()
    self._scene:Destroy()
end

return Film
