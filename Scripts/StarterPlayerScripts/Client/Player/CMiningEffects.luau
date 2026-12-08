-- 水晶采矿表现：服务端矿石只负责碰撞与次数，本地副本负责弹缩、同色碎片和命中特效。
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ProximityPromptService = game:GetService("ProximityPromptService")
local FX = _G.FX
local Text = FX.Text
-- 矿石模型自带彩虹标签，加载后由客户端更新材质颜色。
FX.Loader:RequireShared("Scripts.Game.Shared.MutationVisual")
local Settings = FX.Loader:RequireShared("Scripts.Game.Shared.MiningSettings")
local Utility = FX.Loader:RequireShared("Scripts.Game.Shared.GameUtility")
local TranslationTexts = Text.Define("MineOreHud", {
    Mine = "Mine",
    EquipPickaxe = "Equip Pickaxe",
    Income = "{value}× Income",
})
local Effects = {}
Effects.__index = Effects
local BeltTreadCount = 48
local BeltTreadAngle = math.pi * 2 / BeltTreadCount
-- 原光环按 R6 身体分组；以身体包围盒为基准映射到矿石表面。
local AuraReferenceSize = Vector3.new(4, 5, 2)
local AuraOffsets = {
    Head = Vector3.new(0, 2, 0),
    Torso = Vector3.new(0, 0.5, 0),
    ["Left Arm"] = Vector3.new(-1.5, 0.5, 0),
    ["Right Arm"] = Vector3.new(1.5, 0.5, 0),
    ["Left Leg"] = Vector3.new(-0.5, -1.5, 0),
    ["Right Leg"] = Vector3.new(0.5, -1.5, 0),
}

--- 倒地、乘车或失去角色时，客户端同步收起挖掘提示和动作。
--- @param player Player 本地玩家。
--- @return Model? 当前可以挖掘的角色。
--- @return Humanoid? 当前可以挖掘的角色控制器。
local function GetMiningCharacter(player)
    local character = player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = humanoid and humanoid.RootPart
    if root and not root.Anchored and humanoid.Health > 0 and not humanoid.SeatPart
        and not Settings.IsKnockedDown(humanoid) then
        return character, humanoid
    end
    return nil, nil
end

--- 由矿场组件持有，沿用服务器复制的次数而不预测发奖。
--- @param owner table 矿场客户端组件。
--- @return table 本地采矿表现对象。
function Effects.New(owner)
    local self = setmetatable({}, Effects)
    self._owner = owner
    self._player = owner:GetPlayerNode()
    self._templates = FX.Loader:Shared("Assets.Decorations.MiningEffects")
    self._crystals = {}
    for id, rockType in pairs(_G.GameConfig.MiningRockData) do
        local template = FX.Loader:Shared(rockType.ModelPath)
        local crystals = assert(template:FindFirstChild("Crystals", true), "Mining rock requires crystals")
        self._crystals[id] = assert(crystals:FindFirstChildWhichIsA("BasePart"), "Mining rock requires a crystal part")
    end
    self._mutationTemplates = {}
    for grade, mutation in pairs(_G.GameConfig.MiningRockData) do
        if mutation.EffectPath then
            self._mutationTemplates[mutation.MutationId] = FX.Loader:Shared(mutation.EffectPath)
        end
    end
    self._rocks = {}
    self._pending = {}
    self._fragments = {}
    self._fragmentPool = {}
    self._folder = Instance.new("Folder")
    self._folder.Name = "MiningVisuals"
    self._folder.Parent = FX.Loader:Workspace("Decorations")
    self._added = CollectionService:GetInstanceAddedSignal(Settings.RockTag):Connect(function(rock)
        self:AddRock(rock)
    end)
    self._removed = CollectionService:GetInstanceRemovedSignal(Settings.RockTag):Connect(function(rock)
        self:RemoveRock(rock)
    end)
    self._promptTriggered = ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
        if player == self._player and prompt.Name == Settings.OrePromptName then
            self:SwingPickaxe()
        end
    end)
    for index, rock in ipairs(CollectionService:GetTagged(Settings.RockTag)) do
        self:AddRock(rock)
    end
    return self
end

--- 卸下矿镐、倒地或重生时结束旧角色的挥击表现。
function Effects:StopPickaxeSwing()
    if self._swingTrack then
        self._swingTrack:Stop(0)
        self._swingTrack:Destroy()
        self._swingTrack = nil
    end
    self._swingTool = nil
