-- 幸运首锤的本地分镜。所有镜头、声画和自动锤击只消费已提交的锻造结果。
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ContentProvider = game:GetService("ContentProvider")
local FX = _G.FX
local FXLoader, Text = FX.Loader, FX.Text
local WeaponVisual = FXLoader:RequireShared("Scripts.Game.Shared.WeaponVisual")
local Overlay = FXLoader:RequireShared("Scripts.Game.Shared.OreVisualOverlay")
local FilmAudio = FXLoader:RequireFromParent(script, "CLuckyForgeAudio")
local Celestial = FXLoader:RequireFromParent(script, "CCelestialForge")
local Auras = FXLoader:Shared("Assets.Decorations.OreMutationEffects")
local StarryNightSky = FXLoader:Shared("Assets.Decorations.StarryNightSky")
local SkyDirections = {
    Bk = Vector3.zAxis, Ft = -Vector3.zAxis, Rt = Vector3.xAxis,
    Lf = -Vector3.xAxis, Up = Vector3.yAxis, Dn = -Vector3.yAxis,
}
local LightningImpact = FXLoader:Shared("Assets.Decorations.ForgeLightningImpact")
task.defer(function()
    ContentProvider:PreloadAsync({StarryNightSky, LightningImpact})
end)
local TranslationTexts = Text.Define("LuckyForgeFilm", {
    Title = "LUCKY FORGE",
    Gain = "+{levels:int} Levels",
    Continue = "Click anywhere to continue",
    Skip = "Click anywhere to skip",
    Rainbow = "RAINBOW FORGE!",
    Thunder = "THUNDER FORGE!",
    Solar = "SOLAR FORGE!",
    BlackHole = "BLACK HOLE FORGE!",
    RainbowLine = "Five strikes weave a spectrum of light.",
    ThunderLine = "Lightning strikes the blade.",
    SolarLine = "The hammer holds the heart of the sun.",
    BlackHoleLine = "A dying star collapses into the blade.",
})
local Film = {}
Film.__index = Film

local Beats = {0, 0.30, 0.56, 0.80, 1.01, 1.20, 1.37, 1.52, 1.65, 1.76, 1.85, 1.93, 2}
local Rainbow = {
    Beats = Beats,
    Numbers = {1, 2, 5, 10, 25, 50, 97, 150, 250, 400, 650, 900, 1000},
    Wake = 2.70, Hits = {3.78, 4.02, 4.23, 4.42, 4.72}, Reveal = 4.90, End = 7,
}
local Thunder = {
    Beats = {0, 0.60, 1.12, 1.60, 2.02, 2.40, 2.74, 3.04, 3.30, 3.52, 3.70, 3.86, 4},
    Numbers = {1, 2, 5, 10, 25, 50, 97, 250, 500, 1000, 2000, 3500, 5000},
    Wake = 8.21, Hits = {8.58}, Reveal = 8.62, End = 10.12,
}
local Solar = {
    Beats = Beats, Numbers = Rainbow.Numbers, Wake = 2.25, Hits = {5.95}, Reveal = 6.16, End = 8.1,
    Color = Color3.fromRGB(255, 100, 20), Core = Color3.fromRGB(255, 238, 135),
}
local BlackHole = {
    Beats = Beats, Numbers = Rainbow.Numbers, Wake = 2.25, Hits = {6.65}, Reveal = 6.82, End = 8.9,
    Color = Color3.fromRGB(154, 69, 255), Core = Color3.fromRGB(205, 198, 255), Silence = 0.5,
}
local Tracks = {Rainbow, Thunder, Solar, BlackHole}
local NamedTracks = {Rainbow = Rainbow, Thunder = Thunder, Solar = Solar, BlackHole = BlackHole}
local IntroDuration = 1.85
-- 全屏电影延伸到设备边缘，两种操作提示共用抬高的基线，给底部手势区留白。
local HintPosition = UDim2.fromScale(0.5, 0.875)
local Themes = {
    [Rainbow] = {TranslationTexts.Rainbow, TranslationTexts.RainbowLine, Color3.fromRGB(255, 100, 200)},
    [Thunder] = {TranslationTexts.Thunder, TranslationTexts.ThunderLine, Color3.fromRGB(93, 185, 255)},
    [Solar] = {TranslationTexts.Solar, TranslationTexts.SolarLine, Solar.Color},
    [BlackHole] = {TranslationTexts.BlackHole, TranslationTexts.BlackHoleLine, BlackHole.Color},
}
local StormAt = Thunder.Beats[#Thunder.Beats]
local LaunchAt = Thunder.Wake - 0.18
local Gold = Color3.fromRGB(255, 209, 92)
local ElectricYellow = Color3.fromRGB(255, 185, 0)
local BoltCore = Color3.fromRGB(255, 248, 143)
local White = Color3.new(1, 1, 1)
local Spectrum = ColorSequence.new({
    ColorSequenceKeypoint.new(0, Color3.fromRGB(127, 83, 255)),
    ColorSequenceKeypoint.new(0.35, Color3.fromRGB(255, 102, 186)),
    ColorSequenceKeypoint.new(0.68, Gold), ColorSequenceKeypoint.new(1, Color3.fromRGB(102, 255, 222)),
})
--- 创建居中的演出色块，层级只影响本电影画布。
--- @param parent Instance 电影画布或色块。
--- @param color Color3 底色。
--- @param z number 叠放顺序。
--- @return Frame 动效色块。
local function Panel(parent, color, z)
    local panel = Instance.new("Frame")
    panel.AnchorPoint = Vector2.new(0.5, 0.5)
    panel.Position = UDim2.fromScale(0.5, 0.5)
    panel.Size = UDim2.fromScale(1, 1)
    panel.BackgroundColor3, panel.BorderSizePixel, panel.ZIndex = color, 0, z
    panel.Parent = parent
    return panel
end

--- 让光束和缎带在两端融入背景，避免露出矩形切边。
--- @param panel Frame 居中的演出色块。
--- @param center Color3 中心高光。
--- @param edge Color3 外沿颜色。
local function Glow(panel, center, edge)
    local gradient = Instance.new("UIGradient")
    gradient.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, edge), ColorSequenceKeypoint.new(0.5, center), ColorSequenceKeypoint.new(1, edge),
    })
    gradient.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1),
    })
    gradient.Parent = panel
end

--- 标题保持水平、居中并自适应窗口宽度。
--- @param parent Instance 电影画布。
--- @param z number 叠放顺序。
--- @return TextLabel 空白标题。
local function Caption(parent, z)
    local label = Instance.new("TextLabel")
    label.AnchorPoint = Vector2.new(0.5, 0.5)
    label.BackgroundTransparency, label.TextScaled = 1, true
    label.AutoLocalize, label.Text = false, ""
    label.Font, label.TextColor3, label.ZIndex = Enum.Font.GothamBlack, White, z
    local stroke = Instance.new("UIStroke")
    stroke.Thickness, stroke.Transparency, stroke.Parent = 3, 0.12, label
    label.Parent = parent
    return label
