-- 屏幕交互面板统一管理原生提示的选择、输入和展示。
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local FX = _G.FX
local ActionButton = FX.Loader:RequireFromParent(script, "CActionButton")
local UI = FX.Class("CInteractionUICompClass", "FCUICompClass")

local Style = {
    Width = 176,
    Height = 48,
    Gap = 8,
    MinTouchHeight = 36,
    MinTouchScale = 0.72,
    TouchScaleHeight = 560,
    DesktopScale = 1.25,
    Corner = 10,
    Margin = 16,
    TouchBottom = 112,
    Base = Color3.fromRGB(15, 37, 73),
    Button = Color3.fromRGB(67, 146, 225),
    Hover = Color3.fromRGB(86, 169, 241),
    Disabled = Color3.fromRGB(74, 89, 110),
    Text = Color3.fromRGB(249, 253, 255),
    DisabledText = Color3.fromRGB(185, 198, 214),
    Shortcut = Color3.fromRGB(23, 58, 111),
    DisabledShortcut = Color3.fromRGB(39, 51, 68),
    Font = Enum.Font.GothamBold,
    TextSize = 18,
    MinTextSize = 15,
    Motion = TweenInfo.new(0.1),
}
local RefreshInterval = 0.08
local SwitchMargin = 0.65
local RepeatInterval = 0.22

--- @return string 全游戏共用的客户端交互组件名。
function UI:GetCompName()
    return "CInteractionUI"
end

--- 提前监听原生提示，以便服务端实例先复制、业务随后登记。
--- @param owner table 本地玩家对象。
function UI:Ctor(owner)
    UI.Super.Ctor(self, owner)
    self._actions, self._shown, self._rows = {}, {}, {}
    self._targetAnchors = {}
    self._dirty = true
    self:TrackConnection(ProximityPromptService.PromptShown:Connect(function(prompt)
        if prompt:GetAttribute("ScreenInteraction") then
            self._shown[prompt] = true
            self._dirty = true
        end
    end))
    self:TrackConnection(ProximityPromptService.PromptHidden:Connect(function(prompt)
        if self._shown[prompt] then
            self._shown[prompt] = nil
            self._dirty = true
        end
    end))
end

--- 在独立安全区内创建自动适配高度的按钮列表。
function UI:OnReady()
    local screen = Instance.new("ScreenGui")
    screen.Name = "ScreenInteractionUI"
    screen.ResetOnSpawn = false
    screen.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
    self._rootNode = screen

    local bounds = Instance.new("Frame")
    bounds.Name = "SafeArea"
    bounds.Size = UDim2.fromScale(1, 1)
    bounds.BackgroundTransparency = 1
    bounds.Parent = screen
    self._bounds = bounds

    local group = Instance.new("CanvasGroup")
    group.Name = "InteractionGroup"
    group.AnchorPoint = Vector2.new(1, 1)
    group.BackgroundTransparency = 1
    group.GroupTransparency = 1
    group.Visible = false
    group.Parent = bounds
    self._group = group
    self._groupScale = Instance.new("UIScale")
    self._groupScale.Parent = group

    local list = Instance.new("Frame")
    list.Name = "Actions"
    list.Size = UDim2.fromScale(1, 1)
    list.BackgroundTransparency = 1
    list.BorderSizePixel = 0
    list.Parent = group
    self._list = list

    local layout = Instance.new("UIListLayout")
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, Style.Gap)
    layout.Parent = list
    self._layout = layout
    local playerGui = self:GetPlayerNode():WaitForChild("PlayerGui")
    self._playerGui = playerGui
    self._sideScale = FX.Loader:Here(playerGui, "Main.HUD.SideNav.ResponsiveScale")
    self:TrackConnection(self._sideScale:GetPropertyChangedSignal("Scale"):Connect(function()
        self:_Resize()
    end))
    local multiplier = FX.Loader:Find(playerGui, "Main.HUD.MoneyMultiplier")
    self._multiplier = multiplier
    if multiplier then
        for index, property in ipairs({"AbsolutePosition", "AbsoluteSize", "Visible"}) do
            self:TrackConnection(multiplier:GetPropertyChangedSignal(property):Connect(function()
                self:_Resize()
            end))
        end
    end

    self:TrackConnection(bounds:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        self:_Resize()
    end))
    self:TrackConnection(UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
        self._dirty = true
    end))
    self:TrackConnection(UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(function()
        self._dirty = true
    end))
    self:TrackConnection(UserInputService.InputBegan:Connect(function(input, processed)
        if processed or input.KeyCode == Enum.KeyCode.Unknown then
            return
        end
        for index, row in ipairs(self._rows) do
            local action = row.Action
            if action and action.Interactable and (action.Key == input.KeyCode or action.GamepadKey == input.KeyCode) then
                self:_Activate(action)
                break
            end
        end
    end))
    self:TrackConnection(ProximityPromptService:GetPropertyChangedSignal("Enabled"):Connect(function()
        self._dirty = true
        self:_Refresh()
    end))

    local elapsed = 0
    self:TrackConnection(RunService.Heartbeat:Connect(function(deltaTime)
        if not self._dirty and self._target == nil and next(self._shown) == nil then
            return
        end
        elapsed += deltaTime
        if elapsed >= RefreshInterval then
            elapsed = 0
            self:_Refresh()
        end
    end))
    screen.Parent = playerGui
