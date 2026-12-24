-- 锻造表现：仅克隆外观并在本地挥锤，不修改装备、材料或地图原模型。
local ContentProvider = game:GetService("ContentProvider")
local FX = _G.FX
local FXLoader = FX.Loader
local WeaponVisual = FXLoader:RequireShared("Scripts.Game.Shared.WeaponVisual")
local WorkshopVisuals = FXLoader:RequireShared("Scripts.Game.Shared.WorkshopVisuals")
local Effects = {}
Effects.__index = Effects

local ImpactTime = 0.20
local SwingDuration = 0.52
local WhitenDuration = 0.11
local WhiteHoldDuration = 0.03
local RevealDuration = 0.10
local MaxSwordLength = 10
local SparkGravity = Vector3.new(0, -22, 0)
local SteelHeat = Color3.fromRGB(255, 126, 50)
local SteelWhite = Color3.fromRGB(255, 250, 217)
local ColdCrack = Color3.fromRGB(68, 43, 32)
local CrackPath = {Vector2.new(-0.14, 0.03), Vector2.new(0.04, 0.07),
    Vector2.new(-0.03, 0.11), Vector2.new(0.15, 0.16)}

local Preloads = {}

--- 加载页和锻造共用模板请求，失败后允许实际展示时重试。
--- @param quality number 配置中的武器品质。
--- @param onComplete (() -> ())? 请求结束时推进加载页，失败也不阻塞进度。
function Effects.PreloadWeapon(quality, onComplete)
    local weapon = _G.GameConfig.WeaponData[quality]
    local pending = weapon and Preloads[weapon.ModelPath]
    if not weapon or pending == "Ready" then
        if onComplete then
            onComplete()
        end
        return
    end
    if pending then
        if onComplete then
            table.insert(pending, onComplete)
        end
        return
    end
    local path = weapon.ModelPath
    local callbacks = {onComplete}
    Preloads[path] = callbacks
    task.defer(function()
        local success = true
        local ok, message = pcall(function()
            local template = FXLoader:Shared(path)
            ContentProvider:PreloadAsync(template:GetDescendants(), function(assetId, status)
                if status ~= Enum.AssetFetchStatus.Success then
                    success = false
                    warn("锻造资源加载失败", path, assetId, status)
                end
            end)
        end)
        Preloads[path] = ok and success and "Ready" or nil
        if not ok then
            warn("锻造预加载失败", path, message)
        end
        for index, callback in ipairs(callbacks) do
            callback()
        end
    end)
end

--- 只等模型几何体，贴图由引擎在显示后继续补齐。
--- @param meshes {MeshPart} 新剑中仍需检查的网格部件。
--- @return boolean 所有非空网格是否均已加载。
local function AreMeshesReady(meshes)
    for index, mesh in ipairs(meshes) do
        if mesh.MeshId ~= "" and ContentProvider:GetAssetFetchStatus(mesh.MeshId) ~= Enum.AssetFetchStatus.Success then
            return false
        end
    end
    return true
end

--- 首次进台没有上一把剑时，用原生零件拼出与目标共用轴心的剑胚。
--- @param sword Part 尚在加载的武器根部件。
--- @return Model 可随多重锻造镜头一起抬升的占位剑胚。
local function CreatePlainBlank(sword)
    local blank = Instance.new("Model")
    blank.Name = "ForgeBlank"
    local length, width = sword.Size.Y, sword.Size.X
    local function addPart(name, offset, size)
        local part = Instance.new("Part")
        part.Name, part.Size = name, size
        part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = true, false, false, false
        part.Material = Enum.Material.Metal
        part.Color = Color3.fromRGB(147, 150, 154)
        part.CFrame = sword.CFrame * CFrame.new(0, offset * length, 0)
        part.Parent = blank
    end
    addPart("Blade", 0.12, Vector3.new(width * 0.42, length * 0.76, sword.Size.Z * 0.4))
    addPart("Guard", -0.26, Vector3.new(width, length * 0.06, sword.Size.Z * 0.5))
    addPart("Grip", -0.38, Vector3.new(width * 0.23, length * 0.24, sword.Size.Z * 0.5))
    blank.WorldPivot = sword.CFrame
    return blank
end

