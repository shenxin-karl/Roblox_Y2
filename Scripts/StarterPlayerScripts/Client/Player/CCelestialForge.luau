-- 太阳熔铸与黑洞锻造。所有物件归本次镜头持有，按绝对时间求姿态。
local Celestial = {}
Celestial.__index = Celestial
local White = Color3.new(1, 1, 1)
local Tau = math.pi * 2

--- 平滑切换远近景，掉帧时仍在落锤前回到砧面。
--- @param t number 归一化时间。
--- @return number 两端速度为零的进度。
local function Smooth(t)
    t = math.clamp(t, 0, 1)
    return t * t * (3 - 2 * t)
end

--- 镜头部件不参与碰撞、投影和交互拾取。
--- @param parent Instance 本次过场容器。
--- @param color Color3 初始颜色。
--- @return Part 等待首帧定位的部件。
local function Piece(parent, color)
    local part = Instance.new("Part")
    part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = true, false, false, false
    part.Material, part.CastShadow, part.Transparency = Enum.Material.Neon, false, 1
    part.Color, part.Parent = color, parent
    return part
end

--- 在星体局部空间配对曲线端点，日珥向外拱起，吸积盘沿切线旋转。
--- @param body Part 星体中心。
--- @param track table 本次分镜。
--- @param index number 弧线编号。
--- @return table 弧线及其单位半径参数。
local function Arc(body, track, index)
    local disk = track.Silence ~= nil
    local rim = index <= 4
    local angle = index * (if rim then Tau / 4 else 2.4)
    local radius = if rim then 1.035 elseif disk then 1.18 + index % 8 * 0.18 else 0.91
    local span = if rim or disk then math.pi / 2 else 0.42 + 0.09 * (index % 5)
    local start, finish = Instance.new("Attachment"), Instance.new("Attachment")
    start.Parent, finish.Parent = body, body
    local beam = Instance.new("Beam")
    beam.Attachment0, beam.Attachment1, beam.Segments = start, finish, 16
    beam.FaceCamera, beam.LightEmission, beam.Enabled = true, 0.8, false
    beam.Color = ColorSequence.new(track.Core, if rim then track.Core else track.Color)
    beam.Transparency = NumberSequence.new(if rim then 0.04 else 0.15, if rim then 0.04 else 0.88)
    beam.Parent = body
    return {Beam = beam, A = start, B = finish, Angle = angle, Radius = radius, Span = span, Rim = rim}
end

--- 预建光环和碎片，撞击后复用碎片作为飞散的余烬。
--- @param parent Instance 随分镜销毁的容器。
--- @param origin CFrame 砧面锤击中心。
--- @param track table 分镜时间与色彩。
--- @param grade ColorCorrectionEffect 过场独占调色。
--- @return table 当前天体演出。
function Celestial.New(parent, origin, track, grade)
    local self = setmetatable({}, Celestial)
    self._origin, self._track, self._grade = origin, track, grade
    self._body = Piece(parent, if track.Silence then Color3.new() else track.Core)
    self._body.Shape = Enum.PartType.Ball
    self._light = Instance.new("PointLight")
    self._light.Range, self._light.Color, self._light.Brightness = 15, track.Color, 0
    self._light.Parent = self._body
    self._arcs, self._debris = {}, {}
    for i = 1, 20 do
        self._arcs[i] = Arc(self._body, track, i)
    end
    for i = 1, 36 do
        local rock = i % 4 == 0
        local part = Piece(parent, if rock then Color3.fromRGB(63, 43, 50) else track.Color:Lerp(track.Core, i % 5 / 4))
        if rock then
            part.Material = Enum.Material.Slate
        end
        local width = if rock then 0.24 else 0.028 + i % 3 * 0.018
        part.Size = Vector3.new(width, width * 0.75, if rock then 0.32 else 0.14 + i % 6 * 0.08)
        self._debris[i] = part
    end
    -- 日核在砧面留下熔纹，黑洞则沿成品后方的竖直平面撕开裂隙。
    self._fissures = {}
    local plane = if track.Silence then origin * CFrame.new(0, 1.45, 0.85) * CFrame.Angles(math.pi / 2, 0, 0)
        else origin * CFrame.new(0, 0.04, 0)
    for arm = 1, 8 do
        local start = plane.Position
        for step = 1, 4 do
            local angle = arm * Tau / 8 + 0.16 * math.sin(arm * 13 + step * 5)
            local length = step * (if track.Silence then 1.15 else 0.62)
            local tip = plane:PointToWorldSpace(Vector3.new(math.cos(angle) * length, 0, math.sin(angle) * length * 0.67))
            local vein = Piece(parent, track.Core:Lerp(track.Color, step / 4))
            local width = 0.024 * (5 - step)
            vein.Size = Vector3.new(width, width, (tip - start).Magnitude + 0.02)
            vein.CFrame = CFrame.lookAt((start + tip) / 2, tip)
            self._fissures[vein] = (step - 1) * 0.036
            start = tip
        end
    end
    self._flare = Piece(parent, track.Core)
    return self