end

--- 将原生提示用作范围检测；保留键避免 Unknown 吞掉鼠标，业务快捷键只由交互栏处理。
--- @param prompt ProximityPrompt 由调用方持有的范围检测提示。
--- @param targetId string 交互对象的稳定 ID，同一对象的所有操作共用。
--- @param actionId string 对象内唯一的操作 ID。
--- @param priority number 数字越小越靠上。
--- @param key Enum.KeyCode 键盘快捷键。
--- @param callback function 玩家执行操作时接收当前业务状态。
--- @param gamepadKey Enum.KeyCode? 手柄快捷键。
--- @param targetAnchor Instance? 可选对象锚点。为同一对象登记一次，避免不同操作的提示位置影响目标排序。
function UI:Register(prompt, targetId, actionId, priority, key, callback, gamepadKey, targetAnchor)
    prompt.Style = Enum.ProximityPromptStyle.Custom
    prompt.Exclusivity = Enum.ProximityPromptExclusivity.AlwaysShow
    prompt.ClickablePrompt = false
    prompt.KeyboardKeyCode = Enum.KeyCode.F13
    prompt.GamepadKeyCode = Enum.KeyCode.ButtonL3
    prompt:SetAttribute("ScreenInteraction", true)
    self._actions[prompt] = {
        Prompt = prompt,
        TargetId = targetId,
        Id = actionId,
        Priority = priority,
        Key = key,
        Callback = callback,
        GamepadKey = gamepadKey,
        TargetAnchor = targetAnchor,
        Revision = 0,
        Connection = prompt.Destroying:Connect(function()
            self:Unregister(prompt)
        end),
    }
    if targetAnchor then
        self._targetAnchors[targetId] = targetAnchor
    end
    self._dirty = true
end

--- 更新译文、业务状态与可用性。可见但禁用的操作继续参与同组排版。
--- @param prompt ProximityPrompt 已登记的操作。
--- @param text string 由业务模块翻译后的操作名。
--- @param visible boolean 是否为玩家展示并参与范围检测。
--- @param interactable boolean 当前是否允许触发。
--- @param state any 可选业务状态标识，变化时作废之前的按下。
--- @param key Enum.KeyCode? 同组原生提示占用快捷键时同步更新键帽和输入。
function UI:SetState(prompt, text, visible, interactable, state, key)
    local action = self._actions[prompt]
    if not action then
        return
    end
    key = key or action.Key
    if action.Text ~= text or action.Visible ~= visible or action.Interactable ~= interactable or action.State ~= state
        or action.Key ~= key then
        action.Key = key
        action.Text, action.Visible, action.Interactable, action.State = text, visible, interactable, state
        action.Revision += 1
        self._dirty = true
    end
    prompt.Enabled = visible
end

--- 释放流出、销毁或重新挂载的操作。
--- @param prompt ProximityPrompt 已移出的原生提示。
function UI:Unregister(prompt)
    local action = self._actions[prompt]
    if action then
        action.Connection:Disconnect()
        if action.TargetAnchor and self._targetAnchors[action.TargetId] == action.TargetAnchor then
            self._targetAnchors[action.TargetId] = nil
        end
        self._actions[prompt] = nil
        self._shown[prompt] = nil
        self._dirty = true
    end
