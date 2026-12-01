-- Roblox 原生熔炉判定条，区块高度和命中区共用服务端规则。
local ContentProvider = game:GetService("ContentProvider")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local FX, FC = _G.FX, _G.FC
local Text = FX.Text
local Fields = _G.PlayerDataConfig
local Forge = FX.Loader:RequireShared("Scripts.Game.Shared.ForgeSettings")
local Rules = FX.Loader:RequireShared("Scripts.Game.Shared.SmeltRules")
local Utility = FX.Loader:RequireShared("Scripts.Game.Shared.GameUtility")
local Scene = FX.Loader:RequireFromParent(script, "CSmeltScene")
local View = {}
View.__index = View

local TranslationTexts = Text.Define("SmeltTiming", {
    Judge = "Tap anywhere to judge",
    Claim = "Tap to claim",
    Failed = "Try smelting again.",
    MaxSize = "Max multiplier · {value} Diamonds",
    NotEnoughDiamonds = "You need {value} Diamonds.",
    MaxSizeFailed = "Could not upgrade the multiplier. Try again.",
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

--- 创建判定和出胚共用的本地界面，并提前加载仅供成功过场播放的音效。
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

    local successSound = Instance.new("Sound")
    successSound.Name = "SmeltSuccess"
    successSound.SoundId = "rbxassetid://99275779388543"
    successSound.Parent = screen
    self._successSound = successSound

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
    timing.AnchorPoint = Vector2.new(0, 0.5)
    timing.Position = UDim2.fromScale(0, 0.51)
    timing.Size = UDim2.new(0, 94, 0.63, 0)
    timing.Parent = screen
    self._timing = timing

    local meter = Instance.new("Frame")
    meter.Name = "Meter"
    meter.AnchorPoint = Vector2.new(0.5, 0)
    meter.Position = UDim2.fromScale(0.5, 0.18)
    meter.Size = UDim2.fromScale(0.43, 0.73)
    meter.BackgroundColor3 = Ink
    round(meter, UDim.new(0, 14))
    stroke(meter, 3, Ink)
    local limit = Instance.new("UISizeConstraint")
    limit.MinSize = Vector2.new(34, 0)
    limit.MaxSize = Vector2.new(90, 1000)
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
        segment.Position = UDim2.fromScale(0, 1 - zone.Upper)
        segment.Size = UDim2.fromScale(1, zone.Upper - zone.Lower)
        local gradient = Instance.new("UIGradient")
        gradient.Rotation = 90
        gradient.Color = ColorSequence.new(Colors[index][2], Colors[index][1])
        gradient.Parent = segment
        segment.Parent = fill
        self._zones[index] = segment
        if index > 1 then
            local divider = Instance.new("Frame")
            divider.Name = "Divider" .. index
            divider.BorderSizePixel = 0
            divider.BackgroundColor3 = Ink
            divider.AnchorPoint = Vector2.new(0, 0.5)
            divider.Position = UDim2.fromScale(0, 1 - zone.Lower)
            divider.Size = UDim2.new(1, 0, 0, 2)
            divider.ZIndex = 2
            divider.Parent = fill
        end
    end

    local marker = Instance.new("Frame")
    marker.Name = "Pointer"
    marker.AnchorPoint = Vector2.new(0.5, 0.5)
    marker.Size = UDim2.new(1, 14, 0, 12)
    marker.BackgroundColor3 = Color3.new(1, 1, 1)
    marker.ZIndex = 3
    round(marker, UDim.new(1, 0))
    stroke(marker, 3, Ink)
    marker.Parent = meter
    self._marker = marker

    local value = makeText("TextLabel", "SizeRange", timing)
    value.Position = UDim2.fromScale(0.04, 0)
    value.Size = UDim2.new(0.92, 0, 0.12, 0)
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

    local action = makeText("TextButton", "Claim", screen)
    action.AnchorPoint = Vector2.new(0.5, 1)
    action.Position = UDim2.fromScale(0.5, 0.94)
    action.Size = UDim2.fromScale(0.55, 0.10)
    local actionLimit = Instance.new("UISizeConstraint")
    actionLimit.MaxSize = Vector2.new(274, 54)
    actionLimit.Parent = action
    action.BackgroundColor3 = Ink
    action.BackgroundTransparency = 0.28
    round(action, UDim.new(0, 10))
    local padding = Instance.new("UIPadding")
    padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
    padding.Parent = action
    self._action = action

    local boost = action:Clone()
    boost.Name = "MaxMultiplier"
    boost.Position = UDim2.new(0.5, 0, 0.84, -6)
    boost.BackgroundColor3 = Color3.fromRGB(32, 118, 157)
    boost.Visible = false
    boost.Parent = screen
    self._boost = boost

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
    FX.Network:RegServerMsgCallback("S2C_SmeltStarted", function(roundId, token, origin)
        self:Open(roundId, token, origin)
    end)
    FX.Network:RegServerMsgCallback("S2C_SmeltResult", function(roundId, sizePercent)
        if self._roundId ~= roundId or self._state ~= "Judging" then
            return
        end
        if sizePercent then
            self:PlayResult(sizePercent, 100, self._previewScale)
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
        ContentProvider:PreloadAsync({successSound})
    end)
    return self
end

--- 仅在结果页显示领取和未达上限的付费入口；等待回执时不允许重复操作。
function View:RefreshAction()
    local result = self._state == "Result"
    local showActions = result or self._state == "Claiming" or self._state == "Boosting"
    local cost = {value = Utility.NumberToText(Rules.MaxSizeDiamondCost)}
    self._hint.Visible = self._state == "Timing" or self._state == "Failed" or (result and self._boostError ~= nil)
    self._hint.Position = UDim2.fromScale(0.5, if self._boostError then 0.72 else 0.94)
    self._hint.Text = Text.Tr(self._boostError or (if self._state == "Failed" then TranslationTexts.Failed else TranslationTexts.Judge), cost)
    self._action.Text = Text.Tr(TranslationTexts.Claim)
    self._action.Visible, self._action.Interactable = showActions, result
    self._boost.Text = Text.Tr(TranslationTexts.MaxSize, cost)
    self._boost.Visible, self._boost.Interactable = showActions and self._sizePercent < Rules.MaxSizePercent, result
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

--- 收到本轮起点即开放判定输入，不等待镜头进场。
--- @param roundId number 服务端轮次。
--- @param token string 本轮一次性凭证。
--- @param origin number 扫条的同步时间原点。
function View:Open(roundId, token, origin)
    self:Close(true)
    self._roundId, self._roundToken, self._origin = roundId, token, origin
    local hearth, humanoid = self:GetHearth()
    if not hearth or not workspace.CurrentCamera then
        self:Close(true)
        return
    end
    self._hearth, self._humanoid = hearth, humanoid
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
    -- 引导会逐帧更新 ScreenGui.Enabled；只挂起它创建的遮罩画布。
    local actionFocus = self._playerGui:FindFirstChild("TutorialActionFocus")
    local guideCanvas = actionFocus and actionFocus:FindFirstChild("MaskCanvas")
    if guideCanvas and guideCanvas:IsA("GuiObject") then
        self._guideCanvas, self._guideCanvasWasVisible = guideCanvas, guideCanvas.Visible
        guideCanvas.Visible = false
    end
    self._promptsWereEnabled = ProximityPromptService.Enabled
    self._hud.Enabled, self._hotbar.Enabled, ProximityPromptService.Enabled = false, false, false
    self._openedAt, self._previewScale, self._state = os.clock(), 0.82, "Timing"
    self._timing.Visible, self._timing.GroupTransparency = true, 0
    self._result.Visible, self._boostError = false, nil
    self._result.Position = UDim2.fromScale(0.5, SizeResultBaseY)
    self._zone, self._shownTier, self._impact = nil, nil, nil
    self:ShowPointerAt(workspace:GetServerTimeNow(), false)
    self:RefreshAction()
    self._screen.Enabled = true
end

--- 矿区通知不要盖住炉内正在显示的判定或领取提示。
--- @return boolean 当前是否正在展示熔炉界面。
function View:IsOpen()
    return self._screen.Enabled
end

--- 用同步时间更新指针，记录当前帧时间供点击时定格和提交。
--- @param displayedAt number 此帧的服务器同步时间。
--- @param locked boolean 是否定格并突出当前档位。
function View:ShowPointerAt(displayedAt, locked)
    self._displayedAt = displayedAt
    local progress = Rules.GetProgress(self._origin, displayedAt)
    self._marker.Position = UDim2.fromScale(0.5, 1 - progress)
    local index = Rules.GetZoneIndex(progress)
    if locked or index ~= self._zone then
        self._zone = index
        local zone = Rules.Zones[index]
        self._value.Text = string.format("%d–%d%%", zone.MinSize, zone.MaxSize)
        for segmentIndex, segment in ipairs(self._zones) do
            segment.BackgroundTransparency = if locked and segmentIndex ~= index then 0.58 else 0
        end
    end
end

--- 立即定格已渲染的指针；成功演出只由本轮服务端回执触发。
function View:Judge()
    local displayedAt = self._displayedAt
    self._state = "Judging"
    self:ShowPointerAt(displayedAt, true)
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

--- 首次出炉和付费升满共用同一套演出；重播从购买前的倍率继续长大。
--- @param sizePercent number 服务端确认的最终体型。
--- @param fromPercent number 演出起始体型。
--- @param fromScale number 入场时额外施加的预览缩放。
function View:PlayResult(sizePercent, fromPercent, fromScale)
    self._state = "Cinema"
    self._movieAt, self._movieFromScale, self._movieFromPercent = os.clock(), fromScale, fromPercent
    self._sizePercent, self._finalTier = sizePercent, Rules.GetSizeZoneIndex(sizePercent)
    self._impact = nil
    self._successSound:Stop()
    self._successSound:Play()
    self._result.Visible = true
    self:ShowSize(fromPercent, self._movieAt)
    self:RefreshAction()
end

--- 控制一次成功演出的阶段、黑边和体型面板。
--- @param now number 当前本地演出时间。
--- @param opened number 本轮已经打开的秒数。
function View:UpdateCinema(now, opened)
    local movie = Scene.Movie
    local elapsed = math.min(now - self._movieAt, movie.Duration)
    local start = math.clamp(elapsed / movie.Enter, 0, 1)
    local grow = math.clamp((elapsed - movie.Enter) / (movie.Impact - movie.Enter), 0, 1)
    local cinema = start * math.clamp((movie.Duration - elapsed) / (movie.Duration - movie.Fade), 0, 1)
    local preview = self._movieFromScale + (1 - self._movieFromScale) * start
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
    self._scene:Update(opened, elapsed, preview * percent / 100, cinema, self._finalTier)
    if elapsed >= movie.Duration then
        self._state = "Result"
        self:RefreshAction()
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
        self._scene:Update(opened, Scene.Movie.Duration, self._sizePercent / 100, 0, self._finalTier)
    else
        self._previewScale = 0.82 + 0.18 * math.clamp(opened / 0.8, 0, 1)
        self._scene:Update(opened, nil, self._previewScale, 0, nil)
    end
end

--- 停止过场音效，并还原本轮临时接管的界面、提示系统及镜头。
--- @param notify boolean 是否通知服务端离开；入包回执关闭时不再发请求。
function View:Close(notify)
    if notify and self._roundId then
        FX.Network:SendMsgToServer("C2S_ResolveSmelt", self._roundId, self._roundToken, false)
    end
    self._roundId, self._roundToken, self._state = nil, nil, nil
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
        if self._guideCanvas then
            self._guideCanvas.Visible = self._guideCanvasWasVisible
            self._guideCanvas = nil
        end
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
