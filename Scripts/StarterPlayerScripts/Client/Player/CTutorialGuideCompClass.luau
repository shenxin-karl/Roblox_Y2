-- 项目引导读取服务端目标，显示任务、路线和首次抓矿的操作提示。
local CollectionService = game:GetService("CollectionService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local FX = _G.FX
local Loader = FX.Loader
local Text = FX.Text
local Fields = _G.PlayerDataConfig
local Tutorial = Loader:RequireShared("Scripts.Game.Shared.TutorialGuideConfig")
local Mining = Loader:RequireShared("Scripts.Game.Shared.MiningSettings")
local Forge = Loader:RequireShared("Scripts.Game.Shared.ForgeSettings")
local Utility = Loader:RequireShared("Scripts.Game.Shared.GameUtility")
local TextPrompt = Loader:RequireShared("Scripts.Framework.Client.FCTextPrompt")
local UIRoot = Loader:RequireShared("Scripts.Framework.Client.FCUIRoot")
local TranslationTexts = Text.Define("Y2Tutorial", {
    Mine = "Take an open claw seat around the central quarry.",
    NeedOre = "You need {oreNeeded:int} ore. Take an open claw seat around the central quarry.",
    CastClaw = "Use the arrows to aim, then press the launch button to grab ore.",
    MiningSit = "Hold the Sit button to take a seat.",
    MiningLeft = "Press or hold the left arrow to turn the claw left.",
    MiningRight = "The claw turned left! Now press or hold the right arrow.",
    MiningConfirm = "The claw turned right! Select OK to continue.",
    MiningAim = "Aim at a rock with the arrows, then press Fire.",
    MiningReeling = "Wait for the claw to return.",
    MiningRetry = "The claw came back empty. Adjust your aim and press Fire again.",
    MiningKeep = "You caught some ore! Select Keep to take it and leave the seat.",
    Carry = "Carry the ore out of the quarry and back to your base.",
    Smelt = "Use your furnace to make a sword blank ({ore:int}/{oreNeeded:int} ore).",
    Forge = "Equip your sword blank and put it on your workbench.",
    ForgeStrike = "Press Strike to hammer the sword blank.",
    ForgeFinish = "Press Finish Sword to collect your weapon when you are ready.",
    ForgeCollect = "Collect your weapon to continue.",
    ForgeLeave = "Leave the forge to continue.",
    Pending = "Make room in your backpack, then collect the finished weapon at your workbench.",
    Place = "Equip your homemade weapon and place it in your base to earn cash.",
    Replace = "Remove the weapon in this slot, then place your homemade weapon here.",
    NoSlot = "Free up a starter slot for a homemade weapon.",
    Upgrade = "Upgrade a homemade weapon one level for ${price}.",
    UpgradeShort = "Upgrade for ${price}. You need ${short} more; ${pending} is waiting to be collected at your base.",
    Luck = "Open Upgrades and upgrade furnace luck for ${price}.",
    Collect = "Step onto the green button below your weapon to collect its earnings.",
    LuckCollect = "Step onto a weapon's green button to collect cash. You need ${short} more to upgrade furnace luck.",
    Unlock = "Unlock this weapon slot for ${price}.",
    UnlockShort = "Unlock this slot for ${price}. You need ${short} more.",
    Second = "Make another weapon and check the new blank's luck. {action}",
    SecondPlace = "Place your second homemade weapon in this slot.",
    UpgradeAgain = "Choose a homemade weapon and upgrade it once more. {action}",
    Fill = "Make and place more weapons ({count:int}/{goal:int} placed). {action}",
    Last = "Fill the last starter slot ({count:int}/{goal:int} placed). {action}",
    FirstWeapon = "You forged your first weapon!",
    FirstIncome = "Your weapon is now earning cash!",
    Complete = "All six weapons are earning cash!",
    Hide = "Hide tips",
    Show = "Show tips",
})
local Guide = FX.Class("CTutorialGuideCompClass", "FCTutorialGuideCompClass")
local Yellow = Color3.fromRGB(255, 215, 60)
local MilestoneTexts = {
    ["6"] = TranslationTexts.FirstWeapon,
    ["7"] = TranslationTexts.FirstIncome,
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

--- 复用框架的黄色步骤说明和通用提示避让；按钮及高亮保留在项目层。
function Guide:OnReady()
    local playerGui = Loader:Here(self:GetPlayerNode(), "PlayerGui", math.huge)
    local commonUI = self:RequireComponent("CCommonUICompClass")
    self._instructionGui, self._instruction = TextPrompt.CreateInstruction(self, playerGui, commonUI.Tips)
    self._instructionDisplayOrder = self._instructionGui.DisplayOrder
    self._instruction.Visible = false
    local gui = Instance.new("ScreenGui")
    gui.Name = "TutorialHint"
    gui.DisplayOrder = 40
    gui.ResetOnSpawn = false
    gui.Parent = playerGui
    self._gui = gui
    local toggle = Instance.new("TextButton")
    toggle.Name = "TutorialToggle"
    toggle.Visible = false
    toggle.AutoLocalize = false
    toggle.AnchorPoint = Vector2.new(0.5, 0)
    toggle.Position = UDim2.new(0.5, 0, 0, 115)
    toggle.Size = UDim2.fromOffset(100, 27)
    toggle.TextColor3 = Color3.new(1, 1, 1)
    toggle.BackgroundColor3 = Color3.fromRGB(30, 24, 18)
    toggle.Font = Enum.Font.GothamBold
    toggle.TextSize = 13
    toggle.Parent = gui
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
    local noticeArea = Instance.new("Frame")
    noticeArea.Name = "TutorialMilestoneNotice"
    noticeArea.BackgroundTransparency = 1
    noticeArea.AnchorPoint = Vector2.new(0.5, 1)
    -- 与矿石刷新扫光错开，两个提示同时出现时各占一行。
    noticeArea.Position = UDim2.new(0.5, 0, 1, -158)
    noticeArea.Size = UDim2.new(0.9, 0, 0, 64)
    noticeArea.Parent = UIRoot.Get()
    self._noticeArea = noticeArea
    self._notice, self._noticeEffect = TextPrompt.CreateReminder(noticeArea)
    self._pendingMilestones = {}
    self:CreateActionFocus(playerGui)
    self._actionFocusDisplayOrder = self._actionFocusGui.DisplayOrder
    FX.Network:RegServerMsgCallback("S2C_TutorialMilestone", self.ShowMilestone, self)
    self:TrackConnection(_G.FC.Localization.Changed:Connect(function()
        if self._notice.Visible then
            self._notice.Text = Text.Tr(self._noticeText)
        end
    end))
    Guide.Super.OnReady(self)
    self:OnGuideDataChanged(self:GetTable(Fields.Guide))
    local elapsed = 0
    --- 定期重定位流入客户端的场景对象和移动中的 HUD。
    --- @param dt number 距上帧的秒数。
    self:TrackConnection(RunService.Heartbeat:Connect(function(dt)
        elapsed += dt
        if elapsed >= 0.15 then
            elapsed = 0
            if self._notice.Visible and os.clock() >= self._noticeUntil then
                self._notice.Visible = false
                local nextMilestone = table.remove(self._pendingMilestones, 1)
                if nextMilestone then
                    self:ShowMilestone(nextMilestone)
                end
            end
            self:Refresh()
        end
    end))
    self:Refresh()
end

--- 创建遮罩和提示箭头，保留原生座椅提示和操作按钮的输入。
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
    local arrow = Instance.new("TextLabel")
    arrow.Name = "ActionArrow"
    arrow.AnchorPoint = Vector2.new(0.5, 0.5)
    arrow.Size = UDim2.fromOffset(32, 32)
    arrow.BackgroundTransparency = 1
    arrow.AutoLocalize = false
    arrow.Font = Enum.Font.GothamBold
    arrow.Text = "↓"
    arrow.TextSize = 32
    arrow.TextColor3 = Yellow
    arrow.TextStrokeTransparency = 0
    arrow.Parent = canvas
    self._actionArrow = arrow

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
    end))