end

--- @param anchor Instance 原生提示或整个交互对象的场景锚点。
--- @return Vector3 当前世界坐标。
local function GetAnchorPosition(anchor)
    return if anchor:IsA("Attachment") then anchor.WorldPosition else anchor:GetPivot().Position
end

--- @param root BasePart 存活角色的位置来源。
--- @param action table 业务登记的操作。
--- @return number? 在原生显示范围内的距离。
function UI:_GetDistance(root, action)
    local prompt = action.Prompt
    if not action.Visible or not prompt.Enabled or not prompt:IsDescendantOf(workspace) then
        return nil
    end
    local distance = (root.Position - GetAnchorPosition(prompt.Parent)).Magnitude
    return if distance <= prompt.MaxActivationDistance then distance else nil
end

--- 在原生可见的对象中找最近项，当前对象略远时保持选中。
--- @return string? 选中的目标 ID。
--- @return table 各可见操作的距离表。
function UI:_SelectTarget()
    local distances = {}
    local character = self:GetPlayerCharacter()
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = humanoid and humanoid.Health > 0 and humanoid.RootPart
    if not root or not character:IsDescendantOf(workspace) or not ProximityPromptService.Enabled
        or ActionButton.IsBlockedByPopup(self._playerGui) then
        return nil, distances
    end

    local closest, closestDistance, currentDistance = nil, math.huge, math.huge
    for prompt in pairs(self._shown) do
        local action = self._actions[prompt]
        local distance = action and self:_GetDistance(root, action)
        if distance then
            distances[action] = distance
            local target = action.TargetId
            local anchor = self._targetAnchors[target]
            local targetDistance = if anchor then (root.Position - GetAnchorPosition(anchor)).Magnitude else distance
            if targetDistance < closestDistance or (targetDistance == closestDistance and target < closest) then
                closest, closestDistance = target, targetDistance
            end
            if target == self._target then
                currentDistance = math.min(currentDistance, targetDistance)
            end
        end
    end
    if currentDistance < math.huge and currentDistance <= closestDistance + SwitchMargin then
        return self._target, distances
    end
    return closest, distances
end

--- 鼠标、触屏和键盘共用一个入口，提交前重新核对当前目标和距离。
--- @param action table 按下时对应的操作。
function UI:_Activate(action)
    if UserInputService:GetFocusedTextBox() or not action.Interactable then
        return
    end
    local target, distances = self:_SelectTarget()
    local now = os.clock()
    if target ~= self._target or action.TargetId ~= target or not distances[action]
        or now < (action.NextTrigger or 0) then
        return
    end
    action.NextTrigger = now + RepeatInterval
    action.Callback(action.State)
end

--- @param frame GuiObject 文本的父层。
--- @return TextLabel 使用统一字体和颜色的文本节点。
local function CreateLabel(frame)
    local label = Instance.new("TextLabel")
    label.AutoLocalize = false
    label.BackgroundTransparency = 1
    label.Font = Style.Font
    label.TextColor3 = Style.Text
    label.Text = ""
    label.Parent = frame
    return label
end

--- 统一刷新交互状态，复用行换绑目标时也更新按钮面和键帽。
--- @param row table 需要更新的按钮行。
local function ApplyRowStyle(row)
    local enabled = row.Button.Interactable
    local hovered = row.Button.GuiState == Enum.GuiState.Hover
    row.Face.BackgroundColor3 = if not enabled then Style.Disabled elseif hovered then Style.Hover else Style.Button
    row.Title.TextColor3 = if enabled then Style.Text else Style.DisabledText
    row.Shortcut.TextColor3 = row.Title.TextColor3
    row.Shortcut.BackgroundColor3 = if enabled then Style.Shortcut else Style.DisabledShortcut
end

