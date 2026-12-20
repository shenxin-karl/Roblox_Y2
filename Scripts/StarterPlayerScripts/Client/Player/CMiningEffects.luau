-- 水晶采矿表现：服务端矿石只负责碰撞与次数，本地副本负责弹缩、同色碎片和命中特效。
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local FX = _G.FX
local Text = FX.Text
-- 矿石模型自带彩虹标签，加载后由客户端更新材质颜色。
local Settings = FX.Loader:RequireShared("Scripts.Game.Shared.MiningSettings")
local Utility = FX.Loader:RequireShared("Scripts.Game.Shared.GameUtility")
local TranslationTexts = Text.Define("MineOreHud", {
    Mine = "Mine",
    Income = "{value}× Income",
})
local Effects = {}
Effects.__index = Effects
local BeltTreadCount = 48
local BeltTreadAngle = math.pi * 2 / BeltTreadCount
local MineableVisualScale = 1.25 * Settings.OreVisualScale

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
    self._rocks = {}
    self._hudCandidates = {}
    self._drops = {}
    self._dropRemoved = CollectionService:GetInstanceRemovedSignal("TimedOreDrop"):Connect(function(drop)
        local entry = self._drops[drop]
        if entry then
            entry.Hud:Destroy()
            self._drops[drop] = nil
        end
    end)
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
    for index, rock in ipairs(CollectionService:GetTagged(Settings.RockTag)) do
        self:AddRock(rock)
    end
    return self
end

--- 用本地外观接收点击，受击抖动不影响玩家行走或服务端判定。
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
    local rockId = if mineable then rock:GetAttribute("RockId") else grade
    local prompt = mineable and rock.PrimaryPart and rock.PrimaryPart:FindFirstChild(Settings.OrePromptName)
    if hits and hits <= 0 then
        self:RemoveRock(rock)
        return
    end
    if not hits or not maxHits or not mutationId or not grade or not rockId or not rock.PrimaryPart or (mineable and not prompt) then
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
    local visualOffset = Vector3.zero
    if prompt then
        visual[Settings.OrePromptName]:Destroy()
        -- 围绕包围盒底面中心放大本地外观，保留服务端矿点和交互位置。
        local bounds, size = model:GetBoundingBox()
        local bottom = bounds.Position - Vector3.yAxis * (size.Y / 2)
        visualOffset = (model:GetPivot().Position - bottom) * (MineableVisualScale - 1)
        model:ScaleTo(model:GetScale() * MineableVisualScale)
        model:PivotTo(rock:GetPivot() + visualOffset)
    end
    for index, node in ipairs(model:GetDescendants()) do
        if node:IsA("BasePart") then
            node.CanCollide = false
            node.CanTouch = false
            node.CanQuery = mineable == true
            node.LocalTransparencyModifier = 0
        end
    end
    model.Parent = self._folder
    local entry = {
        Model = model, ModelScale = model:GetScale(),
        Visual = visual, Size = visual.Size, VisualOffset = visualOffset,
        Hits = hits, MaxHits = maxHits,
        Crystal = model.Crystals:FindFirstChildWhichIsA("BasePart"),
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
    entry.Config = _G.GameConfig.MiningRockData[rockId]
    Settings.ApplyOreOverlay(model, entry.Config)
    if prompt then
        -- 放大的可点击外观会挡住内部提示，遮挡仍由服务端按角色到矿点的射线校验。
        prompt.RequiresLineOfSight = false
        local detector = Instance.new("ClickDetector")
        detector.MaxActivationDistance = prompt.MaxActivationDistance
        detector.Parent = model
        detector.MouseClick:Connect(function()
            if prompt.Enabled and entry.Hits > 0 and GetMiningCharacter(self._player) then
                prompt:InputHoldBegin()
                prompt:InputHoldEnd()
            end
        end)
        entry.Prompt = prompt
        entry.PromptShown = prompt.PromptShown:Connect(function()
            entry.Interacting = true
        end)
        entry.PromptHidden = prompt.PromptHidden:Connect(function()
            entry.Interacting = false
        end)
        entry.Level = _G.GameConfig.MineLevelOreData[grade]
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
                model:Destroy()
            end
        end
    end)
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

