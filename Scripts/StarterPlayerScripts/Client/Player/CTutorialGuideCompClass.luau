-- 项目引导读取服务端目标，显示任务、路线和首次抓矿的操作提示。
local CollectionService = game:GetService("CollectionService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local FX = _G.FX
local Loader = FX.Loader
local Text = FX.Text
local Fields = _G.PlayerDataConfig
local Tutorial = Loader:RequireShared("Scripts.Game.Shared.TutorialGuideConfig")
local Forge = Loader:RequireShared("Scripts.Game.Shared.ForgeSettings")
local Sword = Loader:RequireShared("Scripts.Game.Shared.SwordRules")
local Utility = Loader:RequireShared("Scripts.Game.Shared.GameUtility")
local Mining = Loader:RequireShared("Scripts.Game.Shared.MiningSettings")
local Workshop = Loader:RequireShared("Scripts.Game.Shared.UpgradeWorkshopRules")
local MoneyMultiplier = Loader:RequireShared("Scripts.Game.Shared.MoneyMultiplierRules")
local RideControls = Loader:RequireFromParent(script, "CMineRideControls")
local TextPrompt = Loader:RequireShared("Scripts.Framework.Client.FCTextPrompt")
local ActionButton = Loader:Require(script.Parent.Parent, "UI.CActionButton")
local TranslationTexts = Text.Define("Y2Tutorial", {
    BuyMultiplier = "Use {price} diamonds to buy the ×{rate} Money Multiplier!",
    Mine = "Hop in your minecart and go mining!",
    Board = "Hop in! The mine is just ahead.",
    Drive = "Drive forward to the first mine!",
    ForwardKeys = "W or ↑",
    ForwardButtons = "▲",
    JoystickHint = "Switch to joystick controls for your minecart in Settings (top right)!",
    ForwardJoystick = "Push the joystick forward.",
    Trap = "Bomb! Switch tracks!",
    SwitchKeys = "A/D or ←/→",
    SwitchButtons = "◀ / ▶",
    SwitchJoystick = "Move the joystick left or right.",
    ExitCart = "You made it! Hop out and head to the rocks.",
    Break = "Break this rock to see what's inside.",
    Pickup = "You found ore! Pick it up.",
    Retry = "No worries! Try another rock.",
    RecoverDrop = "There's your ore! Pick it back up.",
    StillCarrying = "You still have your ore! Take it back to the cart!",
    ToCart = "One is enough! Take it back to your cart.",
    Reboard = "Hop back in with your ore.",
    BoardAndReturn = "Tap Home to ride your cart back automatically.",
    Return = "Tap Auto Return. You'll go home when the cart arrives!",
    ReturnAgain = "Ore secured! Tap Auto Return.",
    Carry = "A few more steps! Carry the ore into camp.",
    BagFull = "You still have your ore! Make room in your backpack.",
    BackToMine = "Head back to the rocks. One ore is enough to forge a weapon!",
    CollectOre = "Head back to the rocks and collect ore for the furnace!",
    ExitAfterGate = "You can hop out here and mine some ore.",
    Strength = "Want to reach the next mine? Tap Upgrade!",
    StrengthRow = "Upgrade Minecart Strength once.",
    FreeEntry = "Your first minecart upgrade is free! Tap Upgrade.",
    FreeStrength = "Tap Minecart Strength for a free upgrade!",
    Discount = "With your starter discount, Minecart Strength costs just ${price}!",
    GateUpgrade = "Remember that gate? Tap Upgrade to boost your minecart!",
    GateReady = "You're strong enough now! Go break through that gate!",
    Smelt = "Put your ore in the furnace to make a mold.",
    HomeSmelt = "You're home! Put your ore in the furnace to make a mold.",
    SmeltPending = "Your mold is ready! Make room in your backpack.",
    ClaimMold = "Your mold is ready! Tap to claim.",
    HugeMold = "Great timing! Claim your huge mold!",
    Forge = "Take your mold to the workbench while it's hot!",
    NormalForge = "Your mold is ready! Forge a weapon at the workbench.",
    Strike = "Tap Strike to forge your first weapon!",
    Finish = "It's taking shape! Tap Finish Sword.",
    ForgePending = "Your weapon is ready! Make room in your backpack.",
    LeaveEmpty = "Leave the workbench to try again.",
    ForgeEntry = "Tap Upgrade to level up your forge and make higher-quality weapons!",
    ForgeRow = "Upgrade your forge to Level 2 for free!",
    StrengthShort = "Save ${short} more to upgrade your minecart.",
    EquipOre = "Equip your ore, then put it in the furnace.",
    EquipMold = "Equip your mold, then take it to the workbench.",
    EquipWeapon = "Equip your forged weapon first.",
    ForgeLeave = "Take your new weapon and leave the workbench.",
    Pending = "Return to the workbench to finish your weapon.",
    Place = "Hold E for 0.5 seconds to display your new weapon here.",
    RestartIncome = "Hold E for 0.5 seconds to display a weapon and start earning cash.",
    Replace = "Equip your new weapon, then hold E for 0.5 seconds to replace this one.",
    PlacePrompt = "Hold the prompt for 0.5 seconds to display your weapon here.",
    ReplacePrompt = "Equip your new weapon, then hold the prompt for 0.5 seconds to replace this one.",
    MakeRoom = "Make room in your backpack before putting a weapon away.",
    NoSlot = "Unlock a weapon before putting it away.",
    Upgrade = "Use your earnings to upgrade a weapon and earn more every second!",
    UpgradeSign = "👆 Tap the green sign to upgrade your weapon!",
    UpgradeShort = "Your weapon is earning cash. Save ${short} more to upgrade!",
    Earning = "You have enough cash including unclaimed earnings.",
    SaveForSlot = "Save ${short} more to display another weapon!",
    Unlock = "Unlock this slot for your next weapon.",
    FirstWeapon = "From ore to blade, you forged your first weapon!",
    FirstUpgrade = "This weapon earns more every second now!",
    IncomeChange = "Your weapon went from ${before}/s to ${after}/s!",
    SlotUnlocked = "Your next weapon has a spot waiting for it!",
    KeepForging = "Minecart upgraded! Where will you go next?",
    FirstRoundComplete = "Congratulations on completing the tutorial! I can't wait to see you forge the strongest weapon!",
    Hide = "Hide tips",
    Show = "Show tips",
})
local Guide = FX.Class("CTutorialGuideCompClass", "FCTutorialGuideCompClass")
local Yellow = Color3.fromRGB(255, 215, 60)
local HandSize = 55
local HandBobDistance = 8
local HandBobPeriod = 0.8
local HandTipOffset = Vector2.new(-0.15, -0.43) * HandSize
local MilestoneTexts = {
    IncomeChange = TranslationTexts.IncomeChange,
    GateReady = TranslationTexts.GateReady,
    ["6"] = TranslationTexts.FirstWeapon,
    ["9"] = TranslationTexts.FirstUpgrade,
    Unlock = TranslationTexts.SlotUnlocked,
    ["11"] = TranslationTexts.KeepForging,
}

--- 共享引导约定。
--- @return table 项目引导配置。
function Guide:GetGuideConfig()
    return Tutorial
end

--- 读取同步的当前目标，持久进度由服务端保存。
--- @return table 引导同步字段。
function Guide:GetGuideStorage()
    return Fields.Guide
end

--- 返回玩家组件协作名。
--- @return string 引导组件名。
function Guide:GetCompName()
    return "CTutorialGuideComp"
end

--- 黄色引导文字顶对齐，避免不同设备的文本框高度影响导航栏下方的间距。
function Guide:OnReady()
    local playerGui = Loader:Here(self:GetPlayerNode(), "PlayerGui", math.huge)
    local commonUI = self:RequireComponent("CCommonUICompClass")
    self._instructionGui, self._instruction = TextPrompt.CreateInstruction(self, playerGui, commonUI.Tips)
    self._instruction.TextYAlignment = Enum.TextYAlignment.Top
    self._instruction.Visible = false
    local textLimit = self._instruction:FindFirstChildOfClass("UITextSizeConstraint")
    --- 框架重排时会重设大小屏字号上限，键鼠模式下分别放大约 19%，长句仍能自动缩小。
    local function UpdateInstructionSize()
        local desktop = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
        local small = textLimit.MaxTextSize <= 19
        local maximum = if small then (desktop and 19 or 16) else (desktop and 38 or 32)
        if textLimit.MaxTextSize ~= maximum then
            textLimit.MaxTextSize = maximum
        end
    end
    self:TrackConnection(textLimit:GetPropertyChangedSignal("MaxTextSize"):Connect(UpdateInstructionSize))
    self:TrackConnection(UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(UpdateInstructionSize))
    UpdateInstructionSize()
    self._instructionPadding = Instance.new("UIPadding")
    self._instructionPadding.Parent = self._instruction
    local gui = Instance.new("ScreenGui")
    gui.Name = "TutorialHint"
    gui.DisplayOrder = 40
    gui.ResetOnSpawn = false
    gui.Parent = playerGui
    self._gui = gui
    local topNav = Loader:Here(playerGui, "Main.HUD.TopNav")
    local mine = Loader:Here(topNav, "Mine")
    local shop = Loader:Here(topNav, "Shop")
    local toggleX = shop.Position.X.Offset + shop.Size.X.Offset + 12
    local toggleWidth = 132
    self._toggleNav = topNav
    self._toggleNavSize = topNav.Size
    self._toggleNavExpandedSize = UDim2.new(topNav.Size.X.Scale, toggleX + toggleWidth, topNav.Size.Y.Scale, topNav.Size.Y.Offset)
    self._toggleNavPosition = UDim2.fromOffset(toggleX, mine.Position.Y.Offset)
    self._toggleNavButtonSize = UDim2.fromOffset(toggleWidth, mine.Size.Y.Offset)

    local toggle = Instance.new("TextButton")
    toggle.Name = "TutorialToggle"
    toggle.Visible = false
    toggle.Text = ""
    toggle.Position = self._toggleNavPosition
    toggle.Size = self._toggleNavButtonSize
    toggle.ZIndex = mine.ZIndex
    toggle.BackgroundColor3 = Color3.new(1, 1, 1)
    toggle.BorderSizePixel = 0
    mine.Corner:Clone().Parent = toggle
    mine.Outline:Clone().Parent = toggle
    local gradient = Instance.new("UIGradient")
    gradient.Rotation = 90
    gradient.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(177, 133, 255)),
        ColorSequenceKeypoint.new(0.16, Color3.fromRGB(143, 94, 234)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(82, 48, 171)),
    })
    gradient.Parent = toggle

    local caption = Instance.new("TextLabel")
    caption.Name = "TutorialToggleCaption"
    caption.AutoLocalize = false
    caption.Text = ""
    caption.BackgroundTransparency = 1
    caption.Size = UDim2.fromScale(1, 1)
    caption.ZIndex = toggle.ZIndex + 1
    caption.TextColor3 = Color3.new(1, 1, 1)
    caption.TextStrokeColor3 = Color3.fromRGB(25, 15, 53)
    caption.TextStrokeTransparency = 0.25
    caption.FontFace = mine.FontFace
    caption.TextScaled = true
    local padding = Instance.new("UIPadding")
    padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
    padding.Parent = caption
    local textSize = Instance.new("UITextSizeConstraint")
    textSize.MaxTextSize = 22
    textSize.Parent = caption
    caption.Parent = toggle
    self._toggleCaption = caption
    toggle.Parent = topNav
    self._toggle = toggle
    self:TrackConnection(toggle.Activated:Connect(function()
        local target = self._guideTarget
        if target and target.step then
            FX.Network:SendMsgToServer("C2S_TutorialHint", target.type == "Hidden" and "Show" or "Hide", target.step)
        end
    end))
    local highlight = Instance.new("Highlight")
    highlight.FillTransparency = 0.82
    highlight.OutlineColor = Yellow
    highlight.FillColor = Yellow
    highlight.Parent = gui
    self._highlight = highlight
    -- 与矿石刷新扫光错开，两个提示同时出现时各占一行。
    self._noticeArea, self._notice, self._noticeEffect =
        commonUI:CreateBottomNotice(self, "TutorialMilestoneNotice", 80, 64)
    self._pendingMilestones = {}
    if not self:GetTable(Fields.Settings).mineRideHintCompleted then
        --- 只响应第一次按下触屏前进键，独立显示以免打断黄色引导。
        self:SubscribeEvent("MineRideTouchForward", function()
            self:UnsubscribeEvent("MineRideTouchForward")
            self._rideHintArea, self._rideHint, self._rideHintEffect =
                commonUI:CreateBottomNotice(self, "MineRideJoystickHint", 0, 64)
            TextPrompt.SetReminderText(self._rideHint, self._rideHintEffect, Text.Tr(TranslationTexts.JoystickHint), false)
            self._rideHintUntil = os.clock() + 6
        end)
    end
    self._instructionOrder = self._instructionGui.DisplayOrder
    self:CreateActionFocus(playerGui)
    self._actionFocusDisplayOrder = self._actionFocusGui.DisplayOrder
    FX.Network:RegServerMsgCallback("S2C_TutorialMilestone", self.QueueMilestone, self)
    self:TrackConnection(_G.FC.Localization.Changed:Connect(function()
        if self._rideHintUntil then
            self._rideHint.Text = Text.Tr(TranslationTexts.JoystickHint)
        end
        if self._notice.Visible then
            self._notice.Text = Text.Tr(self._noticeText, self._noticeParams)
        end
    end))
    Guide.Super.OnReady(self)
    self:OnGuideDataChanged(self:GetTable(Fields.Guide))
    local elapsed = 0
    --- 驾驶提醒独立避让底部控件，完整展示后回执；教学里程碑按原队列刷新。
    --- @param dt number 距上帧的秒数。
    self:TrackConnection(RunService.Heartbeat:Connect(function(dt)
        local blocked = self:IsBlockedByPopup(self._guideTarget)
        local character = self:GetPlayerCharacter()
        local human = character and character:FindFirstChildOfClass("Humanoid")
        local seat = human and human.SeatPart
        local danger = human and (Mining.IsKnockedDown(human) or human:GetAttribute("GuardZone")
            or seat and (seat:GetAttribute("MineBomb") or seat:GetAttribute("MineBombHit")))
        if self._rideHintUntil then
            self._rideHint.Position = UDim2.new(0.5, 0, 1, -commonUI:GetBottomNoticeOffset())
            if os.clock() >= self._rideHintUntil then
                self._rideHint.Visible = false
                self._rideHintUntil = nil
                FX.Network:SendMsgToServer("C2S_MineRideHintSeen")
            end
        end
        self._noticeArea.Visible = not blocked and not danger
        if (blocked or danger) and self._notice.Visible then
            self._noticeUntil += dt
        end
        if self._congratulationsLeft and self._guideTarget and self._guideTarget.type == "Complete"
            and self._instruction.Visible and self._instructionGui.Enabled and not blocked and not danger then
            self._congratulationsLeft = math.max(0, self._congratulationsLeft - dt)
        end
        elapsed += dt
        if elapsed >= 0.15 then
            elapsed = 0
            -- 升级操作借用现有彩色提示行，离开该步骤后继续展示里程碑。
            local upgrading = self._guideTarget and self._guideTarget.type == "Upgrade"
                and self._instruction.Visible and human and human.Health > 0 and not seat
            if upgrading and not blocked and not danger then
                if not self._notice.Visible or self._noticeText ~= TranslationTexts.UpgradeSign then
                    self._noticeText, self._noticeParams = TranslationTexts.UpgradeSign, nil
                    self._noticeUntil = math.huge
                    TextPrompt.SetReminderText(self._notice, self._noticeEffect, Text.Tr(self._noticeText), false)
                end
            elseif self._notice.Visible and (self._noticeText == TranslationTexts.UpgradeSign or os.clock() >= self._noticeUntil) then
                self._notice.Visible = false
            end
            if not blocked and not danger and not self._notice.Visible then
                local nextMilestone = table.remove(self._pendingMilestones, 1)
                if nextMilestone then
                    self._noticeText = MilestoneTexts[nextMilestone.step]
                    self._noticeParams = nextMilestone.params
                    self._noticeUntil = os.clock() + 3
                    TextPrompt.SetReminderText(self._notice, self._noticeEffect,
                        Text.Tr(self._noticeText, self._noticeParams), false)
                end
            end
            self:Refresh()
        end
    end))
    self:Refresh()
