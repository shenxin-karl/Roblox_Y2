-- 锻造木板：展示服务端同步的品质、幸运、单锤概率和出炉结果。
local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local FX = _G.FX
local FXLoader = FX.Loader
local Text = FX.Text
local TranslationTexts = Text.Define("ForgeView", {
    Title = "Sword Forging",
    CurrentIncome = "Current Income · +{quality:int}",
    CurrentIncomeEmpty = "Current Income",
    NextIncome = "Next Level · +{quality:int}",
    IncomeGrowth = "{percent} Income",
    StrikeSuccess = "SUCCESS! +{quality:int} · {gain}",
    LuckyForge = "LUCKY FORGE +{quality:int} · {gain}",
    MultiForge = "MULTI FORGE +{quality:int} · {gain}",
    LuckyChance = "Strike now · {chance}% Lucky Strike chance",
    Strikes = "Strikes",
    Ready = "Equip a mold to start forging. You can smelt one at the furnace.",
    BlankPlaced = "Mold placed. Strike to start forging.",
    SuccessEffect = "Finished sword obtained",
    GreatSuccessEffect = "Great Success!",
    Broken = "Forging ended. Current quality retained.",
    Damaged = "Finish broken",
    Unchanged = "Unchanged",
    Success = "Successful Strike",
    Quality = "+{quality:int}",
    DestroyChance = "Destroyed",
    Hint = "F: Strike · G or walk away: Finish",
    Failed = "Hold a mold before striking.",
    StrikeButton = "F · Strike",
    GreatStrikeButton = "G · Finish Sword",
    TouchStrike = "Strike",
    TouchFinish = "Finish Sword",
    Destroyed = "The sword was destroyed. No finished sword was obtained.",
    RecoveryButton = "Restore · {value} Diamonds",
    Recovered = "Weapon restored. You can continue forging.",
    Finished = "Sword finished. Equip it to place it in your base.",
    PendingClaim = "Sword finished. Free up backpack space, then press G to claim it.",
})
local Rules = FXLoader:RequireShared("Scripts.Game.Shared.SwordRules")
local Settings = FXLoader:RequireShared("Scripts.Game.Shared.ForgeSettings")
local GameUtility = FXLoader:RequireShared("Scripts.Game.Shared.GameUtility")
local OutcomeNames = {"Broken", "Damaged", "Unchanged", "Success"}
local ProbabilityKeys = {"destroy", "broken", "unchanged", "success"}
local IncomeGreen = Color3.fromRGB(157, 255, 132)
local IncomeRollDuration = 0.38
local View = {}
View.__index = View

--- 按同一把剑的词条计算指定品质的基础秒收益。
--- @param data table 锻造同步状态。
--- @param quality number 用于计算收益的品质。
--- @return number 一级成品的每秒基础收益。
local function GetIncome(data, quality)
    return Rules.GetIncome({Quality = quality, Level = 1, MutationId = data.MutationId, SizePercent = data.SizePercent})
end

--- 沿用项目数值缩写渲染每秒收益。
--- @param income number 每秒基础收益。
--- @return string 木牌显示用的金额。
local function FormatIncome(income)
    return "$" .. GameUtility.NumberToText(income) .. "/s"
end

--- 收益区沿用木牌原有字体，仅调整数字层级和配色。
--- @param parent Frame 收益区。
--- @param template TextLabel 原收益数值标签。
--- @param name string 标签节点名。
--- @param position UDim2 标签在收益区的位置。
--- @param size UDim2 标签在收益区的尺寸。
--- @param textSize number 标签字号上限。
--- @param color Color3 标签颜色。
--- @return TextLabel 收益区自建标签。
local function CreateIncomeLabel(parent, template, name, position, size, textSize, color)
    local label = Instance.new("TextLabel")
    label.Name = name
    label.AutoLocalize = false
    label.BackgroundTransparency = 1
    label.Position = position
    label.Size = size
    label.FontFace = template.FontFace
    label.Text = ""
    label.TextColor3 = color
    label.TextScaled = true
    local constraint = Instance.new("UITextSizeConstraint")
    constraint.MaxTextSize = textSize
    constraint.Parent = label
    label.Parent = parent
    return label