end

--- 持镐交互时播放木镐的原有挥击动画。服务端独立校验和结算。
function Effects:SwingPickaxe()
    local character, humanoid = GetMiningCharacter(self._player)
    local pickaxe = Settings.FindPickaxe(character)
    local now = os.clock()
    if not pickaxe or (self._lastSwing and now - self._lastSwing < Settings.RequestCooldown) then
        return
    end
    if pickaxe ~= self._swingTool then
        self:StopPickaxeSwing()
        local animator = humanoid:FindFirstChildOfClass("Animator")
        local animation = pickaxe:FindFirstChild("RockUpperBodySwing")
        if not animator or not animation then
            return
        end
        self._swingTool = pickaxe
        self._swingTrack = animator:LoadAnimation(animation)
        self._swingTrack.Priority = Enum.AnimationPriority.Action
        self._swingTrack.Looped = false
    end
    self._lastSwing = now
    self._swingTrack:Play(0.06, 1, 2.5)
end

--- 克隆对应矿石模型，让受击抖动只作用于本地外观，避免影响玩家行走。
--- @param rock Instance 流式加载到客户端的矿石。
function Effects:AddRock(rock)
    if self._rocks[rock] or not rock:IsA("Model") then
        return
    end
    local hits = rock:GetAttribute("RemainingHits")
    local maxHits = rock:GetAttribute("MaxHits")
    local mutationId = rock:GetAttribute("MutationId")
    local grade = rock:GetAttribute("RockGrade")
    local mineable = rock:GetAttribute(Settings.MineableAttribute)
    local prompt = mineable and rock.PrimaryPart and rock.PrimaryPart:FindFirstChild(Settings.OrePromptName)
    if hits and hits <= 0 then
        self:RemoveRock(rock)
        return
    end
    if not hits or not maxHits or not mutationId or not grade or not rock.PrimaryPart or (mineable and not prompt) then
        -- 标签与属性可能分批复制；不等待或漏掉稍后才完整到达的矿石。
        if not self._pending[rock] then
            --- 属性或主部件到达后重新检查完整模型，不创建重复外观。
            local function retry()
                self:AddRock(rock)
            end
            self._pending[rock] = {
                rock.AttributeChanged:Connect(retry),
                rock:GetPropertyChangedSignal("PrimaryPart"):Connect(retry),
                rock.DescendantAdded:Connect(retry),
            }
        end
        return
    end
    if self._pending[rock] then
        for index, connection in ipairs(self._pending[rock]) do
            connection:Disconnect()
        end
        self._pending[rock] = nil
    end
    local model = rock:Clone()
    CollectionService:RemoveTag(model, Settings.RockTag)
    local visual = model.PrimaryPart
    if prompt then
        visual[Settings.OrePromptName]:Destroy()
    end
    for index, node in ipairs(model:GetDescendants()) do
        if node:IsA("BasePart") then
            node.CanCollide = false
            node.CanTouch = false
            node.CanQuery = false
            node.LocalTransparencyModifier = 0
        end
    end
    model.Parent = self._folder
    local entry = {
        Model = model, ModelScale = model:GetScale(),
        Visual = visual, Size = visual.Size,
        Hits = hits, MaxHits = maxHits,
        Crystal = self._crystals[grade],
        Transparencies = {}, Lights = {},
    }
    self._rocks[rock] = entry
    for index, node in ipairs(rock:GetDescendants()) do
        if node:IsA("BasePart") then
            entry.Transparencies[node] = node.LocalTransparencyModifier
            node.LocalTransparencyModifier = 1
        elseif node:IsA("Light") then
            entry.Lights[node] = node.Enabled
            node.Enabled = false
        end
    end
    self:AddMutationEffect(entry, mutationId)
    if prompt then
        entry.Prompt = prompt
        entry.Config = _G.GameConfig.MiningRockData[grade]
        self:CreateOreHud(rock, entry)
    end
    entry.Connection = rock:GetAttributeChangedSignal("RemainingHits"):Connect(function()
        local remaining = rock:GetAttribute("RemainingHits")
        if remaining and remaining < entry.Hits then
            entry.Hits = remaining
            entry.Started = os.clock()
            self:PlayHitEffect(entry, remaining == 0)
            self:UpdateOreHealth(entry)
            if remaining == 0 then
                self:ClearMutationEffect(entry)
                model:Destroy()
            end
        end
    end)
