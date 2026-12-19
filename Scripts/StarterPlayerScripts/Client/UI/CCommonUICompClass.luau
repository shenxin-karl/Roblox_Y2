-- 通用提示与确认界面的项目适配。
local FX, FC = _G.FX, _G.FC
local FXLoader = FX.Loader
local Text = FXLoader:RequireShared("Scripts.Framework.Shared.Core.FXText")
local UI = FX.Class("CCommonUICompClass", "FCCommonUICompClass")
local TranslationTexts = Text.Define("Y2InventoryCategories", {
    Stack = "{name} ×{count:int}",
})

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

--- 黄色引导跟随导航栏下沿，黑框沿用原位并优先避让。
--- @param instructionHeight number? 引导单独显示时的实际高度，黑框刷新时省略。
--- @param navBottom number? 顶部导航栏下沿的屏幕纵坐标。
function UI:UpdateTipPosition(instructionHeight, navBottom)
    local group = self.Prompts.ActiveTip
    if instructionHeight and group then
        -- 黑框显示和淡出期间由它刷新参照，框架会将引导排在黑框下方。
        return
    end
    local position = self._defaultTipPosition
    if navBottom then
        local top = math.round(navBottom - self.Root.AbsolutePosition.Y + 10)
        position = UDim2.new(position.X.Scale, position.X.Offset, 0, top)
    end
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

--- 让底部提示随 HUD 缩放，长译文只在放不下时降低设计字号。
--- @param owner table 持有布局监听并负责销毁提示的客户端组件。
--- @param name string 提示容器名。
--- @param rowOffset number 与底行之间的设计距离。
--- @param height number 提示容器的设计高度。
--- @return Frame 显隐和清理使用的容器。
--- @return TextLabel 调用方写入译文的文字节点。
--- @return table 调用方释放的渐变效果。
function UI:CreateBottomNotice(owner, name, rowOffset, height)
    local hudScale = FXLoader:PlayerGui("Main.HUD.Wallet.ResponsiveScale")
    return self.Prompts:CreateBottomNotice(owner, name, rowOffset, height, hudScale)
end

--- 采矿按钮、刷新文案和引导里程碑可同时占据底部行。
--- @return number 临时提醒需要上移的设计像素。
function UI:GetBottomNoticeOffset()
    local offset = 0
    local mining = self.Root:FindFirstChild("OreRefreshNotice")
    if mining and mining.Visible then
        local drop = mining:FindFirstChild("DropOre")
        local notice = mining:FindFirstChild("PurchaseReminder")
        if drop and drop.Visible then
            offset = 80
        end
        if notice and notice.Visible then
            offset += 80
        end
    end
    local guide = self.Root:FindFirstChild("TutorialMilestoneNotice")
    local milestone = guide and guide:FindFirstChild("PurchaseReminder")
    if milestone and guide.Visible and milestone.Visible then
        offset = math.max(offset, 144)
    end
    return offset
end

--- 与采矿和引导使用同一套底部样式及 HUD 缩放。
--- @param key table 本地化文案定义。
function UI:ShowBottomNotice(key)
    self.Prompts:ShowBottomNotice(key, nil, nil, FXLoader:PlayerGui("Main.HUD.Wallet.ResponsiveScale"))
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
    local name = Text.TrSource(source)
    local count = tool:GetAttribute("FrameworkStackCount")
    if count and count > 1 then
        name = Text.Tr(TranslationTexts.Stack, {name = name, count = count})
    end
    if tool.Name ~= name then
        tool.Name = name
    end
    local display = _G.ItemConfig.Display[tool:GetAttribute("FrameworkItemId")]
    local description = if display and display.Desc then Text.TrSource(display.Desc) else name
    if tool.ToolTip ~= description then
        tool.ToolTip = description
    end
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