end

--- 在原收益区放置两列对比，并使用锻造结果页的箭头图片连接两列。
--- @param panel Frame 木牌 SurfaceGui 内的面板。
--- @param template TextLabel 原收益数值标签。
--- @return Frame, table 收益对比容器、箭头和动态标签。
local function CreateIncomeComparison(panel, template)
    local group = Instance.new("Frame")
    group.Name = "IncomeComparison"
    group.Position = UDim2.fromScale(0.055, 0.219)
    group.Size = UDim2.fromScale(0.89, 0.248)
    group.BackgroundColor3 = Color3.fromRGB(44, 24, 12)
    group.BackgroundTransparency = 0.34
    group.BorderSizePixel = 0
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 12)
    corner.Parent = group

    local arrow = Instance.new("ImageLabel")
    arrow.Name = "Arrow"
    arrow.BackgroundTransparency = 1
    arrow.Position = UDim2.fromScale(0.44, 0.22)
    arrow.Size = UDim2.fromScale(0.12, 0.56)
    arrow.Image = "rbxassetid://124911070183024"
    arrow.ScaleType = Enum.ScaleType.Fit
    arrow.Parent = group

    local white = Color3.new(1, 1, 1)
    local cream = Color3.fromRGB(241, 218, 184)
    local labels = {
        CurrentCaption = CreateIncomeLabel(group, template, "CurrentCaption",
            UDim2.fromScale(0.02, 0.08), UDim2.fromScale(0.42, 0.25), 25, cream),
        CurrentValue = CreateIncomeLabel(group, template, "CurrentValue",
            UDim2.fromScale(0.02, 0.35), UDim2.fromScale(0.42, 0.49), 44, white),
        Arrow = arrow,
        NextCaption = CreateIncomeLabel(group, template, "NextCaption",
            UDim2.fromScale(0.56, 0.08), UDim2.fromScale(0.42, 0.25), 25, IncomeGreen),
        NextValue = CreateIncomeLabel(group, template, "NextValue",
            UDim2.fromScale(0.56, 0.29), UDim2.fromScale(0.42, 0.46), 52, IncomeGreen),
        Growth = CreateIncomeLabel(group, template, "Growth",
            UDim2.fromScale(0.56, 0.74), UDim2.fromScale(0.42, 0.20), 22, IncomeGreen),
    }
    group.Parent = panel
    return group, labels
end

--- 复用出炉按钮的配色与描边，在屏幕右上创建独立的恢复操作。
--- @param root ScreenGui 当前玩家的锻造界面。
--- @param template TextButton 用于继承原界面的样式。
--- @return TextButton, TextLabel 恢复按钮和本地化价格标签。
local function CreateRecoveryButton(root, template)
    local button = template:Clone()
    button.Name = "Recover"
    button.Text = ""
    button.AnchorPoint = Vector2.new(1, 0)
    button.Position = UDim2.new(1, -16, 0, 16)
    button.Size = UDim2.fromOffset(224, 48)
    button.Visible = false
    button.AutoLocalize = true
    local padding = button:FindFirstChildOfClass("UIPadding")
    if padding then
        padding:Destroy()
    end

    local icon = Instance.new("ImageLabel")
    icon.Name = "RecoveryIcon"
    icon.BackgroundTransparency = 1
    icon.Position = UDim2.fromOffset(10, 0)
    icon.Size = UDim2.new(0, 30, 1, 0)
    icon.Image = "rbxassetid://115692379614617"
    icon.ScaleType = Enum.ScaleType.Fit
    icon.Parent = button

    local label = Instance.new("TextLabel")
    label.Name = "RecoveryPrice"
    label.AutoLocalize = false
    label.BackgroundTransparency = 1
    label.Position = UDim2.fromOffset(48, 0)
    label.Size = UDim2.new(1, -58, 1, 0)
    label.FontFace = template.FontFace
    label.TextColor3 = template.TextColor3
    label.TextSize = 16
    label.TextScaled = true
    local limit = Instance.new("UITextSizeConstraint")
    limit.MaxTextSize = label.TextSize
    limit.Parent = label
    label.TextWrapped = true
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = button
    button.Parent = root
    return button, label