end

--- 根据同步目标识别首次抓矿，引导完成后的补矿沿用自由操作。
--- @return boolean 当前是否处于首次抓矿目标。
function Guide:IsFirstMiningStep()
    local target = self._guideTarget
    return target ~= nil and target.step == 1 and target.type == "Mine"
end

--- 首把剑的制作、摆放、领取和升级直到首次解锁槽位都使用遮罩，后续轮次只显示箭头。
--- @param target table 服务端同步的当前引导目标。
--- @return boolean 是否需要压暗目标四周。
function Guide:UsesActionMask(target)
    return target.firstUnlock == true or (target.step ~= nil and target.step < 8)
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

--- 用向下箭头标记操作点；靠近屏幕上缘时改从按钮下方向上指。
--- @param position Vector2 目标左上角在提示层内的位置。
--- @param size Vector2 目标在提示层中的尺寸。
function Guide:ShowActionArrow(position, size)
    local viewport = self._actionCanvas.AbsoluteSize
    local below = position.Y < 32
    local x = math.clamp(position.X + size.X / 2, 16, math.max(16, viewport.X - 16))
    local y = math.clamp(if below then position.Y + size.Y + 18 else position.Y - 18, 16, math.max(16, viewport.Y - 16))
    self._actionArrow.Position = UDim2.fromOffset(x, y)
    self._actionArrow.Rotation = if below then 180 else 0