--- 建立本地锻造近景和升品质用的白色填充，原模型只对本人隐藏。
--- @param station Model 服务端分配且已复制的场景台位。
--- @return table 本次锻造会话拥有的表现对象。
function Effects.New(station)
    local desktop = FXLoader:Here(station, "ThickSteelDesktop")
    local board = FXLoader:Here(station, "BlankDisplayBoard")
    local original = FXLoader:Here(station, "BlackHammer")
    local handle = FXLoader:Here(original, "BlackHammerHandle")
    local head = FXLoader:Here(original, "BlackForgedHammerHead")
    local swordTemplate = FXLoader:Shared("Assets.Decorations.Sword.ClassicSword.Handle")
    local self = setmetatable({}, Effects)
    self._station = station
    self._base = desktop.CFrame
    -- 镜头从桌面负 Z 看向正 Z；握柄朝负 X 才位于画面右侧。
    self._hammerBase = self._base * CFrame.new(0, 0, 0.8) * CFrame.Angles(0, math.pi, 0)
    self._hidden = {}
    self._pulseAge = 1
    self._clock = 0
    self._random = Random.new()
    self._streaks = {}
    self._activeSparks = 0
    self._root = Instance.new("Model")
    self._root.Name = "ForgePresentation"

    local localBoard = board:Clone()
    self._localBoard = localBoard
    localBoard.Name = "EnlargedBoard"
    self._boardPanel = FXLoader:Here(localBoard, "BlankWoodPanel")
    local bottom = FXLoader:Here(localBoard, "BottomTimberFrame")
    -- 仅放大本地副本，保持下沿和前后位置不变，沿用已核对的近景构图。
    local anchor = Vector3.new(self._boardPanel.Position.X,
        bottom.Position.Y - bottom.Size.Y / 2, self._boardPanel.Position.Z)
    localBoard:ScaleTo(board:GetScale() * 1.45)
    local scaledAnchor = Vector3.new(self._boardPanel.Position.X,
        bottom.Position.Y - bottom.Size.Y / 2, self._boardPanel.Position.Z)
    localBoard:PivotTo(localBoard:GetPivot() + anchor - scaledAnchor)
    for index, node in ipairs(localBoard:GetDescendants()) do
        if node:IsA("BasePart") then
            node.Anchored, node.CanCollide, node.CanTouch, node.CanQuery = true, false, false, false
            node.LocalTransparencyModifier = 0
        end
    end
    localBoard.Parent = self._root

    self._hammer = original:Clone()
    self._hammerHead = FXLoader:Here(self._hammer, "BlackForgedHammerHead")
    self._hammer.Name = "AnimatedHammer"
    -- 模板平放在桌上；绕握柄长轴翻转 90 度，让锤头长边竖直并用底端敲击。
    local hammerRoll = CFrame.Angles(math.pi / 2, 0, 0)
    self._handleToPivot = hammerRoll * handle.CFrame:ToObjectSpace(original:GetPivot())
    local headFrame = hammerRoll * handle.CFrame:ToObjectSpace(head.CFrame)
    local headOffset = headFrame.Position
    local headHalfHeight = (math.abs(headFrame.RightVector.Y) * head.Size.X
        + math.abs(headFrame.UpVector.Y) * head.Size.Y
        + math.abs(headFrame.LookVector.Y) * head.Size.Z) / 2
    self._gripX = handle.Size.X * 0.44
    self._swordHeight = desktop.Size.Y / 2 + swordTemplate.Size.Y / 2 + 0.03
    local contactHeight = self._swordHeight + swordTemplate.Size.Y / 2
    self._desktopHalfHeight, self._contactHeight = desktop.Size.Y / 2, contactHeight
    self._grip = CFrame.new(self._gripX - headOffset.X,
        contactHeight + headHalfHeight - headOffset.Y, -headOffset.Z)
    for index, node in ipairs(self._hammer:GetDescendants()) do
        if node:IsA("BasePart") then
            node.Anchored, node.CanCollide, node.CanTouch, node.CanQuery = true, false, false, false
            node.LocalTransparencyModifier = 0
        end
    end
    self._hammer.Parent = self._root

    self._weaponHighlight = Instance.new("Highlight")
    self._weaponHighlight.Name = "ForgeUpgradeWhite"
    self._weaponHighlight.DepthMode = Enum.HighlightDepthMode.Occluded
    self._weaponHighlight.FillColor = Color3.new(1, 1, 1)
    self._weaponHighlight.OutlineTransparency = 1
    self._weaponHighlight.Enabled = false
    self._weaponHighlight.Parent = self._root
    self:SetQuality(1)
    self:SetWeaponVisible(false)

    local anchor = Instance.new("Part")
    anchor.Name = "ImpactPoint"
    anchor.Anchored, anchor.CanCollide, anchor.CanTouch, anchor.CanQuery = true, false, false, false
    anchor.Size = Vector3.new(0.1, 0.1, 0.1)
    anchor.Transparency = 1
    anchor.CFrame = self._base * CFrame.new(0, self._contactHeight + 0.03, 0.8)
    self._impactAnchor = anchor
    anchor.Parent = self._root
    -- 火星由亮色尖端与档位色细尾构成，沿飞行方向拉长。
    for index = 1, 40 do
        local tail, tip = Instance.new("Attachment"), Instance.new("Attachment")
        tail.Name, tip.Name = "SparkTail" .. index, "SparkTip" .. index
        tail.Parent, tip.Parent = anchor, anchor
        local core = Instance.new("Beam")
        core.Name = "SparkCore" .. index
        core.Attachment0, core.Attachment1 = tail, tip
        core.FaceCamera, core.Enabled = true, false
        core.LightEmission, core.LightInfluence, core.Brightness = 0.8, 0, 2
        core.Segments = 3
        core.Width0, core.Width1 = 0.025, 0
        core.Parent = anchor
        local glow = core:Clone()
        glow.Name = "SparkGlow" .. index
        glow.Width0 = 0.07
        glow.LightEmission = 1
        glow.Brightness = 1.2
        glow.Transparency = NumberSequence.new(0.55)
        glow.Parent = anchor
        self._streaks[index] = {Tail = tail, Tip = tip, Core = core, Glow = glow}
    end
    self._light = Instance.new("PointLight")
    self._light.Name = "ImpactFlash"
    self._light.Brightness = 0
    self._light.Range = 5
    self._light.Parent = anchor
    self._impactBurst = WorkshopVisuals.CreateBurst(anchor)
    -- 独立于高阶台位的烟雾、光环，所有档位都能看到碎火星和冷却中的铁屑。
    local flecks = WorkshopVisuals.CreateBurst(anchor)
    flecks.Name = "ForgeFlecks"
    flecks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
    flecks.LightEmission, flecks.Brightness = 1, 2.5
    flecks.SpreadAngle = Vector2.new(85, 85)
    flecks.Lifetime = NumberRange.new(0.16, 0.36)
    flecks.Size = NumberSequence.new(0.24, 0.04)
    flecks.Acceleration = Vector3.new(0, -36, 0)
    self._flecks = flecks

    local embers = flecks:Clone()
    embers.Name = "ForgeEmbers"
    embers.Lifetime = NumberRange.new(0.46, 0.72)
    embers.SpreadAngle = Vector2.new(62, 62)
    embers.Size = NumberSequence.new(0.38, 0.12)
    embers.Squash = NumberSequence.new(0.65, 0.1)
    embers.Rotation = NumberRange.new(0, 360)
    embers.RotSpeed = NumberRange.new(-420, 420)
    embers.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0),
        NumberSequenceKeypoint.new(0.55, 0.1),
        NumberSequenceKeypoint.new(1, 1),
    })
    embers.Parent = anchor
    self._embers = embers
    self:RefreshImpactStyle()
    self._bloom = Instance.new("BloomEffect")
    self._bloom.Name = "ForgeContactBloom"
    self._bloom.Intensity, self._bloom.Size, self._bloom.Threshold = 0, 12, 1.5
    self._bloom.Parent = workspace.CurrentCamera

    self:SetAngle(-70, 3.8)
    self._root.Parent = FXLoader:Workspace("Decorations")
    for sourceIndex, source in ipairs({original, board}) do
        for index, node in ipairs(source:GetDescendants()) do
            if node:IsA("BasePart") then
                self._hidden[node] = node.LocalTransparencyModifier
                node.LocalTransparencyModifier = 1
            end
        end
    end
    return self