--- 创建可复用的按钮行，输入始终绑定按下时的操作及状态。
--- @param index number 行的位置。
--- @return table 行节点和输入状态。
function UI:_CreateRow(index)
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(1, 0, 0, Style.Height)
    frame.LayoutOrder = index
    frame.BackgroundTransparency = 1
    frame.Parent = self._list

    local button = Instance.new("TextButton")
    button.Size = UDim2.fromScale(1, 1)
    button.Position = UDim2.fromScale(0.5, 0.5)
    button.AnchorPoint = Vector2.new(0.5, 0.5)
    button.AutoButtonColor = false
    button.BackgroundColor3 = Style.Base
    button.BorderSizePixel = 0
    button:SetAttribute("HoverEnabled", false)
    button:SetAttribute("UsesOwnClickSound", true)
    button.Selectable = false
    button.Text = ""
    button.Parent = frame

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, Style.Corner)
    corner.Parent = button
    local scale = Instance.new("UIScale")
    scale.Parent = button

    local face = Instance.new("Frame")
    face.Name = "Face"
    face.Size = UDim2.new(1, -4, 1, -5)
    face.Position = UDim2.fromOffset(2, 2)
    face.BorderSizePixel = 0
    face.Parent = button
    local faceCorner = corner:Clone()
    faceCorner.CornerRadius = UDim.new(0, Style.Corner - 2)
    faceCorner.Parent = face
    local gradient = Instance.new("UIGradient")
    gradient.Rotation = 90
    gradient.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(102, 144, 207))
    gradient.Parent = face
    local edge = Instance.new("UIStroke")
    edge.Thickness = 1
    edge.Transparency = 0.28
    edge.Color = Color3.fromRGB(187, 224, 255)
    edge.Parent = face
    local edgeGradient = Instance.new("UIGradient")
    edgeGradient.Rotation = 90
    edgeGradient.Transparency = NumberSequence.new(0, 0.85)
    edgeGradient.Parent = edge

    local title = CreateLabel(button)
    title.ZIndex = 2
    title.TextTruncate = Enum.TextTruncate.AtEnd
    title.TextStrokeColor3 = Style.Base
    title.TextStrokeTransparency = 0.65
    local shortcut = CreateLabel(button)
    shortcut.Name = "Shortcut"
    shortcut.ZIndex = 2
    shortcut.AnchorPoint = Vector2.new(0, 0.5)
    shortcut.BackgroundTransparency = 0
    shortcut.BorderSizePixel = 0
    shortcut.TextSize = 13
    local shortcutCorner = Instance.new("UICorner")
    shortcutCorner.CornerRadius = UDim.new(0, 6)
    shortcutCorner.Parent = shortcut
    local row = {Frame = frame, Button = button, Face = face, Title = title, Shortcut = shortcut}

    self:TrackConnection(button:GetPropertyChangedSignal("GuiState"):Connect(function()
        local pressed = button.GuiState == Enum.GuiState.Press and button.Interactable
        ApplyRowStyle(row)
        TweenService:Create(scale, Style.Motion, {Scale = if pressed then 0.97 else 1}):Play()
    end))
    self:TrackConnection(button.InputBegan:Connect(function(input)
        local action = row.Action
        if action and action.Interactable and (input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch) then
            row.PressedInput, row.PressedAction, row.PressedRevision = input, action, action.Revision
        end
    end))
    self:TrackConnection(button.Activated:Connect(function(input)
        local action = row.Action
        local pressedInput = row.PressedInput
        -- 鼠标按下和激活按左键类型匹配，触屏仍按对象区分不同手指。
        local samePress = pressedInput and (pressedInput == input
            or (pressedInput.UserInputType == Enum.UserInputType.MouseButton1
                and input.UserInputType == Enum.UserInputType.MouseButton1))
        if action and samePress and row.PressedAction == action
            and row.PressedRevision == action.Revision then
            row.PressedInput, row.PressedAction = nil, nil
            self:_Activate(action)
        end
    end))
    self._rows[index] = row
    return row
end

