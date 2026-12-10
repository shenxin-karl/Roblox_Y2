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

local function IsAssetReady(id)
    return id == "" or ContentProvider:GetAssetFetchStatus(id) == Enum.AssetFetchStatus.Success
end

local function IsWeaponReady(mesh)
    return IsAssetReady(mesh.MeshId) and IsAssetReady(mesh.TextureID)
end

-- 首次进台还没有上一把剑时，用原生零件拼出剑胚，不依赖网格或贴图。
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
        core.LightEmission, core.LightInfluence, core.Brightness = 0.65, 0, 1.4
        core.Segments = 3
        core.Width0, core.Width1 = 0.025, 0
        core.Parent = anchor
        local glow = core:Clone()
        glow.Name = "SparkGlow" .. index
        glow.Width0 = 0.07
        glow.LightEmission = 1
        glow.Brightness = 0.8
        glow.Transparency = NumberSequence.new(0.8)
        glow.Parent = anchor
        self._streaks[index] = {Tail = tail, Tip = tip, Core = core, Glow = glow}
    end
    self._light = Instance.new("PointLight")
    self._light.Name = "ImpactFlash"
    self._light.Brightness = 0
    self._light.Range = 5
    self._light.Parent = anchor
    self._impactBurst = WorkshopVisuals.CreateBurst(anchor)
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
    local oldMeshPending = self._pendingMesh ~= nil
    self._sword = WeaponVisual.Create(quality, 5.5, mutationId, sizePercent, MaxSwordLength)
    self._sword.Name = "ForgeSword"
    -- 网格和剑身贴图分别下载；两者都就绪后再显示完整武器。
    local model = self._sword:FindFirstChildOfClass("Model")
    local mesh = model:FindFirstChildWhichIsA("MeshPart", true)
    self._pendingMesh = nil
    if mesh and not IsWeaponReady(mesh) then
        self._pendingMesh = mesh
        mesh.LocalTransparencyModifier = 1
        -- 交给引擎按 MeshPart 的属性类型请求网格和贴图。
        task.defer(function()
            ContentProvider:PreloadAsync({mesh})
        end)
        if not self._loadingSword and not oldMeshPending then
            if self._previousSteel then
                self._loadingSword, self._previousSteel = self._previousSteel, nil
            elseif oldSword then
                self._loadingSword, oldSword = oldSword, nil
            end
        end
    elseif self._loadingSword then
        self._loadingSword:Destroy()
        self._loadingSword = nil
    end
    if oldSword then
        oldSword:Destroy()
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
    if self._pendingMesh and not self._loadingSword then
        self._loadingSword = CreatePlainBlank(self._sword)
        self._loadingSword.Parent = self._root
    end
    self._weaponHighlight.Adornee = model
end