end

--- 投影引擎当前显示的工位、槽位或空座椅的原生提示。
--- @param root BasePart 存活角色的根部。
--- @param target Instance? 已选定的交互锚点；为空时查找最近的空座椅。
--- @return Vector2? 原生提示在视口中的中心。
function Guide:FindPromptFocus(root, target)
    local camera = workspace.CurrentCamera
    if not camera then
        return nil
    end
    local closest, position = math.huge, nil
    for prompt in pairs(self._shownPrompts) do
        local anchor = prompt.Parent
        local seat = not target and anchor and anchor:IsA("Attachment") and anchor.Parent
        if anchor and prompt.Enabled and (anchor == target
            or (seat and prompt.Name == "SitPrompt" and seat:GetAttribute(Mining.SeatVacantAttribute))) then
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

--- 按帧跟随当前步骤的实际交互目标，移动、重生和切换步骤时不保留旧亮区。
function Guide:UpdateActionFocus()
    self._miningFocusText = nil
    local target = self._guideTarget
    local character = self:GetPlayerCharacter()
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = humanoid and humanoid.Health > 0 and humanoid.RootPart
    if not root or not target then
        self._actionFocusGui.Enabled = false
        return
    end

    local center
    local button = self._focusGuideTarget == target and self._focusButton
    local kind = target.type
    local useMask = self:UsesActionMask(target)
    if not button and (kind == "Mine" or kind == "NeedOre") and not character:GetAttribute(Mining.CarryAttribute) then
        local seat = humanoid.SeatPart
        if not seat then
            center = self:FindPromptFocus(root)
            if center then
                self._miningFocusText = "MiningSit"
            end
        elseif self:IsFirstMiningStep() and seat:GetAttribute(Mining.SeatAttribute) then
            local mining = self:GetComponent("CMiningComp")
            self._miningFocusText, button = mining:GetMiningTutorialFocus()
        end
    elseif not button and self._focusGuideTarget == target then
        local anchor = self._focusWorldTarget
        if anchor and anchor:IsDescendantOf(workspace) then
            if not useMask or kind == "Upgrade" or kind == "Collect" or kind == "LuckCollect" then
                local camera = workspace.CurrentCamera
                local position = anchor:GetPivot().Position
                if camera and (root.Position - position).Magnitude <= self._focusWorldDistance then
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
    local position, size
    if button and button.Visible and button.AbsoluteSize.X > 0 then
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
    self._actionArrow.Visible = not useMask
    if useMask then
        self:ShowActionFocus(position, size)
    else
        self:ShowActionArrow(position, size)
    end
    self._actionFocusGui.Enabled = true
end

