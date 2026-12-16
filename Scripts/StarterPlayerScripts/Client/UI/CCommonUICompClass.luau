-- 通用提示与确认界面的项目适配。
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local FX, FC = _G.FX, _G.FC
local FXLoader = FX.Loader
local Text = FXLoader:RequireShared("Scripts.Framework.Shared.Core.FXText")
local TextPrompt = FXLoader:RequireShared("Scripts.Framework.Client.FCTextPrompt")
local UI = FX.Class("CCommonUICompClass", "FCCommonUICompClass")

--- 接入通用浮窗与道具名称翻译，不预设玩法联动。
--- @param owner table 所属客户端玩家对象。
function UI:Ctor(owner)
    UI.Super.Ctor(self, owner)
    self._defaultTipPosition = self.Tips.Position
    self.Localization = FC.Localization
    for index, node in ipairs({self.Tips, self.Description}) do
        node.AutoLocalize = false
    end
    --- 语言变化后刷新已显示的翻译文案。
    self:TrackConnection(self.Localization.Changed:Connect(function()
        self:RefreshLocalization()
    end))
    self:RefreshLocalization()
    --- 新复制或在角色与背包之间移动的 Tool 按当前语言更新显示名。
    --- @param node Instance 玩家子树中新复制的节点，包含 Backpack 内的 Tool。
    self:TrackConnection(self:GetPlayerNode().DescendantAdded:Connect(function(node)
        if node:IsA("Tool") then
            self:LocalizeTool(node)
        end
    end))
    --- 角色不在 Player 子树内，装备时需单独监听其 Tool。
    --- @param character Model 引擎创建的当前玩家角色。
    self:TrackConnection(self:GetPlayerNode().CharacterAdded:Connect(function(character)
        self:BindCharacterTools(character)
    end))
    if self:GetPlayerNode().Character then
        self:BindCharacterTools(self:GetPlayerNode().Character)
    end
end

--- 更新黑框和黄色引导共用的位置参照，始终从原位计算，避免偏移累积。
--- @param instructionHeight number? 引导单独显示时的实际高度，黑框刷新时省略。
function UI:UpdateTipPosition(instructionHeight)
    local group = self._tipGroup
    if instructionHeight and group then
        -- 黑框显示和淡出期间由它刷新参照，框架会将引导排在黑框下方。
        return
    end
    local position = self._defaultTipPosition
    local reminder = self.Root.Parent:FindFirstChild("UpgradeReminderUI")
    local panel = reminder and reminder.Enabled and reminder:FindFirstChild("PopupPanelImg")
    if panel and panel.Visible then
        local height = self.Root.AbsoluteSize.Y
        local tipTop = height * position.Y.Scale + position.Y.Offset
        local panelTop = panel.AbsolutePosition.Y - self.Root.AbsolutePosition.Y
        local below = panelTop + panel.AbsoluteSize.Y + 8
        local tipHeight = instructionHeight or group.AbsoluteSize.Y
        if tipTop < below and tipTop + tipHeight + 8 > panelTop then
            position = UDim2.new(position.X.Scale, position.X.Offset, 0, math.round(below))
        end
    end
    if self.Tips.Position ~= position then
        self.Tips.Position = position
    end
    if group and group.Position ~= position then
        group.Position = position
    end
end

--- 按屏幕缩小提示，显示期间跟随升级提醒的显隐与布局变化。
--- @param message string 已准备好的提示内容。
--- @param duration number? 显示时长，单位为秒。
function UI:ShowTips(message, duration)
    self._tipKey, self._tipArguments = nil, nil
    local viewport = self.Root.AbsoluteSize
    local scale = math.clamp(math.min(viewport.X / 1280, viewport.Y / 720), 0.65, 1)
    self.Tips.Size = UDim2.new(0.86, 0, 0, 64 * scale)
    self.Tips.TextSize = math.round(28 * scale)
    self.Tips.TextSizeLimit.MaxTextSize = math.round(28 * scale)
    self.Tips.TextStroke.Thickness = 2 * scale
    self.Tips.Line1.Size = UDim2.new(1, 0, 0, 2 * scale)
    self.Tips.Line2.Size = UDim2.new(1, 0, 0, 2 * scale)
    self.Tips.Line2.Position = UDim2.new(0, 0, 1, -2 * scale)
    UI.Super.ShowTips(self, message, duration)
    self:UpdateTipPosition()
    --- 提醒可能晚于领取提示出现，淡出期间也要让开按钮。
    self._tipLayoutConnection = RunService.PreRender:Connect(function()
        self:UpdateTipPosition()
    end)
end

--- 沿用通用提示的翻译和显隐，附加项目已有的彩色扫光。
--- @param definition table 本地化提示定义。
--- @param arguments table? 传给本地化模板的动态参数。
function UI:ShowColorfulLocalizedTips(definition, arguments)
    self:ShowLocalizedTips(definition, arguments)
    -- 边缘淡化放在整组，给文字标签留出彩色渐变。
    self._tipLabel.EdgeFade.Parent = self._tipGroup
    self._tipTextEffect = TextPrompt.AttachGradient(self._tipLabel)