end

--- 创建遮罩和带黑色描边的黄色手指，不拦截操作按钮的输入。
--- @param playerGui PlayerGui 本地玩家的界面容器。
function Guide:CreateActionFocus(playerGui)
    local screen = Instance.new("ScreenGui")
    screen.Name = "TutorialActionFocus"
    screen.DisplayOrder = 100
    screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    screen.ScreenInsets = Enum.ScreenInsets.None
    screen.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
    screen.ResetOnSpawn = false
    screen.Enabled = false
    screen.Parent = playerGui
    self._actionFocusGui = screen
    local canvas = Instance.new("Frame")
    canvas.Name = "MaskCanvas"
    canvas.Size = UDim2.fromScale(1, 1)
    canvas.BackgroundTransparency = 1
    canvas.BorderSizePixel = 0
    canvas.Active = false
    canvas.Interactable = false
    canvas.Parent = screen
    self._actionCanvas = canvas
    local mask = Instance.new("Frame")
    mask.Name = "Spotlight"
    mask.Size = UDim2.fromScale(1, 1)
    mask.BackgroundTransparency = 1
    mask.Parent = canvas
    self._actionMask = mask
    self._actionShades = {}
    for index, name in ipairs({"Top", "Bottom", "Left", "Right"}) do
        local shade = Instance.new("Frame")
        shade.Name = name
        shade.BackgroundColor3 = Color3.new(0, 0, 0)
        shade.BackgroundTransparency = 0.38
        shade.BorderSizePixel = 0
        shade.Active = false
        shade.Parent = mask
        self._actionShades[index] = shade
    end
    local outline = Instance.new("Frame")
    outline.Name = "FocusOutline"
    outline.BackgroundTransparency = 1
    outline.Active = false
    outline.ZIndex = 2
    outline.Parent = mask
    local stroke = Instance.new("UIStroke")
    stroke.Color, stroke.Thickness = Yellow, 3
    stroke.Parent = outline
    self._actionOutline = outline
    local arrow = Instance.new("Frame")
    arrow.Name = "ActionArrow"
    arrow.AnchorPoint = Vector2.new(0.5, 0.5)
    arrow.Size = UDim2.fromOffset(HandSize, HandSize)
    arrow.BackgroundTransparency = 1
    arrow.ZIndex = 3
    arrow.Parent = canvas
    self._actionArrow = arrow

    local hand = Instance.new("ImageLabel")
    hand.Name = "Hand"
    hand.Size = UDim2.fromScale(1, 1)
    hand.BackgroundTransparency = 1
    hand.Image = "rbxassetid://6018832212"
    hand.ImageColor3 = Yellow
    hand.ScaleType = Enum.ScaleType.Fit
    hand.ZIndex = 2
    hand.Parent = arrow

    -- 用原图的透明轮廓描边，让描边和手指一起转动。
    for x = -1, 1 do
        for y = -1, 1 do
            if x ~= 0 or y ~= 0 then
                local edge = hand:Clone()
                edge.Name = "HandOutline"
                edge.Position = UDim2.fromOffset(x * 2, y * 2)
                edge.ImageColor3 = Color3.new(0, 0, 0)
                edge.ZIndex = 1
                edge.Parent = arrow
            end
        end
    end

    local shownPrompts = {}
    self._shownPrompts = shownPrompts
    self:TrackConnection(ProximityPromptService.PromptShown:Connect(function(prompt)
        shownPrompts[prompt] = true
    end))
    self:TrackConnection(ProximityPromptService.PromptHidden:Connect(function(prompt)
        shownPrompts[prompt] = nil
    end))
    local commonUI = self:RequireComponent("CCommonUICompClass")
    --- 回家引导按手指最远位置预留空间，避免文字跟随动画上下抖动。
    self:TrackConnection(RunService.RenderStepped:Connect(function()
        self:UpdateActionFocus()
        if self._instructionGui.Enabled and self._instruction.Visible then
            local nav = self._toggleNav
            local bottom = nav.AbsolutePosition.Y + nav.AbsoluteSize.Y
            local button = self._focusButton
            if self._actionFocusGui.Enabled and self._actionArrow.Visible and button and button.Parent == nav then
                local handReach = HandTipOffset.Magnitude + HandBobDistance + HandSize / math.sqrt(2)
                bottom = math.max(bottom, button.AbsolutePosition.Y + button.AbsoluteSize.Y + handReach)
            end
            commonUI:UpdateTipPosition(self._instruction.AbsoluteSize.Y, bottom)
        end
        self:UpdateInstructionPadding()
    end))
