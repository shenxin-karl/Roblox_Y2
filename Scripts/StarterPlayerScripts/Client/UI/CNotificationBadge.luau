-- 主界面通知徽标：沿用 Y1 按钮右上角的红色感叹号。
local Badge = {}

--- 创建跟随入口缩放的徽标，资格由所属业务组件更新。
--- @param button GuiButton Studio HUD 入口。
--- @return TextLabel 默认隐藏、不拦截输入的徽标。
function Badge.Create(button)
    local badge = Instance.new("TextLabel")
    badge.Name = "NotificationBadge"
    badge.AnchorPoint = Vector2.new(0.5, 0.5)
    badge.Position = UDim2.new(1, -8, 0, 8)
    badge.Size = UDim2.fromOffset(24, 24)
    badge.ZIndex = 20
    badge.BackgroundColor3 = Color3.fromRGB(235, 65, 77)
    badge.BorderSizePixel = 0
    badge.Text = "!"
    badge.Font = Enum.Font.FredokaOne
    badge.TextSize = 22
    badge.TextColor3 = Color3.new(1, 1, 1)
    badge.TextStrokeColor3 = Color3.fromRGB(110, 20, 30)
    badge.TextStrokeTransparency = 0.4
    badge.AutoLocalize = false
    badge.Active = false
    badge.Interactable = false
    badge.Selectable = false
    badge.Visible = false

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0.5, 0)
    corner.Parent = badge

    local outline = Instance.new("UIStroke")
    outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    outline.Thickness = 2
    outline.Parent = badge
    badge.Parent = button
    return badge
end

return Badge