end

--- 将角色光环的粒子组挂到矿石附着点，保留嵌套节点和素材自身旋转。
--- @param entry table 本地矿石表现及原始尺寸。
--- @param mutationId string 服务器复制的固定变异 ID。
function Effects:AddMutationEffect(entry, mutationId)
    local template = self._mutationTemplates[mutationId]
    if not template then
        return
    end
    entry.AuraRoots = {}
    entry.AuraAttachments = {}
    entry.AuraEmitters = {}
    local dimensions = entry.Size / AuraReferenceSize
    entry.AuraSizeScale = math.min(dimensions.X, dimensions.Y, dimensions.Z)
    for index, group in ipairs(template:GetChildren()) do
        local anchor = Instance.new("Attachment")
        anchor.Name = "MiningAura_" .. group.Name
        local offset = assert(AuraOffsets[group.Name], "Unknown aura group: " .. group.Name)
        table.insert(entry.AuraRoots, anchor)
        table.insert(entry.AuraAttachments, {Node = anchor, Offset = offset / AuraReferenceSize})
        for childIndex, child in ipairs(group:GetChildren()) do
            child:Clone().Parent = anchor
        end
        for descendantIndex, node in ipairs(anchor:GetDescendants()) do
            if node:IsA("Attachment") then
                table.insert(entry.AuraAttachments, {Node = node, Offset = node.Position / AuraReferenceSize})
            elseif node:IsA("ParticleEmitter") then
                node.Enabled = true
                node.LockedToPart = true
                -- 沿用 Money 的加色混合，避免光效纹理露出黑色底框。
                node.LightEmission = 1
                node.Speed = NumberRange.new(node.Speed.Min * entry.AuraSizeScale, node.Speed.Max * entry.AuraSizeScale)
                node.Acceleration *= entry.AuraSizeScale
                table.insert(entry.AuraEmitters, {Node = node, Size = node.Size})
            end
        end
        anchor.Parent = entry.Visual
    end
    self:UpdateMutationEffect(entry, 1)
end

--- 从原始偏移和粒子尺寸缩放，不累计误差；静止矿石不重复构造序列。
--- @param entry table 持有本块矿石光环节点的表现记录。
--- @param scale number 当前受击和残血共同决定的缩放倍率。
function Effects:UpdateMutationEffect(entry, scale)
    if not entry.AuraRoots or entry.AuraScale == scale then
        return
    end
    entry.AuraScale = scale
    for index, attachment in ipairs(entry.AuraAttachments) do
        attachment.Node.Position = attachment.Offset * entry.Visual.Size
    end
    local sizeScale = entry.AuraSizeScale * scale
    for index, emitter in ipairs(entry.AuraEmitters) do
        local points = {}
        for pointIndex, point in ipairs(emitter.Size.Keypoints) do
            points[pointIndex] = NumberSequenceKeypoint.new(point.Time, point.Value * sizeScale, point.Envelope * sizeScale)
        end
        emitter.Node.Size = NumberSequence.new(points)
    end
end

--- 挖完立即清掉存活粒子；其余移除路径随本地外观一起销毁。
--- @param entry table 当前矿石表现记录。
function Effects:ClearMutationEffect(entry)
    if not entry.AuraRoots then
        return
    end
    for index, root in ipairs(entry.AuraRoots) do
        root:Destroy()
    end
    entry.AuraRoots = nil
    entry.AuraAttachments = nil
    entry.AuraEmitters = nil
end

--- 世界文字由项目翻译后写入，避免 Roblox 重复翻译。
--- @param parent Instance HUD 或血条底板。
--- @param name string 文本节点名。
--- @param y number 从父节点顶部计算的比例偏移。
--- @param height number 文字行占父节点高度的比例。
--- @param color Color3 文本颜色。
--- @return TextLabel 客户端填充的文字节点。
local function AddOreLabel(parent, name, y, height, color)
    local label = Instance.new("TextLabel")
    label.Name = name
    label.Position = UDim2.fromScale(0, y)
    label.Size = UDim2.fromScale(1, height)
    label.BackgroundTransparency = 1
    label.Font = Enum.Font.GothamBlack
    label.TextScaled = true
    label.TextColor3 = color
    label.TextStrokeColor3 = Color3.fromRGB(18, 22, 29)
    label.TextStrokeTransparency = 0.12
    label.AutoLocalize = false
    label.Parent = parent
    return label