end

--- 像 Y1 一样让底部提示随 HUD 缩放，长译文只在放不下时降低设计字号。
--- @param owner table 持有布局监听并负责销毁提示的客户端组件。
--- @param name string 提示容器名。
--- @param rowOffset number 与底行之间的设计距离。
--- @param height number 提示容器的设计高度。
--- @return Frame 显隐和清理使用的容器。
--- @return TextLabel 调用方写入译文的文字节点。
--- @return table 调用方释放的渐变效果。
function UI:CreateBottomNotice(owner, name, rowOffset, height)
    local hudScale = FXLoader:PlayerGui("Main.HUD.Wallet.ResponsiveScale")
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
        local scale = hudScale.Scale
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
    owner:TrackConnection(hudScale:GetPropertyChangedSignal("Scale"):Connect(UpdateLayout))
    owner:TrackConnection(label:GetPropertyChangedSignal("ContentText"):Connect(UpdateLayout))
    UpdateLayout()
    return band, label, effect
end

--- 提示替换、淡出结束或组件销毁时，释放布局监听和彩色文字动画。
function UI:_ClearTip()
    if self._tipLayoutConnection then
        self._tipLayoutConnection:Disconnect()
        self._tipLayoutConnection = nil
    end
    if self._tipTextEffect then
        self._tipTextEffect:Destroy()
        self._tipTextEffect = nil
    end
    UI.Super._ClearTip(self)
end

--- 弹窗保存文案定义以便刷新；其余沿用框架文本和回调参数。
--- @param params table DescKey/ConfirmKey/CancelKey 为文案定义；Arguments 为模板参数。
function UI:ShowTooltips(params)
    self._descriptionKey, self._descriptionArguments = params.DescKey, params.Arguments
    self._confirmKey = params.ConfirmKey
    self._cancelKey = params.CancelKey
    local options = table.clone(params)
    if self._descriptionKey then
        options.Desc = Text.Tr(self._descriptionKey, self._descriptionArguments)
    end
    self.Confirm.AutoLocalize = self._confirmKey == nil
    self.Cancel.AutoLocalize = self._cancelKey == nil
    if self._confirmKey then
        options.ConfirmBtnTxt = Text.Tr(self._confirmKey)
    end
    if self._cancelKey then
        options.CancelBtnTxt = Text.Tr(self._cancelKey)
    end
    UI.Super.ShowTooltips(self, options)
    self.TooltipParams = params
end

--- 清除当前弹窗来源，防止语言变化时恢复已关闭或被替换的弹窗。
function UI:HideTooltips()
    self.TooltipParams = nil
    UI.Super.HideTooltips(self)
end

--- 翻译加载完成或玩家切换语言时更新当前文案，不重置提示关闭计时。
function UI:RefreshLocalization()
    for index, node in ipairs(self:GetPlayerNode():GetDescendants()) do
        if node:IsA("Tool") then
            self:LocalizeTool(node)
        end
    end
    local character = self:GetPlayerNode().Character
    if character then
        for index, node in ipairs(character:GetChildren()) do
            if node:IsA("Tool") then
                self:LocalizeTool(node)
            end
        end
    end
    if self._descriptionKey then
        self.Description.Text = Text.Tr(self._descriptionKey, self._descriptionArguments)
    end
    if self._confirmKey then
        self.Confirm.Text = Text.Tr(self._confirmKey)
    end
    if self._cancelKey then
        self.Cancel.Text = Text.Tr(self._cancelKey)
    end
end

--- 原生背包不依赖自动文本采集，显示名与查找属性、存档模板名分离。
--- @param tool Tool 服务器通过 DisplayNameSource 提供配置原文的背包或装备道具。
function UI:LocalizeTool(tool)
    local source = tool:GetAttribute("DisplayNameSource")
    if not source then
        return
    end
    tool.Name = Text.TrSource(source)
    tool.ToolTip = tool.Name
end

--- 每次重生替换角色监听，确保云端加载前后及装备切换都能刷新道具文案。
--- @param character Model 当前玩家的角色，旧角色的连接在重新绑定时释放。
function UI:BindCharacterTools(character)
    if self._characterToolConnection then
        self._characterToolConnection:Disconnect()
    end
    --- Tool 已由服务器设置文案属性后才复制到角色。
    --- @param node Instance 角色新增的直接子节点。
    self._characterToolConnection = character.ChildAdded:Connect(function(node)
        if node:IsA("Tool") then
            self:LocalizeTool(node)
        end
    end)
    for index, node in ipairs(character:GetChildren()) do
        if node:IsA("Tool") then
            self:LocalizeTool(node)
        end
    end
end

--- 清理项目道具翻译监听，框架持有的翻译和按钮服务不随项目组件销毁。
function UI:Dtor()
    if self._characterToolConnection then
        self._characterToolConnection:Disconnect()
    end
    UI.Super.Dtor(self)
end

return UI