end

--- 仅在说明与右上角道具窗相交时缩进右侧，沿用已有字号和自动换行。
function Guide:UpdateInstructionPadding()
    local instruction = self._instruction
    local padding = 0
    if self._instructionGui.Enabled and instruction.Visible and instruction.AbsoluteSize.X > 0 then
        local mainUI = self:GetComponent("CMainUIComp")
        local description = mainUI and mainUI:GetVisibleItemDescription()
        if description then
            local textMin = instruction.AbsolutePosition
            local textMax = textMin + instruction.AbsoluteSize
            local cardMin = description.AbsolutePosition
            local cardMax = cardMin + description.AbsoluteSize
            if textMin.Y < cardMax.Y and textMax.Y > cardMin.Y and textMin.X < cardMax.X then
                padding = math.clamp((textMax.X - cardMin.X + 12) / instruction.AbsoluteSize.X, 0, 1)
            end
        end
    end
    local right = UDim.new(padding, 0)
    if self._instructionPadding.PaddingRight ~= right then
        self._instructionPadding.PaddingRight = right
    end
end

--- 首轮步骤和首次解锁允许聚焦高亮，屏幕遮罩由当前操作决定。
--- @param target table 服务端同步的当前引导目标。
--- @return boolean 是否需要压暗目标四周。
function Guide:UsesActionMask(target)
    local kind = target.type
    return kind == "Strength" or kind == "ForgeUpgrade" or target.firstUnlock == true
        or (target.step ~= nil and target.step <= 4 and (kind == "Smelt" or kind == "Forge"
            or kind == "Pending" or kind == "Place" or kind == "Replace"))
end

--- 按地板局部范围判断是否在本人基地，支持旋转基地。
--- @param root BasePart 存活角色根部。
--- @return boolean 玩家是否位于本人基地的一层地板上方。
function Guide:IsInsideBase(root)
    local baseId = self:GetNumber(Fields.BaseId)
    local floor = Loader:FindFromWorkspace("BlockMeshs.bases.base" .. baseId .. ".BaseLower.Architecture.LowerFloor")
    if not floor then
        return false
    end
    local offset = floor.CFrame:PointToObjectSpace(root.Position)
    local half = floor.Size / 2
    return math.abs(offset.X) <= half.X and math.abs(offset.Z) <= half.Z
        and offset.Y >= 0 and offset.Y <= half.Y + 8
end

--- 四片遮罩共用高亮区域的像素边界，画布外缘按比例贴合视口。
--- @param position Vector2 相对遮罩画布的左上角。
--- @param size Vector2 目标的屏幕尺寸。
function Guide:ShowActionFocus(position, size)
    local viewport = self._actionCanvas.AbsoluteSize
    local padding = Vector2.one * math.clamp(math.min(viewport.X, viewport.Y) * 0.012, 5, 12)
    local low = (position - padding):Max(Vector2.zero):Min(viewport)
    local high = (position + size + padding):Max(low):Min(viewport)
    local left, top = math.round(low.X), math.round(low.Y)
    local right, bottom = math.round(high.X), math.round(high.Y)
    local shades = self._actionShades
    shades[1].Position = UDim2.fromOffset(0, 0)
    shades[1].Size = UDim2.new(1, 0, 0, top)
    shades[2].Position = UDim2.fromOffset(0, bottom)
    shades[2].Size = UDim2.new(1, 0, 1, -bottom)
    shades[3].Position = UDim2.fromOffset(0, top)
    shades[3].Size = UDim2.fromOffset(left, bottom - top)
    shades[4].Position = UDim2.fromOffset(right, top)
    shades[4].Size = UDim2.new(1, -right, 0, bottom - top)
    self._actionOutline.Position = UDim2.fromOffset(left, top)
    self._actionOutline.Size = UDim2.fromOffset(right - left, bottom - top)