end

--- HUD 固定在服务器矿石包围盒上方，受击模型缩放时文字仍保持稳定。
--- @param rock Model 客户端收到的服务器矿石。
--- @param entry table 该矿石的客户端表现记录。
function Effects:CreateOreHud(rock, entry)
    local bounds, size = rock:GetBoundingBox()
    local hud = Instance.new("BillboardGui")
    hud.Name = "MineOreHud"
    hud.Adornee = rock.PrimaryPart
    hud.Size = UDim2.fromScale(6.2, 3.05)
    hud.StudsOffsetWorldSpace = bounds.Position - rock.PrimaryPart.Position + Vector3.new(0, size.Y / 2 + 1.8, 0)
    hud.MaxDistance = 36
    hud.AlwaysOnTop = true
    hud.LightInfluence = 0

    entry.Hud = hud
    entry.OreName = AddOreLabel(hud, "OreName", 0, 0.30, Color3.fromRGB(249, 250, 255))
    entry.MutationName = AddOreLabel(hud, "Mutation", 0.29, 0.24, entry.Crystal.Color:Lerp(Color3.new(1, 1, 1), 0.36))
    entry.Income = AddOreLabel(hud, "IncomeMultiplier", 0.53, 0.24, Color3.fromRGB(166, 255, 102))
    entry.Income.TextStrokeTransparency = 1
    local incomeStroke = Instance.new("UIStroke")
    incomeStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
    incomeStroke.Color = Color3.new(0, 0, 0)
    incomeStroke.Thickness = 3
    incomeStroke.Parent = entry.Income
    local track = Instance.new("Frame")
    track.Name = "Health"
    track.Position = UDim2.fromScale(0.14, 0.82)
    track.Size = UDim2.fromScale(0.72, 0.17)
    track.BackgroundColor3 = Color3.fromRGB(26, 30, 38)
    track.BorderSizePixel = 0
    track.Parent = hud
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0.35, 0)
    corner.Parent = track
    local fill = Instance.new("Frame")
    fill.Name = "Fill"
    fill.BorderSizePixel = 0
    fill.Parent = track
    corner:Clone().Parent = fill
    entry.HealthFill = fill
    entry.HealthText = AddOreLabel(track, "Amount", 0.05, 0.9, Color3.new(1, 1, 1))
    entry.HealthText.ZIndex = 2

    entry.Prompt.AutoLocalize = false
    self:LocalizeOre(entry)
    self:UpdateOreHealth(entry)
    hud.Parent = rock.PrimaryPart
end

--- 从配置读取矿名、变异和收益倍率，切换语言时刷新文字。
--- @param entry table 带挖矿交互和 HUD 的矿石表现记录。
function Effects:LocalizeOre(entry)
    local config = entry.Config
    entry.OreName.Text = Text.TrSource(_G.ItemConfig.Display[config.OreItemId].Name)
    entry.MutationName.Text = Text.TrSource(config.MutationName)
    entry.Income.Text = Text.Tr(TranslationTexts.Income, {value = Utility.NumberToText(config.mutationMultiplier)})
    entry.Prompt.ActionText = Text.Tr(self._pickaxeEquipped and TranslationTexts.Mine or TranslationTexts.EquipPickaxe)
end

--- 客户端语言变化时刷新所有仍在流式范围内的矿石。
function Effects:RefreshOreLanguage()
    for rock, entry in pairs(self._rocks) do
        if entry.Hud then
            self:LocalizeOre(entry)
        end
    end
end

--- 血条从满血起显示，收到最后一击后随矿石隐藏。
--- @param entry table 当前矿石表现和服务端剩余次数。
function Effects:UpdateOreHealth(entry)
    if not entry.Hud then
        return
    end
    local ratio = entry.Hits / entry.MaxHits
    entry.Hud.Enabled = entry.Hits > 0
    entry.HealthFill.Size = UDim2.fromScale(ratio, 1)
    entry.HealthFill.BackgroundColor3 = Color3.fromRGB(245, 79, 75):Lerp(Color3.fromRGB(78, 214, 107), ratio)
    entry.HealthText.Text = string.format("%d / %d", entry.Hits, entry.MaxHits)
end