end

--- 四种片头共用版式，透明输入层覆盖整个电影画面。
function Film:CreateIntro()
    local theme = Themes[self._track]
    local tint = theme[3]
    local root = Panel(self._screen, White, 4)
    root.BackgroundTransparency, root.Visible = 1, false
    self._intro = root
    local rays = Panel(root, White, 4)
    rays.BackgroundTransparency = 1
    self._rays, self._beams, self._shards = rays, {}, {}
    for i = 1, 12 do
        local ray = Panel(rays, White, 4)
        ray.Size, ray.Rotation = UDim2.fromScale(1, if i % 2 == 0 then 0.053 else 0.015), i * 15
        Glow(ray, White, tint)
        self._beams[i] = ray
    end
    for i = 1, 28 do
        local shard = Panel(root, if i % 3 == 0 then White else tint, 5)
        local size = 4 + i % 8
        shard.Size = UDim2.fromOffset(size, size * (if i % 2 == 0 then 2 else 1))
        self._shards[i] = shard
    end
    self._name, self._line, self._odds = Caption(root, 7), Caption(root, 7), Caption(root, 7)
    self._name.UIStroke.Color = Color3.fromRGB(24, 11, 34)
    local gradient = Instance.new("UIGradient")
    gradient.Rotation = 90
    gradient.Color = if self._track == Rainbow then Spectrum else ColorSequence.new({
        ColorSequenceKeypoint.new(0, White), ColorSequenceKeypoint.new(0.4, White),
        ColorSequenceKeypoint.new(0.79, tint), ColorSequenceKeypoint.new(1, tint:Lerp(White, 0.55)),
    })
    gradient.Parent = self._name
    self._odds.TextColor3 = tint:Lerp(White, 0.52)
    local skip = Instance.new("ImageButton")
    skip.Name, skip.Size = "SkipInput", UDim2.fromScale(1, 1)
    skip.BackgroundTransparency, skip.AutoButtonColor, skip.ZIndex = 1, false, 9
    self._skipLabel = Caption(skip, 10)
    self._skipLabel.Position, self._skipLabel.Size = HintPosition, UDim2.fromScale(0.86, 0.04)
    self._skipLabel.Text = Text.Tr(TranslationTexts.Skip)
    skip.Activated:Once(function()
        self._skipRequested = true
    end)
    skip.Parent, self._skip = self._screen, skip
end

--- 末跳先单独定格，片名弹入后碎片向画面两侧飞散。
--- @param elapsed number 数字跳完后的秒数。
function Film:ShowIntro(elapsed)
    local t = elapsed - 0.24
    self._title.Visible = t < 0
    if t < 0 then
        return
    end
    local theme = Themes[self._track]
    local open = 1 - math.max(0, 1 - t / 0.28) ^ 3
    local fade = math.min(1, (IntroDuration - elapsed) / 0.22)
    local strength = open * fade
    local pop = 0.64 + 0.36 * open + 0.15 * math.sin(open * math.pi)
    local size = self._screen.AbsoluteSize
    local unit = math.min(size.X, size.Y)
    local diameter = unit * (1.15 + 0.77 * open + t * 0.32)
    self._intro.Visible = true
    self._shade.BackgroundTransparency = 0.73 - 0.22 * strength
    self._top.Visible, self._bottom.Visible = true, true
    self._top.Position = UDim2.fromScale(0.5, 0.115 * strength - 0.325)
    self._bottom.Position = UDim2.fromScale(0.5, 1.325 - 0.115 * strength)
    self._rays.Size, self._rays.Rotation = UDim2.fromOffset(diameter, diameter), t * 13
    for i, ray in self._beams do
        ray.BackgroundTransparency = 1 - strength * (if i % 2 == 0 then 0.35 else 0.61)
    end
    for i, shard in self._shards do
        local angle = i * 2.4
        local radius = unit * (0.12 + 0.19 * open + t * (0.09 + i % 5 * 0.046))
        shard.Position = UDim2.new(0.5, math.cos(angle) * radius, 0.5, math.sin(angle) * radius * 0.7 + t * t * 27)
        shard.Rotation, shard.BackgroundTransparency = 45 + i * 16 + t * 135, 1 - strength
    end
    self._name.Text, self._line.Text = Text.Tr(theme[1]), Text.Tr(theme[2])
    self._odds.Text = self._title.Text
    self._name.Position, self._name.Size = UDim2.fromScale(0.5, 0.445), UDim2.fromScale(0.78 * pop, 0.21 * pop)
    self._name.Rotation, self._name.UIStroke.Thickness = -4 - 6 * (1 - open), math.clamp(unit * 0.012, 3, 12)
    self._line.Position, self._line.Size = UDim2.fromScale(0.5, 0.601), UDim2.fromScale(0.83, 0.056)
    self._odds.Position, self._odds.Size = UDim2.fromScale(0.5, 0.69), UDim2.fromScale(0.48, 0.09)
    for i, label in {self._name, self._line, self._odds} do
        label.TextTransparency, label.UIStroke.Transparency = 1 - strength, 1 - 0.98 * strength
    end
end

--- 沿朝上的剑面查询可见外观件，跳过透明定位根和特效。
--- @param sword Part 武器定位根。
--- @param probe Vector3 剑局部坐标中的金属取样位置。
--- @return Vector3 武器局部坐标中的表面位置。
local function SwordSurface(sword, probe)
    local origin = sword.CFrame:PointToWorldSpace(probe)
    local parts, queryState, closest, distance = {}, {}, nil, math.huge
    for index, part in ipairs(sword:FindFirstChildOfClass("Model"):GetDescendants()) do
        if part:IsA("BasePart") and part.Transparency < 1 then
            table.insert(parts, part)
            queryState[part] = part.CanQuery
            part.CanQuery = true
            local point = part:GetClosestPointOnSurface(origin)
            local gap = (point - origin).Magnitude
            if gap < distance then
                closest, distance = point, gap
            end
        end
    end
    local query = RaycastParams.new()
    query.FilterType, query.FilterDescendantsInstances = Enum.RaycastFilterType.Include, parts
    local hit = workspace:Raycast(origin, sword.CFrame.ZVector * sword.Size.Z * 3, query)
    for part, wasQueryable in pairs(queryState) do
        part.CanQuery = wasQueryable
    end
    return sword.CFrame:PointToObjectSpace(if hit then hit.Position else closest)
end

--- 创建演出独占的发光部件，避免影响台位碰撞和表面查询。
--- @param parent Instance 本次演出的场景容器。
--- @param color Color3 雷芯或金色外沿。
--- @return Part 初始隐藏的光段。
local function LightningPart(parent, color)
    local part = Instance.new("Part")
    part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
    part.CastShadow = false
    part.Material, part.Color, part.Transparency = Enum.Material.Neon, color, 1
    part.Parent = parent
    return part
end