--- 矿石与掉落物共用矿名、变异和收益，掉落物在顶部额外显示剩余秒数。
--- @param rock Model 客户端收到的服务器矿石。
--- @param entry table 该矿石的客户端表现记录。
function Effects:CreateOreHud(rock, entry)
    local isDrop = not entry.Prompt
    local displayModel = if isDrop then rock else entry.Model
    local bounds, size = displayModel:GetBoundingBox()
    local height = if isDrop then 3.7 else 3.05 * MineableVisualScale
    local hud = Instance.new("BillboardGui")
    hud.Name = "MineOreHud"
    hud.Adornee = rock.PrimaryPart
    hud.Size = UDim2.fromScale(if isDrop then 6.2 else 6.2 * MineableVisualScale, height)
    hud.StudsOffsetWorldSpace = bounds.Position - rock.PrimaryPart.Position + Vector3.new(0, size.Y / 2 + height / 2 + 0.275, 0)
    hud.MaxDistance = if isDrop then 65 else 350
    hud.AlwaysOnTop = false
    hud.LightInfluence = 0

    entry.Hud = hud
    entry.OreName = AddOreLabel(hud, "OreName", if isDrop then 0.34 else 0, if isDrop then 0.24 else 0.30, Color3.fromRGB(249, 250, 255))
    entry.MutationName = AddOreLabel(hud, "Mutation", if isDrop then 0.58 else 0.29, if isDrop then 0.2 else 0.24, entry.Crystal.Color:Lerp(Color3.new(1, 1, 1), 0.36))
    entry.Income = AddOreLabel(hud, "IncomeMultiplier", if isDrop then 0.8 else 0.53, if isDrop then 0.2 else 0.24, Color3.fromRGB(166, 255, 102))
    entry.Income.TextStrokeTransparency = 1
    local incomeStroke = Instance.new("UIStroke")
    incomeStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
    incomeStroke.Color = Color3.new(0, 0, 0)
    incomeStroke.Thickness = 3
    incomeStroke.Parent = entry.Income
    self:LocalizeOre(entry)
    hud.Parent = rock.PrimaryPart
    if isDrop then
        entry.Seconds = AddOreLabel(hud, "Seconds", 0, 0.32, Color3.fromRGB(255, 20, 20))
        entry.Seconds.Font = Enum.Font.FredokaOne
        entry.Seconds.TextStrokeTransparency = 1
        local outline = incomeStroke:Clone()
        outline.Thickness = 4
        outline.Parent = entry.Seconds
        return
    end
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
    self:UpdateOreHealth(entry)
end

--- 掉落模型沿用原矿区和变异，首次收到完整属性时创建 HUD。
--- @param drop Model 已击碎或手动放下的矿石。
--- @param seconds number 服务端截止时间换算出的剩余秒数。
function Effects:UpdateDropHud(drop, seconds)
    local entry = self._drops[drop]
    if not entry then
        local grade = drop:GetAttribute("RockGrade")
        local mutationId = drop:GetAttribute("MutationId")
        local pickup = drop.PrimaryPart and drop.PrimaryPart:FindFirstChildOfClass("ProximityPrompt")
        if not grade or not mutationId or not pickup then
            return
        end
        for _, config in _G.GameConfig.MiningRockData do
            if config.MutationId == mutationId then
                entry = {
                    Config = config,
                    Level = _G.GameConfig.MineLevelOreData[grade],
                    PickupPrompt = pickup,
                    Crystal = drop.Crystals:FindFirstChildWhichIsA("BasePart"),
                }
                self:CreateOreHud(drop, entry)
                self._drops[drop] = entry
                break
            end
        end
    end
    entry.Seconds.Text = tostring(seconds)
end