--- 移除刷新或流式卸载的石头，不把普通移除当作击碎。
--- @param rock Instance 已离开矿场标签集合的石头。
function Effects:RemoveRock(rock)
    if self._pending[rock] then
        for index, connection in ipairs(self._pending[rock]) do
            connection:Disconnect()
        end
        self._pending[rock] = nil
    end
    local entry = self._rocks[rock]
    if entry then
        entry.Connection:Disconnect()
        if entry.Hud then
            entry.Hud:Destroy()
        end
        entry.Model:Destroy()
        if rock.Parent then
            for part, transparency in pairs(entry.Transparencies) do
                if part.Parent then
                    part.LocalTransparencyModifier = transparency
                end
            end
            for light, enabled in pairs(entry.Lights) do
                if light.Parent then
                    light.Enabled = enabled
                end
            end
        end
        self._rocks[rock] = nil
    end
end

--- 命中闪光与飞散粒子跟随水晶原色，击碎时仅保留少量浅色烟尘。
--- @param entry table 石头原始姿态及本地外观。
--- @param broken boolean 是否已经耗尽服务端次数。
function Effects:PlayHitEffect(entry, broken)
    local center = entry.Visual.Position
    local character = self._owner:GetPlayerCharacter()
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local away = root and center - root.Position or Vector3.zAxis
    away = Vector3.new(away.X, 0, away.Z)
    entry.Direction = away.Magnitude > 0.01 and away.Unit or Vector3.zAxis
    local camera = workspace.CurrentCamera
    local direction = camera and camera.CFrame.Position - center or Vector3.zAxis
    local normal = direction.Magnitude > 0.01 and direction.Unit or Vector3.zAxis
    local localDirection = entry.Visual.CFrame:VectorToObjectSpace(normal)
    local half = entry.Visual.Size / 2
    local distance = 1 / math.max(math.abs(localDirection.X) / half.X,
        math.abs(localDirection.Y) / half.Y, math.abs(localDirection.Z) / half.Z)
    local effect = Instance.new("Part")
    effect.Name = "RockHitEffect"
    effect.Size = Vector3.one * 0.1
    effect.Transparency = 1
    effect.Anchored = true
    effect.CanCollide = false
    effect.CanTouch = false
    effect.CanQuery = false
    local position = center + normal * (distance + 0.55)
    effect.CFrame = CFrame.lookAt(position, position + normal)
    effect.Parent = self._folder
    local radius = math.clamp(math.max(entry.Size.X, entry.Size.Y, entry.Size.Z) * 0.55, 1.5, 4)
    local origin = self._templates.ImpactOrigin:Clone()
    local color = entry.Crystal.Color
    origin.ImpactFlash.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.35))
    origin.ImpactShockwave.Color = ColorSequence.new(color)
    origin.ImpactSparks.Color = ColorSequence.new(color)
    local burst = math.min(radius * (broken and 0.8 or 0.55), 2.4)
    origin.ImpactFlash.Size = NumberSequence.new({
        NumberSequenceKeypoint.new(0, burst * 0.45),
        NumberSequenceKeypoint.new(0.15, burst),
        NumberSequenceKeypoint.new(1, burst * 0.65),
    })
    origin.ImpactShockwave.Size = NumberSequence.new({
        NumberSequenceKeypoint.new(0, radius * 0.5),
        NumberSequenceKeypoint.new(0.35, radius * 2),
        NumberSequenceKeypoint.new(1, radius * 3),
    })
    origin.ImpactSparks.Speed = NumberRange.new(radius * 3, radius * 6)
    origin.Parent = effect
    origin.ImpactFlash:Emit(1)
    origin.ImpactShockwave:Emit(1)
    origin.ImpactSparks:Emit(broken and 28 or 18)
    if broken then
        local dustOrigin = Instance.new("Attachment")
        dustOrigin.Position = effect.CFrame:PointToObjectSpace(center)
        dustOrigin.Parent = effect
        local dust = self._templates.Smoke:Clone()
        dust.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.6))
        dust.Lifetime = NumberRange.new(0.2, 0.3)
        dust.Size = NumberSequence.new(1, 3)
        dust.Transparency = NumberSequence.new(0.75, 1)
        dust.Parent = dustOrigin
        dust:Emit(1)
    end
    local sound = self._templates.RockBreak:Clone()
    local settings = self._owner:GetTable(_G.PlayerDataConfig.Settings)
    sound.Volume *= settings.soundEffectsVolume / 100
    sound.Parent = effect
    sound:Play()
    Debris:AddItem(effect, 3)
    local fragmentOrigin = broken and CFrame.lookAt(center, center + normal) or effect.CFrame
    self:SpawnFragments(fragmentOrigin, entry.Size, entry.Crystal, broken)
