-- 客户端通用提示文字与渐变效果；文案和显示条件由调用方提供。
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local FX, FC = _G.FX, _G.FC
local TextPrompt = {}
TextPrompt.__index = TextPrompt
local AnimatedText = {}
AnimatedText.__index = AnimatedText

--- 创建普通提示的模板及装饰节点。
--- @param className string 实例类型。
--- @param name string 节点名称。
--- @param parent Instance 父节点。
--- @param properties table 初始属性。
--- @return Instance 已挂载的节点。
local function Node(className, name, parent, properties)
    local node = Instance.new(className)
    node.Name = name
    for key, value in pairs(properties or {}) do
        node[key] = value
    end
    node.Parent = parent
    return node
end

--- 创建玩家独享的提示模板，顶部引导以此为位置参照。
--- @param owner table 持有监听并提供项目布局的通用 UI 组件。
--- @param root ScreenGui 共享画布。
--- @return table 本玩家的提示控制器。
function TextPrompt.new(owner, root)
    local self = setmetatable({Root = root, _owner = owner}, TextPrompt)
    self.Tips = Node("TextLabel", "Tips", self.Root, {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.fromScale(0.5, 0.08),
        Size = UDim2.new(0.86, 0, 0, 64),
        BackgroundColor3 = Color3.fromRGB(8, 10, 14),
        BackgroundTransparency = 0.35,
        Visible = false,
        AutoLocalize = false,
        BorderSizePixel = 0,
        Text = "",
        ZIndex = 10,
    })
    self.Tips.Font = Enum.Font.GothamBlack
    self.Tips.TextSize = 28
    self.Tips.TextScaled = true
    self.Tips.TextWrapped = false
    self.Tips.TextColor3 = Color3.new(1, 1, 1)
    Node("UITextSizeConstraint", "TextSizeLimit", self.Tips, { MaxTextSize = 28 })
    Node("UISizeConstraint", "MaxWidth", self.Tips, { MaxSize = Vector2.new(900, 120) })
    Node("UIStroke", "TextStroke", self.Tips, {
        ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
        Color = Color3.new(0, 0, 0),
        Thickness = 2,
    })
    local fade = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 1),
        NumberSequenceKeypoint.new(0.15, 0),
        NumberSequenceKeypoint.new(0.85, 0),
        NumberSequenceKeypoint.new(1, 1),
    })
    Node("UIGradient", "EdgeFade", self.Tips, { Transparency = fade })
    for index, position in ipairs({UDim2.new(), UDim2.new(0, 0, 1, -2)}) do
        local line = Node("Frame", "Line" .. index, self.Tips, {
            Position = position,
            Size = UDim2.new(1, 0, 0, 2),
            BackgroundColor3 = Color3.fromRGB(20, 24, 30),
            BackgroundTransparency = 0.3,
            BorderSizePixel = 0,
            ZIndex = 10,
        })
        Node("UIGradient", "EdgeFade", line, { Transparency = fade })
    end
    --- 仅刷新正在显示的文案，不重建提示或重置关闭计时。
    owner:TrackConnection(FC.Localization.Changed:Connect(function()
        if self._tipKey and self._tipLabel then
            self._tipLabel.Text = FX.Text.Tr(self._tipKey, self._tipArguments)
        end
        if self._bottomKey then
            self._bottomLabel.Text = FX.Text.Tr(self._bottomKey, self._bottomArguments)
        end
    end))
    return self
end

--- 清理本次提示的动画和显示节点，保留隐藏模板供下次克隆。
function TextPrompt:_ClearTip()
    self._tipKey, self._tipArguments = nil, nil
    if self._tipLayoutConnection then
        self._tipLayoutConnection:Disconnect()
        self._tipLayoutConnection = nil
    end
    if self.ActiveTip then
        FC.UIAnim:StopProgress(self.ActiveTip)
        self.ActiveTip:Destroy()
        self.ActiveTip = nil
        self._tipLabel = nil
    end
end

