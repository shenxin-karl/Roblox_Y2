-- Roblox 原生熔炉判定条，区块宽度和命中区共用服务端规则。
local ContentProvider = game:GetService("ContentProvider")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local FX, FC = _G.FX, _G.FC
local Text = FX.Text
local Fields = _G.PlayerDataConfig
local Forge = FX.Loader:RequireShared("Scripts.Game.Shared.ForgeSettings")
local Rules = FX.Loader:RequireShared("Scripts.Game.Shared.SmeltRules")
local Sword = FX.Loader:RequireShared("Scripts.Game.Shared.SwordRules")
local Utility = FX.Loader:RequireShared("Scripts.Game.Shared.GameUtility")
local Scene = FX.Loader:RequireFromParent(script, "CSmeltScene")
local View = {}
View.__index = View

local TranslationTexts = Text.Define("SmeltTiming", {
    Judge = "Tap anywhere to judge",
    FirstJudge = "Tap when the pointer enters the far-right zone!",
    Claim = "Claim",
    Failed = "Try smelting again.",
    MaxSizeHeading = "Max multiplier",
    NotEnoughDiamonds = "You need {value} Diamonds.",
    MaxSizeFailed = "Could not upgrade the multiplier. Try again.",
    Mutation = "Mold Mutation",
    Size = "Mold Size",
    Income = "Income",
    SizeValue = "{name} ({size:int}%)",
    IncomeMultiplier = "×{value}",
    StartingQuality = "Starting Quality",
    LuckLevel = "Mold Luck",
    LuckValue = "Lv. {level:int}",
    EstimatedIncome = "Estimated income: ${value}/s",
    Normal = "Normal",
    Medium = "Large",
    Excellent = "Giant",
    Perfect = "Colossal",
})
local TierNames = {TranslationTexts.Normal, TranslationTexts.Medium, TranslationTexts.Excellent, TranslationTexts.Perfect}
local TierColors = {Color3.fromRGB(233, 237, 244), Color3.fromRGB(107, 199, 255),
    Color3.fromRGB(204, 147, 255), Color3.fromRGB(255, 212, 100)}
local Colors = {
    {Color3.fromRGB(234, 64, 49), Color3.fromRGB(255, 142, 47)},
    {Color3.fromRGB(255, 145, 38), Color3.fromRGB(255, 218, 59)},
    {Color3.fromRGB(255, 222, 52), Color3.fromRGB(196, 249, 48)},
    {Color3.fromRGB(194, 250, 56), Color3.fromRGB(128, 255, 68)},
}
local Ink = Color3.fromRGB(22, 18, 23)
local IncomeGreen = Color3.fromRGB(169, 255, 136)
local Brass = Color3.fromRGB(226, 181, 104)
local SizeResultBaseY = -0.035

local function round(node, radius)
    local corner = Instance.new("UICorner")
    corner.CornerRadius = radius
    corner.Parent = node
end

local function stroke(node, thickness, color)
    local outline = Instance.new("UIStroke")
    outline.Thickness = thickness
    outline.Color = color
    outline.Parent = node
    return outline
end

local function makeText(className, name, parent)
    local label = Instance.new(className)
    label.Name = name
    label.AutoLocalize = false
    label.BackgroundTransparency = 1
    label.Font = Enum.Font.GothamBlack
    if label:IsA("TextButton") then
        label:SetAttribute("HoverEnabled", false)
    end
    label.TextColor3 = Color3.new(1, 1, 1)
    label.TextScaled = true
    stroke(label, 2.5, Ink)
    label.Parent = parent
    return label
end

--- 创建结算文字，等待结果数据或翻译填充。
--- @param parent GuiObject 文字所在的卡片或按钮。
--- @param name string 节点名。
--- @param position UDim2 在父节点内的位置。
--- @param size UDim2 在父节点内的尺寸。
--- @param maxSize number 最大字号。
--- @return TextLabel 结果页文字。
local function resultText(parent, name, position, size, maxSize)
    local label = Instance.new("TextLabel")
    label.Name = name
    label.AutoLocalize = false
    label.Text = ""
    label.BackgroundTransparency = 1
    label.Font = Enum.Font.GothamMedium
    label.TextColor3 = Color3.fromRGB(236, 240, 248)
    label.TextScaled = true
    label.Position, label.Size = position, size
    local limit = Instance.new("UITextSizeConstraint")
    limit.MaxTextSize = maxSize
    limit.Parent = label
    label.Parent = parent
    return label
end

--- 判定槽和结算铭牌共用上亮下暗的黄铜包边，保持各自内容区尺寸。
--- @param panel Frame 判定槽或铭牌。
local function brassRim(panel)
    local rim = stroke(panel, 3, Color3.new(1, 1, 1))
    local gradient = Instance.new("UIGradient")
    gradient.Rotation = 90
    gradient.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 218, 147)),
        ColorSequenceKeypoint.new(0.12, Brass),
        ColorSequenceKeypoint.new(0.82, Color3.fromRGB(148, 99, 49)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(75, 45, 26)),
    })
    gradient.Parent = rim
end