end

--- 缩小原水晶部件作为碎片；复用时重设外观，避免不同矿石之间串色。
--- @param origin CFrame 碎片生成位置与飞散朝向。
--- @param rockSize Vector3 原始石头尺寸。
--- @param source BasePart 当前品质模板中的水晶部件，提供形状、颜色与材质。
--- @param broken boolean 击碎时扩大碎片及飞散范围。
function Effects:SpawnFragments(origin, rockSize, source, broken)
    local count = broken and 7 or 3
    local phase = math.random() * math.pi * 2
    for index = 1, count do
        local part = table.remove(self._fragmentPool)
        if not part then
            part = source:Clone()
            part:ClearAllChildren()
            part.Name = "CrystalFragment"
            part.Anchored = true
            part.CanCollide = false
            part.CanTouch = false
            part.CanQuery = false
            part.CastShadow = false
        end
        local size = (0.6 + math.random() * 0.4) * (broken and 1.25 or 0.8)
        part.Size = source.Size * (size / math.max(source.Size.X, source.Size.Y, source.Size.Z))
        part.Color = source.Color
        part.Material = source.Material
        part.MaterialVariant = source.MaterialVariant
        part.Reflectance = source.Reflectance
        part.LocalTransparencyModifier = 0
        part.Transparency = 0
        local rotation = CFrame.Angles(math.random() * math.pi, math.random() * math.pi, math.random() * math.pi)
        local offset = broken and Vector3.new((math.random() - 0.5) * rockSize.X * 0.7,
            (math.random() - 0.5) * rockSize.Y * 0.5, (math.random() - 0.5) * rockSize.Z * 0.7) or Vector3.zero
        part.CFrame = CFrame.new(origin.Position + offset) * rotation
        part.Parent = self._folder
        local angle = phase + (index - 1 + math.random() * 0.4) / count * math.pi * 2
        local spread = broken and (7 + math.random() * 5) or 2
        table.insert(self._fragments, {
            Part = part, Size = part.Size, Position = part.Position, Rotation = rotation,
            Started = os.clock(), Lifetime = 0.55 + math.random() * 0.15,
            Velocity = Vector3.new(math.cos(angle) * spread, broken and (8 + math.random() * 3) or 5,
                math.sin(angle) * spread) + (broken and Vector3.zero or origin.LookVector * 6),
            Spin = Vector3.new(math.random() * 10 - 5, math.random() * 10 - 5, math.random() * 10 - 5),
        })
    end
end

--- 深色履带板和矿石同向同速移动，带板底部与固定底板留出间隙。
function Effects:UpdateBelt()
    local belt = self._beltTreads
    if not belt then
        local entry = FX.Loader:FindFromWorkspace(Settings.BeltPath .. ".BeltEntry")
        local ground = FX.Loader:FindFromWorkspace(Settings.GroundPath)
        if not entry or not ground then
            return
        end
        local center = Vector3.new(ground.Position.X, entry.Position.Y + 0.10, ground.Position.Z)
        local radius = Vector2.new(entry.Position.X - center.X, entry.Position.Z - center.Z).Magnitude
        belt = {Center = center, Radius = radius, Parts = {}, Frames = {}}
        self._beltTreads = belt
    end
    local character = self._owner:GetPlayerCharacter()
    local root = character and character.PrimaryPart
    if not root or (root.Position - belt.Center).Magnitude > 170 then
        return
    end
    local phase = workspace:GetServerTimeNow() % Settings.BeltLapTime * math.pi * 2 / Settings.BeltLapTime
    for index = 1, BeltTreadCount do
        local angle = phase + (index - 1) * BeltTreadAngle
        local outward = Vector3.new(math.cos(angle), 0, math.sin(angle))
        local position = belt.Center + outward * belt.Radius
        belt.Frames[index] = CFrame.lookAt(position, position + outward)
        if not belt.Parts[index] then
            local tread = Instance.new("Part")
            tread.Name = "OreBeltTread"
            tread.Size = Vector3.new(2 * (belt.Radius - 3.2) * math.tan(BeltTreadAngle / 2) - 0.36, 0.10, 6.2)
            tread.CFrame = belt.Frames[index]
            tread.Material = Enum.Material.Metal
            tread.Color = if index % 2 == 0 then Color3.fromRGB(105, 119, 142) else Color3.fromRGB(71, 86, 109)
            tread.Anchored, tread.CanCollide, tread.CanTouch, tread.CanQuery = true, false, false, false
            tread.CastShadow = false
            tread.Parent = self._folder
            belt.Parts[index] = tread
        end
    end
    workspace:BulkMoveTo(belt.Parts, belt.Frames, Enum.BulkMoveMode.FireCFrameChanged)