end

--- 绑定 Studio 原生模板，并在客户端布置木牌的收益对比。
--- @param root ScreenGui 当前玩家的锻造界面。
--- @return table 本组件独享的展示对象。
function View.New(root)
    local self = setmetatable({}, View)
    self._root = root
    self._hotbar = FXLoader:PlayerGui("SvnHotbar")
    -- 锻造仍留在屏幕上；缺钻时让货币商店（30）盖在锻造操作之上。
    root.DisplayOrder = 25
    self._surface = FXLoader:Here(root, "BoardSurface")
    self._panel = FXLoader:Here(self._surface, "Panel")
    self._controls = FXLoader:Here(root, "Controls")
    self._flash = FXLoader:Here(root, "ImpactFlash")
    self._scale = FXLoader:Here(self._controls, "ResponsiveScale")
    self._resultScale = FXLoader:Here(self._panel, "Result.ImpactScale")
    self._labels, self._outcomes, self._values, self._segments, self._pips = {}, {}, {}, {}, {}
    for index, name in ipairs({"Title", "Count", "CountCaption", "Result", "Quality"}) do
        self._labels[name] = FXLoader:Here(self._panel, name)
    end
    local notice = FXLoader:Here(self._panel, "Notice")
    notice.Visible = false
    local station = FXLoader:Here(self._panel, "Station")
    station.Visible = false
    self._incomeGroup, self._incomeLabels = CreateIncomeComparison(self._panel, notice)
    self._resultPosition = UDim2.fromScale(0.055, 0.482)
    self._labels.Result.Position = self._resultPosition
    self._labels.Result.Size = UDim2.fromScale(0.49, 0.141)
    self._resultTextSize = self._labels.Result.TextSize
    for index, name in ipairs(OutcomeNames) do
        self._outcomes[name] = FXLoader:Here(self._panel, "Outcomes." .. name .. ".Label")
        self._values[name] = FXLoader:Here(self._panel, "Outcomes." .. name .. ".Value")
        self._segments[name] = FXLoader:Here(self._panel, "Spectrum." .. name)
    end
    for index = 1, 10 do
        self._pips[index] = FXLoader:Here(self._panel, "Pips.Pip" .. index)
    end
    self.StrikeButton = FXLoader:Here(self._controls, "Strike")
    self.GreatStrikeButton = FXLoader:Here(self._controls, "GreatStrike")
    self.RecoveryButton, self._recoveryPrice = CreateRecoveryButton(root, self.GreatStrikeButton)
    self.GreatStrikeButton.Visible = true
    self.GreatStrikeButton.Position = UDim2.fromOffset(0, 144)
    self.GreatStrikeButton.Size = UDim2.fromOffset(300, 50)
    self._hint = FXLoader:Here(self._controls, "Hint")
    self._touch = UserInputService.TouchEnabled
    if self._touch then
        -- 提高短文案的字号上限，长译文仍由 TextScaled 按可用空间收缩。
        for name, size in pairs({Title = 54, Quality = 58, Count = 30, CountCaption = 25}) do
            self._labels[name]:FindFirstChildOfClass("UITextSizeConstraint").MaxTextSize = size
        end
        for name, size in pairs({CurrentCaption = 30, NextCaption = 30, CurrentValue = 54, NextValue = 57, Growth = 25}) do
            self._incomeLabels[name]:FindFirstChildOfClass("UITextSizeConstraint").MaxTextSize = size
        end
        for index, name in ipairs(OutcomeNames) do
            self._outcomes[name]:FindFirstChildOfClass("UITextSizeConstraint").MaxTextSize = 30
            self._values[name]:FindFirstChildOfClass("UITextSizeConstraint").MaxTextSize = 40
        end
        -- 右手拇指常用的敲击键放在下方，出炉键在上方。
        self._hint.Visible = false
        self._controls.AnchorPoint = Vector2.new(1, 0.5)
        self._controls.Position = UDim2.new(1, -16, 0.66, 0)
        self._controls.Size = UDim2.fromOffset(140, 124)
        for index, button in ipairs({self.GreatStrikeButton, self.StrikeButton}) do
            button.Position = UDim2.fromOffset(0, (index - 1) * 68)
            button.Size = UDim2.fromOffset(140, 56)
            button.TextScaled = true
            local constraint = button:FindFirstChildOfClass("UITextSizeConstraint") or Instance.new("UITextSizeConstraint")
            constraint.MinTextSize = 8
            constraint.MaxTextSize = 23
            constraint.Parent = button
        end
    end
    self._tweens = {}
    self._count, self._stationId = 0, 0
    --- 开关变化时只刷新当前展示中的概率栏。
    local function RefreshGMChance()
        if self._root.Enabled then
            self:RefreshText()
        end
    end
    self._gmChanceConnection = Players.LocalPlayer:GetAttributeChangedSignal("GMGuaranteedForge"):Connect(RefreshGMChance)
    self._luckyChanceConnection = Players.LocalPlayer:GetAttributeChangedSignal("GMLuckyForgeMode"):Connect(RefreshGMChance)
    return self