end

--- 让指尖沿朝向轻轻往返，靠近屏幕边缘时为动作留出空间。
--- @param position Vector2 目标左上角在提示层内的位置。
--- @param size Vector2 目标在提示层中的尺寸。
function Guide:ShowActionArrow(position, size)
    local viewport = self._actionCanvas.AbsoluteSize
    local low = position:Max(Vector2.zero):Min(viewport)
    local high = (position + size):Max(low):Min(viewport)
    local margin = HandSize / 2 + 2 + HandBobDistance
    local below = low.Y < margin + HandTipOffset.Magnitude and viewport.Y - high.Y > low.Y
    local tip = Vector2.new((low.X + high.X) / 2, if below then high.Y else low.Y)
    local centerX = math.clamp(tip.X, margin, math.max(margin, viewport.X - margin))
    local aim = Vector2.new(tip.X - centerX, if below then -HandTipOffset.Magnitude else HandTipOffset.Magnitude)
    local phase = os.clock() % HandBobPeriod / HandBobPeriod
    local retreat = HandBobDistance * (1 - math.cos(phase * 2 * math.pi)) / 2
    local center = tip - aim.Unit * (HandTipOffset.Magnitude + retreat)
    self._actionArrow.Position = UDim2.fromOffset(center.X, center.Y)
    self._actionArrow.Rotation = math.deg(math.atan2(aim.Y, aim.X) - math.atan2(HandTipOffset.Y, HandTipOffset.X))
end

--- 投影引擎当前显示的目标工位或槽位提示。
--- @param root BasePart 存活角色的根部。
--- @param target Instance 已选定的交互锚点。
--- @return Vector2? 原生提示在视口中的中心。
function Guide:FindPromptFocus(root, target)
    local camera = workspace.CurrentCamera
    if not camera then
        return nil
    end
    local closest, position = math.huge, nil
    for prompt in pairs(self._shownPrompts) do
        local anchor = prompt.Parent
        if anchor and anchor == target and prompt.Enabled then
            local worldPosition = if anchor:IsA("Attachment") then anchor.WorldPosition else anchor:GetPivot().Position
            local distance = (root.Position - worldPosition).Magnitude
            if distance < closest and distance <= prompt.MaxActivationDistance then
                local point, onScreen = camera:WorldToViewportPoint(worldPosition)
                if onScreen then
                    closest = distance
                    position = Vector2.new(point.X, point.Y) + prompt.UIOffset
                end
            end
        end
    end
    return position
end

--- 熔炼时仅开放可操作的领取结果。工坊和首档倍率教学只放行对应弹窗。
--- @param target table? 服务端同步的当前引导目标。
--- @return boolean 当前引导是否被无关弹窗挡住。
function Guide:IsBlockedByPopup(target)
    local playerGui = self._gui.Parent
    local smelt = playerGui:FindFirstChild("SmeltTiming")
    local collection = playerGui:FindFirstChild("CollectionUI")
    if collection and collection.Enabled then
        return true
    end
    local allowedPopup = if target and (target.type == "ForgeUpgrade" or target.type == "Strength" or target.type == "Complete")
        then "UpgradeWorkshopUI" else nil
    if target and target.type == "BuyMultiplier" then
        local popup = playerGui:FindFirstChild("ShopPurchaseUI")
        if popup and popup.Enabled then
            local purchase = self:RequireComponent("CMoneyMultiplierUICompClass")
            if purchase.Config.itemId ~= "0" or purchase.State.status ~= "Ready" then
                return true
            end
            allowedPopup = "ShopPurchaseUI"
        end
    end
    if smelt and smelt.Enabled then
        local claim = Loader:Find(smelt, "ResultDock.Claim")
        return not (claim and claim.Visible and claim.Interactable and claim.Parent.Visible)
            or ActionButton.IsBlockedByPopup(playerGui)
    end
    return ActionButton.IsBlockedByPopup(playerGui, allowedPopup)
end

--- 将 Front 面上的单次按钮四角投影到全屏遮罩，随视角和屏幕尺寸更新。
--- @param sign BasePart 升级牌正面锚点。
--- @return Vector2? 屏幕包围框左上角。
--- @return Vector2? 屏幕包围框尺寸。
function Guide:GetUpgradeFocus(sign)
    local camera = workspace.CurrentCamera
    local button = self:RequireComponent("CSlotSwordComp"):GetUpgradeButton(sign.Parent)
    if not camera or not button then
        return
    end
    local face = sign.CFrame * CFrame.new(0, 0, -sign.Size.Z / 2)
    if (camera.CFrame.Position - face.Position):Dot(face.LookVector) <= 0 then
        return
    end
    local canvas = button.Parent.CanvasSize
    local low, high = camera.ViewportSize, Vector2.zero
    for x = 0, 1 do
        for y = 0, 1 do
            local uv = (button.AbsolutePosition + button.AbsoluteSize * Vector2.new(x, y)) / canvas
            local world = face:PointToWorldSpace(Vector3.new((0.5 - uv.X) * sign.Size.X, (0.5 - uv.Y) * sign.Size.Y, 0))
            local point = camera:WorldToViewportPoint(world)
            if point.Z <= 0 then
                return
            end
            local pixel = Vector2.new(point.X, point.Y)
            low, high = low:Min(pixel), high:Max(pixel)
        end
    end
    local center = (low + high) / 2
    if high.X > low.X and high.Y > low.Y and center.X > 0 and center.Y > 0
        and center.X < camera.ViewportSize.X and center.Y < camera.ViewportSize.Y then
        return low, high - low
    end
end

--- 无关弹窗打开时收起引导和遮罩，底部里程碑提示不打断操作。
function Guide:UpdateActionFocus()
    local target = self._guideTarget
    if self:IsBlockedByPopup(target) then
        self._instructionGui.Enabled = false
        self._highlight.Adornee = nil
        self:HideGuideArrow()
        self._actionFocusGui.Enabled = false
        return
    end
    self._actionFocusGui.DisplayOrder = if self._instructionGui.DisplayOrder > self._instructionOrder
        then self._instructionGui.DisplayOrder else self._actionFocusDisplayOrder
    local character = self:GetPlayerCharacter()
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = humanoid and humanoid.Health > 0 and humanoid.RootPart
    self._instructionGui.Enabled = true
    if not root or not target then
        self._actionFocusGui.Enabled = false
        return
    end

    local center
    local button = self._focusGuideTarget == target and self._focusButton
    local workshop = target.type == "Strength" or target.type == "ForgeUpgrade"
    if workshop and not self:RequireComponent("CUpgradeWorkshopUICompClass"):CanGuideUpgrade(target) then
        self._instruction.Visible = false
        self._actionFocusGui.Enabled = false
        return
    end
    local kind = target.type
    -- 首次带矿回家时聚焦按钮，关卡受阻后的返程仍只显示手指。
    local firstReturn = kind == "Mine" and button and target.firstReturn
        and not self:GetPlayerNode():GetAttribute("TutorialGateLevel")
    local maskButton = kind == "BuyMultiplier" or workshop or kind == "Upgrade" or firstReturn == true
    local useMask = maskButton or (not button and self:UsesActionMask(target))
    local position, size
    if not button and self._focusGuideTarget == target then
        local anchor = self._focusWorldTarget
        if anchor and anchor:IsDescendantOf(workspace) then
            if kind == "Upgrade" then
                -- 升级按钮在远处仍可交互，聚焦只取决于按钮的屏幕投影。
                position, size = self:GetUpgradeFocus(anchor)
            elseif not useMask then
                local camera = workspace.CurrentCamera
                local position = anchor:GetPivot().Position
                local inRange = (root.Position - position).Magnitude <= self._focusWorldDistance
                if camera and inRange then
                    local point, onScreen = camera:WorldToViewportPoint(position)
                    if onScreen then
                        center = Vector2.new(point.X, point.Y)
                    end
                end
            else
                center = self:FindPromptFocus(root, anchor)
            end
        end
    end
    if button and button.Visible and button.AbsoluteSize.X > 0
        and (not button:IsA("GuiButton") or button.Interactable) then
        position = button.AbsolutePosition - self._actionCanvas.AbsolutePosition
        size = button.AbsoluteSize
    elseif center then
        size = if useMask then Vector2.new(218, 116) else Vector2.zero
        position = center - size / 2
    end
    if not position then
        self._actionFocusGui.Enabled = false
        return
    end
    self._actionMask.Visible = useMask
    local showHand = not useMask or maskButton
    self._actionArrow.Visible = showHand
    if useMask then
        self:ShowActionFocus(position, size)
    end
    if showHand then
        self:ShowActionArrow(position, size)
    end
    self._actionFocusGui.Enabled = true