end

--- 多重锻造留出新网格首帧绘制的时间，旧外观在同一位置短暂淡出。
--- @param sword Instance 被替换的武器或占位剑胚。
function Effects:RetireSword(sword)
    if self._multiFilm then
        if self._fadingSword then
            self._fadingSword:Destroy()
        end
        self._fadingSword = sword
        self._fadeStart = os.clock()
    else
        sword:Destroy()
    end
end

--- 重建台上的本地剑并限制展示长度，按缩放后的厚度对齐锤头和火星。
--- @param quality number 服务端同步的当前品质。
--- @param mutationId string? 本次锻造的变异 ID，换剑后继续沿用。
--- @param sizePercent number? 本轮剑胚的体型百分数。
function Effects:SetQuality(quality, mutationId, sizePercent)
    if self._quality == quality and self._mutationId == mutationId and self._sizePercent == sizePercent then
        return
    end
    self._quality, self._mutationId, self._sizePercent = quality, mutationId, sizePercent
    local oldSword = self._sword
    if oldSword then
        self:SetWeaponVisible(false)
        -- 连续升级时只交接上一帧真正展示的外观，丢弃尚未显示的模型。
        if self._loadingSword then
            oldSword:Destroy()
            oldSword, self._loadingSword = self._loadingSword, nil
        end
    end
    local prepared = self._prepared
    if prepared and prepared.Quality == quality and prepared.MutationId == mutationId
        and prepared.SizePercent == sizePercent and prepared.Sword then
        self._sword = prepared.Sword
        self._prepared = nil
    else
        self._sword = WeaponVisual.Create(quality, 5.5, mutationId, sizePercent, MaxSwordLength)
    end
    self._sword.Name = "ForgeSword"
    -- 新剑资源未就绪时继续显示上一把剑。
    local model = self._sword:FindFirstChildOfClass("Model")
    local meshes = {}
    for index, node in ipairs(model:GetDescendants()) do
        if node:IsA("MeshPart") then
            table.insert(meshes, node)
        end
    end
    self._pendingMeshes = nil
    if not AreMeshesReady(meshes) then
        self._pendingMeshes = meshes
        self._retried = false
        local path = _G.GameConfig.WeaponData[quality].ModelPath
        if Preloads[path] == "Ready" then
            Preloads[path] = nil
        end
        Effects.PreloadWeapon(quality)
        self._loadingSword = oldSword
    elseif oldSword then
        self:RetireSword(oldSword)
    end
    self._swordHeight = self._desktopHalfHeight + self._sword.Size.Z / 2 + 0.03
    local contactHeight = self._swordHeight + self._sword.Size.Z / 2
    self._grip += Vector3.new(0, contactHeight - self._contactHeight, 0)
    self._contactHeight = contactHeight
    if self._impactAnchor then
        self._impactAnchor.CFrame = self._base * CFrame.new(0, contactHeight + 0.03, 0.8)
    end
    WeaponVisual.SetCFrame(self._sword, self._base * CFrame.new(-0.35, self._swordHeight, 0.8)
        * CFrame.Angles(0, -math.pi / 2, 0) * CFrame.Angles(math.pi / 2, 0, 0))
    self._sword.Parent = self._root
    if self._pendingMeshes and not self._loadingSword then
        self._loadingSword = CreatePlainBlank(self._sword)
        self._loadingSword.Parent = self._root
    end
    self._weaponHighlight.Adornee = model