end

--- 四段圆弧勾出边缘，外层各轨道按半径差速运行。
--- @param t number 天体出现后的秒数。
--- @param radius number 当前世界半径。
--- @param disk boolean 是否绘制黑洞吸积盘。
function Celestial:Orbit(t, radius, disk)
    for i, arc in self._arcs do
        local beam = arc.Beam
        beam.Enabled = radius > 0.12
        if not beam.Enabled then
            continue
        end
        local r = radius * arc.Radius
        local turn = arc.Angle + t * (if disk then 5 / arc.Radius else 0.32)
        local plane = if arc.Rim then CFrame.identity elseif disk then CFrame.Angles(0, 0, -0.23)
            * CFrame.Angles(1.29 + 0.04 * math.sin(i), 0, 0) else CFrame.Angles(0.48 * math.sin(i + t), 0, 0)
        local a = plane * CFrame.Angles(0, 0, turn)
        local b = a * CFrame.Angles(0, 0, arc.Span)
        local loop = not disk and not arc.Rim
        arc.A.CFrame = a * CFrame.new(r, 0, 0) * CFrame.Angles(0, 0, if loop then 0.24 else math.pi / 2)
        arc.B.CFrame = b * CFrame.new(r, 0, 0) * CFrame.Angles(0, 0, if loop then math.pi - 0.24 else math.pi / 2)
        local curve = r * (if loop then 0.62 + 0.28 * math.sin(t * 4 + i) else 0.552285)
        beam.CurveSize0, beam.CurveSize1 = curve, curve
        beam.Width0 = radius * (if arc.Rim then 0.075 elseif i % 4 == 0 then 0.145 else 0.036)
        beam.Width1 = if arc.Rim then beam.Width0 else 0.004
    end
end

--- 太阳托起岩块，黑洞卷入星尘，命中后碎片沿抛物线散开。
--- @param t number 蓄力秒数。
--- @param since number 相对命中秒数。
--- @param center Vector3 当前天体位置。
--- @param power number 蓄力可见度。
function Celestial:Scatter(t, since, center, power)
    local base = self._origin
    for i, part in self._debris do
        local angle = i * 2.4
        local phase = (t * (0.38 + i % 4 * 0.065) + i * 0.618) % 1
        local position, velocity
        if since >= 0 then
            velocity = Vector3.new(math.cos(angle) * 9, 3 + i % 8, math.sin(angle) * 6)
            position = base.Position + Vector3.yAxis * 0.28 + velocity * since - Vector3.yAxis * (10 * since ^ 2)
            velocity -= Vector3.yAxis * (20 * since)
            part.Transparency = Smooth(since / 0.92)
        else
            local disk = self._track.Silence ~= nil
            local spin = angle + (if disk then 6 * phase ^ 2 else t * 0.65)
            local radial = Vector3.new(math.cos(spin), 0, math.sin(spin))
            local distance = if disk then 6 * (1 - phase) + 0.45 else 2.4 + i % 6 * 0.44
            position = base.Position:Lerp(center, phase) + radial * distance + Vector3.yAxis * 0.32
            velocity = Vector3.yAxis:Cross(radial) + Vector3.yAxis * (if disk then -0.25 else -2)
            part.Transparency = 1 - power * math.sin(math.pi * phase)
        end
        part.CFrame = CFrame.lookAt(position, position + velocity)
        if i % 4 == 0 then
            part.CFrame *= CFrame.Angles(t * 3, angle, t * 2)
        end
    end