end

--- 将服务端确认的提示排队，弹窗关闭后按达成顺序显示。
--- @param step string 服务端已达成的里程碑。
--- @param before number? 同一把武器的升级前秒收益。
--- @param after number? 同一把武器的升级后秒收益。
function Guide:QueueMilestone(step, before, after)
    local target = self._guideTarget
    if target and target.type == "Hidden" then
        return
    end
    -- 仅本次完成消息启动计时，重登同步 Complete 或重复消息都不会重播。
    if step == "FirstRoundComplete" or step == "11" or step == "GateReady" then
        if self._congratulationsLeft then
            return
        end
        self._congratulationsLeft = 4
    end
    if not MilestoneTexts[step] then
        return
    end
    local params
    if step == "9" and before and after and after > before then
        local from, to = Utility.NumberToText(before), Utility.NumberToText(after)
        if from ~= to then
            step, params = "IncomeChange", {before = from, after = to}
        end
    end
    table.insert(self._pendingMilestones, {step = step, params = params})
end

--- 引导重开时清理上一轮的提示队列和步骤回执，再交给框架切换目标。
--- @param guideData table 服务端同步的引导数据。
function Guide:OnGuideDataChanged(guideData)
    local revision = guideData and guideData.revision
    if revision ~= self._guideRevision then
        self._guideRevision = revision
        self._congratulationsLeft = nil
        self._shownStep, self._lastLaunches, self._recoveryUntil = nil, nil, nil
        self._notice.Visible = false
        table.clear(self._pendingMilestones)
    end
    Guide.Super.OnGuideDataChanged(self, guideData)
end

--- 接到目标后更新表现；玩家隐藏引导时同时清掉扫光提示。
--- @param target table 服务器目标。
function Guide:OnEnterGuide(target)
    if target.type == "Hidden" then
        self._notice.Visible = false
        table.clear(self._pendingMilestones)
    end
    self:Refresh()
end

--- 目标退出后释放世界箭头，后续目标由刷新接管。
--- @param target table 框架传入的上一目标。
function Guide:OnExitGuide(target)
    self._highlight.Adornee = nil
    if self._noticeText == TranslationTexts.UpgradeSign then
        self._notice.Visible = false
    end
    if target.type ~= "Hidden" then
        self:HideGuideArrow()
    end
end

--- 按归属和编号寻找具体槽位的展示或原生交互提示。
--- @param tag string 现有业务使用的实例标记。
--- @param slot number 目标槽位。
--- @return Instance? 当前已复制的目标。
function Guide:FindOwned(tag, slot)
    for index, node in ipairs(CollectionService:GetTagged(tag)) do
        if node:IsDescendantOf(workspace) and node:GetAttribute("OwnerUserId") == self:GetPlayerId()
            and node:GetAttribute("SlotId") == slot then
            return node
        end
    end
    return nil
end

--- 使用当前基地对应的工位和槽位作为世界引导目标。
--- @param target table 服务端允许展示的目标。
--- @return Instance? 世界目标。
--- @return number? 触发高亮的距离。
--- @return Instance? 可见的高亮模型（交互锚点透明时使用）。
function Guide:FindWorldTarget(target)
    local kind, slot = target.type, target.slot
    local baseId = self:GetNumber(Fields.BaseId)
    if kind == "Carry" then
        return Loader:FindFromWorkspace("BlockMeshs.bases.base" .. baseId .. ".BaseLower.Architecture.LowerFloor"), 9
    elseif kind == "Smelt" or kind == "SmeltPending" or kind == "Forge" or kind == "Pending" then
        if target.inForge then
            return nil
        end
        local workshop = Forge.FindPersonalWorkshop(baseId)
        local part = (kind == "Smelt" or kind == "SmeltPending") and Forge.PersonalFurnacePart or Forge.PersonalForgePart
        return workshop and Loader:Find(workshop, part), Forge.PersonalInteractDistance
    elseif kind == "Upgrade" then
        local display = self:FindOwned("SlotSwordDisplay", slot)
        return display and Loader:Find(display, "UpgradeSign"), 7
    elseif kind == "Place" or kind == "Replace" or kind == "Unlock" then
        local prompt = slot and self:FindOwned(kind == "Unlock" and "BaseUpgradePrompt" or "BaseWeaponPrompt", slot)
        if prompt then
            for index, model in ipairs(CollectionService:GetTagged("BaseDisplaySlot")) do
                if model:GetAttribute("BaseId") == baseId and model:GetAttribute("SlotId") == slot
                    and model:IsDescendantOf(workspace) then
                    return prompt.Parent, prompt.MaxActivationDistance, model
                end
            end
            return prompt.Parent, prompt.MaxActivationDistance
        end
    end
    return nil
end

--- 先指 HUD 的升级入口，工坊打开后指向指定行。
--- @param row string 工坊行名前缀。
--- @return GuiObject? 目标按钮。
--- @return boolean? 是否已进入工坊。
function Guide:FindWorkshopButton(row)
    local screen = self._gui.Parent:FindFirstChild("UpgradeWorkshopUI")
    local popup = screen and screen:FindFirstChild("PopupPanelImg")
    if screen and screen.Enabled and popup and popup.Visible then
        return Loader:Find(popup, row .. "RowImg.UpgradeBtn"), true
    end
    return Loader:Find(self._gui.Parent, "Main.HUD.SideNav.Upgrade")
end

--- 用未缩写的差额决定动作，只在显示时格式化。
--- @param target table 服务端当前目标。
--- @return string 已本地化的引导文字。
function Guide:Format(target)
    local key = target.equip or target.type
    local short = target.short or 0
    if key == "Earning" and short > 0 then
        key = if target.step == 7 then "StrengthShort" elseif target.step == 8 then "SaveForSlot" else "UpgradeShort"
    elseif key == "Smelt" and target.home then
        key = "HomeSmelt"
    elseif key == "Forge" and target.normal then
        key = "NormalForge"
    elseif key == "Pending" and target.bagFull then
        key = "ForgePending"
    elseif (key == "Place" or key == "Replace") and UserInputService.PreferredInput ~= Enum.PreferredInput.KeyboardAndMouse then
        key = if key == "Place" then "PlacePrompt" else "ReplacePrompt"
    elseif key == "Place" and target.step ~= 4 then
        key = "RestartIncome"
    end
    return Text.Tr(TranslationTexts[key], {
        short = Utility.NumberToText(short),
    })
end