end

--- 白光换剑前保留已备好的目标，换完再为下一锤克隆一把，不挂入场景。
--- @param quality number? 下一次普通成功的品质，结束时传 nil。
--- @param mutationId string? 当前剑胚的变异。
--- @param sizePercent number? 当前剑胚的体型百分数。
function Effects:PrepareNext(quality, mutationId, sizePercent)
    if quality then
        Effects.PreloadWeapon(quality)
    end
    local upgrade = self._weaponUpgrade
    if upgrade and not upgrade.RevealAge then
        upgrade.NextQuality = quality
        return
    end
    local prepared = self._prepared
    if prepared and prepared.Quality == quality and prepared.MutationId == mutationId
        and prepared.SizePercent == sizePercent then
        return
    end
    if prepared and prepared.Sword then
        prepared.Sword:Destroy()
    end
    self._prepared = nil
    if not quality then
        return
    end
    local nextSword = {Quality = quality, MutationId = mutationId, SizePercent = sizePercent}
    self._prepared = nextSword
    task.defer(function()
        if self._prepared == nextSword then
            nextSword.Sword = WeaponVisual.Create(quality, 5.5, mutationId, sizePercent, MaxSwordLength)
        end
    end)
end

--- 占位外观与新剑互斥显示，隐藏新剑时同步关闭变异特效。
--- @param visible boolean 是否显示本地外观。
function Effects:SetWeaponVisible(visible)
    self._weaponVisible = visible
    visible = visible or self._damageAge ~= nil
    if self._loadingSword then
        local model = self._loadingSword:FindFirstChildOfClass("Model") or self._loadingSword
        self._weaponHighlight.Adornee = model
        for index, part in ipairs(model:GetDescendants()) do
            if part:IsA("BasePart") then
                part.LocalTransparencyModifier = visible and 0 or 1
            end
        end
        visible = false
    end
    for index, node in ipairs(self._sword:GetDescendants()) do
        if node:IsA("BasePart") then
            node.LocalTransparencyModifier = visible and 0 or 1
        end
    end
    local aura = self._sword:FindFirstChild("MutationAura")
    if aura then
        for index, node in ipairs(aura:GetDescendants()) do
            if node:IsA("Beam") then
                node.Enabled = visible
            elseif node:IsA("ParticleEmitter") then
                node.Enabled = visible
                if not visible then
                    node:Clear()
                end
            end
        end
    end
end