--- 依次显示服务端首次确认的进展，避免后到的里程碑盖过当前提示。
--- @param step string 服务端已达成的里程碑编号。
function Guide:ShowMilestone(step)
    local definition = MilestoneTexts[step]
    if definition then
        if self._notice.Visible then
            table.insert(self._pendingMilestones, step)
            return
        end
        self._noticeText = definition
        self._noticeUntil = os.clock() + 3
        TextPrompt.SetReminderText(self._notice, self._noticeEffect, Text.Tr(definition), false)
    end
end

--- 引导重开时清理上一轮的提示队列和步骤回执，再交给框架切换目标。
--- @param guideData table 服务端同步的引导数据。
function Guide:OnGuideDataChanged(guideData)
    local revision = guideData and guideData.revision
    if revision ~= self._guideRevision then
        self._guideRevision = revision
        self._shownStep = nil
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

--- 使用已发布的动态矿石，以及当前基地分配对应的工位和槽位。
--- @param target table 服务端允许展示的目标。
--- @param root BasePart 存活角色根部。
--- @param seatedAtMine boolean 当前是否坐在矿区操作椅上。
--- @return Instance? 世界目标。
--- @return number? 触发高亮的距离。
--- @return Instance? 可见的高亮模型（交互锚点透明时使用）。
function Guide:FindWorldTarget(target, root, seatedAtMine)
    local kind, slot = target.type, target.slot
    local baseId = self:GetNumber(Fields.BaseId)
    if kind == "Mine" or kind == "NeedOre" then
        local seats = not seatedAtMine and Loader:FindFromWorkspace(Mining.SeatsPath)
        if not seats then
            return nil
        end
        local distance, result = math.huge, nil
        for index, chair in ipairs(seats:GetChildren()) do
            local seat = Loader:Find(chair, "Seat")
            if seat and seat:GetAttribute(Mining.SeatVacantAttribute) then
                local magnitude = (seat.Position - root.Position).Magnitude
                if magnitude < distance then
                    distance, result = magnitude, seat
                end
            end
        end
        return result, 5, result and result.Parent
    elseif kind == "Carry" then
        return Loader:FindFromWorkspace("BlockMeshs.bases.base" .. baseId .. ".BaseLower.Architecture.LowerFloor"), 9
    elseif kind == "Smelt" or kind == "Forge" or kind == "Pending" then
        if target.inForge then
            return nil
        end
        local workshop = Forge.FindPersonalWorkshop(baseId)
        local part = kind == "Smelt" and Forge.PersonalFurnacePart or Forge.PersonalForgePart
        return workshop and Loader:Find(workshop, part), Forge.PersonalInteractDistance
    elseif kind == "Collect" or kind == "LuckCollect" then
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

--- 先指 HUD 的升级入口；工坊打开后指向熔炼行按钮。
--- @return GuiObject? 当前可见的目标按钮。
function Guide:FindLuckButton()
    local screen = self._gui.Parent:FindFirstChild("UpgradeWorkshopUI")
    local popup = screen and screen:FindFirstChild("PopupPanelImg")
    if screen and screen.Enabled and popup and popup.Visible then
        return Loader:Find(popup, "SmeltRowImg.UpgradeBtn")
    end
    return Loader:Find(self._gui.Parent, "Main.HUD.SideNav.Upgrade")
end

--- 生成一条当前任务，使用实际金币费用、待领收益与当前摆放数量。
--- @param target table 服务端同步的当前目标。
--- @param seatedAtMine boolean 当前是否坐在矿区操作椅上。
--- @return string 已翻译的提示。
function Guide:Format(target, seatedAtMine)
    local kind, step = target.type, target.step
    local key = kind
    if (kind == "Mine" or kind == "NeedOre") and self._miningFocusText then
        key = self._miningFocusText
    elseif seatedAtMine and (kind == "Mine" or kind == "NeedOre") then
        key = "CastClaw"
    elseif (kind == "Upgrade" or kind == "Unlock") and target.short and target.short > 0 then
        key = kind .. "Short"
    end
    local format = Utility.NumberToText
    local action = Text.Tr(TranslationTexts[key], {
        price = format(target.price or 0), short = format(target.short or 0), pending = format(target.pending or 0),
        ore = Tutorial.RequiredOre, oreNeeded = Tutorial.RequiredOre,
    })
    if step == 9 then
        if kind == "Place" then
            return Text.Tr(TranslationTexts.SecondPlace)
        end
        return Text.Tr(TranslationTexts.Second, {action = action})
    elseif step == 10 then
        return Text.Tr(TranslationTexts.UpgradeAgain, {action = action})
    elseif step == 11 or step == 12 then
        return Text.Tr(TranslationTexts[step == 11 and "Fill" or "Last"],
            {action = action, count = target.count, goal = target.goal})
    end
    return action