--- 每趟出发按矿车力量选择最远矿区，抵达后直到回站或重生都不再指路。
--- @param root BasePart? 存活角色的根部。
--- @param seat BasePart? 角色当前座位。
--- @return Vector3? 尚未到达的第三轨目标点。
function Guide:GetMineRoute(root, seat)
    local lanes = Loader:FindFromWorkspace("Decorations.MineRailRide.Lanes")
    local start = lanes and lanes:GetAttribute("GuideStart")
    local width = lanes and lanes:GetAttribute("GuideHalfWidth")
    local riding = seat and seat:GetAttribute("MineRideSeat")
    local offset = root and start and start:PointToObjectSpace(root.Position)
    if not offset or not width or (not riding and offset.Z >= -Mining.MineGuideStartGap) then
        self._mineTripRoot = nil
        self._mineArrived = false
        self._mineLastPosition = nil
        return nil
    end
    if self._mineTripRoot ~= root then
        if not riding and (math.abs(offset.X) > width or math.abs(offset.Y) > Mining.ZoneHeight) then
            return nil
        end
        self._mineTripRoot = root
        self._mineArrived = false
        self._mineLastPosition = nil
    end
    if self._mineArrived or (riding and seat:GetAttribute("AutoReturning")) or root.Parent:FindFirstChild("CarriedOre") then
        self._mineLastPosition = nil
        return nil
    end
    local level = riding and seat:GetAttribute("RideMaxZone")
        or Workshop.GetMaxReachableMineLevel(self:GetTable(Fields.UpgradeWorkshop).strength)
    local point = lanes:GetAttribute("GuideZone" .. level)
    if not point then
        return nil
    end
    -- 高速行驶可能在两次刷新间越过目标，按这段行程的最近点判定到达。
    local previous = self._mineLastPosition or root.Position
    self._mineLastPosition = root.Position
    local delta = root.Position - previous
    local lengthSquared = delta:Dot(delta)
    local t = if lengthSquared > 0 then math.clamp((point - previous):Dot(delta) / lengthSquared, 0, 1) else 0
    if (previous + delta * t - point).Magnitude <= Mining.OreHitDistance then
        self._mineArrived = true
        return nil
    end
    return point
end

--- 加载页收起且首个采矿目标就绪后，在默认控制器处理输入后补充空闲帧的移动。
--- @param humanoid Humanoid 本轮开场角色。
--- @param cart Seat 当前最近的可上车矿车。
function Guide:StartFirstWalk(humanoid, cart)
    local character = humanoid.Parent
    local loading = self._gui.Parent:FindFirstChild("ForgeLoadingUI")
    local revision = self._guideRevision or 0
    if self._walkRevision == revision or character:GetAttribute("TutorialWalkToCart") ~= revision
        or loading and loading.Enabled then
        return
    end
    self._walkRevision = revision
    RunService:UnbindFromRenderStep("TutorialWalkToCart")
    local started = os.clock()
    local target = self._guideTarget
    RunService:BindToRenderStep("TutorialWalkToCart", Enum.RenderPriority.Input.Value + 1, function()
        local root = humanoid.RootPart
        if not root or character ~= self:GetPlayerCharacter() or humanoid.Health <= 0 or humanoid.SeatPart
            or humanoid.MoveDirection.Magnitude > 0 or humanoid.Jump or self._guideTarget ~= target
            or not cart:IsDescendantOf(workspace) or not cart.Board.Enabled or os.clock() - started > 3
            or (root.Position - cart.Position).Magnitude <= cart.Board.MaxActivationDistance - 2 then
            RunService:UnbindFromRenderStep("TutorialWalkToCart")
            return
        end
        local delta = (cart.Position - root.Position) * Vector3.new(1, 0, 1)
        if delta.Magnitude > 0 then
            humanoid:Move(delta.Unit, false)
        end
    end)
end

--- 带矿步行出矿区后即可通过基地按钮上车返程，已乘车时引导自动返程。
--- @param target table 服务端同步的采矿目标。
--- @param humanoid Humanoid 当前角色。
--- @param root BasePart 当前角色根部。
function Guide:ShowMining(target, humanoid, root)
    local now = os.clock()
    local seat = humanoid.SeatPart
    local riding = seat and seat:GetAttribute("MineRideSeat")
    local blockedGate = self:GetPlayerNode():GetAttribute("TutorialGateLevel")
    local carrying = target.carrying or root.Parent:FindFirstChild("CarriedOre") ~= nil
    local player = self:GetPlayerNode()
    local cart, cartDistance, dock, dockDistance
    local lanes = Loader:FindFromWorkspace("Decorations.MineRailRide.Lanes")
    if lanes then
        for index, lane in lanes:GetChildren() do
            for cartIndex, model in lane:GetChildren() do
                local candidate = model:FindFirstChild("Seat")
                local board = candidate and candidate:FindFirstChild("Board")
                if board and candidate:IsA("Seat") then
                    local distance = (root.Position - candidate.Position).Magnitude
                    if model.Name == "Cart" and (not dockDistance or distance < dockDistance) then
                        dock, dockDistance = candidate, distance
                    end
                    if board.Enabled and (model.Name == "Cart" or candidate:GetAttribute("OwnerUserId") == player.UserId)
                        and (not cartDistance or distance < cartDistance) then
                        cart, cartDistance = candidate, distance
                    end
                end
            end
        end
    end
    local zone, zoneId, nearest
    local preferredZone = player:GetAttribute("TutorialMineZone") or 1
    for id, config in _G.GameConfig.MineLevelOreData do
        local candidate = Loader:FindFromWorkspace(config.ZonePath)
        if candidate and (not riding or id == preferredZone) then
            local distance = (candidate.Position - root.Position).Magnitude
            if not nearest or distance < nearest then
                zone, zoneId, nearest = candidate, id, distance
            end
        end
    end
    local localPos = zone and zone.CFrame:PointToObjectSpace(root.Position)
    local besideZone = localPos and math.abs(localPos.Z) <= zone.Size.Z / 2 and math.abs(localPos.Y) <= 14
    local onFoot = besideZone and not self:IsInsideBase(root) and localPos.X >= -zone.Size.X * 1.5
        and localPos.X <= zone.Size.X * 1.5 and (not dockDistance or dockDistance > 22)
    local key, anchor, control
    local firstReturn = carrying and target.firstReturn and not blockedGate and not target.bagFull
    local launches = humanoid:GetAttribute("GuardLaunches") or 0
    if seat and seat:GetAttribute("MineBombHit") or Mining.IsKnockedDown(humanoid) then
        self._instruction.Visible = false
        self:HideGuideArrow()
        return
    elseif riding and seat:GetAttribute("AutoReturning") then
        self._instruction.Visible = false
        self:HideGuideArrow()
        return
    elseif riding and seat:GetAttribute("MineBomb") and not firstReturn then
        key, control = "Trap", "Switch"
    elseif humanoid:GetAttribute("GuardZone") then
        self._instruction.Visible = false
        self:HideGuideArrow()
        return
    elseif target.bagFull then
        key = "BagFull"
    else
        if launches > (self._lastLaunches or 0) then
            self._recoveryUntil = now + 2.5
        end
        self._lastLaunches = launches
        if carrying then
            local home = Loader:Find(self._gui.Parent, "Main.HUD.TopNav.Home")
            if not riding and dockDistance and dockDistance <= 28 then
                key, anchor = "Carry", Loader:FindFromWorkspace("BlockMeshs.ground")
            elseif riding or (home and home.Visible and not self:RequireComponent("CBaseOwnerMarkerComp"):IsInMine()) then
                key = if not riding then "BoardAndReturn" elseif firstReturn then "Return" else "ReturnAgain"
                self._focusButton = home
            else
                key = if now < (self._recoveryUntil or 0) then "StillCarrying"
                    elseif cart and cartDistance <= cart.Board.MaxActivationDistance then "Reboard" else "ToCart"
                anchor = cart
            end
        elseif riding then
            local firstMine = target.type == "Mine" and target.step == 1 and not blockedGate
                and lanes and lanes:GetAttribute("GuideZone1")
            if firstMine and RideControls.DriveToFirstMine(seat, firstMine) then
                self._instruction.Visible = false
                -- 自动驾驶和箭头共用停车点，不受动力解锁的最远矿区影响。
                if (root.Position - firstMine).Magnitude <= Mining.OreHitDistance then
                    self._mineArrived = true
                    self:HideGuideArrow()
                else
                    self:ShowGuideArrowToPosition(firstMine)
                end
                return
            end
            key = if besideZone then (if blockedGate then "ExitAfterGate" else "ExitCart")
                elseif blockedGate then "BackToMine" else "Drive"
            anchor = not self._mineArrived and (besideZone or blockedGate) and zone
            control = key == "Drive" and "Forward" or nil
        elseif onFoot then
            local folder = Loader:FindFromWorkspace("Decorations.MineLevelOres.Level" .. zoneId)
            local rock, drop, rockDistance, dropDistance
            if folder then
                for index, model in folder:GetChildren() do
                    if model:IsA("Model") and model.PrimaryPart then
                        local distance = (model.PrimaryPart.Position - root.Position).Magnitude
                        local prompt = model.Name == "DroppedOre" and model:FindFirstChildWhichIsA("ProximityPrompt", true)
                        if prompt and prompt.Enabled and (not dropDistance or distance < dropDistance) then
                            drop, dropDistance = model, distance
                        elseif (model:GetAttribute("RemainingHits") or 0) > 0 and (not rockDistance or distance < rockDistance) then
                            rock, rockDistance = model, distance
                        end
                    end
                end
            end
            anchor = drop or rock or zone
            if now < (self._recoveryUntil or 0) then
                key = drop and "RecoverDrop" or "Retry"
            else
                key = drop and "Pickup" or "Break"
            end
        else
            anchor = cart
            if cart and not seat and target.step == 1 and not carrying then
                self:StartFirstWalk(humanoid, cart)
            end
            key = if cart and cartDistance <= cart.Board.MaxActivationDistance then "Board"
                elseif launches > 0 then "Retry" elseif blockedGate then "BackToMine" else "Mine"
        end
    end
    if key == "BackToMine" and _G.GameConfig.CommonConfig.FurnaceOreCost ~= 1 then
        key = "CollectOre"
    end
    self._instruction.Text = Text.Tr(TranslationTexts[key])
    if control then
        local mode = if UserInputService.PreferredInput == Enum.PreferredInput.Touch then RideControls.GetTouchMode()
            elseif UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then "Joystick" else "Keys"
        self._instruction.Text ..= "  " .. Text.Tr(TranslationTexts[control .. mode])
    end
    if self._mineRoute then
        self:ShowGuideArrowToPosition(self._mineRoute)
        return
    end
    if anchor then
        local position = anchor:GetPivot().Position
        if anchor == cart and cartDistance <= cart.Board.MaxActivationDistance then
            self._highlight.Adornee = cart.Parent
        elseif anchor:IsA("Model") and key ~= "Carry" then
            self._highlight.Adornee = anchor
        end
        if (position - root.Position).Magnitude > Mining.OreHitDistance and not (anchor == cart and self._highlight.Adornee) then
            self:ShowGuideArrowToPosition(position)
            return
        end
    end
    self:HideGuideArrow()
