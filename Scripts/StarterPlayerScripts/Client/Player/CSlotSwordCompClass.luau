-- 槽位剑展示：复用服务端的显示面与公开属性，客户端不计算金币或推测升级结果。
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local FX, FC = _G.FX, _G.FC
local FXLoader = FX.Loader
local Text = FX.Text
local GameUtility = FXLoader:RequireShared("Scripts.Game.Shared.GameUtility")
local SwordRules = FXLoader:RequireShared("Scripts.Game.Shared.SwordRules")
local WeaponRarity = FXLoader:RequireShared("Scripts.Game.Shared.WeaponRarity")
local ModelAnimation = FXLoader:Require(script.Parent.Parent, "CModelAnimation")
local RainbowAura = FXLoader:RequireFromParent(script, "CRainbowAura")
local MoneyRain = FXLoader:Require(script.Parent.Parent, "UI.CMoneyRain")
local ActionButton = FXLoader:Require(script.Parent.Parent, "UI.CActionButton")
local WeaponCommerce = FXLoader:RequireFromParent(script, "CWeaponCommerce")
local CollectAllGoods = FXLoader:RequireShared("Scripts.Game.Shared.CurrencyShop").CollectAllIncome.Goods
local UpgradeRepeatInterval = 0.5
local UpgradeColors = ColorSequence.new(Color3.fromRGB(81, 255, 67), Color3.fromRGB(12, 217, 30))
local PressedColors = ColorSequence.new(Color3.fromRGB(48, 206, 42), Color3.fromRGB(7, 162, 19))
local UpgradeTenColors = ColorSequence.new(Color3.fromRGB(255, 84, 235), Color3.fromRGB(214, 0, 221))
local PressedUpgradeTenColors = ColorSequence.new(Color3.fromRGB(206, 52, 190), Color3.fromRGB(160, 0, 167))
local UnavailableColors = ColorSequence.new(Color3.fromRGB(174, 174, 174), Color3.fromRGB(103, 103, 103))
local CollectColors = ColorSequence.new(Color3.fromRGB(146, 255, 210), Color3.fromRGB(1, 242, 83))
local Ink = Color3.fromRGB(18, 10, 27)
-- 与矿石和变异石共用同一组变异 ID。
local MutationColors = {
    Poison = ColorSequence.new(Color3.fromHex("E1FF56"), Color3.fromHex("28E876")), -- 剧毒
    Flame = ColorSequence.new(Color3.fromHex("FFE96B"), Color3.fromHex("FF441B")), -- 烈焰
    Frostbite = ColorSequence.new(Color3.fromHex("EBFFFF"), Color3.fromHex("26BDFF")), -- 冰霜
    Thunderstorm = ColorSequence.new(Color3.fromHex("ACECFF"), Color3.fromHex("7461FF")), -- 雷暴
    Rainbow = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromHex("FF5376")),
        ColorSequenceKeypoint.new(0.25, Color3.fromHex("FFDF46")),
        ColorSequenceKeypoint.new(0.5, Color3.fromHex("50FF93")),
        ColorSequenceKeypoint.new(0.75, Color3.fromHex("48CEFF")),
        ColorSequenceKeypoint.new(1, Color3.fromHex("E77BFF")),
    }),
    Starlight = ColorSequence.new(Color3.fromHex("FFFDD6"), Color3.fromHex("FFAD18")), -- 星辉
    DarkCorrosion = ColorSequence.new(Color3.fromHex("FF78F6"), Color3.fromHex("AC45FF")), -- 暗蚀
    Storm = ColorSequence.new(Color3.fromHex("DDE5FF"), Color3.fromHex("829AFF")),
}
local TranslationTexts = Text.Define("SlotSword", {
    -- 旧 Income 的云端译文含固定剑名，独立的速率行使用自己的键。
    IncomeValue = "${value}/s",
    Common = "Common",
    Uncommon = "Uncommon",
    Rare = "Rare",
    Epic = "Epic",
    Legendary = "Legendary",
    Mythic = "Mythic",
    Upgrade = "Level {level:int}",
    UpgradeTen = "+10",
    Collected = "${value}",
    Place = "Place Equipped Sword",
    Remove = "Recall Weapon",
    Replace = "Replace Weapon",
    CollectAll = "Collect All Earnings",
    BuyCollectAll = "Buy for {value} Diamonds",
    CollectAllUnlocked = "Permanently Unlocked",
})
local Comp = FX.Class("CSlotSwordCompClass", "FCPlayerCompClass")

--- 余额或按压状态变化时统一更新底色，置灰不影响点击提示和长按。
--- @param upgrade table 单级或十级升级按钮的展示数据。
local function RefreshUpgradeColor(upgrade)
    upgrade.Gradient.Color = if not upgrade.CanUpgrade then UnavailableColors
        elseif upgrade.Button.GuiState == Enum.GuiState.Press then upgrade.PressedColors
        else upgrade.Colors
end

--- 返回玩家组件协作名称。
--- @return string 槽位剑显示组件名。
function Comp:GetCompName()
    return "CSlotSwordComp"
end

