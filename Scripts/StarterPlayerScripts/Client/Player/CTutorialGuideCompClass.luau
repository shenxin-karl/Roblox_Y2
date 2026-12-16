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
local Utility = Loader:RequireShared("Scripts.Game.Shared.GameUtility")
local Mining = Loader:RequireShared("Scripts.Game.Shared.MiningSettings")
local Workshop = Loader:RequireShared("Scripts.Game.Shared.UpgradeWorkshopRules")
local RideControls = Loader:RequireFromParent(script, "CMineRideControls")
local TextPrompt = Loader:RequireShared("Scripts.Framework.Client.FCTextPrompt")
local ActionButton = Loader:Require(script.Parent.Parent, "UI.CActionButton")
local TranslationTexts = Text.Define("Y2Tutorial", {
    Mine = "Head to your minecart!",
    NeedOre = "Let's make another weapon! Head to the mine!",
    Board = "Get in your minecart!",
    Drive = "Drive to the first mining area!",
    DriveAgain = "Drive to a mining area!",
    ForwardKeys = "W or ↑",
    ForwardButtons = "▲",
    ForwardJoystick = "Push the joystick forward.",
    Trap = "Watch out for bombs! Switch tracks to avoid them!",
    SwitchKeys = "A/D or ←/→",
    SwitchButtons = "◀ / ▶",
    SwitchJoystick = "Move the joystick left or right.",
    ExitCart = "Get out and head to the rocks!",
    Guard = "Watch out for the guard!",
    Chase = "The guard is after you! Move away from the rocks!",
    Break = "Break a piece of ore!",
    BreakAgain = "Watch out for the guard and break some ore!",
    Pickup = "Pick up the ore and take it to the cart!",
    Retry = "Get back in and try again!",
    StillCarrying = "You still have your ore! Take it back to the cart!",
    Return = "Get in and tap Auto Return!",
    Carry = "Carry your ore onto the camp ground!",
    BagFull = "Make room in your backpack.",
    Strength = "Tap Upgrade.",
    StrengthRow = "Upgrade your minecart strength!",
    GateWeak = "Upgrade minecart strength to level {level:int} to pass!",
    GateUpgrade = "Upgrade your minecart strength to break through!",
    GateReady = "You're strong enough! Head back to the gate!",
    GateBroken = "You broke through! Explore the next mining area!",
    ForgeUpgradeHint = "Upgrade Forging to unlock higher weapon qualities!",
    ForgeUpgrade = "Awesome! You can now forge higher-quality weapons!",
    IncomeHint = "Boost your multiplier to earn more from every weapon!",
    IncomeUpgrade = "Your weapons are earning even more cash!",
    Mutation = "This ore has a mutation! Weapons made with it earn more cash!",
    Smelt = "Turn your ore into a mold!",
    SmeltAgain = "Let's make a new mold!",
    SmeltPending = "Make room in your backpack to receive your mold.",
    FirstMold = "Nice! You made your first mold!",
    MoldSize = "Mold size affects your weapon's earnings!",
    Forge = "Place your mold on the workbench.",
    ForgeAgain = "Time to forge another weapon!",
    ForgeStrike = "Tap Strike to start forging!",
    ForgeFinish = "Looking good! Tap Finish Sword.",
    ForgeCollect = "Tap Collect Weapon to claim your weapon!",
    ForgePending = "Make room in your backpack, then tap Finish Sword.",
    ForgeLeave = "Leave the workbench to place your weapon!",
    Pending = "Make room in your backpack, then collect the finished weapon at your workbench.",
    Place = "Place your weapon in an empty slot and start earning cash!",
    Replace = "Remove the weapon in this slot, then place your homemade weapon here.",
    NoSlot = "Free up a starter slot for a homemade weapon.",
    Upgrade = "Spend ${price} to upgrade your weapon!",
    UpgradeShort = "Earn ${short} more to upgrade your weapon!",
    Collect = "Step on the green button to collect your cash!",
    SaveForSlot = "Your weapons are earning cash. Earn ${short} more to unlock a slot!",
    CollectForSlot = "Step on the green button to collect ${short} more for a new slot!",
    BuyMultiplier = "Use your {price} welcome diamonds to buy the 2x Money Multiplier on the right!",
    Unlock = "You have enough cash to unlock a new slot!",
    UnlockShort = "Unlock this slot for ${price}. You need ${short} more.",
    SecondPlace = "Let's fill that new slot!",
    PlaceAgain = "Place your weapon in an empty slot!",
    UpgradeAgain = "Pick a weapon and upgrade it!",
    Fill = "Keep forging! Fill your empty slots!",
    Last = "Just one more weapon! You're almost there!",
    FirstWeapon = "Amazing! You got your first weapon!",
    SecondWeapon = "Look at that! You made another weapon!",
    FirstIncome = "Your weapon is making money!",
    FirstUpgrade = "Nice! You're earning more every second!",
    SlotUnlocked = "A new spot for your next weapon!",
    KeepForging = "Great job! Keep forging weapons to earn more cash!",
    SecondPlaced = "Two weapons earning money for you!",
    UpgradedAgain = "Even more cash!",
    PlacementCount = "{count:int}/6 weapons! Your collection is growing!",
    Complete = "You did it! Six weapons, all made by you!",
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
    FirstMold = TranslationTexts.FirstMold,
    MoldSize = TranslationTexts.MoldSize,
    Mutation = TranslationTexts.Mutation,
    GateBroken = TranslationTexts.GateBroken,
    ForgeUpgrade = TranslationTexts.ForgeUpgrade,
    IncomeUpgrade = TranslationTexts.IncomeUpgrade,
    ["6"] = TranslationTexts.FirstWeapon,
    ["8"] = TranslationTexts.FirstIncome,
    ["9"] = TranslationTexts.FirstUpgrade,
    Unlock = TranslationTexts.SlotUnlocked,
    ["11"] = TranslationTexts.KeepForging,
    ["12"] = TranslationTexts.SecondWeapon,
    ["13"] = TranslationTexts.UpgradedAgain,
    SecondPlaced = TranslationTexts.SecondPlaced,
    PlacementCount = TranslationTexts.PlacementCount,
    ["18"] = TranslationTexts.Complete,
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

--- 复用框架的顶部黄色引导，并在通用提示显示时让出位置。
function Guide:OnReady()
    local playerGui = Loader:Here(self:GetPlayerNode(), "PlayerGui", math.huge)
    local commonUI = self:RequireComponent("CCommonUICompClass")
    self._instructionGui, self._instruction = TextPrompt.CreateInstruction(self, playerGui, commonUI.Tips)
    self._instructionDisplayOrder = self._instructionGui.DisplayOrder
    self._instruction.Visible = false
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
    self._contextSeen = {}
    self:CreateActionFocus(playerGui)
    self._actionFocusDisplayOrder = self._actionFocusGui.DisplayOrder
    FX.Network:RegServerMsgCallback("S2C_TutorialMilestone", self.QueueMilestone, self)
    self:TrackConnection(_G.FC.Localization.Changed:Connect(function()
        if self._notice.Visible then
            self._notice.Text = Text.Tr(self._noticeText, self._noticeParams)
        end
    end))
    Guide.Super.OnReady(self)
    self:OnGuideDataChanged(self:GetTable(Fields.Guide))
    local elapsed = 0
    --- 定期重定位流入客户端的场景对象和移动中的 HUD。
    --- @param dt number 距上帧的秒数。
    self:TrackConnection(RunService.Heartbeat:Connect(function(dt)
        local blocked = self:IsBlockedByPopup(self._guideTarget)
        local character = self:GetPlayerCharacter()
        local human = character and character:FindFirstChildOfClass("Humanoid")
        local seat = human and human.SeatPart
        local danger = human and (Mining.IsKnockedDown(human) or human:GetAttribute("GuardZone")
            or seat and (seat:GetAttribute("MineBomb") or seat:GetAttribute("MineBombHit")))
        self._noticeArea.Visible = not blocked and not danger
        if (blocked or danger) and self._notice.Visible then
            self._noticeUntil += dt
        end
        elapsed += dt
        if elapsed >= 0.15 then
            elapsed = 0
            if self._notice.Visible and os.clock() >= self._noticeUntil then
                self._notice.Visible = false
            end
            if not blocked and not danger and not self._notice.Visible then
                local nextMilestone = table.remove(self._pendingMilestones, 1)
                if nextMilestone then
                    self._noticeStep = nextMilestone.step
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
    self:TrackConnection(RunService.RenderStepped:Connect(function()
        self:UpdateActionFocus()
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
    return self._focusMask == true or kind == "Strength" or target.firstUnlock == true
        or (target.step ~= nil and target.step <= 4 and (kind == "Smelt" or kind == "Forge"
            or kind == "Pending" or kind == "Place" or kind == "Replace"))
end

--- 收款引导进入本人基地后展示，按地板局部范围判断以支持旋转基地。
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

--- 熔炼期间暂停场景引导和里程碑；熔炉幸运步骤允许引导工坊弹窗内的操作。
--- @param target table? 服务端同步的当前引导目标。
--- @return boolean 当前引导是否被无关弹窗挡住。
function Guide:IsBlockedByPopup(target)
    local playerGui = self._gui.Parent
    local smelt = playerGui:FindFirstChild("SmeltTiming")
    if smelt and smelt.Enabled then
        return true
    end
    local allowedPopup = if target and (target.type == "Strength" or self._contextRow) then "UpgradeWorkshopUI" else nil
    return ActionButton.IsBlockedByPopup(playerGui, allowedPopup)
end

--- 服务端目标刷新前，到账或余额变化时立即停止指向购买按钮。
--- @param target table? 服务端当前目标。
--- @return boolean 是否还需购买首档倍率。
function Guide:NeedsMultiplier(target)
    return target ~= nil and target.type == "BuyMultiplier"
        and self:GetNumber(Fields.PaidMultiplierTier) == 0
        and self:GetNumber(Fields.Diamonds) >= target.price
end

--- 按帧跟随当前操作；共享购买页只指向首档倍率的可用确认按钮。
--- 首次熔炼只在领取可用时指向按钮；炉运升级的高亮同时显示手指。
function Guide:UpdateActionFocus()
    local target = self._guideTarget
    local leavingForge = self._focusGuideTarget == target and self._focusForgeLeave
    if self:IsBlockedByPopup(target) or (self._notice.Visible and self._noticeArea.Visible and not leavingForge) then
        self._instructionGui.Enabled = false
        self._highlight.Adornee = nil
        if self._noticeStep ~= "GateBroken" or not self._notice.Visible or self:IsBlockedByPopup(target) then
            self:HideGuideArrow()
        end
        local popup, button
        if target and target.step == 2 and (target.type == "Smelt" or target.type == "SmeltPending") then
            popup = self._gui.Parent:FindFirstChild("SmeltTiming")
            button = popup and popup.Enabled and Loader:Find(popup, "ResultDock.Claim")
        elseif self:NeedsMultiplier(target) then
            popup = self._gui.Parent:FindFirstChild("ShopPurchaseUI")
            if popup and popup.Enabled and not ActionButton.IsBlockedByPopup(self._gui.Parent, "ShopPurchaseUI") then
                local purchase = self:RequireComponent("CMoneyMultiplierUICompClass")
                if purchase.Config.itemId == "0" and purchase.State.status == "Ready" then
                    button = purchase.BuyBtn
                end
            end
        end
        if button and button.Visible and button.Interactable and button.AbsoluteSize.X > 0 then
            self._actionMask.Visible = false
            self._actionArrow.Visible = true
            self:ShowActionArrow(button.AbsolutePosition - self._actionCanvas.AbsolutePosition, button.AbsoluteSize)
            self._actionFocusGui.DisplayOrder = popup.DisplayOrder + 1
            self._actionFocusGui.Enabled = true
            return
        end
        self._actionFocusGui.Enabled = false
        return
    end
    self._actionFocusGui.DisplayOrder = self._forgeFocusDisplayOrder or self._actionFocusDisplayOrder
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
    local kind = target.type
    local collecting = kind == "Collect" or self._contextCollect
    local pointAtWorldTarget = kind == "Upgrade" or collecting
    local useMask = self._focusMask or (not pointAtWorldTarget and self:UsesActionMask(target))
    if not button and self._focusGuideTarget == target then
        local anchor = self._focusWorldTarget
        if anchor and anchor:IsDescendantOf(workspace) then
            local slotPrompt = (kind == "Place" or kind == "Replace") and anchor:FindFirstChild("SlotWeapon")
            local screenSlot = slotPrompt and slotPrompt:GetAttribute("ScreenInteraction")
            if screenSlot and (root.Position - anchor:GetPivot().Position).Magnitude <= self._focusWorldDistance then
                local interactions = self:RequireComponent("CInteractionUI")
                button = interactions:GetButton(slotPrompt)
            end
            -- 目标操作尚未出现在按钮栏时，首轮保留槽位高亮，后续用手指指向槽位。
            if not button and not useMask then
                local camera = workspace.CurrentCamera
                local position = anchor:GetPivot().Position
                local inRange = if collecting then self:IsInsideBase(root)
                    else (root.Position - position).Magnitude <= self._focusWorldDistance
                if camera and inRange then
                    local point, onScreen = camera:WorldToViewportPoint(position)
                    if onScreen then
                        center = Vector2.new(point.X, point.Y)
                    end
                end
            elseif not button and not screenSlot then
                center = self:FindPromptFocus(root, anchor)
            end
        end
    end
    local position, size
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
    local showHand = not useMask or self._contextRow ~= nil
    self._actionArrow.Visible = showHand
    if useMask then
        self:ShowActionFocus(position, size)
    end
    if pointAtWorldTarget and center then
        self:ShowActionArrow(center, Vector2.zero)
    elseif showHand then
        self:ShowActionArrow(position, size)
    end
    self._actionFocusGui.Enabled = true
end

--- 将服务端确认的提示排队，弹窗关闭后按达成顺序显示。
--- @param step string 服务端已达成的里程碑。
--- @param count number? 实际摆放的武器数量。
function Guide:QueueMilestone(step, count)
    local target = self._guideTarget
    if MilestoneTexts[step] and (not target or target.type ~= "Hidden") then
        table.insert(self._pendingMilestones, {step = step, params = count and {count = count}})
    end
end

--- 引导重开时清理上一轮的提示队列和步骤回执，再交给框架切换目标。
--- @param guideData table 服务端同步的引导数据。
function Guide:OnGuideDataChanged(guideData)
    local revision = guideData and guideData.revision
    if revision ~= self._guideRevision then
        self._guideRevision = revision
        self._shownStep, self._guardWarningUntil, self._sawChase, self._chaseEnded = nil, nil, nil, nil
        self._lastGate, self._lastKnockdowns, self._recoveryUntil = nil, nil, nil
        table.clear(self._contextSeen)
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
    elseif kind == "Collect" then
        local display = self:FindOwned("SlotSwordDisplay", slot)
        local anchor = display and Loader:Find(display, "CollectArea")
        local visual = anchor and Loader:Find(anchor, "AnimationTarget")
        return anchor, 5, visual and visual.Value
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

--- 每次只显示当前操作，后续轮次在寻路或摆放阶段使用对应的进度文案。
--- @param target table 服务端同步的当前目标。
--- @return string 已翻译的提示。
function Guide:Format(target)
    local kind, step = target.type, target.step
    local key = kind
    if (kind == "Upgrade" or kind == "Unlock") and target.short and target.short > 0 then
        key = kind .. "Short"
    elseif step >= 9 then
        if kind == "NeedOre" then
            if step == 11 or step == 12 then
                key = step == 11 and "Fill" or "Last"
            end
        elseif kind == "Place" then
            key = if step == 9 and target.newSlot then "SecondPlace"
                elseif step == 12 then "Last" else "PlaceAgain"
        elseif kind == "Upgrade" then
            key = "UpgradeAgain"
        elseif kind == "Carry" or kind == "Smelt" or kind == "Forge" then
            key = kind .. "Again"
        end
    end
    local format = Utility.NumberToText
    return Text.Tr(TranslationTexts[key], {
        price = format(target.price or 0), short = format(target.short or 0), pending = format(target.pending or 0),
    })
end

--- 根据实际车位、所在矿层和掉落物选择当下可执行的操作。
--- @param target table 服务端同步的采矿目标。
--- @param humanoid Humanoid 当前角色。
--- @param root BasePart 当前角色根部。
function Guide:ShowMining(target, humanoid, root)
    local now = os.clock()
    local seat = humanoid.SeatPart
    local riding = seat and seat:GetAttribute("MineRideSeat")
    local first = target.step == 1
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
    local preferredZone = if first then 1 else player:GetAttribute("TutorialMineZone") or 1
    for id, config in _G.GameConfig.MineLevelOreData do
        local candidate = Loader:FindFromWorkspace(config.ZonePath)
        if candidate and (not first or id == 1) and (not riding or id == preferredZone) then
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
    local knockdowns = humanoid:GetAttribute("GuardKnockdowns") or 0
    if seat and seat:GetAttribute("MineBombHit") or Mining.IsKnockedDown(humanoid) then
        self._instruction.Visible = false
        self:HideGuideArrow()
        return
    elseif target.bagFull then
        key = "BagFull"
    elseif riding and seat:GetAttribute("MineBomb") and first and not target.trapDone then
        key, control = "Trap", "Switch"
    elseif riding and seat:GetAttribute("AutoReturning") then
        self._instruction.Visible = false
        self:HideGuideArrow()
        return
    elseif first and humanoid:GetAttribute("GuardZone") and not self._chaseEnded then
        self._sawChase = true
        key = "Chase"
    else
        if self._sawChase then
            self._chaseEnded = true
        end
        if knockdowns > (self._lastKnockdowns or 0) then
            self._recoveryUntil = now + 2.5
        end
        self._lastKnockdowns = knockdowns
        if carrying then
            if riding then
                key = "Return"
                self._focusButton = Loader:Find(self._gui.Parent, "Main.HUD.TopNav.Home")
            elseif dockDistance and dockDistance <= 28 then
                key, anchor = "Carry", Loader:FindFromWorkspace("BlockMeshs.ground")
            else
                key = if first and now < (self._recoveryUntil or 0) then "StillCarrying"
                    elseif cart and cartDistance <= cart.Board.MaxActivationDistance then "Return" else "Pickup"
                anchor = cart
            end
        elseif riding then
            key = if besideZone then "ExitCart" elseif first then "Drive" else "DriveAgain"
            anchor = besideZone and zone
            control = first and not besideZone and "Forward" or nil
        elseif onFoot then
            local folder = Loader:FindFromWorkspace("Decorations.MineLevelOres.Level" .. zoneId)
            local rock, drop, rockDistance, dropDistance
            if folder then
                for index, model in folder:GetChildren() do
                    if model:IsA("Model") and model.PrimaryPart then
                        local distance = (model.PrimaryPart.Position - root.Position).Magnitude
                        if model.Name == "DroppedOre" and (not dropDistance or distance < dropDistance) then
                            drop, dropDistance = model, distance
                        elseif (model:GetAttribute("RemainingHits") or 0) > 0 and (not rockDistance or distance < rockDistance) then
                            rock, rockDistance = model, distance
                        end
                    end
                end
            end
            anchor = drop or rock or zone
            if first and now < (self._recoveryUntil or 0) then
                key = "Retry"
            elseif first and not self._guardWarningUntil and rockDistance and rockDistance < 42 then
                self._guardWarningUntil = now + 2
                key = "Guard"
            elseif now < (self._guardWarningUntil or 0) then
                key = "Guard"
            else
                key = if drop then "Pickup" elseif first then "Break" else "BreakAgain"
            end
        else
            anchor = cart or dock
            key = if cart and cartDistance <= cart.Board.MaxActivationDistance then "Board"
                elseif first then "Mine" elseif target.step == 11 then "Fill" elseif target.step == 12 then "Last" else "NeedOre"
        end
    end
    self._instruction.Text = Text.Tr(TranslationTexts[key])
    if control then
        local mode = if UserInputService.PreferredInput == Enum.PreferredInput.Touch then RideControls.GetTouchMode() else "Keys"
        self._instruction.Text ..= "  " .. Text.Tr(TranslationTexts[control .. mode])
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

--- 情境提示短暂占用主栏，收款提醒只展示一次，避免反复覆盖后续主线。
--- @param target table 当前主线目标。
--- @param humanoid Humanoid 当前角色。
--- @param root BasePart 当前角色根部。
--- @return boolean 是否已显示情境提示。
function Guide:ShowContext(target, humanoid, root)
    local now = os.clock()
    local player = self:GetPlayerNode()
    local level = player:GetAttribute("TutorialGateLevel")
    local levels = self:GetTable(Fields.UpgradeWorkshop)
    local key, row, destination
    local atBase = self:IsInsideBase(root)
    if level ~= self._lastGate then
        self._gateBaseUntil = nil
        self._lastGate, self._gateUntil = level, now + 3
        self._readyUntil = nil
    end
    if level and Workshop.GetLevel(levels.strength) >= level then
        self._readyUntil = self._readyUntil or now + 4
        if now < self._readyUntil then
            key = "GateReady"
            destination = if humanoid.SeatPart then Loader:FindFromWorkspace("Decorations.MineRailRide.Gates." .. (player:GetAttribute("TutorialGateName") or ""))
                else Loader:FindFromWorkspace("Decorations.MineRailRide.Lanes.Lane2.Cart.Seat")
        end
    elseif level and now < self._gateUntil then
        key = "GateWeak"
    elseif level then
        if atBase then
            self._gateBaseUntil = self._gateBaseUntil or now + 4
        end
        local button, opened = self:FindWorkshopButton("Strength")
        if now < self._gateUntil + 3 or atBase and (now < self._gateBaseUntil or opened and self._contextRow == "Strength") then
            key, row = "GateUpgrade", atBase and "Strength"
        end
    end
    if not key and atBase then
        local cash = self:GetNumber(Fields.Money)
        for index, id in {"forge", "income"} do
            local seen = if id == "forge" then target.forgeHintSeen else target.incomeHintSeen
            if levels[id] == 0 and (not seen or self._contextSeen[id]) and cash >= Workshop.GetPrice(id, 0) then
                local name = if id == "forge" then "Forge" else "Income"
                if not self._contextSeen[id] then
                    self._contextSeen[id] = now + 4
                    FX.Network:SendMsgToServer("C2S_TutorialHint", name .. "Hint", target.step)
                end
                local button, opened = self:FindWorkshopButton(name)
                if now < self._contextSeen[id] or (opened and self._contextRow == name) then
                    row, key = name, if id == "forge" then "ForgeUpgradeHint" else "IncomeHint"
                    break
                end
            end
        end
    end
    self._contextRow = row
    if not key and atBase and target.canCollectMultiplier and target.step >= 9 and not self._contextSeen.income then
        local anchor, distance = self:FindWorldTarget({type = "Collect", slot = target.incomeSlot})
        if anchor and now < (self._contextSeen.collect or math.huge) then
            self._contextSeen.collect = self._contextSeen.collect or now + 4
            self._focusWorldTarget, self._focusWorldDistance = anchor, distance
            self._contextCollect = true
            self._instruction.Text = Text.Tr(TranslationTexts.Collect)
            self:HideGuideArrow()
            return true
        end
    end
    if not key then
        return false
    end
    self._instruction.Text = Text.Tr(TranslationTexts[key], {level = level or 0})
    self._focusButton = row and self:FindWorkshopButton(row)
    self._focusMask = row == "Income"
    if destination then
        self:ShowGuideArrowToPosition(destination:GetPivot().Position)
    else
        self:HideGuideArrow()
    end
    return true
end

--- 刷新步骤说明与路线；解锁槽位时，待领收益足够补齐差额才指向收款按钮。
function Guide:Refresh()
    local target = self._guideTarget
    local character = self:GetPlayerCharacter()
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = humanoid and humanoid.Health > 0 and humanoid.RootPart
    local visible = target and target.type ~= "None" and root ~= nil and root ~= false
    local hidden = visible and target.type == "Hidden"
    self._instruction.Visible = visible and not hidden or false
    self._toggle.Visible = visible and target.step >= 9 and target.step <= 12 or false
    local forge = self:GetNumber(Fields.ForgeStation) > 0 and self:RequireComponent("CForgeComp")
    local forgeButton, forgeKey, resultDisplayOrder
    if forge and self._instruction.Visible then
        forgeButton, forgeKey, resultDisplayOrder = forge:GetTutorialFocus()
    end
    self._forgeFocusDisplayOrder = resultDisplayOrder and resultDisplayOrder + 1
    self._instructionGui.DisplayOrder = resultDisplayOrder and resultDisplayOrder + 2 or self._instructionDisplayOrder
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
    self._focusForgeLeave = false
    self._focusMask, self._contextCollect = false, false
    if not visible or hidden or forge or target.type == "Strength" then
        self._contextRow = nil
    end
    if self._toggle.Visible then
        self._toggleCaption.Text = Text.Tr(hidden and TranslationTexts.Show or TranslationTexts.Hide)
    end
    if not self._instruction.Visible or self:IsBlockedByPopup(target) then
        self._instruction.Visible = false
        self:HideGuideArrow()
        return
    end
    local seat = humanoid.SeatPart
    local danger = humanoid:GetAttribute("GuardZone") or Mining.IsKnockedDown(humanoid)
        or seat and (seat:GetAttribute("MineBomb") or seat:GetAttribute("MineBombHit"))
    if self._notice.Visible and not danger then
        self._instruction.Visible = false
        if forgeKey == "ForgeLeave" then
            self._focusButton, self._focusForgeLeave = forgeButton, true
        end
        local nextZone = self._noticeStep == "GateBroken" and self:GetPlayerNode():GetAttribute("TutorialMineZone")
        local config = nextZone and _G.GameConfig.MineLevelOreData[nextZone]
        local zone = config and Loader:FindFromWorkspace(config.ZonePath)
        if zone and seat then
            local position = Vector3.new(seat.Position.X, seat.Position.Y, zone.Position.Z)
            self:ShowGuideArrowToPosition(position)
        else
            self:HideGuideArrow()
        end
        return
    end
    if target.type ~= "Complete" and self._shownStep ~= target.step then
        self._shownStep = target.step
        FX.Network:SendMsgToServer("C2S_TutorialHint", "Shown", target.step)
    end
    if forge and target.type ~= "Complete" then
        self._focusButton = forgeButton
        self._focusMask = target.step <= 4 and forgeKey ~= "ForgePending"
        self._instruction.Visible = forgeKey ~= nil
        if forgeKey then
            self._instruction.Text = Text.Tr(TranslationTexts[forgeKey])
        end
        self:HideGuideArrow()
        return
    end
    if target.type == "BuyMultiplier" then
        self._contextRow = nil
        self._instruction.Visible = not danger and self:NeedsMultiplier(target)
        if self._instruction.Visible then
            self._focusButton = Loader:Find(self._gui.Parent, "Main.HUD.MoneyMultiplier")
            self._instruction.Text = self:Format(target)
        end
        self:HideGuideArrow()
        return
    end
    if not danger and target.type ~= "Strength" and target.type ~= "SmeltPending" and target.type ~= "Pending"
        and not target.carrying and self:ShowContext(target, humanoid, root) then
        return
    end
    if target.type == "Complete" then
        self._instruction.Visible = false
        self:HideGuideArrow()
        return
    end
    if target.type == "Mine" or target.type == "NeedOre" then
        self:ShowMining(target, humanoid, root)
        return
    end
    if target.step == 8 and target.short and target.short > 0 then
        local remaining = target.short - target.pending
        if remaining > 0 then
            self._instruction.Text = Text.Tr(TranslationTexts.SaveForSlot, {short = Utility.NumberToText(remaining)})
            self:HideGuideArrow()
            return
        end
        self._instruction.Text = Text.Tr(TranslationTexts.CollectForSlot, {short = Utility.NumberToText(target.short)})
    else
        self._instruction.Text = self:Format(target)
    end
    local worldTarget, distance, visibleModel = self:FindWorldTarget(target)
    local button
    if target.type == "Strength" then
        local inWorkshop
        button, inWorkshop = self:FindWorkshopButton("Strength")
        self._instruction.Text = Text.Tr(if inWorkshop then TranslationTexts.StrengthRow else TranslationTexts.Strength)
    end
    if button and button:IsA("GuiObject") and button.Visible then
        self._focusButton = button
    end
    if worldTarget and worldTarget:IsA("PVInstance") then
        if target.type ~= "Carry" then
            self._focusWorldTarget, self._focusWorldDistance = worldTarget, distance
        end
        local position = worldTarget:GetPivot().Position
        local collecting = target.type == "Collect"
        local showRoute = if collecting then not self:IsInsideBase(root) else (position - root.Position).Magnitude > distance
        if showRoute then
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

--- 释放步骤说明层、里程碑扫光、消息订阅及自建节点；箭头及引导订阅由基类释放。
function Guide:Dtor()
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