end

--- 只在客户端报价与服务端教学报价一致时显示操作指示。
--- @param target table 工坊首级升级目标。
function Guide:ShowWorkshopUpgrade(target)
    self:HideGuideArrow()
    local workshop = self:RequireComponent("CUpgradeWorkshopUICompClass")
    if not workshop:CanGuideUpgrade(target) then
        self._instruction.Visible = false
        return
    end
    if target.type == "ForgeUpgrade" then
        local button, opened = self:FindWorkshopButton("Forge")
        self._focusButton = button
        self._instruction.Text = Text.Tr(if opened then TranslationTexts.ForgeRow else TranslationTexts.ForgeEntry)
        return
    end
    local button, opened = self:FindWorkshopButton("Strength")
    local gate = self:GetPlayerNode():GetAttribute("TutorialGateLevel")
    local key = if not opened then (if target.price == 0 then "FreeEntry" elseif gate then "GateUpgrade" else "Strength")
        elseif target.price == 0 then "FreeStrength"
        elseif target.price < Workshop.GetPrice("strength", 0) then "Discount" else "StrengthRow"
    self._instruction.Text = Text.Tr(TranslationTexts[key], {price = Utility.NumberToText(target.price)})
    self._focusButton = button
end

--- 矿区路线优先，离开后按手持矿石或剑胚指路，同一工位的教学沿用原有提示。
function Guide:Refresh()
    local target = self._guideTarget
    local character = self:GetPlayerCharacter()
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = humanoid and humanoid.Health > 0 and humanoid.RootPart
    local visible = target and target.type ~= "None" and root ~= nil and root ~= false
    local hidden = visible and target.type == "Hidden"
    self._instruction.Visible = visible and not hidden or false
    self._toggle.Visible = visible and target.step ~= nil and (target.step <= 8 or target.step == 14) or false
    local forge = self:GetNumber(Fields.ForgeStation) > 0 and self:RequireComponent("CForgeComp")
    local forgeButton, forgeKey
    if forge and self._instruction.Visible then
        forgeButton, forgeKey = forge:GetTutorialFocus()
    end
    local board = self._toggle.Visible and forge and forge:GetTutorialToggleParent()
    local toggleParent = board or self._toggleNav
    if self._toggle.Parent ~= toggleParent then
        if board then
            self._toggle.AnchorPoint = Vector2.new(1, 1)
            self._toggle.Position = UDim2.fromScale(0.945, 0.989)
            self._toggle.Size = UDim2.fromOffset(186, 30)
        else
            self._toggle.AnchorPoint = Vector2.zero
            self._toggle.Position = self._toggleNavPosition
            self._toggle.Size = self._toggleNavButtonSize
        end
        self._toggle.Parent = toggleParent
    end
    self._toggleNav.Size = if self._toggle.Visible and not board then self._toggleNavExpandedSize else self._toggleNavSize
    self._highlight.Adornee = nil
    self._focusGuideTarget, self._focusButton, self._focusWorldTarget = target, nil, nil
    self._instructionGui.DisplayOrder = self._instructionOrder
    if self._toggle.Visible then
        self._toggleCaption.Text = Text.Tr(hidden and TranslationTexts.Show or TranslationTexts.Hide)
    end
    local seat = humanoid and humanoid.SeatPart
    self._mineRoute = self:GetMineRoute(root, seat)
    if not root or self:IsBlockedByPopup(target) then
        self._instruction.Visible = false
        self:HideGuideArrow()
        return
    end
    local danger = humanoid:GetAttribute("GuardZone") or Mining.IsKnockedDown(humanoid)
        or seat and (seat:GetAttribute("MineBomb") or seat:GetAttribute("MineBombHit"))
    if self._mineRoute and not (target and target.type == "Mine") and not danger then
        self._instruction.Visible = false
        self:ShowGuideArrowToPosition(self._mineRoute)
        return
    end
    local smelt = self._gui.Parent:FindFirstChild("SmeltTiming")
    local tool = character:FindFirstChildOfClass("Tool")
    local itemId = tool and tool:GetAttribute("FrameworkItemId")
    local item = itemId and _G.ItemConfig.Data[itemId]
    local stationKind
    if itemId == Sword.BlankItemId then
        stationKind = "Forge"
    elseif item and item.Type == "Ore" then
        stationKind = "Smelt"
    end
    local guidingStation = target and (target.type == stationKind and not target.equip
        or stationKind == "Forge" and target.type == "Pending"
        or stationKind == "Smelt" and target.type == "SmeltPending")
    if stationKind and not guidingStation and not forge and not danger and not seat and not (smelt and smelt.Enabled) then
        -- 新手目标可能已结束、隐藏或指向其他操作，复用同一条路线避免同时指向两个目标。
        self._instruction.Visible = false
        local station, distance = self:FindWorldTarget({type = stationKind})
        if station and (station.Position - root.Position).Magnitude > distance then
            self:ShowGuideArrowToPosition(station.Position)
        else
            self:HideGuideArrow()
        end
        return
    end
    if not self._instruction.Visible then
        self:HideGuideArrow()
        return
    end
    if target.type ~= "Complete" and self._shownStep ~= target.step then
        self._shownStep = target.step
        FX.Network:SendMsgToServer("C2S_TutorialHint", "Shown", target.step)
    end
    if target.type == "Complete" then
        self:HideGuideArrow()
        self._instruction.Visible = not danger and (self._congratulationsLeft or 0) > 0
        if self._instruction.Visible then
            self._instruction.Text = Text.Tr(TranslationTexts.FirstRoundComplete)
        end
        return
    end
    if danger or (seat and seat:GetAttribute("AutoReturning")) then
        self:ShowMining(target, humanoid, root)
        return
    end
    if smelt and smelt.Enabled then
        self:HideGuideArrow()
        self._instructionGui.DisplayOrder = smelt.DisplayOrder + 1
        local full = target.type == "SmeltPending" and target.bagFull
        local key = if full then "SmeltPending" elseif smelt:GetAttribute("HugeMold") then "HugeMold" else "ClaimMold"
        self._instruction.Text = Text.Tr(TranslationTexts[key])
        self._focusButton = not full and Loader:Find(smelt, "ResultDock.Claim")
        return
    end
    if forge then
        self._focusButton = forgeButton
        self._instruction.Visible = forgeKey ~= nil
        if forgeKey then
            self._instruction.Text = Text.Tr(TranslationTexts[forgeKey])
        end
        self:HideGuideArrow()
        return
    end
    if target.type == "Mine" then
        self:ShowMining(target, humanoid, root)
        return
    end
    if target.type == "BuyMultiplier" then
        self:HideGuideArrow()
        self._instruction.Visible = self:GetNumber(Fields.PaidMultiplierTier) == 0
            and self:GetNumber(Fields.Diamonds) >= target.price
        if self._instruction.Visible then
            local popup = self._gui.Parent:FindFirstChild("ShopPurchaseUI")
            if popup and popup.Enabled then
                self._instructionGui.DisplayOrder = popup.DisplayOrder + 1
                self._focusButton = self:RequireComponent("CMoneyMultiplierUICompClass").BuyBtn
            else
                self._focusButton = Loader:Find(self._gui.Parent, "Main.HUD.MoneyMultiplier")
            end
            self._instruction.Text = Text.Tr(TranslationTexts.BuyMultiplier, {
                price = Utility.NumberToText(target.price), rate = Utility.NumberToText(MoneyMultiplier.GetMultiplier(1)),
            })
        end
        return
    end
    if target.type == "ForgeUpgrade" or target.type == "Strength" then
        self:ShowWorkshopUpgrade(target)
        return
    end
    self._instruction.Text = self:Format(target)
    if target.bagFull or target.equip then
        self:HideGuideArrow()
        return
    end
    local worldTarget, distance, visibleModel = self:FindWorldTarget(target)
    if worldTarget and worldTarget:IsA("PVInstance") then
        if target.type ~= "Carry" then
            self._focusWorldTarget, self._focusWorldDistance = worldTarget, distance
        end
        local position = worldTarget:GetPivot().Position
        if (position - root.Position).Magnitude > distance then
            self:ShowGuideArrowToPosition(position)
            return
        end
        if self:UsesActionMask(target) then
            self._highlight.Adornee = visibleModel or worldTarget
        end
    end
    self:HideGuideArrow()