end

--- 为本次分配的木板开启展示，新的进入会话重新计数。
--- @param panel BasePart 已核对正面的木板。
--- @param stationId number 服务端同步的台位编号。
function View:Open(panel, stationId)
    self:Close()
    self._savedHotbarEnabled = self._hotbar.Enabled
    self._hotbar.Enabled = false
    if self._touch then
        self._savedTouchControls = GuiService.TouchControlsEnabled
        GuiService.TouchControlsEnabled = false
    end
    self._stationId, self._count, self._powerful, self._busy = stationId, 0, nil, nil
    self._failed = false
    self._forgeData = nil
    self._boardCanQuery = panel.CanQuery
    panel.CanQuery = true
    self._surface.Active = true
    self._surface.Adornee = panel
    self._surface.Enabled, self._root.Enabled = true, true
    for index, pip in ipairs(self._pips) do
        pip.BackgroundTransparency = 0.6
    end
    self:SetBusy(false)
end

--- 取消本展示对象持有的补间，不影响其他界面动画。
function View:CancelTweens()
    for index, tween in ipairs(self._tweens) do
        tween:Cancel()
    end
    table.clear(self._tweens)
end

--- 退出时清理残留闪屏与木板引用，不销毁 Studio 模板副本。
function View:Close()
    if self._savedHotbarEnabled ~= nil then
        self._hotbar.Enabled = self._savedHotbarEnabled
        self._savedHotbarEnabled = nil
    end
    if self._savedTouchControls ~= nil then
        GuiService.TouchControlsEnabled = self._savedTouchControls
        self._savedTouchControls = nil
    end
    self:CancelTweens()
    self:StopIncomeRoll()
    self._strikeGain, self._multiGain = nil, nil
    self._root.Enabled, self._surface.Enabled = false, false
    local panel = self._surface.Adornee
    if panel and self._boardCanQuery ~= nil then
        panel.CanQuery = self._boardCanQuery
    end
    self._boardCanQuery = nil
    self._surface.Active = false
    self._surface.Adornee = nil
    self.RecoveryButton.Visible = false
    self._flash.BackgroundTransparency = 1
    self._resultScale.Scale = 1
    self._labels.Result.Position = self._resultPosition
end

--- 为玩家已有引导按钮提供木牌右下角的容器。
--- @return Frame? 当前打开的木牌面板。
function View:GetTutorialToggleParent()
    return self._surface.Enabled and self._surface.Adornee and self._panel or nil
end

--- 电影接管输入和镜头时收起木牌、操作键与引导挂点。
--- @param playing boolean 是否正在展示幸运一锤。
function View:SetFilmPlaying(playing)
    self._root.Enabled = not playing
    self._surface.Enabled = not playing
end

--- 锻造忙碌时只禁用出炉；敲击按钮仍可接收下一锤的输入。
--- @param busy boolean 当前锤击是否仍在结算、播放动画或冷却。
function View:SetBusy(busy)
    if self._busy == busy then
        return
    end
    self._busy = busy
    self.GreatStrikeButton.Active = not busy
    self.GreatStrikeButton.AutoButtonColor = not busy
    self.GreatStrikeButton.TextTransparency = busy and 0.4 or 0
    self:RefreshText()