--- 品质提升时先保留旧剑；动画期间只更新揭晓后的最终可见性。
--- @param quality number? 目标展示品质，刚放上时使用原剑胚外观。
--- @param visible boolean 动画结束后剑是否仍留在台上。
--- @param upgradeFrom number? 本次升品质前的展示品质；未升级时不传。
--- @param mutationId string? 本次锻造的变异 ID。
--- @param sizePercent number? 本轮剑胚的体型百分数。
function Effects:ApplyWeapon(quality, visible, upgradeFrom, mutationId, sizePercent)
    local upgrade = self._weaponUpgrade
    if upgrade and upgrade.Quality == quality and upgrade.MutationId == mutationId and upgrade.SizePercent == sizePercent then
        upgrade.Visible = visible
        return
    end
    self._weaponUpgrade = nil
    if upgradeFrom then
        self:SetQuality(upgradeFrom, mutationId, sizePercent)
        self:SetWeaponVisible(true)
        self._weaponUpgrade = {Quality = quality, MutationId = mutationId, SizePercent = sizePercent,
            Visible = visible, Age = 0}
        self._weaponHighlight.FillTransparency = 1
        self._weaponHighlight.FillColor = SteelHeat
        self._weaponHighlight.OutlineColor = SteelWhite
        self._weaponHighlight.Enabled = true
    else
        if visible and not self._weaponVisible then
            self._heat = 0.65
        end
        if quality then
            self:SetQuality(quality, mutationId, sizePercent)
        end
        self:SetWeaponVisible(visible)
    end
end

--- 仅在权威回执到达后表现受损；停锻留下细裂纹，彻底损毁才抛出钢片。
--- @param outcome string 已确认的本次锻造结果。
function Effects:ShowStrikeResult(outcome)
    if outcome == "Broken" then
        self._damageAge = 0
        self:SetWeaponVisible(self._weaponVisible)
        local size = self._sword.Size
        self._cracks = {}
        for index = 1, #CrackPath - 1 do
            local from, to = CrackPath[index], CrackPath[index + 1]
            local a = Vector3.new(from.X * size.X, from.Y * size.Y, -size.Z / 2 - 0.02)
            local b = Vector3.new(to.X * size.X, to.Y * size.Y, a.Z)
            local line = Instance.new("Part")
            line.Name = "HairlineFracture"
            line.Anchored, line.CanCollide, line.CanTouch, line.CanQuery = true, false, false, false
            line.CastShadow, line.Material, line.Color = false, Enum.Material.Neon, SteelHeat
            line.Size = Vector3.new(0.045, 0.025, (b - a).Magnitude)
            line.CFrame = self._sword.CFrame * CFrame.lookAt((a + b) / 2, b, Vector3.zAxis)
            line.Parent = self._root
            table.insert(self._cracks, line)
        end
    elseif outcome == "Destroyed" then
        self._heat = 0
        self._shardAge = 0
        self._shards = {}
        for index = 1, 6 do
            local shard = Instance.new("WedgePart")
            shard.Name = "FracturedSteel"
            shard.Anchored, shard.CanCollide, shard.CanTouch, shard.CanQuery = true, false, false, false
            shard.CastShadow, shard.Material = false, Enum.Material.Metal
            shard.Color = Color3.fromRGB(137, 146, 155)
            shard.Size = Vector3.new(0.12, 0.2, self._random:NextNumber(0.32, 0.66))
            local along = (index - 3.5) / 9
            local origin = self._sword.CFrame * CFrame.new(0, self._sword.Size.Y * along, -self._sword.Size.Z / 2)
            shard.CFrame, shard.Parent = origin, self._root
            local velocity = self._base.RightVector * along * 9 + self._base.UpVector * self._random:NextNumber(3, 5)
                + self._base.LookVector * self._random:NextNumber(-2, 2)
            table.insert(self._shards, {Part = shard, Origin = origin, Velocity = velocity})
        end
    end
end