end

--- 复用 Y1 的彩色路线箭头与白色穿透轮廓。
--- @param position Vector3 世界目标。
function Guide:ShowGuideArrowToPosition(position)
    self._worldTargetPosition = position
    if not self._arrowTrans then
        local decorations = Loader:Workspace("Decorations")
        local arrow = Instance.new("Part")
        arrow.Name = "TutorialGuideArrow"
        arrow.Size = Vector3.new(0.1, 0.1, 0.1)
        arrow.Anchored = true
        arrow.CanCollide, arrow.CanTouch, arrow.CanQuery = false, false, false
        arrow.Transparency = 1
        arrow.CastShadow = false
        self._arrowTriangles = {}
        arrow.Parent = decorations
        self._arrowTrans = arrow
        local overlay = Instance.new("WireframeHandleAdornment")
        overlay.Name = "OcclusionOverlay"
        overlay.Adornee = arrow
        overlay.AlwaysOnTop = true
        overlay.ZIndex = 1
        overlay.Color3 = Color3.fromRGB(255, 255, 255)
        overlay.Transparency = 0
        overlay.Parent = arrow
        self._arrowOverlay = overlay
        self._renderSteppedConn = RunService.RenderStepped:Connect(function()
            self:UpdateGuideArrow()
        end)
    end
    self:UpdateGuideArrow()
end

--- 彩色三角形沿路线滚动并淡出首尾；白色穿透轮廓复用同一组顶点。
function Guide:UpdateGuideArrow()
    local character = self:GetPlayerCharacter()
    local root = character and Loader:Find(character, "HumanoidRootPart")
    if not self._arrowTrans then
        return
    end
    local camera = workspace.CurrentCamera
    local origin = root and root.Position - Vector3.new(0, 2.5, 0)
    local target = self._worldTargetPosition and self._worldTargetPosition + Vector3.new(0, 0.5, 0)
    local direction = origin and target and target - origin
    local distance = direction and direction.Magnitude or 0
    local spacing = 4
    local count = root and camera and math.min(32, math.max(0, math.ceil((distance - 3.32) / spacing))) or 0
    local now = os.clock()
    local forward, side, normal, flatForward
    local flatDirection = direction and Vector3.new(direction.X, 0, direction.Z)
    local flatDistance = flatDirection and flatDirection.Magnitude or 0
    if count > 0 and flatDistance > 0.01 then
        forward = direction.Unit
        flatForward = flatDirection / flatDistance
        side = Vector3.new(0, 1, 0):Cross(flatForward)
        normal = Vector3.new(0, 1, 0)
    else
        count = 0
    end
    local overlayLines = {}
    for index = 1, math.max(count, #self._arrowTriangles) do
        local triangle = self._arrowTriangles[index]
        if not triangle then
            triangle = {}
            for half = 1, 2 do
                local wedge = Instance.new("WedgePart")
                wedge.Name = "Triangle" .. index .. "Half" .. half
                wedge.Size = Vector3.new(0.048, 1.2, 2.64)
                wedge.Anchored = true
                wedge.CanCollide, wedge.CanTouch, wedge.CanQuery = false, false, false
                wedge.CastShadow = false
                wedge.Material = Enum.Material.Neon
                wedge.Parent = self._arrowTrans
                triangle[half] = wedge
            end
            self._arrowTriangles[index] = triangle
        end
        local along = index <= count and 2 + (index - 1) * spacing + (now * 1.5) % spacing
        local visible = along and along < distance - 1.32
        if visible then
            local center = origin + forward * along
            local tip = self._arrowTrans.CFrame:PointToObjectSpace(center + flatForward * 1.32)
            local left = self._arrowTrans.CFrame:PointToObjectSpace(center - flatForward * 1.32 - side * 1.2)
            local right = self._arrowTrans.CFrame:PointToObjectSpace(center - flatForward * 1.32 + side * 1.2)
            table.insert(overlayLines, tip)
            table.insert(overlayLines, left)
            table.insert(overlayLines, left)
            table.insert(overlayLines, right)
            table.insert(overlayLines, right)
            table.insert(overlayLines, tip)
        end
        for half, wedge in ipairs(triangle) do
            local visibility = visible and math.clamp(math.min(along - 2, distance - 1.32 - along) / 0.6, 0, 1) or 0
            wedge.Transparency = 1 - 0.95 * visibility
            if visible then
                local sign = half == 1 and 1 or -1
                local center = origin + forward * along + side * (sign * 0.6)
                wedge.CFrame = CFrame.fromMatrix(center, normal * sign, side * sign, -flatForward)
                wedge.Color = Color3.fromHSV((along / distance - now * 0.2) % 1, 0.85, 1)
            end
        end
    end
    self._arrowOverlay:Clear()
    self._arrowOverlay:AddLines(overlayLines)
end

--- 复用基类的节点和连接清理，并释放路线箭头的实例引用。
function Guide:HideGuideArrow()
    Guide.Super.HideGuideArrow(self)
    self._arrowTriangles = nil
    self._arrowOverlay = nil
end

--- 释放步骤说明层、驾驶提醒和里程碑扫光；箭头及引导订阅由基类释放。
function Guide:Dtor()
    RunService:UnbindFromRenderStep("TutorialWalkToCart")
    if self._rideHintArea then
        self._rideHintEffect:Destroy()
        self._rideHintArea:Destroy()
    end
    if self._noticeArea then
        FX.Network:UnRegServerMsgCallback("S2C_TutorialMilestone")
        self._noticeEffect:Destroy()
        self._noticeArea:Destroy()
    end
    if self._toggle then
        self._toggle:Destroy()
        if self._toggleNav.Parent then
            self._toggleNav.Size = self._toggleNavSize
        end
    end
    if self._gui then
        self._gui:Destroy()
    end
    if self._instructionGui then
        self._instructionGui:Destroy()
    end
    if self._actionFocusGui then
        self._actionFocusGui:Destroy()
    end
    Guide.Super.Dtor(self)
end

return Guide