--- 仅创建自有世界界面，支持晚复制的基地和玩家语言刷新。
function Comp:OnReady()
    self._views = {}
    self._prompts = {}
    self._interactions = self:RequireComponent("CInteractionUI")
    self._buttonRayParams = RaycastParams.new()
    self._buttonRayParams.FilterType = Enum.RaycastFilterType.Exclude
    self._buttonRayParams.RespectCanCollide = true
    self._uiRoot = Instance.new("Folder")
    self._uiRoot.Name = "SlotSwordUI"
    -- 世界界面独立挂在 PlayerGui 下，避免嵌套在共享 ScreenGui 中参与屏幕界面的输入排序。
    self._uiRoot.Parent = self:GetPlayerNode():WaitForChild("PlayerGui")
    self:WatchDataChanged(_G.PlayerDataConfig.CollectAllIncomeUnlocked, function()
        for display in pairs(self._views) do
            if display:GetAttribute("CollectAll") then
                self:Render(display)
            end
        end
    end)
    self:TrackConnection(CollectionService:GetInstanceAddedSignal("SlotSwordDisplay"):Connect(function(display)
        self:TrackDisplay(display)
    end))
    self:TrackConnection(CollectionService:GetInstanceRemovedSignal("SlotSwordDisplay"):Connect(function(display)
        self:RemoveDisplay(display)
    end))
    self:TrackConnection(FC.Localization.Changed:Connect(function()
        for display, view in pairs(self._views) do
            view.RenderedQuality = nil
            self:Render(display)
        end
        self:RefreshPrompts()
    end))
    local player = self:GetPlayerNode()
    local function RefreshOwnedSigns()
        for display in pairs(self._views) do
            if display:GetAttribute("OwnerUserId") == player.UserId then
                self:Render(display)
            end
        end
    end
    self:TrackConnection(player:GetAttributeChangedSignal("GMFreeUpgrades"):Connect(RefreshOwnedSigns))
    self:WatchDataChanged(_G.PlayerDataConfig.Money, RefreshOwnedSigns)
    self:TrackConnection(CollectionService:GetInstanceAddedSignal("BaseWeaponPrompt"):Connect(function(prompt)
        self:TrackSlotPrompt(prompt)
    end))
    self:TrackConnection(CollectionService:GetInstanceRemovedSignal("BaseWeaponPrompt"):Connect(function(prompt)
        self:RemoveSlotPrompt(prompt)
    end))
    for index, prompt in ipairs(CollectionService:GetTagged("BaseWeaponPrompt")) do
        self:TrackSlotPrompt(prompt)
    end
    self:WatchDataChanged(_G.PlayerDataConfig.BaseData, function()
        self:RefreshPrompts()
    end)
    for index, display in ipairs(CollectionService:GetTagged("SlotSwordDisplay")) do
        self:TrackDisplay(display)
    end
    self:TrackConnection(RunService.PreRender:Connect(function(deltaTime)
        self:UpdateAnimations(deltaTime)
    end))
end

--- @param baseId number 槽位所在的地图基地编号。
--- @param slotId number 基地内的槽位编号。
--- @return string 同一槽位的锁定和说明操作分组。
local function GetSlotTarget(baseId, slotId)
    return string.format("SwordSlot:%d:%d", baseId, slotId)
end

--- 本人槽位共用一个原生提示，按下和完成时必须是同一次摆放、收回或更换。
--- @param prompt ProximityPrompt 服务端创建的摆放或收回提示。
function Comp:TrackSlotPrompt(prompt)
    local ownerId = prompt:GetAttribute("OwnerUserId")
    if ownerId ~= self:GetPlayerId() then
        prompt.Enabled = false
        return
    end
    if self._prompts[prompt] then
        return
    end
    local slotId = prompt:GetAttribute("SlotId")
    prompt.Enabled = false
    prompt:SetAttribute("ScreenInteraction", nil)
    prompt.Style = Enum.ProximityPromptStyle.Default
    prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
    prompt.ClickablePrompt = true
    prompt.KeyboardKeyCode, prompt.GamepadKeyCode = Enum.KeyCode.E, Enum.KeyCode.ButtonX
    prompt.HoldDuration = 0.5
    local entry = {}
    self._prompts[prompt] = entry
    entry.Began = prompt.PromptButtonHoldBegan:Connect(function(player)
        if player == self:GetPlayerNode() then
            entry.Holding = entry.State
        end
    end)
    entry.Triggered = prompt.Triggered:Connect(function(player)
        if player ~= self:GetPlayerNode() then
            return
        end
        local state = entry.Holding
        entry.Holding = nil
        if not state or state ~= entry.State or ActionButton.IsBlockedByPopup(self._uiRoot.Parent) then
            return
        end
        FX.Network:SendMsgToServer("C2S_TransferSlotSword", slotId, state.HadSword, state.PlacementId,
            if state.HadSword then state.HeldId else nil)
    end)
    self:RefreshPrompts()
end

--- 清理槽位提示在客户端流出时的交互登记。
--- @param prompt ProximityPrompt 已移出的摆放或收回提示。
function Comp:RemoveSlotPrompt(prompt)
    local entry = self._prompts[prompt]
    if entry then
        entry.Began:Disconnect()
        entry.Triggered:Disconnect()
        prompt.Enabled = false
        self._prompts[prompt] = nil
    end
end

--- 仅手持武器或槽位变化时作废长按，收益同步不打断操作。
function Comp:RefreshPrompts()
    local data = self:GetTable(_G.PlayerDataConfig.BaseData)
    for prompt, entry in pairs(self._prompts) do
        local key = tostring(prompt:GetAttribute("SlotId"))
        local unlocked = data.UnlockedSlots[key] == true
        local sword = data.SlotData[key]
        local hadSword = sword ~= nil
        local placementId = sword and sword.PlacementId
        local canTransfer = unlocked and (if self._heldId then not hadSword or type(placementId) == "string" else hadSword)
        if not canTransfer then
            entry.State = nil
        elseif not entry.State or entry.State.HadSword ~= hadSword or entry.State.PlacementId ~= placementId
            or entry.State.HeldId ~= self._heldId then
            entry.State = {HadSword = hadSword, PlacementId = placementId, HeldId = self._heldId}
        end
        local action = if not hadSword then TranslationTexts.Place
            elseif self._heldId then TranslationTexts.Replace else TranslationTexts.Remove
        prompt.ActionText = Text.Tr(action)
        prompt.Enabled = canTransfer
    end
end

-- 相对槽位正面的前倾、转刃、侧摆角度。三套动作共用出刀和收势时点。
local SwingStep = 0.13
local LeftSlash = {
    Vector3.zero,
    Vector3.new(12, -18, 44),
    Vector3.new(58, -8, -5),
    Vector3.new(70, 12, -52),
    Vector3.new(61, 44, -48),
    Vector3.new(59, 18, 6),
    Vector3.new(16, -16, 47),
    Vector3.new(-4, -6, 14),
    Vector3.new(2, 2, -4),
    Vector3.zero,
}
local RightSlash = {}
for index, angles in ipairs(LeftSlash) do
    RightSlash[index] = Vector3.new(angles.X, -angles.Y, -angles.Z)