--- 用连续的高光、斜面和暗底缘表现按键厚度，纹理只覆盖按键正面。
--- @param dock Frame 结算操作区。
--- @param name string 动作按钮节点名。
--- @param face Color3 按键正面颜色。
--- @param edge Color3 按键底缘颜色。
--- @param border Color3 外描边颜色。
--- @return TextButton 保持原有点击绑定的按钮。
local function resultButton(dock, name, face, edge, border)
    local button = Instance.new("TextButton")
    button.Name, button.Text = name, ""
    button:SetAttribute("HoverEnabled", false)
    button.BackgroundColor3 = Color3.new(1, 1, 1)
    button.BorderSizePixel = 0
    button.Visible = false
    round(button, UDim.new(0, 7))
    stroke(button, 2, border).ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    local gradient = Instance.new("UIGradient")
    gradient.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, face:Lerp(Color3.new(1, 1, 1), 0.65)),
        ColorSequenceKeypoint.new(0.07, face:Lerp(Color3.new(1, 1, 1), 0.34)),
        ColorSequenceKeypoint.new(0.08, face:Lerp(Color3.new(1, 1, 1), 0.12)),
        ColorSequenceKeypoint.new(0.48, face),
        ColorSequenceKeypoint.new(0.79, face:Lerp(edge, 0.23)),
        ColorSequenceKeypoint.new(0.83, face),
        ColorSequenceKeypoint.new(0.84, edge),
        ColorSequenceKeypoint.new(1, edge:Lerp(Ink, 0.42)),
    })
    gradient.Rotation = 90
    gradient.Parent = button

    local studs = Instance.new("ImageLabel")
    studs.Name = "StudTileImg"
    studs.BackgroundTransparency = 1
    studs.Position = UDim2.new(0, 3, 0.08, 0)
    studs.Size = UDim2.new(1, -6, 0.71, 0)
    studs.ImageTransparency = 0.55
    studs.Image = "rbxassetid://82793028306773"
    studs.ScaleType = Enum.ScaleType.Tile
    studs.TileSize = UDim2.fromOffset(24, 24)
    studs.Parent = button
    button.Parent = dock
    return button
end