--- 提示固定在原位，默认显示 2 秒后用 1 秒整组淡出并销毁。
--- @param message string 已准备好的提示文案。
--- @param duration number? 淡出前的显示时长，默认 2 秒。
function TextPrompt:ShowTips(message, duration)
    self:_ClearTip()
    local viewport = self.Root.AbsoluteSize
    local scale = math.clamp(math.min(viewport.X / 1280, viewport.Y / 720), 0.65, 1)
    self.Tips.Size = UDim2.new(0.86, 0, 0, 64 * scale)
    self.Tips.TextSize = math.round(28 * scale)
    self.Tips.TextSizeLimit.MaxTextSize = math.round(28 * scale)
    self.Tips.TextStroke.Thickness = 2 * scale
    self.Tips.Line1.Size = UDim2.new(1, 0, 0, 2 * scale)
    self.Tips.Line2.Size = UDim2.new(1, 0, 0, 2 * scale)
    self.Tips.Line2.Position = UDim2.new(0, 0, 1, -2 * scale)
    local group = Node("CanvasGroup", "ActiveTip", self.Tips.Parent, {
        AnchorPoint = self.Tips.AnchorPoint,
        Position = self.Tips.Position,
        Size = self.Tips.Size,
        BackgroundTransparency = 1,
        ZIndex = self.Tips.ZIndex,
    })
    self.Tips.MaxWidth:Clone().Parent = group
    local label = self.Tips:Clone()
    label.AnchorPoint = Vector2.zero
    label.Position = UDim2.new()
    label.Size = UDim2.fromScale(1, 1)
    label.AutoLocalize = false
    label.Text = tostring(message)
    label.Visible = true
    label.Parent = group
    self.ActiveTip, self._tipLabel = group, label
    if self._owner.UpdateTipPosition then
        self._owner:UpdateTipPosition()
        self._tipLayoutConnection = RunService.PreRender:Connect(function()
            self._owner:UpdateTipPosition()
        end)
    end
    FC.UIAnim:FadeOut(group, function()
        self:_ClearTip()
    end, 1, duration or 2)
end

--- 显示本地化提示并保存来源，以便语言变化时刷新。
--- @param key table Key/Source 文案定义。
--- @param arguments table? 文案模板参数。
--- @param duration number? 淡出前显示秒数。
function TextPrompt:ShowLocalizedTips(key, arguments, duration)
    FX.Text.ValidateDefinition(key)
    self:ShowTips(FX.Text.Tr(key, arguments), duration)
    self._tipKey, self._tipArguments = key, arguments
end

--- 以独立渐变控制文字颜色，调用方负责在移除文字前释放效果。
--- @param label TextLabel 由调用方管理内容、布局和显隐的文字节点。
--- @return table 可通过 Destroy 释放的文字特效。
function TextPrompt.AttachGradient(label)
    local self = setmetatable({}, AnimatedText)
    self._label = label
    self._originalColor = label.TextColor3
    label.TextColor3 = Color3.new(1, 1, 1)
    self._gradient = Instance.new("UIGradient")
    self._gradient.Name = "AnimatedTextGradient"
    self._gradient.Parent = label
    self:Update(0)
    local elapsed = 0
    local pending = 0
    --- 限制渐变重建频率，隐藏时跳过计算，恢复显示后沿用连续动画时间。
    --- @param deltaTime number 本帧经过的秒数。
    self._connection = RunService.RenderStepped:Connect(function(deltaTime)
        elapsed += deltaTime
        pending += deltaTime
        local gui = label:FindFirstAncestorWhichIsA("LayerCollector")
        if pending < 1 / 30 or not label.Visible or (gui and not gui.Enabled) then
            return
        end
        pending = 0
        self:Update(elapsed)
    end)
    return self
end

--- 在彩色渐变中插入移动的纯白峰值；扫光离开后留出停顿再重播。
--- @param elapsed number 特效已持续的秒数。
function AnimatedText:Update(elapsed)
    local center = (elapsed % 2.8) / 1.4 * 1.3 - 0.15
    local times = {0, 0.25, 0.5, 0.75, 1}
    for index, offset in ipairs({-0.09, 0, 0.09}) do
        local position = center + offset
        if position > 0 and position < 1 then
            table.insert(times, position)
        end
    end
    table.sort(times)
    local keypoints = {}
    local previous = -1
    for index, position in ipairs(times) do
        if position > previous then
            local color = Color3.fromHSV((elapsed / 8 + position * 0.35) % 1, 0.65, 1)
            local shine = math.max(0, 1 - math.abs(position - center) / 0.09)
            table.insert(keypoints, ColorSequenceKeypoint.new(position, color:Lerp(Color3.new(1, 1, 1), shine)))
            previous = position
        end
    end
    self._gradient.Color = ColorSequence.new(keypoints)