--- 默认一行，必要时换行并缩至最小可读字号。
--- @param row table 当前按钮行。
--- @param width number 当前按钮的整体像素宽度。
--- @param height number 当前按钮的整体像素高度。
local function FitText(row, width, height)
    local label = row.Title
    local shortcut = row.Shortcut
    local inset = 10
    if shortcut.Visible then
        local keyWidth = TextService:GetTextSize(shortcut.Text, shortcut.TextSize, Style.Font, Vector2.new(1000, 100)).X
        local badgeWidth = math.max(26, keyWidth + 10)
        shortcut.Position = UDim2.new(0, inset, 0.5, -1)
        shortcut.Size = UDim2.fromOffset(badgeWidth, math.min(26, math.max(0, height - 10)))
        inset += badgeWidth + 10
    end
    local textWidth = math.max(1, width - inset - 10)
    label.TextXAlignment = if shortcut.Visible then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
    local size = Style.TextSize
    local singleLine = TextService:GetTextSize(label.Text, size, Style.Font, Vector2.new(10000, 100))
    label.TextWrapped = singleLine.X > textWidth
    if label.TextWrapped then
        for candidate = Style.TextSize, Style.MinTextSize, -1 do
            size = candidate
            local measured = TextService:GetTextSize(label.Text, size, Style.Font, Vector2.new(textWidth, 1000))
            local line = TextService:GetTextSize("Ag", size, Style.Font, Vector2.new(1000, 100))
            if measured.Y <= math.min(height, line.Y * 2) then
                break
            end
        end
    end
    local line = TextService:GetTextSize("Ag", size, Style.Font, Vector2.new(1000, 100))
    local labelHeight = math.min(height, line.Y * 2)
    label.Position = UDim2.fromOffset(inset, (height - labelHeight) / 2 - 1)
    label.Size = UDim2.fromOffset(textWidth, labelHeight)
    label.TextSize = size
end

--- 电脑端跟随左侧导航整体缩放，触屏保留原有行高和跳跃键避让规则。
function UI:_Resize()
    local count = self._rowCount or 0
    if count == 0 then
        return
    end
    local size = self._bounds.AbsoluteSize
    local origin = self._bounds.AbsolutePosition
    local touch = UserInputService.TouchEnabled
    local desktopScale = if touch then 1 else math.max(1, self._sideScale.Scale * Style.DesktopScale)
    local scale = if touch then math.clamp(size.Y / Style.TouchScaleHeight, Style.MinTouchScale, 1) else desktopScale
    local rowHeight = math.max(Style.MinTouchHeight, math.round(Style.Height * scale))
    local gap = math.round(Style.Gap * scale)
    local width = math.clamp(size.X - 2 * Style.Margin, 1, math.round(Style.Width * scale))
    local contentHeight = count * (rowHeight + gap) - gap
    local bottom = math.min(math.floor(size.Y * 0.72), size.Y - Style.Margin)
    if touch then
        local jump = FX.Loader:Find(self._playerGui, "TouchGui.TouchControlFrame.JumpButton")
        local touchBottom = size.Y - Style.TouchBottom
        if jump and jump.Visible and jump.AbsoluteSize.Y > 0 then
            touchBottom = jump.AbsolutePosition.Y - origin.Y - gap
        end
        bottom = math.min(bottom, touchBottom)
    end
    bottom = math.max(0, bottom)
    local top = math.min(math.floor(size.Y * 0.2), math.max(0, bottom - contentHeight))
    local right = Style.Margin
    local multiplier = self._multiplier
    if multiplier and multiplier.Visible and multiplier.AbsoluteSize.Y > 0 then
        local hud = multiplier.AbsolutePosition - origin
        local hudBottom = hud.Y + multiplier.AbsoluteSize.Y + gap
        if hud.Y < bottom and hudBottom > bottom - math.min(contentHeight, bottom - top) then
            local leftOfHud = size.X - hud.X + gap
            if contentHeight > bottom - hudBottom and size.X - leftOfHud - width >= size.X * 0.5 then
                right = math.max(right, leftOfHud)
            else
                top = math.max(top, math.min(hudBottom, bottom - rowHeight))
            end
        end
    end
    local available = bottom - top
    if contentHeight > available then
        local fit = available / contentHeight
        gap = math.floor(gap * fit)
        rowHeight = math.max(0, math.floor((available - gap * (count - 1)) / count))
    end
    self._group.Position = UDim2.new(1, -right, 0, bottom)
    -- 避让按屏幕像素计算，布局和文字测量换回缩放前的尺寸。
    self._groupScale.Scale = desktopScale
    width = math.round(width / desktopScale)
    gap = math.round(gap / desktopScale)
    rowHeight = math.round(rowHeight / desktopScale)
    local height = count * rowHeight + (count - 1) * gap
    self._group.Size = UDim2.fromOffset(width, height)
    self._layout.Padding = UDim.new(0, gap)
    for index = 1, count do
        local row = self._rows[index]
        row.Frame.Size = UDim2.new(1, 0, 0, rowHeight)
        FitText(row, width, rowHeight)
    end