--- 让旧剑完整变白再换模型，自动出炉的成品也保留短暂展示时间。
--- @param deltaTime number 当前渲染帧经过的秒数。
function Effects:UpdateWeapon(deltaTime)
    -- 新网格就绪后才交接占位外观。
    if self._pendingMeshes and AreMeshesReady(self._pendingMeshes) then
        self._pendingMeshes = nil
        self:RetireSword(self._loadingSword)
        self._loadingSword = nil
        self._weaponHighlight.Adornee = self._sword:FindFirstChildOfClass("Model")
        self:SetWeaponVisible(self._weaponVisible)
    elseif self._pendingMeshes and not self._retried and not Preloads[_G.GameConfig.WeaponData[self._quality].ModelPath] then
        self._retried = true
        Effects.PreloadWeapon(self._quality)
    end
    if self._damageAge then
        self._damageAge += deltaTime
        local fade = math.min(self._damageAge / 0.32, 1)
        for index, line in ipairs(self._cracks) do
            line.Color = SteelHeat:Lerp(ColdCrack, fade)
            if fade == 1 then
                line:Destroy()
            end
        end
        if fade == 1 then
            self._damageAge, self._cracks = nil, nil
            self:SetWeaponVisible(self._weaponVisible)
        end
    end
    if self._shardAge then
        self._shardAge += deltaTime
        local age = self._shardAge
        for index, shard in ipairs(self._shards) do
            if age >= 0.38 then
                shard.Part:Destroy()
            else
                shard.Part.CFrame = (shard.Origin + shard.Velocity * age + SparkGravity * (age * age / 2))
                    * CFrame.Angles(age * index, age * 7, 0)
                shard.Part.Transparency = math.clamp((age - 0.17) / 0.21, 0, 1)
            end
        end
        if age >= 0.38 then
            self._shardAge, self._shards = nil, nil
        end
    end
    local upgrade = self._weaponUpgrade
    if not upgrade then
        local heat = math.max(0, (self._heat or 0) - deltaTime / 0.8)
        self._heat = heat
        self._weaponHighlight.Enabled = heat > 0 and (self._weaponVisible or self._damageAge ~= nil)
        if self._weaponHighlight.Enabled then
            self._weaponHighlight.FillColor = SteelHeat
            self._weaponHighlight.FillTransparency = 1 - heat * 0.48
            self._weaponHighlight.OutlineTransparency = 1
        end
        return
    end
    if upgrade.Age < WhitenDuration then
        upgrade.Age = math.min(upgrade.Age + deltaTime, WhitenDuration)
        local progress = upgrade.Age / WhitenDuration
        self._weaponHighlight.FillColor = SteelHeat:Lerp(SteelWhite, progress)
        self._weaponHighlight.OutlineTransparency = 1 - progress * 0.7
        self._weaponHighlight.FillTransparency = 1 - progress * progress
    elseif not upgrade.RevealAge then
        upgrade.Age += deltaTime
        if upgrade.Age >= WhitenDuration + WhiteHoldDuration then
            self:SetQuality(upgrade.Quality, upgrade.MutationId, upgrade.SizePercent)
            self:SetWeaponVisible(true)
            upgrade.RevealAge = 0
            self:PrepareNext(upgrade.NextQuality, upgrade.MutationId, upgrade.SizePercent)
        end
    else
        upgrade.RevealAge += deltaTime
        local reveal = math.min(upgrade.RevealAge / RevealDuration, 1)
        self._weaponHighlight.FillTransparency = reveal
        self._weaponHighlight.OutlineTransparency = 0.3 + reveal * 0.7
        self._weaponHighlight.FillColor = SteelWhite:Lerp(SteelHeat, reveal)
        if upgrade.RevealAge >= RevealDuration then
            self._weaponUpgrade = nil
            self._heat = 0.5
            self:SetWeaponVisible(upgrade.Visible)
        end
    end
end

--- 木牌界面只绑定本人副本，不改变其他玩家看到的场景原牌。
--- @return BasePart 本次会话的本地放大木牌面板。
function Effects:GetBoardPanel()
    return self._boardPanel
end

--- 剑平放时局部 X 轴朝向镜头，宽剑的近端超出训练剑时沿视线退让。
--- @return number 手机近景需要额外后退的距离。
function Effects:GetSwordCameraRetreat()
    if not self._sword then
        return 0
    end
    return math.max(0, (self._sword.Size.X * 0.5 - 1.06) * 1.25)
end

--- 太阳落入当前锤头，跟随实际握柄旋转与位移。
--- @return Vector3 动画锤头的世界坐标。
function Effects:GetHammerPosition()
    return self._hammerHead.Position
end

--- 围绕握柄尾端旋转，负角度抬起位于负 X 方向的锤头。
--- @param degrees number 桌面局部 Z 轴旋转角度。
--- @param rightOffset number 向画面右侧移开的距离，命中时必须为零。
function Effects:SetAngle(degrees, rightOffset)
    local base = self._hammerBase - self._base.RightVector * rightOffset
    local pose = base * self._grip * CFrame.Angles(0, 0, math.rad(degrees))
        * CFrame.new(-self._gripX, 0, 0)
    self._hammer:PivotTo(pose * self._handleToPivot)
end

--- 挥锤和换剑结束后才接受下一锤，命中回调只执行一次。
--- @param powerful boolean 是否使用较强的展示反馈，不代表装备强化结果。
--- @param onImpact function 命中时通知所属 UI 的回调。
--- @return boolean 是否开始本次挥锤。
function Effects:Strike(powerful, onImpact)
    if self._destroyed or self:IsBusy() then
        return false
    end
    self._swingAge = 0
    self._powerful = powerful
    self._onImpact = onImpact
    self._impacted = false
    return true
end

--- 告知界面当前是否仍在挥锤或揭晓新剑。
--- @return boolean 是否应暂缓下一次敲击和出炉。
function Effects:IsBusy()
    return not self._destroyed and (self._swingAge ~= nil or self._weaponUpgrade ~= nil)
end