end

--- 维护本地挖掘提示，并只在位置或受击缩放变化时更新矿石模型和粒子。
function Effects:Update()
    local now = os.clock()
    local character = GetMiningCharacter(self._player)
    local pickaxe = Settings.FindPickaxe(character)
    if self._swingTool and self._swingTool ~= pickaxe then
        self:StopPickaxeSwing()
    end
    local canInteract = character ~= nil
        and (pickaxe ~= nil or Settings.FindPickaxe(self._player:FindFirstChildOfClass("Backpack")) ~= nil)
    local equipped = pickaxe ~= nil
    if equipped ~= self._pickaxeEquipped then
        self._pickaxeEquipped = equipped
        self:RefreshOreLanguage()
    end
    for rock, entry in pairs(self._rocks) do
        local prompt = entry.Prompt
        if prompt then
            local enabled = canInteract and entry.Hits > 0
            if prompt.Enabled ~= enabled then
                prompt.Enabled = enabled
            end
        end
        if entry.Hits > 0 and rock.PrimaryPart then
            local pose = rock:GetPivot()
            if not entry.Started then
                if pose ~= entry.LastPose then
                    entry.Model:PivotTo(pose)
                    entry.LastPose = pose
                end
                continue
            end
            local ratio = entry.Hits / entry.MaxHits
            local scale = ratio > 0.66 and 1 or (ratio > 0.33 and 0.92 or 0.84)
            local progress = math.clamp((now - entry.Started) / 0.35, 0, 1)
            scale *= 1 + math.sin(progress * math.pi * 2) * (1 - progress) * 0.18
            local position = pose.Position + Vector3.new(0, entry.Size.Y * (scale - 1) / 2, 0)
            local kickProgress = math.clamp((now - entry.Started) / 0.16, 0, 1)
            local kick = math.sin(kickProgress * math.pi * 2) * (1 - kickProgress)
            local direction = entry.Direction or Vector3.zAxis
            local tiltAxis = pose:VectorToObjectSpace(Vector3.yAxis:Cross(direction))
            entry.Model:ScaleTo(entry.ModelScale * scale)
            self:UpdateMutationEffect(entry, scale)
            entry.Model:PivotTo(CFrame.new(position + direction * (0.18 * kick)) * pose.Rotation
                * CFrame.fromAxisAngle(tiltAxis, math.rad(4) * kick))
            if progress == 1 then
                entry.Started = nil
                entry.LastPose = pose
            end
        end
    end
    for index = #self._fragments, 1, -1 do
        local fragment = self._fragments[index]
        local elapsed = now - fragment.Started
        if elapsed >= fragment.Lifetime then
            fragment.Part.Parent = nil
            table.insert(self._fragmentPool, fragment.Part)
            table.remove(self._fragments, index)
        else
            local fade = math.clamp((elapsed / fragment.Lifetime - 0.7) / 0.3, 0, 1)
            local position = fragment.Position + fragment.Velocity * elapsed + Vector3.new(0, -14 * elapsed * elapsed, 0)
            local spin = fragment.Spin * elapsed
            fragment.Part.CFrame = CFrame.new(position) * fragment.Rotation * CFrame.Angles(spin.X, spin.Y, spin.Z)
            fragment.Part.Size = fragment.Size * math.max(0.05, 1 - fade)
            fragment.Part.Transparency = fade
        end
    end
end

--- 断开矿石监听并销毁本地矿石表现与碎片池。
function Effects:Destroy()
    self:StopPickaxeSwing()
    self._promptTriggered:Disconnect()
    self._added:Disconnect()
    self._removed:Disconnect()
    for rock in pairs(self._pending) do
        self:RemoveRock(rock)
    end
    for rock in pairs(self._rocks) do
        self:RemoveRock(rock)
    end
    self._folder:Destroy()
    for index, fragment in ipairs(self._fragmentPool) do
        fragment:Destroy()
    end
end

return Effects