end

--- 仰拍星体，跟随坠落或坍缩推近，爆发后交还原有成品镜头。
--- @param camera Camera 当前锻造相机。
--- @param age number 分镜时刻。
--- @param shot CFrame 近景机位。
--- @param target Vector3 近景焦点。
--- @param hammer Vector3 本帧锤头位置。
--- @param fade number 退场可见度。
--- @return CFrame 混合后的机位。
--- @return Vector3 混合后的焦点。
function Celestial:Update(camera, age, shot, target, hammer, fade)
    local track, base = self._track, self._origin
    local t, since = age - track.Wake, age - track.Hits[1]
    local disk = track.Silence ~= nil
    local rise = Smooth(t / 1.3)
    local collapse = Smooth(1 + (since + (track.Silence or 0)) / (if disk then 0.46 else 0.95))
    local power = rise * (1 - collapse)
    local flash = if since < 0 then 0 else 1 - Smooth(since / 0.38)
    local intensity = rise * (1 - Smooth(since / 1.65)) * fade
    local grade = self._grade
    grade.TintColor = White:Lerp(if disk then Color3.fromRGB(149, 115, 238) else Color3.fromRGB(255, 154, 87), intensity)
    grade.Contrast = 0.19 * intensity
    grade.Brightness = (if disk then -0.19 else 0.035) * intensity + 0.42 * flash
    if since >= 0.95 then
        if self._body then
            self._body:Destroy()
            self._body = nil
            self._flare:Destroy()
            for vein in self._fissures do
                vein:Destroy()
            end
            for index, part in self._debris do
                part:Destroy()
            end
        end
        return shot, target
    end
    local impact = base.Position + Vector3.yAxis * 0.36
    local high = base:PointToWorldSpace(Vector3.new(0, 3.2 + 2.3 * rise, 1.1))
    local center = high:Lerp(if disk then impact + Vector3.yAxis * 0.65 else hammer, collapse)
    if since >= 0 then
        center = impact
    end
    local radius = 0.07 + power * (if disk then 1.6 else 2.25) * (1 + 0.034 * math.sin(t * 7))
    local focus = base:PointToWorldSpace(Vector3.new(0, 3.65, 0.6))
    local aspect = camera.ViewportSize.X / math.max(1, camera.ViewportSize.Y)
    local depth = math.max(5.9, 5.1 / math.max(0.1, aspect)) / math.tan(math.rad(camera.FieldOfView / 2))
    local pan = (if disk then -1 else 1) * (0.48 - t * 0.21)
    local eye = focus + base:VectorToWorldSpace(Vector3.new(math.sin(pan), -0.12, -math.cos(pan))).Unit * depth
    local wide = CFrame.lookAt(eye, focus)
    local mix = Smooth(t / 0.82) * (1 - collapse)
    shot, target = shot:Lerp(wide, mix), target:Lerp(focus, mix)
    local tremor = if disk then power * math.min(1, t / 3) ^ 3 else 0
    shot *= CFrame.new(0.048 * tremor * math.sin(t * 61), 0.035 * tremor * math.cos(t * 48), 0.46 * flash)
    self._body.CFrame = CFrame.new(center) * shot.Rotation
    self._body.Size = Vector3.one * (if since < 0 then 2 * radius else 0.16 + 7 * (1 - flash))
    self._body.Color = if disk and collapse < 0.96 then Color3.new() else track.Core
    self._body.Transparency = if since < 0 then 1 - Smooth(t / 0.36) else 1 - 0.68 * flash
    self._light.Brightness = 4 * power + 9 * flash
    self:Orbit(t, radius, disk)
    self:Scatter(t, since, center, power)
    if since >= 0 then
        for vein, delay in self._fissures do
            vein.Transparency = if since < delay then 1 else Smooth((since - delay) / 0.76)
        end
    end
    self._flare.CFrame = CFrame.new(center) * shot.Rotation
    self._flare.Size = Vector3.new(0.1 + 12 * flash + 1.6 * collapse, 0.025 + 0.12 * flash, 0.04)
    self._flare.Transparency = 1 - (if since < 0 then 0.76 * collapse else flash)
    return shot, target
end

return Celestial
