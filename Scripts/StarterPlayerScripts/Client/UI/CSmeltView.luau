-- Roblox 原生熔炉判定条，区块高度和命中区共用服务端规则。
local RunService = game:GetService("RunService")
local FX, FC = _G.FX, _G.FC
local Text = FX.Text
local Fields = _G.PlayerDataConfig
local Forge = FX.Loader:RequireShared("Scripts.Game.Shared.ForgeSettings")
local Rules = FX.Loader:RequireShared("Scripts.Game.Shared.SmeltRules")
local View = {}
View.__index = View

local TranslationTexts = Text.Define("SmeltTiming", {
    Smelt = "Smelt",
    Smelting = "Smelting...",
    Failed = "Try smelting again.",
})
local Colors = {
    {Color3.fromRGB(234, 64, 49), Color3.fromRGB(255, 142, 47)},
    {Color3.fromRGB(255, 145, 38), Color3.fromRGB(255, 218, 59)},
    {Color3.fromRGB(255, 222, 52), Color3.fromRGB(196, 249, 48)},
    {Color3.fromRGB(194, 250, 56), Color3.fromRGB(128, 255, 68)},
}
local Ink = Color3.fromRGB(22, 18, 23)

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

--- 创建独立的熔炉界面，服务端确认本轮出炉后自动关闭。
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

    local meter = Instance.new("Frame")
    meter.Name = "Meter"
    meter.AnchorPoint = Vector2.new(0.5, 0)
    meter.Position = UDim2.fromScale(0.5, 0.165)
    meter.Size = UDim2.fromScale(0.065, 0.55)
    meter.BackgroundColor3 = Ink
    round(meter, UDim.new(0, 14))
    stroke(meter, 3, Ink)
    local limit = Instance.new("UISizeConstraint")
    limit.MinSize = Vector2.new(34, 0)
    limit.MaxSize = Vector2.new(90, 1000)
    limit.Parent = meter
    meter.Parent = screen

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

    local value = makeText("TextLabel", "SizeRange", marker)
    value.Position = UDim2.new(1, 10, 0.5, -13)
    value.Size = UDim2.fromOffset(124, 26)
    value.TextXAlignment = Enum.TextXAlignment.Left
    value.ZIndex = 4
    self._value = value

    local action = makeText("TextButton", "Smelt", screen)
    action.AnchorPoint = Vector2.new(0.5, 0)
    action.Position = UDim2.fromScale(0.5, 0.76)
    action.Size = UDim2.fromOffset(208, 45)
    action.BackgroundColor3 = Ink
    action.BackgroundTransparency = 0.28
    round(action, UDim.new(0, 10))
    local padding = Instance.new("UIPadding")
    padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
    padding.Parent = action
    self._action = action

    local close = makeText("TextButton", "Close", screen)
    close.AnchorPoint = Vector2.new(0, 0.5)
    close.Position = UDim2.new(0.5, 112, 0.76, 22)
    close.Size = UDim2.fromOffset(40, 40)
    close.Text = "×"

    self._connections = {
        action.Activated:Connect(function()
            self:Activate()
        end),
        close.Activated:Connect(function()
            self:Close()
        end),
        FC.Localization.Changed:Connect(function()
            self:RefreshAction()
        end),
        RunService.RenderStepped:Connect(function()
            self:Update()
        end),
    }
    FX.Network:RegServerMsgCallback("S2C_SmeltStarted", function(roundId, token, origin)
        self._roundId, self._roundToken, self._origin = roundId, token, origin
        self._pending, self._finished, self._zone = nil, nil, nil
        self:ShowPointerAt(workspace:GetServerTimeNow(), false)
        self:RefreshAction()
        screen.Enabled = true
    end)
    FX.Network:RegServerMsgCallback("S2C_SmeltResult", function(roundId, progress)
        if self._roundId ~= roundId then
            return
        end
        if progress then
            self:Close()
            return
        end
        self._pending, self._finished = nil, true
        self._value.Text = ""
        self:RefreshAction()
    end)
    screen.Parent = owner:GetPlayerNode():WaitForChild("PlayerGui")
    return self
end

--- 点击后显示正在结算，收到服务端拒绝时提示重试。
function View:RefreshAction()
    local caption = TranslationTexts.Smelt
    if self._finished then
        caption = TranslationTexts.Failed
    elseif self._pending then
        caption = TranslationTexts.Smelting
    end
    self._action.Text = Text.Tr(caption)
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

--- 立即定格当前帧，提交轮次凭证和此帧时间供服务端校验。
function View:Activate()
    if self._finished then
        self:Close()
    elseif self._roundId and not self._pending then
        local displayedAt = self._displayedAt
        self._pending = true
        self:ShowPointerAt(displayedAt, true)
        self:RefreshAction()
        FX.Network:SendMsgToServer("C2S_FinishSmelt", self._roundId, self._roundToken, displayedAt)
    end
end

--- 每帧更新指针及熔炼有效状态，定格后等待服务端回执。
function View:Update()
    if not self._roundId then
        return
    end
    local character = self._owner:GetPlayerCharacter()
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local workshop = Forge.FindPersonalWorkshop(self._owner:GetNumber(Fields.BaseId))
    local hearth = workshop and FX.Loader:Find(workshop, Forge.PersonalFurnacePart)
    if not hearth or not humanoid or not humanoid.RootPart or humanoid.Health <= 0 or humanoid.PlatformStand
        or (hearth.Position - humanoid.RootPart.Position).Magnitude > Forge.PersonalInteractDistance
        or self._owner:GetNumber(Fields.ForgeStation) > 0 then
        self:Close()
        return
    end
    if not self._pending and not self._finished then
        self:ShowPointerAt(workspace:GetServerTimeNow(), false)
    end
end

--- 关闭界面并丢弃客户端持有的轮次凭证。
function View:Close()
    self._roundId, self._roundToken, self._pending = nil, nil, nil
    self._screen.Enabled = false
end

function View:Destroy()
    FX.Network:UnRegServerMsgCallback("S2C_SmeltStarted")
    FX.Network:UnRegServerMsgCallback("S2C_SmeltResult")
    for _, connection in ipairs(self._connections) do
        connection:Disconnect()
    end
    self._screen:Destroy()
end

return View