--- 隐藏本人近景中的剑时，同时关闭变异特效并清理已发出的粒子。
--- @param visible boolean 是否显示本地外观。
function Effects:SetWeaponVisible(visible)
    self._weaponVisible = visible
    visible = visible or self._damageAge ~= nil
    if self._loadingSword then
        local model = self._loadingSword:FindFirstChildOfClass("Model") or self._loadingSword
        for _, part in ipairs(model:GetDescendants()) do
            if part:IsA("BasePart") then
                part.LocalTransparencyModifier = visible and 0 or 1
            end
        end
    end
    for index, node in ipairs(self._sword:GetDescendants()) do
        if node:IsA("BasePart") then
            node.LocalTransparencyModifier = visible and node ~= self._pendingMesh and 0 or 1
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
    if self._previousSteel then
        self._previousSteel:Destroy()
        self._previousSteel = nil
    end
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
    if self._pendingMesh and IsWeaponReady(self._pendingMesh) then
        self._pendingMesh = nil
        if self._loadingSword then
            self._loadingSword:Destroy()
            self._loadingSword = nil
        end
        self:SetWeaponVisible(self._weaponVisible)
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
            if self._quality ~= upgrade.Quality then
                -- 留下不带变异光环的旧剑虚影，让轮廓变化在短揭晓窗口内仍然可辨。
                self:SetWeaponVisible(false)
                self._previousSteel = self._sword
                self._previousSteel.Name = "PreviousSteelSilhouette"
                self._sword = nil
                for index, part in ipairs(self._previousSteel:GetDescendants()) do
                    if part:IsA("BasePart") then
                        part.LocalTransparencyModifier = part == self._pendingMesh and 1 or 0.82
                    end
                end
                self._previousSteel.CFrame += self._base.UpVector * 0.1
            end
            self:SetQuality(upgrade.Quality, upgrade.MutationId, upgrade.SizePercent)
            self:SetWeaponVisible(true)
            upgrade.RevealAge = 0
        end
    else
        upgrade.RevealAge += deltaTime
        local reveal = math.min(upgrade.RevealAge / RevealDuration, 1)
        self._weaponHighlight.FillTransparency = reveal
        self._weaponHighlight.OutlineTransparency = 0.3 + reveal * 0.7
        self._weaponHighlight.FillColor = SteelWhite:Lerp(SteelHeat, reveal)
        if upgrade.RevealAge >= RevealDuration then
            if self._previousSteel then
                self._previousSteel:Destroy()
                self._previousSteel = nil
            end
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
    self._light.Color = style.Color
    self._impactBurstCount = WorkshopVisuals.SetBurstStyle(self._impactBurst, tier)
    local core = ColorSequence.new(style.Color, style.Accent)
    local glow = ColorSequence.new(style.Color)
    for index, streak in ipairs(self._streaks) do
        streak.Core.Color, streak.Glow.Color = core, glow
    end
end

--- 落锤沿用现有火星池，叠加当前档位的短粒子反馈。
function Effects:EmitImpact()
    self:RefreshImpactStyle()
    self._heat = 1
    self._pulseAge = 0
    self._sparkAge = 0
    self._activeSparks = self._powerful and 40 or 22
    if self._visualTier >= 4 then
        self._impactBurst:Emit(self._impactBurstCount)
    end
    for index, streak in ipairs(self._streaks) do
        local active = index <= self._activeSparks
        streak.Core.Enabled, streak.Glow.Enabled = active, active
        if active then
            local angle = self._random:NextNumber(0, math.pi * 2)
            local speed = self._random:NextNumber(14, self._powerful and 38 or 26)
            streak.Velocity = Vector3.new(math.cos(angle) * speed,
                (math.sin(angle) * 0.8 + 0.25) * speed, self._random:NextNumber(-14, -5))
            streak.Lifetime = self._random:NextNumber(0.17, self._powerful and 0.42 or 0.31)
            local longStreak = self._random:NextNumber() < 0.2
            streak.TailTime = longStreak
                and self._random:NextNumber(0.025, self._powerful and 0.045 or 0.035)
                or self._random:NextNumber(0.006, 0.018)
            streak.Width = self._random:NextNumber(0.018, 0.033)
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
            streak.Core.Width0 = streak.Width * (1 - progress * 0.55)
            streak.Glow.Width0 = streak.Core.Width0 * 2.5
            streak.Core.Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, fade),
                NumberSequenceKeypoint.new(1, fade),
            })
            streak.Glow.Transparency = NumberSequence.new(0.8 + fade * 0.2)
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
    self:UpdateSparks(sparkDelta)
    local flash = math.max(0, 1 - math.max(0, self._pulseAge - 0.025) / (self._powerful and 0.14 or 0.1))
    self:UpdateWeapon(deltaTime)
    self._light.Brightness = flash * flash * (self._powerful and 3.5 or 2)
    self._bloom.Intensity = flash * (self._powerful and 0.28 or 0.18)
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
    for part, transparency in pairs(self._hidden) do
        if part.Parent then
            part.LocalTransparencyModifier = transparency
        end
    end
    self._bloom:Destroy()
    self._root:Destroy()
end

return Effects