--- 创建判定和出胚共用的本地界面，并提前加载指针与成功过场音效。
--- @param owner table 客户端矿场组件，用于读取本人基地和角色。
--- @return table 管理由此方法创建的 GUI 和监听。
function View.New(owner)
    local self = setmetatable({_owner = owner, _zones = {}}, View)
    local screen = Instance.new("ScreenGui")
    screen.Name = "SmeltTiming"
    screen.DisplayOrder = 105
    screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    screen.ResetOnSpawn = false
    screen.Enabled = false
    self._screen = screen
    local playerGui = FX.Loader:Player("PlayerGui")
    self._playerGui = playerGui
    self._hud = FX.Loader:Here(playerGui, "Main")
    self._hotbar = FX.Loader:Here(playerGui, "SvnHotbar")

    local soundComp = owner:GetOwner():RequireComponent("CSoundComp")
    local successSound = Instance.new("Sound")
    successSound.Name = "SmeltSuccess"
    successSound.SoundId = "rbxassetid://99275779388543"
    soundComp:BindEffectSound(successSound)
    successSound.Parent = screen
    self._successSound = successSound

    local pointerSound = Instance.new("Sound")
    pointerSound.Name = "SmeltPointerMove"
    pointerSound.SoundId = "rbxassetid://109021412869428"
    pointerSound.Looped = true
    soundComp:BindEffectSound(pointerSound)
    pointerSound.Parent = screen
    self._pointerSound = pointerSound

    local matte = Instance.new("ScreenGui")
    matte.Name = "SmeltLetterbox"
    matte.DisplayOrder = screen.DisplayOrder - 1
    matte.ScreenInsets = Enum.ScreenInsets.None
    matte.ResetOnSpawn = false
    matte.Enabled = false
    matte.Parent = playerGui
    self._matte, self._bars = matte, {}
    for index = 1, 2 do
        local bar = Instance.new("Frame")
        bar.BorderSizePixel = 0
        bar.BackgroundColor3 = Color3.fromRGB(10, 8, 13)
        bar.Parent = matte
        self._bars[index] = bar
    end

    local timing = Instance.new("CanvasGroup")
    timing.Name = "Timing"
    timing.BackgroundTransparency = 1
    timing.AnchorPoint = Vector2.new(0.5, 0.5)
    timing.Position = UDim2.fromScale(0.5, 0.75)
    timing.Size = UDim2.fromScale(0.65, 0.12)
    timing.Parent = screen
    self._timing = timing

    local meter = Instance.new("Frame")
    meter.Name = "Meter"
    meter.AnchorPoint = Vector2.new(0.5, 0)
    meter.Position = UDim2.fromScale(0.5, 0.48)
    meter.Size = UDim2.fromScale(0.94, 0.40)
    meter.BackgroundColor3 = Ink
    round(meter, UDim.new(0, 14))
    brassRim(meter)
    local limit = Instance.new("UISizeConstraint")
    limit.MinSize = Vector2.new(34, 0)
    limit.MaxSize = Vector2.new(1000, 42)
    limit.Parent = meter
    meter.Parent = timing

    local fill = Instance.new("CanvasGroup")
    fill.Name = "Zones"
    fill.Size = UDim2.fromScale(1, 1)
    fill.BackgroundColor3 = Ink
    round(fill, UDim.new(0, 14))
    fill.Parent = meter
    for index, zone in ipairs(Rules.Zones) do
        local segment = Instance.new("Frame")
        segment.Name = "Zone" .. index
        segment.BorderSizePixel = 0
        segment.BackgroundColor3 = Color3.new(1, 1, 1)
        segment.Position = UDim2.fromScale(zone.Lower, 0)
        segment.Size = UDim2.fromScale(zone.Upper - zone.Lower, 1)
        local gradient = Instance.new("UIGradient")
        gradient.Rotation = 90
        local top, base = Colors[index][2], Colors[index][1]
        gradient.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, top:Lerp(Ink, 0.5)),
            ColorSequenceKeypoint.new(0.17, top),
            ColorSequenceKeypoint.new(0.76, base),
            ColorSequenceKeypoint.new(1, base:Lerp(Ink, 0.38)),
        })
        gradient.Parent = segment
        segment.Parent = fill
        self._zones[index] = segment
        if index > 1 then
            local divider = Instance.new("Frame")
            divider.Name = "Divider" .. index
            divider.BorderSizePixel = 0
            divider.BackgroundColor3 = Ink
            divider.AnchorPoint = Vector2.new(0.5, 0)
            divider.Position = UDim2.fromScale(zone.Lower, 0)
            divider.Size = UDim2.new(0, 2, 1, 0)
            divider.ZIndex = 2
            divider.Parent = fill
        end
    end

    local marker = Instance.new("Frame")
    marker.Name = "Pointer"
    marker.AnchorPoint = Vector2.new(0.5, 0.5)
    marker.Size = UDim2.new(0, 8, 1.24, 0)
    marker.BackgroundColor3 = Color3.new(1, 1, 1)
    marker.ZIndex = 3
    round(marker, UDim.new(1, 0))
    stroke(marker, 3, Ink)
    local glint = Instance.new("UIGradient")
    glint.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Brass),
        ColorSequenceKeypoint.new(0.35, Color3.new(1, 1, 1)),
        ColorSequenceKeypoint.new(0.72, Color3.new(1, 1, 1)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 230, 166)),
    })
    glint.Parent = marker
    marker.Parent = meter
    self._marker = marker

    local value = makeText("TextLabel", "SizeRange", timing)
    value.Position = UDim2.fromScale(0.04, 0)
    value.Size = UDim2.fromScale(0.92, 0.42)
    value.ZIndex = 4
    self._value = value

    local hint = makeText("TextLabel", "TimingHint", screen)
    hint.AnchorPoint = Vector2.new(0.5, 1)
    hint.Position = UDim2.fromScale(0.5, 0.94)
    hint.Size = UDim2.new(0.82, 0, 0.055, 0)
    local hintLimit = Instance.new("UITextSizeConstraint")
    hintLimit.MaxTextSize = 26
    hintLimit.Parent = hint
    self._hint = hint

    local dock = Instance.new("Frame")
    dock.Name = "ResultDock"
    dock.AnchorPoint = Vector2.new(0.5, 1)
    dock.BackgroundTransparency = 1
    dock.Parent = screen
    self._dock = dock

    local action = resultButton(dock, "Claim", Color3.fromRGB(255, 196, 75),
        Color3.fromRGB(182, 94, 21), Color3.fromRGB(62, 34, 19))
    self._action = action
    self._actionCaption = resultText(action, "Caption", UDim2.fromScale(0.08, 0.09), UDim2.fromScale(0.84, 0.68), 32)
    self._actionCaption.Font = Enum.Font.GothamBlack

    local boost = resultButton(dock, "MaxMultiplier", Color3.fromRGB(20, 191, 255),
        Color3.fromRGB(12, 86, 202), Color3.fromRGB(8, 34, 84))
    self._boost = boost
    self._boostCaption = resultText(boost, "Caption", UDim2.fromScale(0.06, 0.04), UDim2.fromScale(0.88, 0.42), 26)
    self._boostCaption.Font = Enum.Font.GothamBlack
    local diamond = Instance.new("ImageLabel")
    diamond.Name = "Diamond"
    diamond.BackgroundTransparency = 1
    diamond.Image = "rbxassetid://123110249883616"
    diamond.ScaleType = Enum.ScaleType.Fit
    diamond.AnchorPoint = Vector2.new(1, 0)
    diamond.Position = UDim2.fromScale(0.47, 0.47)
    diamond.Size = UDim2.fromScale(0.18, 0.32)
    diamond.Parent = boost
    self._boostPrice = resultText(boost, "Price", UDim2.fromScale(0.50, 0.46), UDim2.fromScale(0.43, 0.35), 24)
    self._boostPrice.Font = Enum.Font.GothamBlack
    self._boostPrice.TextXAlignment = Enum.TextXAlignment.Left
    for _, label in ipairs({self._actionCaption, self._boostCaption, self._boostPrice}) do
        label.TextColor3 = Color3.new(1, 1, 1)
        stroke(label, 2, Color3.new(0, 0, 0))
    end

    local close = makeText("TextButton", "Close", screen)
    close.AnchorPoint = Vector2.new(1, 0)
    close.Position = UDim2.new(1, -12, 0, 8)
    close.Size = UDim2.fromOffset(44, 44)
    close.BackgroundColor3 = Ink
    close.BackgroundTransparency = 0.2
    round(close, UDim.new(1, 0))
    close.Text = "×"

    local result = Instance.new("Frame")
    result.Name = "SizeResult"
    result.AnchorPoint = Vector2.new(0.5, 0)
    result.Position = UDim2.fromScale(0.5, SizeResultBaseY)
    result.Size = UDim2.fromScale(0.52, 0.17)
    result.BackgroundTransparency = 1
    result.Parent = screen
    self._result = result
    self._multiplier = makeText("TextLabel", "Multiplier", result)
    self._multiplier.Size = UDim2.fromScale(1, 0.64)
    local resultLimit = Instance.new("UITextSizeConstraint")
    resultLimit.MaxTextSize = 64
    resultLimit.Parent = self._multiplier
    self._tier = makeText("TextLabel", "Tier", result)
    self._tier.AnchorPoint = Vector2.new(0.5, 0.5)
    self._tier.Position = UDim2.fromScale(0.5, 0.82)
    self._tier.Size = UDim2.fromScale(1, 0.36)
    local tierLimit = Instance.new("UITextSizeConstraint")
    tierLimit.MaxTextSize = 29
    tierLimit.Parent = self._tier
    self._tierScale = Instance.new("UIScale")
    self._tierScale.Parent = self._tier
    self:CreateSummary(dock)

    self._connections = {
        action.Activated:Connect(function()
            if self._state == "Result" then
                self._state = "Claiming"
                self._boostError = nil
                self:RefreshAction()
                FX.Network:SendMsgToServer("C2S_ResolveSmelt", self._roundId, self._roundToken, true)
            end
        end),
        boost.Activated:Connect(function()
            if self._state == "Result" and self._sizePercent < Rules.MaxSizePercent then
                self._state = "Boosting"
                self._boostError = nil
                self:RefreshAction()
                FX.Network:SendMsgToServer("C2S_MaxSmeltSize", self._roundId, self._roundToken)
            end
        end),
        close.Activated:Connect(function()
            if self._state ~= "Boosting" then
                self:Close(true)
            end
        end),
        UserInputService.InputBegan:Connect(function(input, processed)
            if processed or self._state ~= "Timing" then
                return
            end
            local inputType = input.UserInputType
            if inputType ~= Enum.UserInputType.MouseButton1 and inputType ~= Enum.UserInputType.Touch then
                return
            end
            local point = Vector2.new(input.Position.X, input.Position.Y) - close.AbsolutePosition
            local size = close.AbsoluteSize
            if point.X >= 0 and point.X <= size.X and point.Y >= 0 and point.Y <= size.Y then
                return
            end
            self:Judge()
        end),
        FC.Localization.Changed:Connect(function()
            self:RefreshAction()
        end),
        RunService.RenderStepped:Connect(function()
            self:Update()
        end),
    }
    FX.Network:RegServerMsgCallback("S2C_SmeltStarted", function(roundId, token, origin, firstMold)
        self:Open(roundId, token, origin, firstMold)
    end)
    FX.Network:RegServerMsgCallback("S2C_SmeltResult", function(roundId, sizePercent, mutationId, blankLuckLevel)
        if self._roundId ~= roundId or self._state ~= "Judging" then
            return
        end
        if sizePercent then
            self._mutationId, self._blankLuckLevel = mutationId, blankLuckLevel
            self:PlayResult(sizePercent, Rules.Zones[1].MinSize, 0.5)
        else
            self._state = "Failed"
            self:RefreshAction()
        end
    end)
    FX.Network:RegServerMsgCallback("S2C_MaxSmeltSizeResult", function(roundId, sizePercent, insufficientDiamonds)
        if self._roundId ~= roundId or self._state ~= "Boosting" then
            return
        end
        if sizePercent then
            self._scene:ResetImpact()
            self:PlayResult(sizePercent, self._sizePercent, 1)
        else
            self._state = "Result"
            self._boostError = if insufficientDiamonds then TranslationTexts.NotEnoughDiamonds else TranslationTexts.MaxSizeFailed
            self:RefreshAction()
        end
    end)
    FX.Network:RegServerMsgCallback("S2C_SmeltDelivery", function(roundId, blankId)
        if self._roundId ~= roundId then
            return
        end
        if blankId then
            self:Close(false)
        elseif self._state == "Claiming" then
            self._state = "Result"
            self:RefreshAction()
        end
    end)
    screen.Parent = playerGui
    task.defer(function()
        ContentProvider:PreloadAsync({successSound, pointerSound})
    end)
    return self