--- 预先摆好光段，略微重叠以免折角露出缝隙。
--- @param root Instance 本次演出的场景容器。
--- @param a Vector3 光段起点。
--- @param b Vector3 光段终点。
--- @param width number 光段粗细。
--- @param color Color3 光段颜色。
--- @return Part 初始隐藏的光段。
local function LightningSegment(root, a, b, width, color)
    local part = LightningPart(root, color)
    part.Size = Vector3.new(width, width, (b - a).Magnitude + width * 0.45)
    part.CFrame = CFrame.lookAt((a + b) / 2, b)
    return part
end

--- 沿仰拍画面展开云间电弧，所有支路都接在主雷的真实起点。
--- @param root Instance 本次演出的场景容器。
--- @param sky CFrame 以雷源为中心的仰拍平面。
--- @param random Random 本次落雷共用的随机源。
--- @return table 按放电顺序排列的电弧组。
local function CloudArcs(root, sky, random)
    local arcs = {}
    for index, angle in ipairs({0.24, 2.8, -1.98, 1.34, -0.62}) do
        local axis = sky * CFrame.Angles(0, 0, angle)
        local parts = {}
        local start = sky.Position
        local length = 6 + 8 * math.abs(math.cos(angle))
        for step = 1, 10 do
            local along = length * (step + random:NextNumber(-0.38, 0.38)) / 10
            local tip = axis:PointToWorldSpace(Vector3.new(along,
                random:NextNumber(-1.25, 1.25), random:NextNumber(-0.6, 0.6)))
            local width = 0.19 - step * 0.014
            table.insert(parts, LightningSegment(root, start, tip, width, BoltCore))
            if step == 4 or step == 7 then
                local fork = start + axis.RightVector * 1.7 + axis.UpVector * (-1) ^ step * 1.6
                table.insert(parts, LightningSegment(root, start, fork, width * 0.6, ElectricYellow))
                table.insert(parts, LightningSegment(root, fork, fork + axis.RightVector * 1.4, 0.04, ElectricYellow))
            end
            start = tip
        end
        arcs[index] = parts
    end
    return arcs
end

--- 主干从云间雷源进入，分叉沿主干的放电顺序向外生长。
--- @param root Instance 演出独占的场景容器。
--- @param frame CFrame 原点贴在剑面，朝向沿用桌面坐标。
--- @return table 雷头、雷路和镜头构图参考点。
local function Storm(root, frame)
    local random = Random.new()
    local path = {Vector3.new(random:NextNumber(-3, 3), 32, random:NextNumber(-2, 2)), Vector3.zero}
    for level = 1, 5 do
        for index = #path, 2, -1 do
            local start, finish = path[index - 1], path[index]
            local spread = math.min(3, (start.Y - finish.Y) * 0.36)
            local mid = start:Lerp(finish, random:NextNumber(0.42, 0.58))
            table.insert(path, index, mid + Vector3.new(random:NextNumber(-spread, spread), 0, random:NextNumber(-spread, spread)))
        end
    end

    local bolts, forks = {}, {}
    local nextFork = random:NextInteger(9, 12)
    local side = random:NextInteger(0, 1) * 2 - 1
    for index = 2, #path do
        local a, b = frame:PointToWorldSpace(path[index - 1]), frame:PointToWorldSpace(path[index])
        local width = random:NextNumber(0.16, 0.25)
        table.insert(bolts, {
            Finish = b,
            Core = LightningSegment(root, a, b, width, BoltCore),
            Glow = LightningSegment(root, a, b, width * 3.4, ElectricYellow),
        })
        if index == nextFork and path[index].Y > 3 then
            local start = b
            local count = random:NextInteger(4, 7)
            for step = 1, count do
                local offset = Vector3.new(side * random:NextNumber(-0.24, 1.15),
                    -random:NextNumber(0.16, 0.72), random:NextNumber(-0.42, 0.42))
                local tip = start + frame:VectorToWorldSpace(offset)
                local taper = 1 - (step - 1) / count
                table.insert(forks, {
                    Part = LightningSegment(root, start, tip, 0.025 + 0.075 * taper, ElectricYellow),
                    At = index - 1 + step * 0.5, Strength = 0.4 + 0.6 * taper,
                })
                start = tip
            end
            nextFork += random:NextInteger(3, 6)
            side = -side
        end
    end
    local head = LightningPart(root, BoltCore)
    head.Shape = Enum.PartType.Ball
    local light = Instance.new("PointLight")
    light.Color, light.Range, light.Brightness, light.Parent = ElectricYellow, 10, 0, head
    local origin = frame:PointToWorldSpace(path[1])
    local skyShot = CFrame.lookAt(frame:PointToWorldSpace(Vector3.new(2, 19, -12)), origin)
    return {Bolts = bolts, Forks = forks, Head = head, Light = light,
        Origin = origin, Target = frame.Position, SkyShot = skyShot,
        Arcs = CloudArcs(root, CFrame.new(origin) * skyShot.Rotation, random)}
end

--- 以砧面为圆心复用一圈短光段，五连击和雷锤共享同一冲击环。
--- @param parent Instance 演出场景。
--- @param origin CFrame 剑面落点。
--- @return Model 可整体扩张的光环。
local function ImpactRing(parent, origin)
    local ring = Instance.new("Model")
    ring.WorldPivot = origin
    for index = 1, 16 do
        local angle = index * math.pi / 8
        local segment = Instance.new("Part")
        segment.Anchored, segment.CanCollide, segment.CanTouch, segment.CanQuery = true, false, false, false
        segment.Material, segment.Transparency = Enum.Material.Neon, 1
        segment.Size = Vector3.new(0.40, 0.04, 0.04)
        segment.CFrame = origin * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, 1)
        segment.Parent = ring
    end
    ring.Parent = parent
    return ring
end