end

--- 淡入和淡出共用列表，淡出期间立即撤销旧按钮的输入。
--- @param visible boolean 是否显示列表。
function UI:_SetVisible(visible)
    if self._visible == visible then
        return
    end
    self._visible = visible
    if self._fade then
        self._fade:Cancel()
    end
    local group = self._group
    group.Visible = true
    self._fade = TweenService:Create(group, Style.Motion, {GroupTransparency = if visible then 0 else 1})
    self._fade:Play()
    if not visible then
        self._fade.Completed:Once(function(playbackState)
            if playbackState == Enum.PlaybackState.Completed and not self._visible then
                group.Visible = false
            end
        end)
    end
end

--- 同一帧替换全部行的目标和文案；走动时仅在对象或可用操作变化后重排。
function UI:_Refresh()
    local target, distances = self:_SelectTarget()
    local actions = {}
    for action in pairs(distances) do
        if action.TargetId == target then
            table.insert(actions, action)
        end
    end
    table.sort(actions, function(left, right)
        if left.Priority == right.Priority then
            return left.Id < right.Id
        end
        return left.Priority < right.Priority
    end)
    local changed = self._dirty or target ~= self._target or #actions ~= self._rowCount
    if not changed then
        for index, action in ipairs(actions) do
            if self._rows[index].Action ~= action then
                changed = true
                break
            end
        end
    end
    if not changed then
        return
    end
    self._dirty, self._target, self._rowCount = false, target, #actions

    local input = UserInputService.PreferredInput
    -- 与触屏布局使用相同条件，外接键盘或手柄时也隐藏键帽。
    local showShortcut = not UserInputService.TouchEnabled and input ~= Enum.PreferredInput.Touch
    for index, action in ipairs(actions) do
        local row = self._rows[index] or self:_CreateRow(index)
        if row.Action ~= action then
            row.PressedInput, row.PressedAction = nil, nil
        end
        row.Action = action
        row.DisplayedRevision = action.Revision
        row.Button.Interactable = action.Interactable
        ApplyRowStyle(row)
        row.Title.Text = action.Text
        local key = if not showShortcut then nil
            elseif input == Enum.PreferredInput.Gamepad then action.GamepadKey else action.Key
        local shortcut = key and UserInputService:GetStringForKeyCode(key) or ""
        if key and shortcut == "" then
            shortcut = key.Name:gsub("^Button", "")
        end
        row.Shortcut.Text = shortcut
        row.Shortcut.Visible = shortcut ~= ""
        row.Frame.Visible = true
    end
    for index = #actions + 1, #self._rows do
        local row = self._rows[index]
        row.Action, row.PressedInput, row.PressedAction = nil, nil, nil
        row.Button.Interactable = false
        if #actions > 0 then
            row.Frame.Visible = false
        end
    end
    if #actions > 0 then
        self:_Resize()
    end
    self:_SetVisible(#actions > 0)
end

--- 供新手引导定位已按当前业务状态显示的操作，避免聚焦还未刷新文案的复用行。
--- @param prompt ProximityPrompt 引导目标的原生提示。
--- @return TextButton? 当前列表内该提示对应的按钮。
function UI:GetButton(prompt)
    local action = self._actions[prompt]
    if self._visible and action and self._shown[prompt] and prompt.Enabled and action.Interactable then
        for index, row in ipairs(self._rows) do
            if row.Action == action and row.DisplayedRevision == action.Revision and row.Frame.Visible then
                return row.Button
            end
        end
    end
    return nil
end

--- 释放全局监听、已登记提示的连接及自有界面。
function UI:Dtor()
    for prompt in pairs(self._actions) do
        self:Unregister(prompt)
    end
    table.clear(self._shown)
    if self._fade then
        self._fade:Cancel()
    end
    if self._rootNode then
        self._rootNode:Destroy()
    end
    UI.Super.Dtor(self)
end

return UI