end

--- 服务端确认本次敲击后播放命中反馈，实际品质与结果沿用同步数据。
--- @param powerful boolean 是否显示大成功的视觉预览。
--- @param count number 动画回调的会话锤数；木牌计数沿用 SetForgeData 的累计锤数。
function View:Impact(powerful, count)
    self._failed = false
    self._powerful = powerful
    self:RefreshText()
    self:CancelTweens()
    self._resultScale.Scale = powerful and 1.08 or 1.04
    self._flash.BackgroundTransparency = powerful and 0.88 or 0.96
    local resultTween = TweenService:Create(self._resultScale,
        TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Scale = 1})
    local flashTween = TweenService:Create(self._flash,
        TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {BackgroundTransparency = 1})
    self._tweens = {resultTween, flashTween}
    resultTween:Play()
    flashTween:Play()
end

--- 开锻缺少手持剑胚时，在木牌上提示如何继续。
function View:ShowFailure()
    self._failed = true
    self:RefreshText()
end

--- 刷新当前收益和正常成功一锤后的预期收益，出炉或销毁后撤下预览。
function View:RefreshIncome()
    local data = self._forgeData
    local quality = data and data.Outcome ~= "Destroyed" and data.Quality or nil
    local income = quality and GetIncome(data, quality)
    local canUpgrade = quality ~= nil and data.Active and not data.Finished
    local previewFrom = self._previewQuality or quality
    local labels = self._incomeLabels
    labels.CurrentCaption.Text = quality and Text.Tr(TranslationTexts.CurrentIncome, {quality = previewFrom})
        or Text.Tr(TranslationTexts.CurrentIncomeEmpty)
    local left = canUpgrade and 0.02 or 0.29
    labels.CurrentCaption.Position = UDim2.fromScale(left, 0.08)
    labels.CurrentValue.Position = UDim2.fromScale(left, 0.35)
    labels.CurrentValue.Text = income and FormatIncome(self._rollingIncome or income) or "—"
    labels.Arrow.Visible, labels.NextCaption.Visible, labels.NextValue.Visible, labels.Growth.Visible =
        canUpgrade, canUpgrade, canUpgrade, canUpgrade
    if canUpgrade then
        local nextQuality = self._previewQuality and previewFrom + 1 or Rules.GetNextForgeQuality(data)
        local nextIncome = GetIncome(data, nextQuality)
        local previewIncome = self._previewQuality and GetIncome(data, previewFrom) or income
        labels.NextCaption.Text = Text.Tr(TranslationTexts.NextIncome, {quality = nextQuality})
        labels.NextValue.Text = FormatIncome(nextIncome)
        labels.Growth.Visible = previewIncome > 0
        if labels.Growth.Visible then
            labels.Growth.Text = Text.Tr(TranslationTexts.IncomeGrowth, {
                percent = string.format("%+.0f%%", (nextIncome / previewIncome - 1) * 100),
            })
        end
    end
end

--- 停止收益动画并释放上一品质的预览，使后续刷新读取最新同步值。
function View:StopIncomeRoll()
    if self._incomeRoll then
        self._incomeRoll:Disconnect()
        self._incomeRoll = nil
    end
    self._rollingIncome, self._previewQuality = nil, nil
end