--- 从配置读取矿名、变异和收益倍率，切换语言时刷新文字。
--- @param entry table 带挖矿交互和 HUD 的矿石表现记录。
function Effects:LocalizeOre(entry)
    local config = entry.Config
    entry.OreName.Text = Text.TrSource(entry.Level.OreName)
    entry.MutationName.Text = Text.TrSource(config.OreMutationName)
    entry.Income.Text = Text.Tr(TranslationTexts.Income, {value = Utility.NumberToText(config.mutationMultiplier)})
    if entry.Prompt then
        entry.Prompt.ActionText = Text.Tr(TranslationTexts.Mine)
    elseif entry.PickupPrompt then
        entry.PickupPrompt.ActionText = Text.Tr(Settings.PickUpText)
        entry.PickupPrompt.ObjectText = entry.OreName.Text
    end
end

--- 客户端语言变化时刷新所有仍在流式范围内的矿石。
function Effects:RefreshOreLanguage()
    for _, entry in self._drops do
        self:LocalizeOre(entry)
    end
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
            entry.PromptShown:Disconnect()
            entry.PromptHidden:Disconnect()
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

--- 交互提示所在的矿石优先，同等条件下优先保留近处的信息。
--- @param left table 左侧候选矿石记录。
--- @param right table 右侧候选矿石记录。
--- @return boolean 左侧是否优先显示。
local function CompareOreHud(left, right)
    if (left.Interacting == true) ~= (right.Interacting == true) then
        return left.Interacting == true
    end
    return left.HudDistance < right.HudDistance
end

--- 仅在可采矿石之间避让，隐藏的标签也按原尺寸投影，视角移开后可以恢复。
--- @param candidates table 本帧位于显示范围内的矿石记录。
local function ResolveOreHudOverlap(candidates)
    table.sort(candidates, CompareOreHud)
    for index, entry in ipairs(candidates) do
        local visible = true
        for previous = 1, index - 1 do
            local other = candidates[previous]
            if other.Hud.Enabled then
                local delta = entry.HudCenter - other.HudCenter
                local extent = entry.HudExtent + other.HudExtent
                if math.abs(delta.X) < extent.X and math.abs(delta.Y) < extent.Y then
                    visible = false
                    break
                end
            end
        end
        if entry.Hud.Enabled ~= visible then
            entry.Hud.Enabled = visible
        end
    end
end

--- 维护本地挖掘提示，并只在位置或受击缩放变化时更新矿石模型和粒子。
function Effects:Update()
    local now = os.clock()
    local canInteract = GetMiningCharacter(self._player) ~= nil
    local camera = workspace.CurrentCamera
    local candidates = self._hudCandidates
    table.clear(candidates)
    for rock, entry in pairs(self._rocks) do
        local prompt = entry.Prompt
        if prompt then
            local enabled = canInteract and entry.Hits > 0
            if prompt.Enabled ~= enabled then
                prompt.Enabled = enabled
            end
            local hud = entry.Hud
            if camera and entry.Hits > 0 and rock.PrimaryPart then
                local center = rock.PrimaryPart.Position + hud.StudsOffsetWorldSpace
                local distance = (camera.CFrame.Position - center).Magnitude
                if distance <= hud.MaxDistance then
                    local point, onScreen = camera:WorldToViewportPoint(center)
                    if onScreen then
                        local size = hud.Size
                        local corner = center + camera.CFrame.RightVector * (size.X.Scale / 2)
                            - camera.CFrame.UpVector * (size.Y.Scale / 2)
                        entry.HudCenter = point
                        entry.HudExtent = camera:WorldToViewportPoint(corner) - point
                        entry.HudDistance = distance
                        table.insert(candidates, entry)
                    end
                end
            end
        end
        if entry.Hits > 0 and rock.PrimaryPart then
            local pose = rock:GetPivot() + entry.VisualOffset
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
            entry.Model:PivotTo(CFrame.new(position + direction * (0.18 * kick)) * pose.Rotation
                * CFrame.fromAxisAngle(tiltAxis, math.rad(4) * kick))
            if progress == 1 then
                entry.Started = nil
                entry.LastPose = pose
            end
        end
    end
    ResolveOreHudOverlap(candidates)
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
    self._dropRemoved:Disconnect()
    for _, entry in self._drops do
        entry.Hud:Destroy()
    end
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