end

--- 用一块锻造铭牌展示剑胚属性，按属性和收益组织成两列。
--- @param dock Frame 放置铭牌和操作键的结算区。
function View:CreateSummary(dock)
    local summary = Instance.new("Frame")
    summary.Name = "BlankSummary"
    summary.BackgroundColor3 = Color3.new(1, 1, 1)
    summary.BorderSizePixel = 0
    summary.Visible = false
    summary.Parent = dock
    round(summary, UDim.new(0, 7))
    brassRim(summary)
    local surface = Instance.new("UIGradient")
    surface.Rotation = 90
    surface.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(66, 56, 49)),
        ColorSequenceKeypoint.new(0.25, Color3.fromRGB(39, 36, 37)),
        ColorSequenceKeypoint.new(0.26, Color3.fromRGB(31, 30, 34)),
        ColorSequenceKeypoint.new(1, Ink),
    })
    surface.Parent = summary
    self._summary = summary

    local topRule = Instance.new("Frame")
    topRule.Name = "HeaderRule"
    topRule.Position = UDim2.fromScale(0.04, 0.25)
    topRule.Size = UDim2.new(0.92, 0, 0, 1)
    topRule.BorderSizePixel = 0
    topRule.BackgroundColor3 = Brass
    topRule.BackgroundTransparency = 0.42
    topRule.Parent = summary

    local bottomRule = topRule:Clone()
    bottomRule.Name = "FooterRule"
    bottomRule.Position = UDim2.fromScale(0.04, 0.76)
    bottomRule.BackgroundTransparency = 0.72
    bottomRule.Parent = summary

    local labels = {
        BlankName = resultText(summary, "BlankName", UDim2.fromScale(0.04, 0.025), UDim2.fromScale(0.92, 0.21), 28),
        EstimatedIncome = resultText(summary, "EstimatedIncome", UDim2.fromScale(0.04, 0.77), UDim2.fromScale(0.92, 0.21), 25),
    }
    labels.BlankName.Font = Enum.Font.GothamBlack
    labels.BlankName.TextColor3 = Brass
    labels.BlankName.TextXAlignment = Enum.TextXAlignment.Left
    labels.EstimatedIncome.Font = Enum.Font.GothamBold
    labels.EstimatedIncome.TextColor3 = IncomeGreen
    self._summaryLabels = labels

    local cards = {
        {"Mutation", 0.04, true, Color3.fromRGB(224, 180, 255)},
        {"Size", 0.52, true, Color3.fromRGB(161, 220, 246)},
        {"StartingQuality", 0.04, false, Color3.fromRGB(236, 240, 248)},
        {"LuckLevel", 0.52, false, Color3.fromRGB(236, 240, 248)},
    }
    for index, spec in ipairs(cards) do
        local name, x, hasMultiplier, accent = spec[1], spec[2], spec[3], spec[4]
        local card = Instance.new("Frame")
        card.Name = name
        card.BackgroundTransparency = 1
        card.Position = UDim2.fromScale(x, if hasMultiplier then 0.28 else 0.60)
        card.Size = UDim2.fromScale(0.44, if hasMultiplier then 0.30 else 0.15)
        card.Parent = summary

        local title = resultText(card, "Caption", UDim2.fromScale(0, 0),
            UDim2.fromScale(0.72, if hasMultiplier then 0.44 else 1), 19)
        title.TextColor3 = Color3.fromRGB(190, 194, 197)
        title.TextXAlignment = Enum.TextXAlignment.Left
        local value = resultText(card, "Value", UDim2.fromScale(if hasMultiplier then 0 else 0.74, if hasMultiplier then 0.44 else 0),
            UDim2.fromScale(if hasMultiplier then 0.72 else 0.26, if hasMultiplier then 0.56 else 1), 24)
        value.Font = Enum.Font.GothamBold
        value.TextColor3 = accent
        value.TextXAlignment = if hasMultiplier then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right
        labels[name] = {Title = title, Value = value}
        if hasMultiplier then
            local income = resultText(card, "IncomeCaption", UDim2.fromScale(0.70, 0), UDim2.fromScale(0.30, 0.44), 18)
            income.TextXAlignment = Enum.TextXAlignment.Right
            income.TextColor3 = Color3.fromRGB(190, 202, 218)
            local multiplier = resultText(card, "Multiplier", UDim2.fromScale(0.74, 0.44), UDim2.fromScale(0.26, 0.56), 23)
            multiplier.Font = Enum.Font.GothamBold
            multiplier.TextXAlignment = Enum.TextXAlignment.Right
            multiplier.TextColor3 = IncomeGreen
            labels[name].Income, labels[name].Multiplier = income, multiplier
        end
    end