end

--- 刷新步骤说明、真实操作目标与路线；六槽完成只显示短暂扫光。
function Guide:Refresh()
    local target = self._guideTarget
    local character = self:GetPlayerCharacter()
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = humanoid and humanoid.Health > 0 and humanoid.RootPart
    local visible = target and target.type ~= "None" and target.type ~= "Complete" and root ~= nil and root ~= false
    local hidden = visible and target.type == "Hidden"
    self._instruction.Visible = visible and not hidden or false
    self._toggle.Visible = visible and target.step >= 9 and target.step <= 12 or false
    local forge = self:GetNumber(Fields.ForgeStation) > 0 and self:RequireComponent("CForgeComp")
    local forgeButton, forgeKey, resultDisplayOrder
    if forge and self._instruction.Visible then
        forgeButton, forgeKey, resultDisplayOrder = forge:GetTutorialFocus()
    end
    self._actionFocusGui.DisplayOrder = resultDisplayOrder and resultDisplayOrder + 1 or self._actionFocusDisplayOrder
    self._instructionGui.DisplayOrder = resultDisplayOrder and resultDisplayOrder + 2 or self._instructionDisplayOrder
    local board = self._toggle.Visible and forge and forge:GetTutorialToggleParent()
    local toggleParent = board or self._gui
    if self._toggle.Parent ~= toggleParent then
        if board then
            self._toggle.AnchorPoint = Vector2.new(1, 1)
            self._toggle.Position = UDim2.fromScale(0.945, 0.989)
            self._toggle.Size = UDim2.fromOffset(186, 30)
            self._toggle.TextSize = 22
        else
            self._toggle.AnchorPoint = Vector2.new(0.5, 0)
            self._toggle.Position = UDim2.new(0.5, 0, 0, 115)
            self._toggle.Size = UDim2.fromOffset(100, 27)
            self._toggle.TextSize = 13
        end
        self._toggle.Parent = toggleParent
    end
    self._highlight.Adornee = nil
    self._focusGuideTarget, self._focusButton, self._focusWorldTarget = target, nil, nil
    if self._toggle.Visible then
        self._toggle.Text = Text.Tr(hidden and TranslationTexts.Show or TranslationTexts.Hide)
    end
    if not self._instruction.Visible then
        self:HideGuideArrow()
        return
    end
    local seat = humanoid.SeatPart
    local seatedAtMine = seat ~= nil and seat:GetAttribute(Mining.SeatAttribute) == true
    if target.type ~= "Complete" and self._shownStep ~= target.step then
        self._shownStep = target.step
        FX.Network:SendMsgToServer("C2S_TutorialHint", "Shown", target.step)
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
    if self:IsFirstMiningStep() and character:GetAttribute(Mining.CarryAttribute) then
        target = {type = "Carry", step = target.step}
    end
    self._instruction.Text = self:Format(target, seatedAtMine)
    local button = target.type == "Luck" and self:FindLuckButton()
    if button and button:IsA("GuiObject") and button.Visible then
        self._focusButton = button
    end
    local worldTarget, distance, visibleModel = self:FindWorldTarget(target, root, seatedAtMine)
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

--- 释放步骤说明层、扫光、消息订阅及自建节点；箭头及引导订阅由基类释放。
function Guide:Dtor()
    if self._noticeArea then
        FX.Network:UnRegServerMsgCallback("S2C_TutorialMilestone")
        self._noticeEffect:Destroy()
        self._noticeArea:Destroy()
    end
    if self._toggle then
        self._toggle:Destroy()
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