--- 在命中当帧接管显示；分镜等概率抽签独立于服务器的品质抽签。
--- @param station Model 当前锻造台。
--- @param effects table 现有本地锻造表现。
--- @param sound table 本玩家音效组件。
--- @param before table 锤击前的权威数据。
--- @param result table 首锤提交后的权威数据。
--- @return table 本次电影播放对象。
function Film.New(station, effects, sound, before, result)
    local self = setmetatable({}, Film)
    self.RoundId, self._result, self._gain = result.RoundId, result, result.Quality - before.Quality
    self._blankQuality = before.Quality
    local mode = Players.LocalPlayer:GetAttribute("GMLuckyForgeMode")
    self._track = NamedTracks[mode] or Tracks[Random.new():NextInteger(1, #Tracks)]
    local thunder = self._track == Thunder
    self._effects, self._sound = effects, sound
    self._beat, self._hit = if thunder then 0 else 1, 0
    self._normal = workspace.CurrentCamera.CFrame
    local desktop = FXLoader:Here(station, "ThickSteelDesktop")
    self._table = desktop.CFrame * CFrame.new(0, desktop.Size.Y / 2, 0.8)
    -- 落雷和调色只作用于本玩家的锻造镜头。
    self._scene = Instance.new("Folder")
    self._scene.Name, self._scene.Parent = "LuckyForgeShot", workspace.CurrentCamera
    self._audio = FilmAudio.New(self._scene, sound, thunder, self._track)
    self._grade = Instance.new("ColorCorrectionEffect")
    self._grade.Name, self._grade.Parent = "LuckyForgeLight", workspace.CurrentCamera
    if self._track.Color then
        self._celestial = Celestial.New(self._scene, self._table, self._track, self._grade)
    end
    self._ring = ImpactRing(self._scene, self._table * CFrame.new(0, 0.16, 0))
    self._screen = Instance.new("ScreenGui")
    self._screen.Name, self._screen.DisplayOrder = "LuckyForgeFilm", 150
    self._screen.ScreenInsets, self._screen.ResetOnSpawn = Enum.ScreenInsets.None, false
    self._screen.ZIndexBehavior = Enum.ZIndexBehavior.Global
    self._screen.Parent = FXLoader:Player("PlayerGui")
    self._shade = Panel(self._screen, Color3.new(), 1)
    self._shade.BackgroundTransparency, self._shade.Active = 0.73, true
    self:CreateIntro()
    self._top, self._bottom = Panel(self._screen, Color3.new(), 3), Panel(self._screen, Color3.new(), 3)
    for index, bar in ipairs({self._top, self._bottom}) do
        bar.Size, bar.Visible = UDim2.fromScale(if thunder then 2.4 else 1.6, 0.65), false
    end
    self._title, self._sub = Caption(self._screen, 5), Caption(self._screen, 5)
    self._title.Position, self._title.Size = UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.86, 0.145)
    self._title.Text = "1/1"
    self._sub.Size, self._sub.Visible = UDim2.fromScale(0.67, 0.058), false
    -- 雷霆预建展示层，其他分镜仅跳过时才需要。
    if not thunder then
        self._sound:PlayUpgradeClick()
        return self
    end
    self:CreateResultView()
    return self
end

--- 雷霆或跳过时用独立展示层，避免依赖中途的场景剑胚。
function Film:CreateResultView()
    local result = self._result
    local viewport = Instance.new("ViewportFrame")
    viewport.Name = "ForgedWeapon"
    viewport.Size, viewport.BackgroundTransparency = UDim2.fromScale(1, 1), 1
    viewport.ZIndex, viewport.ClipsDescendants, viewport.ImageTransparency = 4, false, 1
    viewport.Ambient = Color3.fromRGB(170, 183, 204)
    viewport.Parent = self._screen
    local viewer = Instance.new("Camera")
    viewer.FieldOfView, viewer.Parent = 38, viewport
    viewport.CurrentCamera = viewer
    self._resultView = viewport
    local sword = WeaponVisual.Create(result.Quality, 5.5, result.MutationId, result.SizePercent, 10)
    for index, part in ipairs(sword:FindFirstChildOfClass("Model"):GetDescendants()) do
        if part:IsA("BasePart") then
            part.Anchored = true
        end
    end
    sword.Parent = viewport
    self._resultSword = sword
end

--- 创建剑胚或切换到成品，彩虹分镜始终使用场景模型。
--- @param quality number 本镜头要展示的品质。
function Film:SetSword(quality)
    if self._sword then
        self._sword:Destroy()
    end
    self._rim = nil
    if self._track == Thunder and self._revealed then
        self._sword = self._resultSword
        return
    end
    local sword = WeaponVisual.Create(quality, 5.5, self._result.MutationId, self._result.SizePercent, 10)
    self._sword = sword
    WeaponVisual.SetCFrame(sword, self._table * CFrame.new(-0.35, sword.Size.Z / 2 + 0.03, 0)
        * CFrame.Angles(0, -math.pi / 2, 0) * CFrame.Angles(math.pi / 2, 0, 0))
    sword.Parent = self._scene
    if self._track == Thunder then
        self._blankHeight, self._blankLength = sword.Size.Z / 2 + 0.03, sword.Size.Y
        self._contactLocal = SwordSurface(sword, Vector3.new(0, sword.Size.Y * 0.12, -sword.Size.Z))
        self._arcEnd = SwordSurface(sword, Vector3.new(0, sword.Size.Y * 0.41, -sword.Size.Z))
        local contact = sword.CFrame:PointToWorldSpace(self._contactLocal)
        self._storm = Storm(self._scene, CFrame.new(contact) * self._table.Rotation)
    end
    self._effects:SetWeaponVisible(false)
end

--- 每段用四分之一圈的切线连接，光带穿到剑背时由模型自然遮挡。
--- @param sword Part 本次结算的成品根部件。
--- @param track table 本次分镜的光带配色。
--- @return table 两条光带的控制点。
--- @return ParticleEmitter 汇聚到剑尖时触发的星光。
local function WrapSword(sword, track)
    local size = sword.Size
    local radius = math.max(size.X * 0.53, size.Z * 0.6, size.Y * 0.075)
    local solar = track == Solar
    if solar then
        radius *= 1.22
    end
    local step = size.Y * 0.75 / 8
    local strands = {}
    for side = 1, 2 do
        local previous
        for i = 0, 8 do
            local point = Instance.new("Attachment")
            point.Parent = sword
            local t = i / 8
            local r = radius * (1 - t ^ 4)
            local tangent = Vector3.new(0, step, r * math.pi / 2)
            local width = size.Y * (if side == 1 then 0.024 else 0.014) * math.sin(math.pi * t)
            if solar then
                width = width * 1.35 + size.Y * 0.012 * t
            end
            local color = Color3.fromHSV((0.76 - t * 0.85 + (side - 1) * 0.48) % 1, 0.83, 1)
            if track.Color then
                color = track.Color:Lerp(track.Core, if side == 1 then t else 1 - t)
            end
            if previous then
                local beam = Instance.new("Beam")
                beam.Attachment0, beam.Attachment1 = previous.Point, point
                beam.CurveSize0, beam.CurveSize1 = previous.Curve, tangent.Magnitude / 3
                beam.Width0, beam.Width1 = previous.Width, width
                beam.Color = ColorSequence.new(previous.Color, color)
                beam.FaceCamera, beam.LightEmission, beam.Transparency = true, 0.48, NumberSequence.new(0.22)
                beam.Parent = sword
                if solar then
                    -- 保留橙色主带的轮廓，在外层叠一圈低亮度金光。
                    local halo = beam:Clone()
                    halo.Width0, halo.Width1 = beam.Width0 * 2.6, beam.Width1 * 2.6
                    halo.Color = ColorSequence.new(Gold)
                    halo.LightEmission, halo.Transparency = 1, NumberSequence.new(0.8)
                    halo.Parent = sword
                end
            end
            previous = {Point = point, Curve = tangent.Magnitude / 3, Width = width, Color = color}
            table.insert(strands, {Point = point, Angle = i * math.pi / 2 + side * math.pi,
                Offset = Vector3.new(r, step * i, 0), Axis = tangent.Unit})
        end
    end
    local light = Instance.new("PointLight")
    light.Color, light.Range, light.Brightness = Color3.fromRGB(255, 229, 183), size.Y * 0.7, 1.6
    light.Parent = strands[5].Point
    local stars = Instance.new("ParticleEmitter")
    stars.Enabled, stars.Texture = false, "rbxasset://textures/particles/sparkles_main.dds"
    stars.Color, stars.LightEmission, stars.SpreadAngle = Spectrum, 1, Vector2.new(180, 180)
    if track.Color then
        light.Color, stars.Color = track.Core, ColorSequence.new(track.Core, track.Color)
    end
    stars.Lifetime, stars.Speed = NumberRange.new(0.24, 0.48), NumberRange.new(1, 4)
    stars.Size, stars.Parent = NumberSequence.new(size.Y * 0.065, 0), strands[9].Point
    if solar then
        stars.Lifetime, stars.Speed = NumberRange.new(0.4, 0.8), NumberRange.new(1.5, 5)
        stars.Size = NumberSequence.new(size.Y * 0.11, 0)
        stars.Rate = 12
        -- 光带抵达剑尖后点亮固定星芒，散射火星仍独立飞出。
        local flare = stars:Clone()
        flare.Name, flare.LockedToPart = "SolarFlare", true
        flare.Speed, flare.Lifetime, flare.Rate = NumberRange.new(0), NumberRange.new(0.35), 6
        flare.RotSpeed = NumberRange.new(60, 100)
        flare.Size = NumberSequence.new(size.Y * 0.27, 0)
        flare.Parent = stars.Parent
    end
    return strands, stars
end

--- 主雷注能后再点亮剑胚，结算换剑时在新品质上恢复同款光效。
function Film:AwakenSword()
    local sword = self._sword
    if not self._celestial then
        Overlay.Apply(sword, if self._storm then Auras.Thunderstorm else Auras.Rainbow, "FilmAura")
    end
    self._rim = Instance.new("Highlight")
    self._rim.Adornee = sword:FindFirstChildOfClass("Model")
    self._rim.DepthMode = Enum.HighlightDepthMode.Occluded
    self._rim.FillTransparency, self._rim.OutlineTransparency = 0.64, 0.12
    self._rim.Parent = sword
    if self._revealed then
        self._rim.FillTransparency, self._rim.OutlineTransparency = 1, if self._track == Solar then 0.18 else 0.58
        self._strands, self._stars = WrapSword(sword, self._track)
        return
    end
    local start, tip = Instance.new("Attachment"), Instance.new("Attachment")
    start.Position = self._contactLocal or Vector3.new(0, -sword.Size.Y * 0.22, -sword.Size.Z * 0.51)
    local bladeEnd = self._arcEnd or Vector3.new(0, sword.Size.Y * 0.46, start.Position.Z)
    tip.Position = bladeEnd
    start.Parent, tip.Parent = sword, sword
    local ribbon = Instance.new("Beam")
    ribbon.Attachment0, ribbon.Attachment1, ribbon.Segments = start, tip, 16
    ribbon.Width0, ribbon.Width1 = if self._storm then 0.055 else sword.Size.X * 0.23, 0.02
    ribbon.Color = if self._storm then ColorSequence.new(ElectricYellow, BoltCore) else Spectrum
    if self._celestial then
        ribbon.Color = ColorSequence.new(self._track.Color, self._track.Core)
    end
    ribbon.LightEmission, ribbon.FaceCamera, ribbon.Transparency = 1, true, NumberSequence.new(0.18)
    if self._storm then
        ribbon.Texture = "rbxasset://textures/particles/sparkles_main.dds"
        ribbon.TextureLength, ribbon.TextureSpeed = 0.8, 2.5
        tip.Position = start.Position
    end
    ribbon.Parent = sword
    self._bladeTip, self._bladeStart, self._bladeEnd = tip, start.Position, bladeEnd
end

--- 一次计时同时驱动屏幕和声音，掉帧只播放当前可见的跳数节拍。
--- @param age number 自 1/1 首次呈现起经过的秒数。
function Film:ShowNumbers(age)
    local beats = self._track.Beats
    local last = #beats
    local rollEnd = beats[last]
    local beat = self._beat
    while beat < last and age >= beats[beat + 1] do
        beat += 1
    end
    if self._beat ~= beat then
        self._beat = beat
        self._title.Text = "1/" .. self._track.Numbers[beat]
        if (self._track == Thunder or self._track == BlackHole) and self._track.Numbers[beat] >= 50 and not self._weather then
            self:SwitchThunderSky()
        end
        self._sound:PlayUpgradeClick()
        if beat == last then
            if self._track == Thunder then
                self._lastNumberAt = age
            else
                self._sound:PlayForgeContact("Lift")
            end
        end
    end
    local pulse = if beat == last then 0 else math.max(0, 1 - (age - beats[beat]) / 0.12)
    if self._track == Thunder then
        pulse *= 1 - 0.65 * beats[beat] / rollEnd
    end
    self._title.Size = UDim2.fromScale(0.86, 0.145 + 0.012 * pulse)
    self._title.TextColor3 = White:Lerp(Gold, math.min(age / rollEnd, 1))
    self._title.Visible = age < rollEnd
end

--- 用同一份落点表驱动锤头、武器受力、音效与上下黑边回弹。
--- @param age number 电影时刻。
--- @return number 武器和黑边的命中脉冲。
function Film:Swing(age)
    local hits = self._track.Hits
    local index = self._hit
    while index < #hits and age >= hits[index + 1] do
        index += 1
    end
    local landed = index ~= self._hit
    if landed then
        self._hit = index
        self._effects:EmitImpact()
        if index == #hits then
            self._audio:FinalHit()
        else
            self._sound:PlayForgeHit("Success")
        end
    end
    local since = if index > 0 then age - hits[index] else math.huge
    local untilHit = if hits[index + 1] then hits[index + 1] - age else math.huge
    if since < 0.24 or self._ringVisible then
        local expand = math.clamp(since / 0.24, 0, 1)
        self._ring:ScaleTo(0.32 + expand * (if self._storm then 3 else 1.8))
        self._ringVisible = expand < 1
        local color = if self._storm then ElectricYellow else Color3.fromHSV((age * 0.7) % 1, 0.8, 1)
        color = self._track.Core or color
        for _, segment in ipairs(self._ring:GetChildren()) do
            segment.Color, segment.Transparency = color, expand
        end
    end
    local lift = if landed then 0 else math.clamp(math.min(since / 0.10, untilHit / 0.12), 0, 1)
    if self._celestial then
        lift = if landed then 0 else math.clamp(math.min(since / 0.32, untilHit / 0.26), 0, 1)
    end
    self._effects:SetAngle(-72 * lift, (if self._track == Solar and index == 0 then 1.6 else 3.8) * lift)
    return if landed then 1 else math.max(0, 1 - since / 0.12)
end

--- 进入 1/50 的数字节拍时切换天空；提前离台也由 Destroy 恢复。
function Film:SwitchThunderSky()
    local weather = {}
    self._weather = weather
    weather.OriginalSkies = {}
    for _, sky in Lighting:GetChildren() do
        if sky:IsA("Sky") then
            table.insert(weather.OriginalSkies, sky)
            sky.Parent = nil
        end
    end
    weather.Sky = StarryNightSky:Clone()
    weather.Sky.Parent = Lighting
    local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
    if atmosphere then
        weather.Atmosphere = atmosphere
        weather.Density, weather.Haze = atmosphere.Density, atmosphere.Haze
        atmosphere.Density, atmosphere.Haze = 0, 0
    end
    -- 在场景几何之后绘制六面，让仰拍画面也使用同一组天空贴图。
    for face, direction in SkyDirections do
        local panel = Instance.new("Part")
        panel.Name = "Sky" .. face
        panel.Anchored, panel.CanCollide, panel.CanTouch, panel.CanQuery = true, false, false, false
        panel.Transparency, panel.CastShadow = 1, false
        panel.Size = Vector3.new(1200.2, 1200.2, 0.1)
        local up = if direction.Y == 0 then Vector3.yAxis else Vector3.zAxis * direction.Y
        panel.CFrame = CFrame.lookAt(self._table.Position + direction * 600, self._table.Position, up)
        local surface = Instance.new("SurfaceGui")
        surface.Face, surface.LightInfluence = Enum.NormalId.Front, 0
        surface.CanvasSize = Vector2.new(1024, 1024)
        surface.Parent = panel
        local image = Instance.new("ImageLabel")
        image.BackgroundTransparency, image.Size = 1, UDim2.fromScale(1, 1)
        image.Image, image.Parent = weather.Sky["Skybox" .. face], surface
        panel.Parent = self._scene
    end
end

--- 拉远拍摄从高空劈下的闪电，再切回剑面近景。
--- @param camera Camera 用于按当前视角计算全景构图的锻造相机。
--- @param age number 从首次跳数起经过的秒数。
--- @param closeShot CFrame 剑面受击时的近景构图。
--- @param closeFocus Vector3 近景对焦位置。
--- @return CFrame 本帧雷神镜头。
--- @return Vector3 本帧对焦位置。
function Film:UpdateStorm(camera, age, closeShot, closeFocus)
    local storm = self._storm
    local flight = math.clamp((age - LaunchAt) / (Thunder.Wake - LaunchAt), 0, 1)
    -- 首道电弧对齐远雷，随后轮流复亮，蓄力结束时一起汇入主雷。
    local charge = age - StormAt - 0.30
    local cloudFlash = 0
    if charge >= 0 and storm.Arcs then
        local surge = math.clamp(1 - (LaunchAt - age) / 0.48, 0, 1)
        for index, parts in ipairs(storm.Arcs) do
            local elapsed = charge - (index - 1) * 0.21
            local pulse = math.max(0, 1 - (elapsed % 1.05) / 0.42)
            local power = math.max(0.32 + 0.68 * pulse ^ 2, surge) * (1 - flight)
            local count = math.floor(math.clamp(elapsed / 0.12, 0, 1) * #parts)
            for step, part in ipairs(parts) do
                part.Transparency = if step <= count then 1 - power else 1
            end
            if count > 0 then
                cloudFlash = math.max(cloudFlash, power)
            end
        end
        if flight >= 1 then
            storm.Arcs = nil
        end
    end
    if flight >= 1 and not storm.ImpactAt then
        storm.ImpactAt = age
        storm.Head.Position = storm.Target
        local impact = LightningImpact:Clone()
        impact.Parent = storm.Head
        for _, emitter in impact:GetChildren() do
            emitter.Color = ColorSequence.new(BoltCore, ElectricYellow)
            emitter:Emit(math.max(1, math.round(emitter.Rate * 0.15)))
        end
        self._audio:Discharge()
    end
    local since = if storm.ImpactAt then age - storm.ImpactAt else math.huge
    local impact = math.max(0, 1 - since / 0.085)
    local returnFlash = math.max(impact, 0.72 - math.abs(since - 0.135) / 0.10)
    -- 命中前逐段点亮，过曝的雷芯先熄灭，金色余辉稍晚消散。
    if flight > 0 and not storm.Finished then
        local travelled = #storm.Bolts * flight
        local power = if storm.ImpactAt then returnFlash else 0.78
        local glow = math.max(power, 0.45 - since * 1.6)
        for index, bolt in ipairs(storm.Bolts) do
            bolt.Core.Transparency = if index <= travelled then 1 - power else 1
            bolt.Glow.Transparency = if index <= travelled then 1 - 0.48 * glow else 1
        end
        for index, fork in ipairs(storm.Forks) do
            fork.Part.Transparency = if fork.At <= travelled then 1 - fork.Strength * power else 1
        end
        local head = storm.Head
        local tip = storm.Bolts[math.floor(travelled)]
        head.Position = if tip then tip.Finish else storm.Bolts[1].Finish
        head.Size = Vector3.one * (0.12 + 0.48 * impact)
        head.Transparency = 1 - power
        storm.Light.Brightness = 9 * power
        storm.Finished = glow == 0
    end
    local overcast = math.clamp((age - StormAt) / 0.35, 0, 1)
        * math.clamp((Thunder.Reveal - age) / 0.4, 0, 1)
    self._grade.TintColor = White:Lerp(Color3.fromRGB(199, 203, 229), overcast):Lerp(BoltCore, 0.42 * returnFlash)
    self._grade.Brightness = -0.045 * overcast + 0.085 * cloudFlash ^ 3 + 0.18 * returnFlash

    local boltHeight = (storm.Origin - storm.Target).Magnitude
    local wideFocus = storm.Target:Lerp(storm.Origin, 0.47)
    local direction = self._table:VectorToWorldSpace(Vector3.new(0.22, -0.26, -1)).Unit
    local distance = (boltHeight + 1) / (1.52 * math.tan(math.rad(camera.FieldOfView / 2)))
    local wide = CFrame.lookAt(wideFocus + direction * distance, wideFocus)
    local skyFocus, skyShot = storm.Origin, storm.SkyShot
    local tiltUp = math.clamp((age - StormAt) / 0.45, 0, 1)
    local pullBack = math.clamp((age - (LaunchAt - 1.2)) / 1.2, 0, 1)
    pullBack = pullBack * pullBack * (3 - 2 * pullBack)
    local closeIn = math.clamp((age - Thunder.Wake - 0.08) / 0.25, 0, 1)
    closeIn = closeIn * closeIn * (3 - 2 * closeIn)
    local shot = self._normal:Lerp(skyShot, tiltUp):Lerp(wide, pullBack):Lerp(closeShot, closeIn)
    local focus = closeFocus:Lerp(skyFocus, tiltUp):Lerp(wideFocus, pullBack):Lerp(closeFocus, closeIn)
    local shake = math.max(0, 1 - since / 0.11)
    return shot * CFrame.new(0.10 * shake * math.cos(since < 0.11 and since * 110 or 0),
        0.09 * shake * math.cos(since < 0.11 and since * 91 or 0), 0), focus
end

--- 成品在全屏视口内轻转，取景按武器的完整包围盒为黑边交叉留余量。
--- @param age number 完整演出时钟。
--- @param reveal number 斜边入场进度。
--- @param fade number 结算退场前剩余的画面强度。
function Film:UpdateResultWeapon(age, reveal, fade)
    local viewport = self._resultView
    local camera = viewport.CurrentCamera
    local size = self._sword.Size
    local aspect = viewport.AbsoluteSize.X / math.max(1, viewport.AbsoluteSize.Y)
    if aspect <= 0 then
        return
    end
    local angle = math.min(math.rad(72), math.atan(0.72 / aspect))
    local cross = math.sqrt(size.X ^ 2 + size.Z ^ 2)
    local width = size.Y * math.cos(angle) + cross * math.sin(angle)
    local height = size.Y * math.sin(angle) + cross * math.cos(angle)
    local center = 0.63 + 0.008 * (1 - reveal) + 0.008 * (1 - fade)
    local heightRoom = 2 * math.min(center - 0.28, 0.98 - center)
    local tangent = math.tan(math.rad(camera.FieldOfView / 2))
    local depth = math.max(width / (0.94 * aspect), height / heightRoom) / (2 * tangent) + cross * 0.5
    local orbit = CFrame.Angles(0, 0.32 + 0.26 * math.sin((age - self._track.Reveal) * 7), 0)
        * CFrame.Angles(0, 0, math.pi * 0.5 - angle)
    camera.CFrame = orbit * CFrame.new(0, (center - 0.5) * (depth - cross * 0.5) * 2 * tangent, depth)
    viewport.LightDirection = orbit:VectorToWorldSpace(Vector3.new(0.32, -0.65, -0.52))
    viewport.LightColor = White:Lerp(self._track.Core or BoltCore, 0.6 * (1 - reveal * 0.75) * fade)
    viewport.ImageTransparency = 1 - fade
end

--- 光带从护手延伸到剑尖，成品转正后仍沿剑轴缓慢流动。
--- @param elapsed number 成品出现后的秒数。
function Film:UpdateRainbow(elapsed)
    local length = self._sword.Size.Y
    local sweep = math.min(1, elapsed / 0.56)
    for index, knot in ipairs(self._strands) do
        local angle = knot.Angle - elapsed * 3.6
        local radial = Vector3.new(math.cos(angle), 0, math.sin(angle))
        knot.Point.Position = radial * knot.Offset.X + Vector3.yAxis * (knot.Offset.Y * sweep - length * 0.25)
        knot.Point.Axis = Vector3.yAxis * knot.Axis.Y + radial:Cross(Vector3.yAxis) * knot.Axis.Z
    end
    if sweep == 1 and self._stars then
        if self._track == Solar then
            local flare = self._stars.Parent.SolarFlare
            flare.Enabled, self._stars.Enabled = true, true
            flare:Emit(3)
            self._stars:Emit(42)
        else
            self._stars:Emit(24)
        end
        self._stars = nil
    end
end

--- 正常播放与跳过都显示同一次服务器结算的实际提升。
--- @param viewport boolean 是否为独立成品展示层。
--- @param fade number 结算可见度。
function Film:ShowGain(viewport, fade)
    self._title.Visible, self._sub.Visible = true, true
    self._title.Text, self._sub.Text = Text.Tr(TranslationTexts.Gain, {levels = self._gain}), Text.Tr(TranslationTexts.Title)
    self._title.Position = UDim2.fromScale(0.5, if viewport then 0.14 else 0.19)
    self._sub.Position = UDim2.fromScale(0.5, if viewport then 0.24 else 0.29)
    self._sub.Size = UDim2.fromScale(0.67, 0.058)
    self._title.TextTransparency, self._sub.TextTransparency = 1 - fade, 1 - fade
    self._title.UIStroke.Transparency, self._sub.UIStroke.Transparency = 1 - 0.88 * fade, 1 - 0.88 * fade
end

--- 直接切到成品，不能快进时间线补发雷击、落锤或蓄力声。
--- @param camera Camera 当前锻造相机。
function Film:Skip(camera)
    self._skipRequested, self._skippedAt = false, os.clock()
    self._intro.Visible, self._top.Visible, self._bottom.Visible = false, false, false
    self:RestoreSky()
    self._scene:ClearAllChildren()
    self._grade.Enabled = false
    self._effects:SetAngle(-70, 3.8)
    self._effects:SetWeaponVisible(false)
    camera.CFrame, camera.Focus = self._normal, CFrame.new(self._table.Position)
    if not self._resultView then
        self:CreateResultView()
    end
    self._sword = self._resultSword
    if not self._revealed then
        self._sound:PlayForgeResult("Success", true)
    end
end

--- 先取景砧面与落锤，彩虹结算为光带和上下黑边保留空间。
--- @param camera Camera 当前锻造相机。
--- @return boolean 是否还需播放下一帧。
function Film:Update(camera)
    local now = os.clock()
    self._started = self._started or now
    local age, track = now - self._started, self._track
    local rollEnd = track.Beats[#track.Beats]
    local introTime = age - rollEnd
    self._skipLabel.Text = Text.Tr(TranslationTexts.Skip)
    if self._skipRequested then
        self:Skip(camera)
    end
    if self._skippedAt then
        age = track.End + math.max(0, now - self._skippedAt)
    elseif introTime >= 0 and introTime < IntroDuration then
        self:ShowNumbers(rollEnd)
        self:ShowIntro(introTime)
        return true
    elseif introTime >= IntroDuration then
        age = introTime - IntroDuration + (if track == Thunder then rollEnd else track.Wake)
        self._intro.Visible = false
    end
    self._skip.Visible = age < track.End
    if age >= track.End and not self._continueHint then
        local button = Instance.new("ImageButton")
        button.Size, button.BackgroundTransparency = UDim2.fromScale(1, 1), 1
        button.AutoButtonColor, button.ZIndex = false, 6
        button.Activated:Once(function()
            self._dismissedAt = os.clock()
        end)
        self._continueHint = Caption(button, 7)
        self._continueHint.Position = HintPosition
        self._continueHint.Size = UDim2.fromScale(0.86, 0.045)
        button.Parent = self._screen
    end
    local fade = if self._dismissedAt then 1 - (now - self._dismissedAt) / 0.23 else 1
    if fade <= 0 then
        return false
    end
    if self._continueHint then
        self._continueHint.Text = Text.Tr(TranslationTexts.Continue)
        self._continueHint.TextTransparency = 1 - fade
        self._continueHint.UIStroke.Transparency = 1 - 0.88 * fade
    end
    local thunder = track == Thunder
    local clearSky = if thunder then math.clamp((age - StormAt) / 0.18, 0, 1) else 0
    self._shade.BackgroundTransparency = if age < track.Wake then 0.73 + 0.27 * clearSky else 1
    if self._skippedAt then
        self._shade.BackgroundTransparency = 1 - 0.65 * fade
        self:ShowGain(true, fade)
        self:UpdateResultWeapon(age, 1, fade)
        return true
    end
    self:ShowNumbers(age)
    self._audio:Update(age, rollEnd, track.Wake, track.Hits[1], track.End)
    local barsAt = if thunder then (self._lastNumberAt or StormAt) + 0.055 else 3.42
    if self._celestial then
        barsAt = rollEnd
    end
    local bars = math.clamp((age - barsAt) / 0.16, 0, 1)
    local reveal = math.clamp((age - track.Reveal) / (if thunder then 0.19 else 0.46), 0, 1)
    if not thunder then
        reveal = reveal * reveal * (3 - 2 * reveal)
    end
    local pulse = 0
    -- 末跳后定位剑胚，保持静止到雷头接触采样的金属表面。
    if not self._sword and age >= (if thunder then StormAt else track.Wake) then
        self:SetSword(self._blankQuality)
    end
    if age >= track.Wake then
        if not self._revealed and not self._rim then
            self:AwakenSword()
        end
        pulse = self:Swing(age)
    end
    local finalPulse = if self._hit == #track.Hits then pulse else 0
    local tilt = (if thunder then -7 else -3) * reveal * fade
    local inset = (0.09 + (if thunder then 0.045 else -0.02) * reveal + 0.012 * (pulse + finalPulse)) * bars * fade
    self._top.Visible, self._bottom.Visible = bars > 0, bars > 0
    self._top.Rotation, self._bottom.Rotation = tilt, tilt
    self._top.Position, self._bottom.Position = UDim2.fromScale(0.5, inset - 0.325), UDim2.fromScale(0.5, 1 - inset + 0.325)
    if age >= track.Reveal and not self._revealed then
        self._revealed = true
        self:SetSword(self._result.Quality)
        if not thunder then
            self:AwakenSword()
        end
        self._sound:PlayForgeResult("Success", true)
    end
    if self._revealed then
        self:ShowGain(thunder, fade)
    end
    local shotStart = if thunder then barsAt else track.Wake
    if age < shotStart then
        return true
    end
    local height = if thunder then self._blankHeight else self._sword.Size.Z / 2 + 0.03
    local chargeAt = if thunder then self._storm.ImpactAt or age else track.Wake
    local levitate = math.clamp((age - chargeAt) / 0.36, 0, 1)
    local lift = levitate * (0.64 + 0.05 * math.sin(age * 8)) * (1 - pulse)
    if self._celestial then
        lift *= math.clamp((track.Hits[1] - age) / 0.3, 0, 1) + reveal
    end
    local center = self._table:PointToWorldSpace(Vector3.new(-0.35, height + lift + (if thunder then 0 else reveal * 1.3), 0))
    local aspect = camera.ViewportSize.X / math.max(1, camera.ViewportSize.Y)
    local length = if thunder then self._blankLength else self._sword.Size.Y
    local distance = math.max(6.7, (length + 1.6) / (2 * math.tan(math.rad(camera.FieldOfView / 2)) * aspect))
    local direction = self._table:VectorToWorldSpace(Vector3.new(0.08, 0.32, -1)).Unit
    local target = center + Vector3.yAxis * (0.65 + (if thunder then 0 else reveal * 0.8) + levitate * 0.64 * pulse)
    local shot = CFrame.lookAt(target + direction * distance, target)
    if thunder then
        shot, target = self:UpdateStorm(camera, age, shot, target)
        self._grade.Brightness += 0.30 * finalPulse ^ 3
    else
        if self._revealed then
            local size = self._sword.Size
            local tangent = math.tan(math.rad(camera.FieldOfView / 2))
            local cross = math.max(size.X * 1.12, size.Z * 1.3, length * 0.18)
            local fit = math.max((length + cross * 0.3) / (0.86 * aspect), (length * 0.29 + cross) / 0.52)
            local depth = fit / (2 * tangent) + cross * 0.5
            local focus = center + shot.UpVector * (0.22 * depth * tangent)
            shot = shot:Lerp(CFrame.new(focus + direction * depth) * shot.Rotation, reveal)
            target = target:Lerp(focus, reveal)
            self._grade.Contrast = reveal * 0.1 * fade
        end
        if self._celestial then
            shot, target = self._celestial:Update(camera, age, shot, target, self._effects:GetHammerPosition(), fade)
        end
        fade *= math.clamp((age - shotStart) / 0.32, 0, 1)
    end
    camera.CFrame = self._normal:Lerp(shot, fade)
        * self._effects:GetShake() * CFrame.new(0, -0.06 * finalPulse, -0.16 * finalPulse)
    camera.Focus = CFrame.new(target)
    if thunder and self._revealed then
        self:UpdateResultWeapon(age, reveal, fade)
    else
        local flat = CFrame.Angles(0, -math.pi / 2, 0) * CFrame.Angles(math.pi / 2, 0, 0)
        local blade = (shot.RightVector + shot.UpVector * 0.29).Unit
        local display = CFrame.fromMatrix(center, shot.ZVector:Cross(blade), blade)
        local pose = (CFrame.new(center) * self._table.Rotation * flat):Lerp(display, reveal)
        if self._revealed then
            local elapsed = age - track.Reveal
            local turn = 1 - math.min(1, elapsed / 0.68)
            local roll = math.pi * 2 * (1 - turn ^ 2) + 0.52 * math.sin(elapsed * 3) * reveal
            pose *= CFrame.Angles(0, roll, 0)
        end
        self._sword.CFrame = pose
    end
    if self._rim then
        if self._strands then
            self:UpdateRainbow(age - track.Reveal)
        else
            local sweep = math.clamp((age - chargeAt) / (if thunder then 0.30 else 0.45), 0, 1)
            self._bladeTip.Position = self._bladeStart:Lerp(self._bladeEnd, sweep)
        end
        self._rim.FillColor = track.Color or (if self._storm then ElectricYellow else Color3.fromHSV((age * 0.7) % 1, 0.85, 1))
        self._rim.OutlineColor = self._rim.FillColor:Lerp(White, 0.65)
    end
    return true
end

--- 中断和自然结束都要归还临时替换的天空。
function Film:RestoreSky()
    local storm = self._weather
    self._weather = nil
    if storm and storm.Sky then
        storm.Sky:Destroy()
        if storm.Atmosphere then
            storm.Atmosphere.Density, storm.Atmosphere.Haze = storm.Density, storm.Haze
        end
        for _, sky in storm.OriginalSkies do
            sky.Parent = Lighting
        end
    end
end

--- 死亡、离台或正常退场都立即释放电影独占的实例。
function Film:Destroy()
    self:RestoreSky()
    self._screen:Destroy()
    self._scene:Destroy()
    self._grade:Destroy()
    self._effects:SetAngle(-70, 3.8)
    self._effects:SetWeaponVisible(true)
end

return Film