end

--- 用本轮剑胚属性预估起始品质成品的秒收益，不包含玩家加成。
function View:RefreshSummary()
    local labels = self._summaryLabels
    local mutation = Sword.GetMutation(self._mutationId)
    local quality = Sword.StartingQuality
    labels.BlankName.Text = Text.TrSource(_G.ItemConfig.Display[Sword.BlankItemId].Name)
    local incomeHeading = Text.Tr(TranslationTexts.Income)
    labels.Mutation.Title.Text = Text.Tr(TranslationTexts.Mutation)
    labels.Mutation.Value.Text = Text.TrSource(mutation.MutationName)
    labels.Mutation.Income.Text = incomeHeading
    labels.Mutation.Multiplier.Text = Text.Tr(TranslationTexts.IncomeMultiplier, {
        value = Utility.NumberToText(mutation.mutationMultiplier),
    })
    labels.Size.Title.Text = Text.Tr(TranslationTexts.Size)
    labels.Size.Value.Text = Text.Tr(TranslationTexts.SizeValue, {
        name = Text.Tr(TierNames[self._finalTier]), size = self._sizePercent,
    })
    labels.Size.Income.Text = incomeHeading
    labels.Size.Multiplier.Text = Text.Tr(TranslationTexts.IncomeMultiplier, {
        value = Utility.NumberToText(Rules.GetSizeIncomeMultiplier(self._sizePercent)),
    })
    labels.StartingQuality.Title.Text = Text.Tr(TranslationTexts.StartingQuality)
    labels.StartingQuality.Value.Text = tostring(quality)
    labels.LuckLevel.Title.Text = Text.Tr(TranslationTexts.LuckLevel)
    labels.LuckLevel.Value.Text = Text.Tr(TranslationTexts.LuckValue, {level = self._blankLuckLevel})
    local income = Sword.GetIncome({
        Quality = quality, Level = 1, MutationId = self._mutationId, SizePercent = self._sizePercent,
    })
    labels.EstimatedIncome.Text = Text.Tr(TranslationTexts.EstimatedIncome, {value = Utility.NumberToText(income)})