end

--- 断开动画并恢复原始文字颜色，不销毁调用方持有的文字节点。
function AnimatedText:Destroy()
    self._connection:Disconnect()
    self._gradient:Destroy()
    self._label.TextColor3 = self._originalColor
end

--- 创建已由调用方翻译的提示文字及黑色描边。
--- @param name string 文字节点名。
--- @param thickness number 描边厚度。
--- @param strokeName string? 指定描边节点名；省略时沿用默认名称。
--- @return TextLabel 还未挂载的文字节点。
local function CreateLabel(name, thickness, strokeName)
    local label = Instance.new("TextLabel")
    label.Name = name
    label.BackgroundTransparency = 1
    label.Font = Enum.Font.GothamBold
    label.TextWrapped = true
    label.TextStrokeColor3 = Color3.new(0, 0, 0)
    label.TextStrokeTransparency = 1
    label.AutoLocalize = false
    label.Text = ""
    local stroke = Instance.new("UIStroke")
    stroke.Name = strokeName or "UIStroke"
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
    stroke.Color = Color3.new(0, 0, 0)
    stroke.Thickness = thickness
    stroke.Parent = label
    return label
end

--- 创建底部提示；先放入原布局，允许调用方绑定已有文字适配。
--- @param parent GuiObject 提示使用的布局容器。
--- @return TextLabel 供文字适配和相邻提示测量的节点。
--- @return table 由调用方释放的渐变效果。
function TextPrompt.CreateReminder(parent)
    local label = CreateLabel("PurchaseReminder", 3, "TextOutline")
    label.AnchorPoint = Vector2.new(0.5, 1)
    label.Position = UDim2.fromScale(0.5, 1)
    label.Size = UDim2.fromScale(1, 1)
    label.TextYAlignment = Enum.TextYAlignment.Bottom
    label.TextSize = 28
    label.LineHeight = 1.35
    label.Visible = false
    label.Active = false
    label.Interactable = false
    label.Parent = parent
    return label, TextPrompt.AttachGradient(label)
end

--- 在富文本和整行渐变之间切换；传入 nil 隐藏提示。
--- @param label TextLabel 底部提示节点。
--- @param effect table 此节点的渐变效果。
--- @param text string? 调用方已处理的显示文案。
--- @param richText boolean 是否按富文本显示。
function TextPrompt.SetReminderText(label, effect, text, richText)
    label.RichText = richText
    effect._gradient.Enabled = not richText
    label.Text = text or ""
    label.Visible = text ~= nil
end

--- 让底部提示随 HUD 缩放，长译文只在放不下时降低设计字号。
--- @param owner table 持有布局监听并负责销毁提示的客户端组件。
--- @param name string 提示容器名。
--- @param rowOffset number 与底行之间的设计距离。
--- @param height number 提示容器的设计高度。
--- @param hudScale UIScale? 项目 HUD 缩放，省略时使用原始尺寸。
--- @return Frame 显隐和清理使用的容器。
--- @return TextLabel 调用方写入译文的文字节点。
--- @return table 调用方释放的渐变效果。
function TextPrompt:CreateBottomNotice(owner, name, rowOffset, height, hudScale)
    local band = Instance.new("Frame")
    band.Name = name
    band.BackgroundTransparency = 1
    band.AnchorPoint = Vector2.new(0.5, 1)
    band.Parent = self.Root
    local responsiveScale = Instance.new("UIScale")
    responsiveScale.Parent = band
    local label, effect = TextPrompt.CreateReminder(band)
    local designSize = label.TextSize

    --- 在设计坐标中测量换行和行高，实际字号与描边交由 UIScale 一起缩放。
    local function UpdateLayout()
        local width = self.Root.AbsoluteSize.X * 0.9
        local scale = hudScale and hudScale.Scale or 1
        if width <= 0 or scale <= 0 then
            return
        end
        local designWidth = width / scale
        responsiveScale.Scale = scale
        band.Size = UDim2.fromOffset(designWidth, height)
        -- 触屏快捷栏有独立缩放，底行需保留至少原有的 78 像素间距。
        band.Position = UDim2.new(0.5, 0, 1, -(78 * math.max(1, scale) + rowOffset * scale))
        local content = label.ContentText
        local lower, upper = 1, designSize
        while lower < upper do
            local middle = math.ceil((lower + upper) / 2)
            local bounds = TextService:GetTextSize(content, middle, label.Font, Vector2.new(designWidth, 100000))
            if bounds.X <= designWidth and bounds.Y * label.LineHeight <= height then
                lower = middle
            else
                upper = middle - 1
            end
        end
        label.TextSize = lower
    end

    owner:TrackConnection(self.Root:GetPropertyChangedSignal("AbsoluteSize"):Connect(UpdateLayout))
    if hudScale then
        owner:TrackConnection(hudScale:GetPropertyChangedSignal("Scale"):Connect(UpdateLayout))
    end
    owner:TrackConnection(label:GetPropertyChangedSignal("ContentText"):Connect(UpdateLayout))
    UpdateLayout()
    return band, label, effect