--- 当前收益滚动至已结算的金额，成功提示上弹后再推进右侧的预览。
--- @param previous table 同一轮次上一锤的状态。
--- @param data table 服务端结算后的状态。
function View:PlayIncomeRoll(previous, data)
    local fromIncome = GetIncome(previous, previous.Quality)
    local gain = GetIncome(data, data.Quality) - fromIncome
    self._strikeGain = gain
    local delta = data.Quality - previous.Quality
    if not data.LuckyStrike and data.HammerCount == previous.HammerCount + 1 and _G.GameConfig.MultiForgeData[delta] then
        self._multiGain = delta
    end
    self._rollingIncome = fromIncome
    self._previewQuality = previous.Quality
    local elapsed = 0
    self._incomeRoll = RunService.Heartbeat:Connect(function(deltaTime)
        elapsed += deltaTime
        local alpha = math.min(elapsed / IncomeRollDuration, 1)
        if alpha >= 1 then
            self:StopIncomeRoll()
            self._labels.Result.Position = self._resultPosition
            self:RefreshText()
            return
        end
        local eased = TweenService:GetValue(alpha, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
        self._rollingIncome = fromIncome + gain * eased
        self._incomeLabels.CurrentValue.Text = FormatIncome(self._rollingIncome)
        self._labels.Result.Position = self._resultPosition + UDim2.fromOffset(0, -10 * math.sin(alpha * math.pi))
    end)
end

--- 刷新木牌、概率和操作文案；放大简短的成功提示，长提示保留模板字号。
function View:RefreshText()
    local data = self._forgeData
    local canRecover = self._root.Enabled and data ~= nil and data.RecoveryId ~= nil
    self.RecoveryButton.Visible = canRecover
    self.RecoveryButton.Interactable = canRecover and not self._busy
    if canRecover then
        self._recoveryPrice.Text = Text.Tr(TranslationTexts.RecoveryButton, {
            value = GameUtility.NumberToText(Settings.RecoveryDiamondCost),
        })
    end
    self._labels.Title.Text = data and data.Quality and Text.TrSource(_G.GameConfig.WeaponData[data.Quality].Name)
        or Text.Tr(TranslationTexts.Title)
    self._labels.Count.Text = tostring(self._count)
    self._labels.CountCaption.Text = Text.Tr(TranslationTexts.Strikes)
    self._labels.Quality.Text = data and data.Quality and Text.Tr(TranslationTexts.Quality, {quality = data.Quality}) or ""
    self:RefreshIncome()
    local resultKey = TranslationTexts.Ready
    local resultColor = Color3.fromRGB(255, 241, 217)
    if self._failed then
        resultKey = TranslationTexts.Failed
        resultColor = Color3.fromRGB(255, 130, 110)
    elseif data and data.Active and data.HammerCount == 0 then
        resultKey = TranslationTexts.BlankPlaced
    elseif self._powerful ~= nil then
        resultKey = self._powerful and TranslationTexts.GreatSuccessEffect or TranslationTexts.SuccessEffect
        resultColor = self._powerful and Color3.fromRGB(221, 166, 255) or Color3.fromRGB(128, 215, 255)
    end
    if not self._failed and data and data.Outcome then
        if data.Active and data.Finished then
            resultKey = TranslationTexts.PendingClaim
        elseif data.Outcome == "Destroyed" then
            resultKey = TranslationTexts.Destroyed
            resultColor = Color3.fromRGB(255, 133, 111)
        elseif data.Outcome == "Recovered" then
            resultKey = TranslationTexts.Recovered
        elseif data.Outcome == "Broken" then
            resultKey = TranslationTexts.Broken
            resultColor = Color3.fromRGB(244, 192, 106)
        elseif data.Outcome == "Finished" then
            resultKey = TranslationTexts.Finished
        elseif data.Outcome == "Unchanged" then
            resultKey = TranslationTexts.Unchanged
            resultColor = Color3.fromRGB(177, 226, 180)
        elseif data.Outcome == "Success" then
            resultKey = TranslationTexts.Success
            resultColor = Color3.fromRGB(167, 219, 245)
        end
    end
    local showGain = not self._failed and data and self._strikeGain ~= nil
        and (data.Outcome == "Success" or self._incomeRoll ~= nil)
    if showGain then
        local gainSign = self._strikeGain >= 0 and "+" or "−"
        local strikeText = if data.LuckyStrike then TranslationTexts.LuckyForge
            elseif self._multiGain then TranslationTexts.MultiForge else TranslationTexts.StrikeSuccess
        self._labels.Result.Text = Text.Tr(strikeText, {
            quality = self._multiGain or data.Quality, gain = gainSign .. FormatIncome(math.abs(self._strikeGain)),
        })
        resultColor = if data.LuckyStrike or self._multiGain then Color3.fromRGB(255, 212, 88) else IncomeGreen
    elseif resultKey == TranslationTexts.BlankPlaced then
        local lucky = Rules.GetLuckyStrikePercent(data, Players.LocalPlayer:GetAttribute("GMLuckyForgeMode") ~= nil)
        self._labels.Result.Text = if lucky > 0 then Text.Tr(TranslationTexts.LuckyChance, {chance = tostring(lucky)})
            else Text.Tr(resultKey)
    else
        self._labels.Result.Text = Text.Tr(resultKey)
    end
    self._labels.Result.TextColor3 = resultColor
    local result = self._labels.Result
    result.TextSize = if self._touch then 40 elseif showGain then 32 else self._resultTextSize
    local limit = result:FindFirstChildOfClass("UITextSizeConstraint")
    if limit then
        limit.MaxTextSize = result.TextSize
    end
    local probabilities
    if data and data.Active and not data.Finished then
        local forceLucky = Players.LocalPlayer:GetAttribute("GMLuckyForgeMode") ~= nil
        local guaranteed = ((data.TutorialFirstWeapon or forceLucky) and data.HammerCount == 0)
            or Players.LocalPlayer:GetAttribute("GMGuaranteedForge") == true
        probabilities = Rules.GetForgeProbabilities(data, guaranteed)
    end
    local offset = 0
    for index, name in ipairs(OutcomeNames) do
        self._outcomes[name].Text = Text.Tr(name == "Broken" and TranslationTexts.DestroyChance or TranslationTexts[name])
        local chance = probabilities and probabilities[ProbabilityKeys[index]]
        self._values[name].Text = chance and string.format("%.1f%%", chance) or "—"
        local segment = self._segments[name]
        segment.Visible = chance ~= nil and chance > 0
        segment.Position = UDim2.fromScale(offset / 100, 0)
        segment.Size = UDim2.fromScale((chance or 0) / 100, 1)
        offset += chance or 0
    end
    for index, pip in ipairs(self._pips) do
        pip.BackgroundTransparency = index <= self._count and 0 or 0.6
    end
    self._hint.Text = if self._busy then "" else Text.Tr(TranslationTexts.Hint)
    self.StrikeButton.Text = Text.Tr(self._touch and TranslationTexts.TouchStrike or TranslationTexts.StrikeButton)
    self.GreatStrikeButton.Text = Text.Tr(self._touch and TranslationTexts.TouchFinish or TranslationTexts.GreatStrikeButton)
end

--- 仅在当前展示轮次收到已结算的升品质结果时滚动收益。
--- @param data table 服务端同步的锻造状态。
function View:SetForgeData(data)
    local previous = self._forgeData
    local sameRound = previous and data.RoundId ~= nil and previous.RoundId == data.RoundId
    local newStrike = sameRound and data.HammerCount > previous.HammerCount
    if not sameRound or newStrike or (data.Outcome ~= "Success" and data.Outcome ~= "Finished") then
        self:StopIncomeRoll()
        self._strikeGain, self._multiGain = nil, nil
        self._labels.Result.Position = self._resultPosition
    end
    if self._root.Enabled and newStrike and previous.Active and data.Quality > previous.Quality
        and (data.Outcome == "Success" or data.Outcome == "Finished") then
        self:PlayIncomeRoll(previous, data)
    end
    self._failed = false
    self._forgeData = data
    self._count = data.HammerCount or 0
    self:RefreshText()
end

--- 触屏按安全区宽度给底部操作留边，桌面沿用右侧布局。
--- @param viewportSize Vector2 当前相机视口的像素尺寸。
function View:Resize(viewportSize)
    if self._touch then
        self._scale.Scale = math.min(self._root.AbsoluteSize.X / 640, math.clamp(viewportSize.Y / 480, 0.7, 1))
        return
    end
    self._scale.Scale = math.clamp(math.min(viewportSize.X, viewportSize.Y) / 720, 0.75, 1)
end

--- 组件释放时只关闭本视图和自有补间。
function View:Destroy()
    self._gmChanceConnection:Disconnect()
    self._luckyChanceConnection:Disconnect()
    self:Close()
    self._incomeGroup:Destroy()
    self.RecoveryButton:Destroy()
end

return View