--- 同步台位档色到本地锤子、发光和火星；原地升级后下次落锤会刷新。
function Effects:RefreshImpactStyle()
    local tier = self._station:GetAttribute("WorkshopVisualTier") or 1
    if self._visualTier == tier then
        return
    end
    self._visualTier = tier
    local style = WorkshopVisuals.GetStyle(tier)
    WorkshopVisuals.ApplyColors(self._hammer, tier, "Forge")
    self._light.Color = style.Color:Lerp(SteelWhite, 0.65)
    self._impactBurstCount = WorkshopVisuals.SetBurstStyle(self._impactBurst, tier)
    self._flecks.Color = ColorSequence.new(SteelWhite, style.Accent)
    self._embers.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, SteelWhite),
        ColorSequenceKeypoint.new(0.3, style.Accent),
        ColorSequenceKeypoint.new(0.6, style.Color),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(235, 60, 12)),
    })
    local core = ColorSequence.new(style.Color, style.Accent:Lerp(SteelWhite, 0.55))
    local glow = ColorSequence.new(style.Color)
    for index, streak in ipairs(self._streaks) do
        streak.Core.Color, streak.Glow.Color = core, glow
    end
end

--- 重击增加飞溅距离和碎屑数量，保留各档台位原有的附加特效。
function Effects:EmitImpact()
    self._flecks.TimeScale, self._embers.TimeScale = 1, 1
    self:RefreshImpactStyle()
    self._heat = 1
    self._pulseAge = 0
    self._sparkAge = 0
    self._activeSparks = self._powerful and 40 or 24
    self._flecks.Speed = self._powerful and NumberRange.new(13, 29) or NumberRange.new(8, 19)
    self._embers.Speed = self._powerful and NumberRange.new(11, 17) or NumberRange.new(7, 12)
    self._flecks:Emit(self._powerful and 48 or 26)
    self._embers:Emit(self._powerful and 10 or 5)
    if self._visualTier >= 4 then
        self._impactBurst:Emit(self._impactBurstCount)
    end
    for index, streak in ipairs(self._streaks) do
        local active = index <= self._activeSparks
        streak.Core.Enabled, streak.Glow.Enabled = active, active
        if active then
            local angle = self._random:NextNumber(0, math.pi * 2)
            local speed = self._random:NextNumber(14, self._powerful and 42 or 26)
            streak.Velocity = Vector3.new(math.cos(angle) * speed,
                (math.sin(angle) * 0.8 + 0.25) * speed, self._random:NextNumber(-14, -5))
            streak.Lifetime = self._random:NextNumber(0.17, self._powerful and 0.42 or 0.31)
            local longStreak = self._random:NextNumber() < (self._powerful and 0.45 or 0.3)
            streak.TailTime = longStreak
                and self._random:NextNumber(0.035, self._powerful and 0.065 or 0.048)
                or self._random:NextNumber(0.006, 0.018)
            streak.Width = longStreak and self._random:NextNumber(0.052, 0.078)
                or self._random:NextNumber(0.028, 0.045)
            streak.Tail.Position, streak.Tip.Position = Vector3.zero, Vector3.zero
        end
    end
end

--- 细长火星高速向外飞散，尾迹随速度方向移动并冷却消失，不铺满常驻粒子。
--- @param deltaTime number 本渲染帧经过的秒数。
function Effects:UpdateSparks(deltaTime)
    if self._activeSparks == 0 then
        return
    end
    self._sparkAge += deltaTime
    local age = self._sparkAge
    for index = 1, self._activeSparks do
        local streak = self._streaks[index]
        if age >= streak.Lifetime then
            streak.Core.Enabled, streak.Glow.Enabled = false, false
        else
            local tailAge = math.max(0, age - streak.TailTime)
            -- 发射面略靠锤头前缘，让刚炸开的火星不被锤头整个挡住。
            local origin = Vector3.new(0, 0, -0.45)
            streak.Tip.Position = origin + streak.Velocity * age + SparkGravity * (age * age / 2)
            streak.Tail.Position = origin + streak.Velocity * tailAge + SparkGravity * (tailAge * tailAge / 2)
            local progress = age / streak.Lifetime
            local fade = math.clamp((progress - 0.45) / 0.55, 0, 1)
            local width = streak.Width * (1 - progress * 0.55)
            streak.Core.Width0, streak.Core.Width1 = width * 0.35, width
            streak.Glow.Width0, streak.Glow.Width1 = width, width * 2.6
            streak.Core.Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, fade),
                NumberSequenceKeypoint.new(1, fade),
            })
            streak.Glow.Transparency = NumberSequence.new(0.55 + fade * 0.45)
        end
    end
    if age >= 0.42 then
        self._activeSparks = 0
    end
end