end

--- 临时提醒共用一行，新文案替换旧文案并重新计时。
--- @param key table 本地化定义。
--- @param arguments table? 文案模板参数。
--- @param duration number? 显示秒数，默认 3 秒。
--- @param hudScale UIScale? 项目 HUD 缩放。
function TextPrompt:ShowBottomNotice(key, arguments, duration, hudScale)
    FX.Text.ValidateDefinition(key)
    if not self._bottomLabel then
        self._bottomBand, self._bottomLabel, self._bottomEffect =
            self:CreateBottomNotice(self._owner, "BottomNotice", 0, 64, hudScale)
    end
    self._bottomKey, self._bottomArguments = key, arguments
    self._bottomUntil = os.clock() + (duration or 3)
    local label = self._bottomLabel
    TextPrompt.SetReminderText(label, self._bottomEffect, FX.Text.Tr(key, arguments), false)
    if self._bottomConnection then
        return
    end
    --- 只在显示期间跟随其他底部控件让位。
    local function UpdateNotice()
        if os.clock() >= self._bottomUntil then
            label.Visible = false
            self._bottomKey, self._bottomArguments = nil, nil
            self._bottomConnection:Disconnect()
            self._bottomConnection = nil
        elseif self._owner.GetBottomNoticeOffset then
            label.Position = UDim2.new(0.5, 0, 1, -self._owner:GetBottomNoticeOffset())
        end
    end
    self._bottomConnection = RunService.PreRender:Connect(UpdateNotice)
    UpdateNotice()
end

--- 仅回收控制器创建的短提示，独立引导和常驻提醒由各自调用方释放。
function TextPrompt:Destroy()
    self:_ClearTip()
    self.Tips:Destroy()
    if self._bottomConnection then
        self._bottomConnection:Disconnect()
    end
    if self._bottomBand then
        self._bottomEffect:Destroy()
        self._bottomBand:Destroy()
    end
end

--- 把底部提示放到遮罩上方，同时继续跟随原容器的布局、缩放和显隐。
--- @param owner table 持有布局监听的客户端组件。
--- @param source ScreenGui 原界面。
--- @param group GuiObject 原布局容器。
--- @param responsiveScale UIScale 原布局的缩放节点。
--- @param label TextLabel 需要显示在遮罩上方的提示。
--- @return ScreenGui 由调用方在销毁时释放的提示层。
function TextPrompt.CreateReminderOverlay(owner, source, group, responsiveScale, label)
    local screen = Instance.new("ScreenGui")
    screen.Name = "MainReminderUI"
    screen.ResetOnSpawn = false
    screen.DisplayOrder = 101
    local layout = Instance.new("Frame")
    layout.BackgroundTransparency = 1
    layout.Parent = screen
    local scale = Instance.new("UIScale")
    scale.Parent = layout
    --- 沿用原界面的倍率，避免重复计算安全区或缩放。
    local function SyncLayout()
        layout.Position = group.Position
        layout.Size = group.Size
        layout.AnchorPoint = group.AnchorPoint
        layout.Visible = group.Visible
        scale.Scale = responsiveScale.Scale
        screen.Enabled = source.Enabled
        screen.ScreenInsets = source.ScreenInsets
    end
    for index, property in ipairs({"Position", "Size", "AnchorPoint", "Visible"}) do
        owner:TrackConnection(group:GetPropertyChangedSignal(property):Connect(SyncLayout))
    end
    for index, property in ipairs({"Enabled", "ScreenInsets"}) do
        owner:TrackConnection(source:GetPropertyChangedSignal(property):Connect(SyncLayout))
    end
    owner:TrackConnection(responsiveScale:GetPropertyChangedSignal("Scale"):Connect(SyncLayout))
    SyncLayout()
    screen.Parent = source.Parent
    label.Parent = layout
    return screen