end

--- 仅在结果页显示领取和未达上限的付费入口；等待回执时不允许重复操作。
function View:RefreshAction()
    local result = self._state == "Result"
    self._screen:SetAttribute("HugeMold", result and self._finalTier == #TierNames)
    local showActions = result or self._state == "Claiming" or self._state == "Boosting"
    local cost = {value = Utility.NumberToText(Rules.MaxSizeDiamondCost)}
    self._hint.Visible = self._state == "Timing" or self._state == "Failed" or (result and self._boostError ~= nil)
    self._hint.Position = UDim2.fromScale(0.5, 0.94)
    self._hint.Text = Text.Tr(self._boostError or (if self._state == "Failed" then TranslationTexts.Failed else TranslationTexts.Judge), cost)
    if self._firstTiming and self._state == "Timing" then
        self._hint.Text = Text.Tr(TranslationTexts.FirstJudge)
    end
    self._actionCaption.Text = Text.Tr(TranslationTexts.Claim)
    self._action.Visible, self._action.Interactable = showActions, result
    self._boostCaption.Text = Text.Tr(TranslationTexts.MaxSizeHeading)
    self._boostPrice.Text = cost.value
    self._boost.Visible, self._boost.Interactable = showActions and self._sizePercent < Rules.MaxSizePercent, result
    if showActions then
        self:RefreshSummary()
    end
    self._summary.Visible = showActions
    if self._shownTier then
        self._tier.Text = Text.Tr(TierNames[self._shownTier])
    end
end

--- 进入熔炉或检查离开条件时，按本人当前炉台和存活角色核验。
--- @return BasePart? 当前可操作的炉台。
--- @return Humanoid? 当前角色控制器。
function View:GetHearth()
    local character = self._owner:GetPlayerCharacter()
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local workshop = Forge.FindPersonalWorkshop(self._owner:GetNumber(Fields.BaseId))
    local hearth = workshop and FX.Loader:Find(workshop, Forge.PersonalFurnacePart)
    if hearth and humanoid and humanoid.RootPart and humanoid.Health > 0 and not humanoid.PlatformStand
        and (hearth.Position - humanoid.RootPart.Position).Magnitude <= Forge.PersonalInteractDistance
        and self._owner:GetNumber(Fields.ForgeStation) <= 0 then
        return hearth, humanoid
    end
    return nil, nil
end

--- 收到本轮起点即开放判定输入，在指针开始往返时播放循环音效。
--- @param roundId number 服务端轮次。
--- @param token string 本轮一次性凭证。
--- @param origin number 扫条的同步时间原点。
--- @param firstMold boolean 本轮是否仍在首次制模教学。
function View:Open(roundId, token, origin, firstMold)
    self:Close(true)
    self._roundId, self._roundToken, self._origin = roundId, token, origin
    local hearth, humanoid = self:GetHearth()
    if not hearth or not workspace.CurrentCamera then
        self:Close(true)
        return
    end
    self._hearth, self._humanoid = hearth, humanoid
    self._firstTiming = firstMold
    self._scene = Scene.New(hearth, humanoid)
    self._hudWasEnabled, self._hotbarWasEnabled = self._hud.Enabled, self._hotbar.Enabled
    self._hiddenGuides = {}
    for index, name in ipairs({"TutorialGuideUI", "TutorialHint"}) do
        local guide = self._playerGui:FindFirstChild(name)
        if guide and guide:IsA("ScreenGui") then
            self._hiddenGuides[guide] = guide.Enabled
            guide.Enabled = false
        end
    end
    self._promptsWereEnabled = ProximityPromptService.Enabled
    self._hud.Enabled, self._hotbar.Enabled, ProximityPromptService.Enabled = false, false, false
    self._openedAt, self._state = os.clock(), "Timing"
    self._timing.Visible, self._timing.GroupTransparency = true, 0
    self._result.Visible, self._boostError = false, nil
    self._result.Position = UDim2.fromScale(0.5, SizeResultBaseY)
    self._zone, self._shownTier, self._impact = nil, nil, nil
    self:ShowPointerAt(workspace:GetServerTimeNow(), false)
    self._scene:Update(0, nil, self._previewPercent / 100, 0, nil)
    self:RefreshAction()
    self._screen.Enabled = true
    self._pointerSound:Play()
end

--- 矿区通知不要盖住炉内正在显示的判定或领取提示。
--- @return boolean 当前是否正在展示熔炉界面。
function View:IsOpen()
    return self._screen.Enabled
end

--- 指针和剑胚按同一帧定格；档内插值只做预览，实际体型由服务端在该档随机。
--- @param displayedAt number 此帧的服务器同步时间。
--- @param locked boolean 是否定格并突出当前档位。
function View:ShowPointerAt(displayedAt, locked)
    self._displayedAt = displayedAt
    local progress = Rules.GetProgress(self._origin, displayedAt)
    self._marker.Position = UDim2.fromScale(progress, 0.5)
    local index = Rules.GetZoneIndex(progress)
    local zone = Rules.Zones[index]
    local fraction = (progress - zone.Lower) / (zone.Upper - zone.Lower)
    self._previewPercent = zone.MinSize + (zone.MaxSize - zone.MinSize) * fraction
    if locked or index ~= self._zone then
        self._zone = index
        self._value.Text = string.format("%d–%d%%", zone.MinSize, zone.MaxSize)
        for segmentIndex, segment in ipairs(self._zones) do
            local highlight = if locked then index elseif self._firstTiming then #self._zones else nil
            segment.BackgroundTransparency = if highlight and segmentIndex ~= highlight then 0.58 else 0
        end
    end
end

--- 立即定格已渲染的指针并停止移动音效，等待本轮服务端回执。
function View:Judge()
    local displayedAt = self._displayedAt
    self._state = "Judging"
    self:ShowPointerAt(displayedAt, true)
    self._pointerSound:Stop()
    self:RefreshAction()
    FX.Network:SendMsgToServer("C2S_FinishSmelt", self._roundId, self._roundToken, displayedAt)
end

--- 体型数字和档名使用同一显示百分数，且中途换档只轻弹文字。
--- @param sizePercent number 要显示的整数体型百分数。
--- @param now number 当前本地演出时间。
function View:ShowSize(sizePercent, now)
    self._multiplier.Text = string.format("%.2f×", sizePercent / 100)
    local tier = Rules.GetSizeZoneIndex(sizePercent)
    if self._shownTier ~= tier then
        self._tierPopAt = if self._shownTier then now else nil
        self._shownTier = tier
        self._tier.Text, self._tier.TextColor3 = Text.Tr(TierNames[tier]), TierColors[tier]
    end
    local pop = if self._tierPopAt then math.clamp((now - self._tierPopAt) / 0.2, 0, 1) else 1
    self._tierScale.Scale = 1 + 0.16 * (1 - pop)
end

--- 首次出炉从小剑胚开始放大，付费升满从购买前的倍率继续长大。
--- @param sizePercent number 服务端确认的最终体型。
--- @param fromPercent number 演出起始体型。
--- @param fromScale number 仅作用于入场模型的起始缩放，不影响显示倍率。
function View:PlayResult(sizePercent, fromPercent, fromScale)
    self._state = "Cinema"
    self._movieAt, self._movieFromPercent = os.clock(), fromPercent
    self._movieFromScale = fromScale
    self._sizePercent, self._finalTier = sizePercent, Rules.GetSizeZoneIndex(sizePercent)
    self._impact = nil
    self._successSound:Stop()
    self._successSound:Play()
    self._result.Visible = true
    self:ShowSize(fromPercent, self._movieAt)
    self:RefreshAction()
end

--- 将结算操作放在视口底部，窄屏将按钮移至铭牌下方，并把可用区域交给镜头。
--- @param opened number 本轮已经打开的秒数。
function View:UpdateResultScene(opened)
    local screenSize = self._screen.AbsoluteSize
    if screenSize.X <= 24 or screenSize.Y <= 80 then
        return
    end
    local screenOrigin = self._screen.AbsolutePosition
    local width = math.min(screenSize.X * 0.94, 940)
    local compact = width < 540
    local height = math.min(screenSize.Y * (if compact then 0.37 else 0.36), if compact then 240 else 180)
    local dockTop = screenSize.Y - 12 - height
    self._dock.Position = UDim2.new(0.5, 0, 1, -12)
    self._dock.Size = UDim2.fromOffset(width, height)
    local showBoost = self._boost.Visible
    if compact then
        self._summary.Size = UDim2.fromScale(1, 0.72)
        self._boost.Position, self._boost.Size = UDim2.fromScale(0, 0.77), UDim2.fromScale(0.49, 0.23)
        self._action.Position = UDim2.fromScale(if showBoost then 0.51 else 0, 0.77)
        self._action.Size = UDim2.fromScale(if showBoost then 0.49 else 1, 0.23)
    else
        self._summary.Size = UDim2.fromScale(0.68, 1)
        self._boost.Position, self._boost.Size = UDim2.fromScale(0.70, 0), UDim2.fromScale(0.30, 0.47)
        self._action.Position = UDim2.fromScale(0.70, if showBoost then 0.53 else 0.265)
        self._action.Size = UDim2.fromScale(0.30, 0.47)
    end
    local bottom = dockTop - 12
    if self._hint.Visible then
        self._hint.Position = UDim2.new(0.5, 0, 0, bottom)
        bottom -= screenSize.Y * self._hint.Size.Y.Scale + 6
    end
    local top = math.max(12, screenSize.Y * 0.13)
    local safeArea = Rect.new(screenOrigin + Vector2.new(12, top),
        screenOrigin + Vector2.new(screenSize.X - 12, bottom))
    self._scene:Update(opened, Scene.Movie.Duration, self._sizePercent / 100, 0, self._finalTier, safeArea)
end

--- 控制一次成功演出的阶段和黑边，退场后切换到剑胚汇总。
--- @param now number 当前本地演出时间。
--- @param opened number 本轮已经打开的秒数。
function View:UpdateCinema(now, opened)
    local movie = Scene.Movie
    local elapsed = math.min(now - self._movieAt, movie.Duration)
    local start = math.clamp(elapsed / movie.Enter, 0, 1)
    local grow = math.clamp((elapsed - movie.Enter) / (movie.Impact - movie.Enter), 0, 1)
    local cinema = start * math.clamp((movie.Duration - elapsed) / (movie.Duration - movie.Fade), 0, 1)
    local percent = self._movieFromPercent + (self._sizePercent - self._movieFromPercent) * (grow * grow * (3 - 2 * grow))
    local displayed = if grow == 1 then self._sizePercent else math.floor(percent)
    self:ShowSize(displayed, now)
    self._timing.GroupTransparency, self._timing.Visible = start, self._timing.Visible and start < 1
    self._matte.Enabled = cinema > 0
    self._bars[1].Position = UDim2.fromScale(0, -0.08 + 0.08 * cinema)
    self._bars[2].Position = UDim2.fromScale(0, 1 - 0.08 * cinema)
    for index, bar in ipairs(self._bars) do
        bar.Size = UDim2.fromScale(1, 0.08)
    end
    self._result.Position = UDim2.fromScale(0.5, SizeResultBaseY + 0.025 * cinema)
    if elapsed >= movie.Impact and not self._impact then
        self._impact = true
        self._scene:Impact(self._finalTier)
    end
    if elapsed >= movie.Duration then
        self._result.Visible = false
        self._state = "Result"
        self:RefreshAction()
        self:UpdateResultScene(opened)
    else
        local entryScale = self._movieFromScale + (1 - self._movieFromScale) * start
        self._scene:Update(opened, elapsed, entryScale * percent / 100, cinema, self._finalTier)
    end
end

--- 每帧更新指针及熔炼有效状态，定格后等待服务端回执。
function View:Update()
    if not self._scene then
        return
    end
    local hearth, humanoid = self:GetHearth()
    if hearth ~= self._hearth or humanoid ~= self._humanoid or not self._scene:HasCamera() then
        self:Close(true)
        return
    end
    local now = os.clock()
    local opened = now - self._openedAt
    if self._state == "Timing" then
        self:ShowPointerAt(workspace:GetServerTimeNow(), false)
    end
    if self._state == "Cinema" then
        self:UpdateCinema(now, opened)
    elseif self._state == "Result" or self._state == "Claiming" or self._state == "Boosting" then
        self:UpdateResultScene(opened)
    else
        self._scene:Update(opened, nil, self._previewPercent / 100, 0, nil)
    end
end

--- 停止本轮指针和过场音效，并还原临时接管的界面、提示系统及镜头。
--- @param notify boolean 是否通知服务端离开；入包回执关闭时不再发请求。
function View:Close(notify)
    if notify and self._roundId then
        FX.Network:SendMsgToServer("C2S_ResolveSmelt", self._roundId, self._roundToken, false)
    end
    self._roundId, self._roundToken, self._state = nil, nil, nil
    self._mutationId, self._blankLuckLevel = nil, nil
    self._pointerSound:Stop()
    self._successSound:Stop()
    self._screen.Enabled = false
    self._matte.Enabled = false
    if self._scene then
        self._scene:Destroy()
        self._scene = nil
        self._hud.Enabled, self._hotbar.Enabled = self._hudWasEnabled, self._hotbarWasEnabled
        for guide, enabled in pairs(self._hiddenGuides) do
            guide.Enabled = enabled
        end
        self._hiddenGuides = nil
        ProximityPromptService.Enabled = self._promptsWereEnabled
    end
end

--- 组件卸载时还原镜头并解除本轮的全部监听。
function View:Destroy()
    self:Close(true)
    FX.Network:UnRegServerMsgCallback("S2C_SmeltStarted")
    FX.Network:UnRegServerMsgCallback("S2C_SmeltResult")
    FX.Network:UnRegServerMsgCallback("S2C_SmeltDelivery")
    FX.Network:UnRegServerMsgCallback("S2C_MaxSmeltSizeResult")
    for _, connection in ipairs(self._connections) do
        connection:Disconnect()
    end
    self._screen:Destroy()
    self._matte:Destroy()
end

return View