--- 逐帧推进挥锤、火星与换剑；退出后不会有延迟回调修改场景。
--- @param deltaTime number 当前渲染帧经过的秒数。
function Effects:Update(deltaTime)
    if self._destroyed then
        return
    end
    self._clock += deltaTime
    self._pulseAge += deltaTime
    local sparkDelta = deltaTime
    if self._swingAge then
        self._swingAge += deltaTime
        local age = self._swingAge
        if not self._impacted and age >= ImpactTime then
            self._impacted = true
            self:SetAngle(0, 0)
            self:EmitImpact()
            -- 新火星只推进本帧命中后的余量，避免低帧率时首帧就跳到远处。
            sparkDelta = math.max(0, age - ImpactTime)
            self._pulseAge = sparkDelta
            self._onImpact()
            if self._destroyed then
                return
            end
        end
        local angle, rightOffset
        if age < 0.12 then
            local progress = age / 0.12
            angle = -70 - 8 * math.sin(progress * math.pi / 2)
            rightOffset = 3.8
        elseif age < ImpactTime then
            local progress = (age - 0.12) / (ImpactTime - 0.12)
            angle = -78 * (1 - progress * progress * progress)
            rightOffset = 3.8 * (1 - progress * progress * progress)
        elseif age < 0.26 then
            angle = -13 * math.sin((age - ImpactTime) / (0.26 - ImpactTime) * math.pi / 2)
            rightOffset = 0
        else
            local progress = math.clamp((age - 0.26) / (SwingDuration - 0.26), 0, 1)
            local eased = progress * progress * (3 - 2 * progress)
            angle = -13 - 57 * eased
            rightOffset = 3.8 * eased
        end
        self:SetAngle(angle, rightOffset)
        if age >= SwingDuration then
            self._swingAge, self._onImpact = nil, nil
        end
    end
    -- 多重锻造蓄力时让首锤火星悬停，追加落锤后恢复正常速度。
    self:UpdateSparks(sparkDelta * self._flecks.TimeScale)
    local flash = math.max(0, 1 - math.max(0, self._pulseAge - 0.025) / (self._powerful and 0.14 or 0.1))
    self:UpdateWeapon(deltaTime)
    self._light.Brightness = flash * flash * (self._powerful and 6 or 3.5)
    self._bloom.Intensity = flash * (self._powerful and 0.28 or 0.18)
end

--- 多重分镜暂时收起普通锤和木牌，避免仰拍时挡住虚影。
--- @param playing boolean 是否进入分镜。
--- @return CFrame 当前剑面落锤点，局部 X 指向画面右侧。
function Effects:SetMultiFilm(playing)
    self._multiFilm = playing
    if not playing and self._fadingSword then
        self._fadingSword:Destroy()
        self._fadingSword = nil
    end
    self._flecks.TimeScale = playing and 0.12 or 1
    self._embers.TimeScale = self._flecks.TimeScale
    local parent = if playing then nil else self._root
    self._hammer.Parent, self._localBoard.Parent = parent, parent
    return self._impactAnchor.CFrame * CFrame.Angles(0, math.pi, 0)
end

--- 成品、未加载完时的占位剑和淡出中的旧剑共用同一姿态，避免换剑时跳回台面。
--- @param height number 相对桌面的额外抬升。
function Effects:LiftWeapon(height)
    local pose = self._base * CFrame.new(-0.35, self._swordHeight + height, 0.8)
        * CFrame.Angles(0, -math.pi / 2, 0) * CFrame.Angles(math.pi / 2 - height * 0.12, height * 0.65, 0)
    self._sword.CFrame = pose
    if self._loadingSword then
        self._loadingSword:PivotTo(pose)
    end
    local fading = self._fadingSword
    if fading then
        local fade = (os.clock() - self._fadeStart) / RevealDuration
        if fade >= 1 then
            fading:Destroy()
            self._fadingSword = nil
            return
        end
        fading:PivotTo(pose)
        local model = fading:FindFirstChildOfClass("Model") or fading
        for index, part in ipairs(model:GetDescendants()) do
            if part:IsA("BasePart") then
                part.LocalTransparencyModifier = fade
            end
        end
    end
end

--- 返回衰减的近景轻震动，不直接接管玩家相机。
--- @return CFrame 所属组件应叠加到固定近景镜头上的局部偏移。
function Effects:GetShake()
    local strength = math.max(0, 1 - self._pulseAge / 0.2) ^ 2
        * (self._powerful and 0.09 or 0.045)
    return CFrame.new(math.sin(self._clock * 91) * strength,
        math.cos(self._clock * 107) * strength, 0)
        * CFrame.Angles(0, 0, math.sin(self._clock * 83) * strength * 0.12)
end

--- 退出、死亡和销毁共用清理，恢复本人隐藏的原木牌和锤子。
function Effects:Destroy()
    if self._destroyed then
        return
    end
    self._destroyed = true
    self._onImpact = nil
    if self._prepared and self._prepared.Sword then
        self._prepared.Sword:Destroy()
    end
    self._prepared = nil
    for part, transparency in pairs(self._hidden) do
        if part.Parent then
            part.LocalTransparencyModifier = transparency
        end
    end
    self._bloom:Destroy()
    self._root:Destroy()
end

return Effects