end

--- 创建独立的顶部说明层；通用提示显示或淡出时为它让位。
--- @param owner table 持有布局监听的客户端组件。
--- @param playerGui PlayerGui 所属玩家的界面容器。
--- @param tips TextLabel 通用提示组件使用的模板节点，作为位置参照。
--- @return ScreenGui 由调用方在销毁时释放的提示层。
--- @return TextLabel 供调用方写入已翻译文案的节点。
function TextPrompt.CreateInstruction(owner, playerGui, tips)
    local screen = Instance.new("ScreenGui")
    screen.Name = "TutorialGuideUI"
    screen.ResetOnSpawn = false
    screen.DisplayOrder = 101
    local label = CreateLabel("Instruction", 2)
    label.AnchorPoint = Vector2.new(0.5, 0)
    label.Size = UDim2.fromOffset(1024, 48)
    label.TextSize = 32
    label.TextScaled = true
    label.TextColor3 = Color3.fromRGB(255, 223, 75)
    label.Parent = screen
    local textSizeConstraint = Instance.new("UITextSizeConstraint")
    textSizeConstraint.MinTextSize = 12
    textSizeConstraint.Parent = label
    local scale = Instance.new("UIScale")
    scale.Parent = label
    local tipsScreen = tips.Parent
    --- 沿用通用提示的安全区和比例坐标；小视口降低字号上限，给长译文留出换行空间。
    local function UpdateLayout()
        screen.ScreenInsets = tipsScreen.ScreenInsets
        local size = screen.AbsoluteSize
        if size.X <= 0 or size.Y <= 0 then
            return
        end
        local layoutScale = math.min(size.X / 1280, size.Y / 720)
        textSizeConstraint.MaxTextSize = layoutScale < 0.6 and 16 or 32
        scale.Scale = layoutScale
        label.Size = UDim2.fromOffset(1024, math.max(48, 48 / layoutScale))
        local positionY = tips.Position.Y
        local yScale, yOffset = positionY.Scale, positionY.Offset
        if tipsScreen.Enabled and tipsScreen:FindFirstChild("ActiveTip") then
            local height = tips.Size.Y
            yScale += height.Scale
            yOffset += height.Offset + 12 * layoutScale
        end
        label.Position = UDim2.new(0.5, 0, yScale, yOffset)
    end
    --- 通用提示显示或淡出完毕时调整说明的位置。
    --- @param child Instance 新增或移除的直属节点。
    local function OnTipChanged(child)
        if child.Name == "ActiveTip" then
            UpdateLayout()
        end
    end
    owner:TrackConnection(screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(UpdateLayout))
    owner:TrackConnection(tipsScreen:GetPropertyChangedSignal("ScreenInsets"):Connect(UpdateLayout))
    owner:TrackConnection(tipsScreen:GetPropertyChangedSignal("Enabled"):Connect(UpdateLayout))
    owner:TrackConnection(tipsScreen.ChildAdded:Connect(OnTipChanged))
    owner:TrackConnection(tipsScreen.ChildRemoved:Connect(OnTipChanged))
    owner:TrackConnection(tips:GetPropertyChangedSignal("Position"):Connect(UpdateLayout))
    owner:TrackConnection(tips:GetPropertyChangedSignal("Size"):Connect(UpdateLayout))
    screen.Parent = playerGui
    UpdateLayout()
    return screen, label
end

return TextPrompt