end
-- 正面下劈后略向侧边翻刃，沿另一侧回挑。
local DownSlash = {
    Vector3.zero,
    Vector3.new(-18, -8, 9),
    Vector3.new(36, -4, 4),
    Vector3.new(86, 8, -5),
    Vector3.new(78, 36, -19),
    Vector3.new(34, 14, -14),
    Vector3.new(-12, -8, -4),
    Vector3.new(6, -4, 3),
    Vector3.new(-2, 2, -1),
    Vector3.zero,
}
local SwingPatterns = {LeftSlash, RightSlash, DownSlash}

--- 每把剑在双挥开始时随机选一次方向，连续到账时让当前动作完整播完。
--- @param view table 对应槽位的展示状态。
--- @param now number 当前客户端时刻。
local function StartDoubleSwing(view, now)
    if not view.Sword or view.SwingStartedAt then
        return
    end
    view.SwingAngles = SwingPatterns[math.random(#SwingPatterns)]
    view.SwingStartedAt = now
    -- 已经跳起时让它自然落下，避免领取瞬间向下瞬移。
    if view.NextHopAt > now then
        view.NextHopAt = now + math.random(5, 10)
    end
end

--- 服务端确认后让对应武器向前双挥，只有领取者看到单槽飞钱或一键金币雨。
--- @param display Model 服务端创建的槽位剑展示容器。
function Comp:TrackDisplay(display)
    if self._views[display] then
        return
    end
    local view = {Connections = {}}
    self._views[display] = view
    view.Connections[1] = display.ChildAdded:Connect(function()
        self:BuildView(display)
    end)
    view.Connections[2] = display.AttributeChanged:Connect(function()
        self:Render(display)
    end)
    --- 服务端仅在奖励提交成功后递增序号。
    view.Connections[3] = display:GetAttributeChangedSignal("CollectSequence"):Connect(function()
        local now = os.clock()
        local ownerId = display:GetAttribute("OwnerUserId")
        local collectAll = display:GetAttribute("CollectAll")
        if collectAll then
            for otherDisplay, otherView in pairs(self._views) do
                if otherView.Sword and otherDisplay:GetAttribute("OwnerUserId") == ownerId then
                    StartDoubleSwing(otherView, now)
                end
            end
        else
            StartDoubleSwing(view, now)
        end
        if ownerId == self:GetPlayerId() then
            if collectAll then
                MoneyRain.Play()
            else
                MoneyRain.FlyToWallet()
            end
        end
    end)
    self:BuildView(display)
end

--- 只认角色正踩住的实际碰撞面，不把领钱范围或空中经过当成踩住。
--- @return BasePart? 脚下的碰撞部件。
function Comp:GetButtonContact()
    local character = self:GetPlayerCharacter()
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = humanoid and humanoid.RootPart
    if not root or humanoid.Health <= 0 or humanoid.Sit or humanoid.FloorMaterial == Enum.Material.Air then
        return nil
    end
    if self._buttonCharacter ~= character then
        self._buttonCharacter = character
        self._buttonRayParams.FilterDescendantsInstances = {character}
    end
    local rayLength = humanoid.HipHeight + root.Size.Y / 2 + 1
    if humanoid.RigType == Enum.HumanoidRigType.R6 then
        rayLength += 2
    end
    local hit = workspace:Raycast(root.Position, Vector3.new(0, -rayLength, 0), self._buttonRayParams)
    return hit and hit.Instance
end

--- 首次挥动时创建白色刃光，外沿亮线和内侧薄光都沿真实剑身运动轨迹淡出。
--- @param sword BasePart 槽位展示根部件。
--- @return Attachment 挂点及两层拖尾的清理根节点。
local function CreateSlash(sword)
    local tip = Instance.new("Attachment")
    tip.Name = "SlotSlash"
    tip.Position = Vector3.new(0, sword.Size.Y * 0.5, 0)
    tip.Parent = sword
    for index, width in ipairs({0.32, 0.045}) do
        local inner = Instance.new("Attachment")
        inner.Position = Vector3.new(0, -sword.Size.Y * width, 0)
        inner.Parent = tip
        local trail = Instance.new("Trail")
        trail.Name = if index == 1 then "Glow" else "Edge"
        trail.Enabled = false
        trail.Attachment0, trail.Attachment1 = tip, inner
        trail.Color = ColorSequence.new(Color3.new(1, 1, 1))
        trail.LightEmission, trail.LightInfluence = 1, 0
        trail.Lifetime = 0.16
        trail.MinLength = 0.025
        trail.WidthScale = NumberSequence.new(1, 0)
        trail.Transparency = NumberSequence.new(if index == 1 then 0.62 else 0.04, 1)
        trail.Parent = tip
    end
    return tip
end

--- 用相邻姿态的切线平滑衔接两刀，首尾速度为零，换向时不经过直立姿态。
--- @param view table 带有初始朝向和剑身尺寸的槽位视图。
--- @param frame number 从零开始的连续动作帧。
--- @return CFrame 包含剑柄位移和转刃的世界姿态。
local function GetSwingPose(view, frame)
    local index = math.floor(frame) + 1
    local t = frame % 1
    local poses = view.SwingAngles
    local a, b = poses[index], poses[index + 1]
    local previous, following = poses[index - 1] or b, poses[index + 2] or a
    local angles = a:Lerp(b, t * t * (3 - 2 * t))
        + ((b - previous) * (1 - t) - (following - a) * t) * (0.5 * t * (1 - t))
    local pitch, twist, roll = math.rad(angles.X), math.rad(angles.Y), math.rad(angles.Z)
    local basis = view.IncomeOrigin.Rotation
    local rotation = basis * CFrame.Angles(-pitch, 0, roll) * CFrame.Angles(0, twist, 0) * basis:Inverse()
    local origin = view.SwordOrigin
    -- 剑柄随横扫探出，大剑的额外位移封顶，避免整把剑冲出展台。
    local reach = math.min(view.Sword.Size.Y, 5)
    local grip = origin.UpVector * (reach * 0.29)
    local travel = basis:VectorToWorldSpace(Vector3.new(-0.085 * math.sin(roll), 0.06, -0.15)
        * (reach * math.sin(pitch)))
    return CFrame.new(origin.Position - grip + travel) * rotation * CFrame.new(grip) * origin.Rotation
end

--- 仅在两次出刀时点亮刃光，翻刃和收势时保持文字直立。
--- @param view table 已创建悬浮牌的槽位视图。
--- @param now number 当前客户端时刻。
--- @return number? 仅在刃光亮起的首帧返回出刀序号。
local function AnimateSword(view, now)
    local phase = (now - view.FloatStartedAt) * (2 * math.pi / 2.8)
    local lift = 0.12 + 0.16 * (1 - math.cos(phase))
    local pose = view.SwordOrigin
    local cutting = false
    local swingCue
    if view.SwingStartedAt then
        local frame = (now - view.SwingStartedAt) / SwingStep
        if frame < #view.SwingAngles - 1 then
            pose = GetSwingPose(view, frame)
            cutting = (frame >= 1 and frame < 3) or (frame >= 4 and frame < 6)
            if cutting and (not view.Slash or not view.Slash.Glow.Enabled) then
                swingCue = if frame < 3 then 1 else 2
            end
        else
            view.SwingStartedAt = nil
        end
    end
    if now >= view.NextHopAt then
        local t = (now - view.NextHopAt) / 0.55
        if t < 1 then
            lift += 0.85 * 4 * t * (1 - t)
        else
            view.NextHopAt = now + math.random(5, 10)
        end
    end
    if cutting and not view.Slash then
        view.Slash = CreateSlash(view.Sword)
    end
    if view.Slash and view.Slash.Glow.Enabled ~= cutting then
        view.Slash.Glow.Enabled, view.Slash.Edge.Enabled = cutting, cutting
    end
    local offset = Vector3.new(0, lift, 0)
    view.Sword.CFrame = pose + offset
    view.IncomeAnchor.CFrame = view.IncomeOrigin + offset
    return swingCue
end

--- 跟踪手持武器变化，处理升级长按、踩压、武器展示和彩虹流光。
--- @param deltaTime number 距离上一渲染帧的秒数。
function Comp:UpdateAnimations(deltaTime)
    local character = self:GetPlayerCharacter()
    local tool = character and character:FindFirstChildOfClass("Tool")
    local heldId = if tool and tool:GetAttribute("FrameworkItemId") == SwordRules.ItemId
        then tool:GetAttribute("WeaponId") else nil
    if self._heldId ~= heldId then
        self._heldId = heldId
        self:RefreshPrompts()
    end
    local hit = self:GetButtonContact()
    local now = os.clock()
    RainbowAura.Update(now)
    local camera = workspace.CurrentCamera
    local playerId = self:GetPlayerId()
    local swingCue
    for display, view in pairs(self._views) do
        if view.CollectArea and display:GetAttribute("CollectAll") then
            local target = view.CollectArea:FindFirstChild("AnimationTarget")
            local standing = hit ~= nil and target ~= nil and target.Value == hit
                and display:GetAttribute("OwnerUserId") == playerId
                and not self:GetFlag(_G.PlayerDataConfig.CollectAllIncomeUnlocked)
            if standing then
                view.CollectEnteredAt = view.CollectEnteredAt or now
                if not view.PurchasePrompted and now - view.CollectEnteredAt >= 0.5 then
                    view.PurchasePrompted = true
                    self:GetOwner():RequireComponent("CCurrencyShopUICompClass"):OpenCollectAll()
                end
            else
                view.CollectEnteredAt = nil
                view.PurchasePrompted = nil
            end
        end
        if view.UpgradeButtons then
            for index, upgrade in ipairs(view.UpgradeButtons) do
                if upgrade.NextRepeatAt and now >= upgrade.NextRepeatAt then
                    if view.Sign.Enabled and upgrade.Button.Interactable
                        and upgrade.Button.GuiState == Enum.GuiState.Press
                        and display:GetAttribute("OwnerUserId") == playerId then
                        upgrade.Repeated = true
                        upgrade.NextRepeatAt = now + UpgradeRepeatInterval
                        FX.Network:SendMsgToServer(upgrade.Message, display:GetAttribute("SlotId"),
                            display:GetAttribute("PlacementId"))
                    else
                        upgrade.NextRepeatAt = nil
                    end
                end
            end
        end
        if view.CollectArea and (view.AnimationTarget or (hit and display:GetAttribute("OwnerUserId") == playerId)) then
            local target = view.CollectArea:FindFirstChild("AnimationTarget")
            local button = target and target.Value
            if view.AnimationTarget and view.AnimationTarget ~= button then
                ModelAnimation.Stop(view.AnimationTarget)
                view.AnimationTarget = nil
                view.Collect.Adornee = view.CollectArea
            end
            if button and (button == hit or view.AnimationTarget) then
                local visual = ModelAnimation.UpdatePress(button, display, button == hit, deltaTime)
                view.AnimationTarget = visual and button
                local adornee = visual or view.CollectArea
                if view.Collect.Adornee ~= adornee then
                    view.Collect.Adornee = adornee
                end
            end
        end
        if view.Sword and (view.SwingStartedAt or (camera and (camera.CFrame.Position - view.SwordOrigin.Position).Magnitude < 100)) then
            local cue = AnimateSword(view, now)
            if cue and display:GetAttribute("OwnerUserId") == playerId then
                swingCue = cue
            end
        end
    end
    if swingCue then
        self:RequireComponent("CSoundComp"):PlaySlotSwing(swingCue)
    end
end

--- 按展示面的实际比例创建画布；顶面文字转向牌子正面，避免金额沿地面短边排列。
--- @param part BasePart 已核对的服务端展示面。
--- @param face Enum.NormalId 展示面方向。
--- @param interactive boolean 是否创建自带按下和长按音效的升级按钮。
--- @return SurfaceGui 本地界面。
--- @return TextLabel|TextButton 由本脚本翻译的文本节点。
function Comp:CreateSurface(part, face, interactive)
    local surface = Instance.new("SurfaceGui")
    surface.Adornee, surface.Face = part, face
    surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
    local isTop = face == Enum.NormalId.Top
    surface.CanvasSize = isTop
        and Vector2.new(600 * part.Size.Z / part.Size.X, 600)
        or Vector2.new(600, 600 * part.Size.Y / part.Size.X)
    surface.MaxDistance = 80
    surface.Active = interactive
    surface.ResetOnSpawn = false
    surface.Parent = self._uiRoot
    local label = Instance.new(interactive and "TextButton" or "TextLabel")
    label.Name = interactive and "Upgrade" or "Amount"
    if interactive then
        label:SetAttribute("UsesOwnClickSound", true)
    end
    label.AutoLocalize = false
    label.BackgroundTransparency = 1
    label.AnchorPoint = Vector2.new(0.5, 0.5)
    label.Position = UDim2.fromScale(0.5, 0.5)
    label.Size = isTop
        and UDim2.fromOffset(surface.CanvasSize.Y * 0.9, surface.CanvasSize.X * 0.8)
        or UDim2.fromScale(0.92, 0.88)
    label.Rotation = isTop and -90 or 0
    label.Font = Enum.Font.GothamBlack
    label.TextColor3 = Color3.new(1, 1, 1)
    label.TextStrokeTransparency = 0
    label.TextScaled = true
    label.Text = ""
    label.Parent = surface
    return surface, label
end

--- 给本组件的世界界面添加圆角渐变底板，不修改地图源模型。
--- @param label TextLabel|TextButton 已创建的金额或升级节点。
--- @param colors ColorSequence 牌面从上到下的配色。
--- @param size UDim2? 底板尺寸，省略时与文本节点相同。
--- @return UIGradient 渐变，用于按下时切换配色。
function Comp:CreatePlate(label, colors, size)
    local plate = Instance.new("Frame")
    plate.Name = "Plate"
    plate.AnchorPoint, plate.Position = label.AnchorPoint, label.Position
    plate.Size, plate.Rotation = size or label.Size, label.Rotation
    plate.BackgroundColor3 = Color3.new(1, 1, 1)
    plate.BorderSizePixel = 0
    plate.Parent = label.Parent
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0.12, 0)
    corner.Parent = plate
    local border = Instance.new("UIStroke")
    border.Color = Color3.fromRGB(49, 23, 79)
    border.Thickness = 8
    border.Parent = plate
    local gradient = Instance.new("UIGradient")
    gradient.Rotation = 90
    gradient.Color = colors
    gradient.Parent = plate
    label.ZIndex = 2
    return gradient
end

--- 创建带粗黑描边的牌面文字，文字由调用处提供翻译结果。
--- @param parent Instance 本组件拥有的按钮或显示面。
--- @param name string 文本节点名称。
--- @param position UDim2 相对按钮的位置。
--- @param size UDim2 相对按钮的尺寸。
--- @param color Color3 文本颜色。
--- @return TextLabel 文本节点。
function Comp:CreateSignText(parent, name, position, size, color)
    local label = Instance.new("TextLabel")
    label.Name = name
    label.AutoLocalize = false
    label.BackgroundTransparency = 1
    label.Position, label.Size = position, size
    label.Font = Enum.Font.GothamBlack
    label.TextScaled = true
    label.TextColor3 = color
    label.Text = ""
    label.ZIndex = 3
    local outline = Instance.new("UIStroke")
    outline.Color = Ink
    outline.Thickness = name == "Price" and 6 or 5
    outline.LineJoinMode = Enum.LineJoinMode.Round
    outline.Parent = label
    label.Parent = parent
    return label
end

--- 用带宽杆的实心箭头标示升级，保持图标大小不受本地字体字形影响。
--- @param parent TextButton 升级按钮。
function Comp:CreateUpgradeArrow(parent)
    local icon = Instance.new("Frame")
    icon.Name = "UpgradeArrow"
    icon.BackgroundTransparency = 1
    icon.AnchorPoint = Vector2.new(0.5, 0.5)
    icon.Position = UDim2.fromScale(0.145, 0.5)
    icon.Size = UDim2.fromOffset(96, 134)
    icon.ZIndex = 3
    icon.Parent = parent

    for layer = 1, 2 do
        local isFill = layer == 2
        local radius = isFill and 36 or 48
        local color = isFill and Color3.fromRGB(30, 220, 255) or Ink
        local shaft = Instance.new("Frame")
        shaft.AnchorPoint = Vector2.new(0.5, 0)
        shaft.Position = UDim2.new(0.5, 0, 0, 38)
        shaft.Size = UDim2.fromOffset(isFill and 36 or 50, isFill and 88 or 95)
        shaft.BackgroundColor3 = color
        shaft.BorderSizePixel = 0
        shaft.ZIndex = 3 + layer
        shaft.Parent = icon

        -- 只保留旋转方块的上半部，形成实心箭头尖。
        local head = Instance.new("Frame")
        head.AnchorPoint = Vector2.new(0.5, 0)
        head.Position = UDim2.new(0.5, 0, 0, isFill and 7 or 0)
        head.Size = UDim2.fromOffset(radius * 2, radius)
        head.BackgroundTransparency = 1
        head.ClipsDescendants = true
        head.ZIndex = shaft.ZIndex
        head.Parent = icon
        local diamond = Instance.new("Frame")
        diamond.AnchorPoint = Vector2.new(0.5, 0.5)
        diamond.Position = UDim2.fromScale(0.5, 1)
        diamond.Size = UDim2.fromOffset(radius * math.sqrt(2), radius * math.sqrt(2))
        diamond.Rotation = 45
        diamond.BackgroundColor3 = color
        diamond.BorderSizePixel = 0
        diamond.ZIndex = head.ZIndex
        diamond.Parent = head
    end
end

--- 用透明底板悬浮展示永久解锁报价，购买仅由踩住领取区触发。
--- @param billboard BillboardGui 本组件拥有的悬浮界面。
--- @param view table 当前容器的界面及连接记录。
function Comp:BuildCollectAllHUD(billboard, view)
    billboard.Size = UDim2.fromScale(7, 3)
    billboard.Active = false
    billboard.AlwaysOnTop = false
    billboard.LightInfluence = 0
    local panel = Instance.new("Frame")
    panel.Name = "Offer"
    panel.Size = UDim2.fromScale(1, 0.72)
    panel.BackgroundTransparency = 1
    panel.BorderSizePixel = 0
    panel.Parent = billboard
    view.CollectTitle = self:CreateSignText(panel, "Title", UDim2.fromScale(0.04, 0.07),
        UDim2.fromScale(0.92, 0.32), Color3.new(1, 1, 1))
    local icon = Instance.new("ImageLabel")
    icon.Name = "Diamond"
    icon.BackgroundTransparency = 1
    icon.Position = UDim2.fromScale(0.06, 0.46)
    icon.Size = UDim2.fromScale(0.16, 0.4)
    icon.Image = "rbxassetid://123110249883616"
    icon.ScaleType = Enum.ScaleType.Fit
    icon.Parent = panel
    view.CollectPrice = self:CreateSignText(panel, "Price", UDim2.fromScale(0.24, 0.47),
        UDim2.fromScale(0.71, 0.36), Color3.fromRGB(97, 234, 255))
    view.Amount.Position = UDim2.fromScale(0, 0.77)
    view.Amount.Size = UDim2.fromScale(1, 0.23)
    view.DiamondIcon = icon
end

--- 总领取报价和金额以不可点击的三维 HUD 悬浮于按钮上方；槽位升级牌仅本人可点击。
--- @param display Model 服务端槽位剑容器。
function Comp:BuildView(display)
    local view = self._views[display]
    local sword, sign, collect = display:FindFirstChild("Sword"), display:FindFirstChild("UpgradeSign"), display:FindFirstChild("CollectArea")
    if view and display:GetAttribute("CollectAll") then
        if collect and not view.Collect then
            local billboard = Instance.new("BillboardGui")
            billboard.Name = "CollectAllAmount"
            billboard.Adornee = collect
            billboard.Size = UDim2.fromScale(6, 1.5)
            billboard.StudsOffsetWorldSpace = Vector3.new(0, collect.Size.Y / 2 + 2.5, 0)
            billboard.MaxDistance = 80
            billboard.ResetOnSpawn = false
            local label = Instance.new("TextLabel")
            label.Name = "Amount"
            label.AutoLocalize = false
            label.BackgroundTransparency = 1
            label.Size = UDim2.fromScale(1, 1)
            label.Font = Enum.Font.GothamBlack
            label.TextColor3 = Color3.fromRGB(120, 255, 80)
            label.TextStrokeColor3 = Color3.new(0, 0, 0)
            label.TextStrokeTransparency = 0
            label.TextScaled = true
            label.Text = ""
            label.Parent = billboard
            billboard.Parent = self._uiRoot
            view.Collect, view.Amount = billboard, label
            view.CollectArea = collect
            self:BuildCollectAllHUD(billboard, view)
            self:Render(display)
        end
        return
    end
    if not view or view.IncomeGui or not sword or not sign or not collect then
        return
    end
    view.Sign, view.Upgrade = self:CreateSurface(sign, Enum.NormalId.Front, true)
    local targetId = GetSlotTarget(display:GetAttribute("BaseId"), display:GetAttribute("SlotId"))
    view.CommercePrompt = WeaponCommerce.Attach(self, display, sign, targetId)
    view.Collect, view.Amount = self:CreateSurface(collect, Enum.NormalId.Top, false)
    view.Sign.LightInfluence, view.Collect.LightInfluence = 0, 0
    view.Upgrade.Position = UDim2.fromScale(0.33, 0.5)
    view.Upgrade.Size = UDim2.fromScale(0.65, 0.93)
    view.Upgrade.AutoButtonColor = false
    local upgradeGradient = self:CreatePlate(view.Upgrade, UpgradeColors)
    upgradeGradient.Parent.UIStroke.Color = Ink
    self:CreateUpgradeArrow(view.Upgrade)
    view.Price = self:CreateSignText(view.Upgrade, "Price", UDim2.fromScale(0.28, 0.07),
        UDim2.fromScale(0.68, 0.5), Color3.new(1, 1, 1))
    view.Levels = self:CreateSignText(view.Upgrade, "Levels", UDim2.fromScale(0.28, 0.61),
        UDim2.fromScale(0.68, 0.28), Color3.new(1, 1, 1))
    local upgradeTen = Instance.new("TextButton")
    upgradeTen.Name = "UpgradeTen"
    upgradeTen.AutoLocalize = false
    upgradeTen.Text = ""
    upgradeTen.TextScaled = true
    upgradeTen.TextColor3 = Color3.new(1, 1, 1)
    upgradeTen.TextStrokeTransparency = 1
    upgradeTen.Font = Enum.Font.GothamBlack
    upgradeTen.AnchorPoint = Vector2.new(0.5, 0.5)
    upgradeTen.Position = UDim2.fromScale(0.83, 0.5)
    upgradeTen.Size = UDim2.fromScale(0.30, 0.93)
    upgradeTen.BackgroundTransparency = 1
    upgradeTen.ZIndex = 2
    upgradeTen.Parent = view.Sign
    upgradeTen:SetAttribute("UsesOwnClickSound", true)
    local upgradeTenTextStroke = Instance.new("UIStroke")
    upgradeTenTextStroke.Color = Ink
    upgradeTenTextStroke.Thickness = 5
    upgradeTenTextStroke.LineJoinMode = Enum.LineJoinMode.Round
    upgradeTenTextStroke.Parent = upgradeTen
    local upgradeTenGradient = self:CreatePlate(upgradeTen, UpgradeTenColors)
    upgradeTenGradient.Parent.UIStroke.Color = Ink
    view.UpgradeTen = upgradeTen
    local canvas = view.Collect.CanvasSize
    view.Amount.Size = UDim2.fromOffset(canvas.Y * 0.78, canvas.X * 0.57)
    self:CreatePlate(view.Amount, CollectColors, UDim2.fromOffset(canvas.Y - 10, canvas.X - 10))
    view.Amount.TextColor3 = Color3.fromRGB(131, 255, 20)
    view.Amount.TextStrokeTransparency = 1
    local amountOutline = Instance.new("UIStroke")
    amountOutline.Color = Ink
    amountOutline.Thickness = 7
    amountOutline.LineJoinMode = Enum.LineJoinMode.Round
    amountOutline.Parent = view.Amount
    view.UpgradeButtons = {
        {Button = view.Upgrade, Gradient = upgradeGradient, Colors = UpgradeColors,
            PressedColors = PressedColors, Message = "C2S_UpgradeSlotSword"},
        {Button = upgradeTen, Gradient = upgradeTenGradient, Colors = UpgradeTenColors,
            PressedColors = PressedUpgradeTenColors, Message = "C2S_UpgradeSlotSwordTen"},
    }
    for index, upgrade in ipairs(view.UpgradeButtons) do
        local button = upgrade.Button
        table.insert(view.Connections, button:GetPropertyChangedSignal("GuiState"):Connect(function()
            local pressed = button.GuiState == Enum.GuiState.Press
            RefreshUpgradeColor(upgrade)
            if pressed then
                upgrade.Repeated = false
                upgrade.NextRepeatAt = os.clock() + UpgradeRepeatInterval
            else
                upgrade.NextRepeatAt = nil
            end
        end))
        table.insert(view.Connections, button.Activated:Connect(function()
            -- 长按已发过升级请求时，松手不再额外发一次。
            if not upgrade.Repeated and display:GetAttribute("OwnerUserId") == self:GetPlayerId() then
                FX.Network:SendMsgToServer(upgrade.Message, display:GetAttribute("SlotId"),
                    display:GetAttribute("PlacementId"))
            end
        end))
    end
    view.CollectArea = collect
    local anchor = Instance.new("Part")
    anchor.Name = "IncomeUIAnchor"
    -- 实际高度已经包含品质和体型增幅，压缩大剑增幅以免盖住相邻槽位。
    local scale = math.clamp((sword.Size.Y / 4) ^ 0.32, 1, 1.55)
    anchor.Size = Vector3.new(6.4 * scale, 3.7 * scale, 0.01)
    anchor.Anchored, anchor.CanCollide, anchor.CanTouch, anchor.CanQuery = true, false, false, false
    anchor.Transparency = 1
    anchor.CastShadow = false
    local halfHeight = (math.abs(sword.CFrame.RightVector.Y) * sword.Size.X
        + math.abs(sword.CFrame.UpVector.Y) * sword.Size.Y
        + math.abs(sword.CFrame.LookVector.Y) * sword.Size.Z) / 2
    local position = sword.Position + Vector3.new(0, halfHeight + 0.45 + anchor.Size.Y / 2, 0)
    local forward = Vector3.new(sign.CFrame.LookVector.X, 0, sign.CFrame.LookVector.Z).Unit
    anchor.CFrame = CFrame.lookAt(position, position + forward)
    view.IncomeGui, view.Income = self:CreateSurface(anchor, Enum.NormalId.Front, false)
    view.IncomeGui.LightInfluence = 0
    view.IncomeAnchor = anchor
    view.Sword, view.SwordOrigin, view.IncomeOrigin = sword, sword.CFrame, anchor.CFrame
    view.FloatStartedAt = os.clock()
    view.NextHopAt = view.FloatStartedAt + math.random(2, 8)
    -- 先登记界面再挂入展示容器，避免 ChildAdded 回调重复创建。
    anchor.Parent = display
    -- 从剑尖向上依次排收益、品质、剑名和可选变异，隐藏变异时其余三行不移位。
    local white = Color3.new(1, 1, 1)
    view.Mutation = self:CreateSignText(view.IncomeGui, "Mutation", UDim2.fromScale(0.02, 0.01),
        UDim2.fromScale(0.96, 0.18), white)
    view.MutationGradient = Instance.new("UIGradient")
    view.MutationGradient.Rotation = 90
    view.MutationGradient.Parent = view.Mutation
    view.WeaponName = self:CreateSignText(view.IncomeGui, "WeaponName", UDim2.fromScale(0.02, 0.21),
        UDim2.fromScale(0.96, 0.21), white)
    view.Rarity = self:CreateSignText(view.IncomeGui, "Rarity", UDim2.fromScale(0.02, 0.44),
        UDim2.fromScale(0.96, 0.19), white)
    view.RarityGradient = Instance.new("UIGradient")
    view.RarityGradient.Rotation = 90
    view.RarityGradient.Parent = view.Rarity
    view.Income.Name = "Income"
    view.Income.Position = UDim2.fromScale(0.5, 0.82)
    view.Income.Size = UDim2.fromScale(0.96, 0.32)
    local incomeGradient = Instance.new("UIGradient")
    incomeGradient.Rotation = 90
    incomeGradient.Color = ColorSequence.new(Color3.fromRGB(228, 255, 62), Color3.fromRGB(89, 255, 24))
    incomeGradient.Parent = view.Income
    -- 收益文字使用粗黑边，避免默认细描边在草地背景上丢失轮廓。
    view.Income.TextStrokeTransparency = 1
    local outline = Instance.new("UIStroke")
    outline.Name = "TextOutline"
    outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
    outline.Color = Color3.new(0, 0, 0)
    outline.Thickness = 6
    outline.LineJoinMode = Enum.LineJoinMode.Round
    outline.Parent = view.Income
    self:Render(display)
end

--- 按服务端属性更新牌面，只有主人可在远处看见并点击自己的升级牌。
--- @param display Model 正在刷新的槽位剑容器。
function Comp:Render(display)
    local view = self._views[display]
    if view and display:GetAttribute("CollectAll") then
        if view.Collect then
            local stored = display:GetAttribute("StoredMoney")
            local isOwner = display:GetAttribute("OwnerUserId") == self:GetPlayerId()
            local unlocked = self:GetFlag(_G.PlayerDataConfig.CollectAllIncomeUnlocked)
            view.Collect.Enabled = stored ~= nil and isOwner
            view.CollectTitle.Text = Text.Tr(TranslationTexts.CollectAll)
            view.DiamondIcon.Visible = not unlocked
            view.CollectPrice.Position = UDim2.fromScale(unlocked and 0.04 or 0.24, 0.47)
            view.CollectPrice.Size = UDim2.fromScale(unlocked and 0.92 or 0.71, 0.36)
            view.CollectPrice.Text = unlocked and Text.Tr(TranslationTexts.CollectAllUnlocked)
                or Text.Tr(TranslationTexts.BuyCollectAll, {value = GameUtility.NumberToText(CollectAllGoods.Price)})
            if stored ~= nil then
                view.Amount.Text = Text.Tr(TranslationTexts.Collected, {value = GameUtility.NumberToText(stored)})
            end
        end
        return
    end
    local level, income = display:GetAttribute("Level"), display:GetAttribute("Income")
    local price, stored = display:GetAttribute("UpgradePrice"), display:GetAttribute("StoredMoney")
    local upgradeTenPrice = display:GetAttribute("UpgradeTenPrice")
    -- 服务端按最多十级报价，连一级都不能升时没有报价，免费升级也受此限制。
    local hasUpgradeTarget = upgradeTenPrice ~= nil
    if not view or not view.IncomeGui then
        return
    end
    WeaponCommerce.Render(self, display, view.CommercePrompt)
    local ready = display:GetAttribute("HasSword") == true
        and level ~= nil and income ~= nil and price ~= nil and stored ~= nil
    view.Sign.Enabled, view.Collect.Enabled = ready, ready
    local quality = display:GetAttribute("Quality")
    local weapon = _G.GameConfig.WeaponData[quality]
    view.IncomeGui.Enabled = ready and weapon ~= nil
    local mutationId = display:GetAttribute("MutationId")
    -- 存钱数值频繁刷新，只有换剑、变异或切换语言才需要重绘标题。
    if ready and weapon and (quality ~= view.RenderedQuality or mutationId ~= view.RenderedMutation) then
        local rarity = WeaponRarity.Get(quality)
        local mutation = SwordRules.GetMutation(mutationId)
        view.Mutation.Visible = mutation ~= nil and mutation.MutationId ~= "Normal"
        if view.Mutation.Visible then
            view.Mutation.Text = Text.TrSource(mutation.MutationName)
            local colors = MutationColors[mutation.MutationId]
            view.MutationGradient.Enabled = colors ~= nil
            if colors then
                view.MutationGradient.Color = colors
            end
        end
        view.WeaponName.Text = Text.TrSource(weapon.Name)
        view.Rarity.Text = Text.Tr(TranslationTexts[rarity.Name])
        view.RarityGradient.Color = ColorSequence.new(rarity.Top, rarity.Top:Lerp(rarity.Bottom, 0.55))
        view.RenderedQuality, view.RenderedMutation = quality, mutationId
    end
    local isOwner = display:GetAttribute("OwnerUserId") == self:GetPlayerId()
    if isOwner and self:GetPlayerNode():GetAttribute("GMFreeUpgrades") == true then
        price, upgradeTenPrice = 0, 0
    end
    view.Sign.MaxDistance = isOwner and 0 or 80
    view.Sign.Active = isOwner and ready
    view.Upgrade.Active = isOwner
    view.Upgrade.Interactable = isOwner and ready
    view.UpgradeTen.Active = isOwner
    view.UpgradeTen.Visible = upgradeTenPrice ~= nil
    view.UpgradeTen.Interactable = isOwner and ready and upgradeTenPrice ~= nil
    local balance = self:GetNumber(_G.PlayerDataConfig.Money)
    for index, upgrade in ipairs(view.UpgradeButtons) do
        local cost = if upgrade.Button == view.Upgrade then price else upgradeTenPrice
        upgrade.CanUpgrade = upgrade.Button.Interactable and hasUpgradeTarget and balance >= cost
        RefreshUpgradeColor(upgrade)
    end
    if upgradeTenPrice ~= nil then
        view.UpgradeTen.Text = Text.Tr(TranslationTexts.UpgradeTen)
    end
    if ready then
        view.Income.Text = Text.Tr(TranslationTexts.IncomeValue, {value = GameUtility.NumberToText(income)})
        view.Price.Text = Text.Tr(TranslationTexts.Collected, {value = GameUtility.NumberToText(price)})
        view.Levels.Text = Text.Tr(TranslationTexts.Upgrade, {level = level})
        view.Amount.Text = Text.Tr(TranslationTexts.Collected, {value = GameUtility.NumberToText(stored)})
    end
end

--- 给引导提供真实单次升级按钮，避免把连升区域也框入遮罩。
--- @param display Model 槽位展示模型。
--- @return TextButton? 已允许交互的单次升级按钮。
function Comp:GetUpgradeButton(display)
    local view = self._views[display]
    local button = view and view.Upgrade
    return if button and button.Interactable and button.Visible then button else nil
end

--- 基地释放或流出时清理本地动画与界面，恢复展示武器的原位。
--- @param display Model 不再展示的槽位剑容器。
function Comp:RemoveDisplay(display)
    local view = self._views[display]
    if not view then
        return
    end
    for index, connection in ipairs(view.Connections) do
        connection:Disconnect()
    end
    if view.CommercePrompt then
        self._interactions:Unregister(view.CommercePrompt)
        view.CommercePrompt:Destroy()
    end
    if view.AnimationTarget then
        ModelAnimation.Stop(view.AnimationTarget)
    end
    if view.Slash then
        view.Slash:Destroy()
    end
    if view.Sword and view.Sword.Parent then
        view.Sword.CFrame = view.SwordOrigin
    end
    if view.IncomeGui then
        view.IncomeGui:Destroy()
        view.IncomeAnchor:Destroy()
        view.Sign:Destroy()
    end
    if view.Collect then
        view.Collect:Destroy()
    end
    self._views[display] = nil
end

--- 销毁本组件拥有的界面与连接，不接管玩家的其他 UI。
function Comp:Dtor()
    for prompt in pairs(self._prompts or {}) do
        self:RemoveSlotPrompt(prompt)
    end
    for display in pairs(self._views or {}) do
        self:RemoveDisplay(display)
    end
    if self._uiRoot then
        self._uiRoot:Destroy()
    end
    Comp.Super.Dtor(self)
end

return Comp
