-- 领取反馈：单槽金币飞向钱包，批量领取保留满屏洒落。
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local FX = _G.FX
local FXLoader = FX.Loader
local UIRoot = FXLoader:RequireShared("Scripts.Framework.Client.FCUIRoot")

local MoneyRain = {}

--- 单槽领取时在屏幕中心散开少量金币，再依次飞向当前布局的钱包图标。
function MoneyRain.FlyToWallet()
    local template = FXLoader:PlayerGui("Main.HUD.Wallet.CashStat.Icon")
    local root = UIRoot.Get()
    local screen = GuiService:GetInsetArea(Enum.ScreenInsets.None)
    local center = (screen.Min + screen.Max) / 2 - root.AbsolutePosition
    local size = math.clamp(template.AbsoluteSize.Y, 24, 64)
    local count = 6
    for index = 1, count do
        local angle = index * 2 * math.pi / count
        local offset = Vector2.new(math.cos(angle), math.sin(angle)) * size * 1.4
        local icon = template:Clone()
        icon.Name = "SlotMoney"
        icon.AnchorPoint = Vector2.new(0.5, 0.5)
        icon.Position = UDim2.fromOffset(center.X, center.Y)
        icon.Size = UDim2.fromOffset(size * 0.5, size * 0.5)
        icon.Active, icon.Interactable, icon.Visible = false, false, true
        icon.ZIndex = 20
        icon.Parent = root

        local burst = TweenService:Create(icon, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
            Position = UDim2.fromOffset(center.X + offset.X, center.Y + offset.Y),
            Size = UDim2.fromOffset(size, size),
            Rotation = math.cos(angle) * 25,
        })
        burst.Completed:Once(function()
            burst:Destroy()
            local target = template.AbsolutePosition + template.AbsoluteSize / 2 - root.AbsolutePosition
            local flight = TweenService:Create(icon,
                TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, (index - 1) * 0.035), {
                    Position = UDim2.fromOffset(target.X, target.Y),
                    Size = UDim2.fromOffset(size * 0.55, size * 0.55),
                    Rotation = 0,
                })
            flight.Completed:Once(function()
                flight:Destroy()
                icon:Destroy()
            end)
            flight:Play()
        end)
        burst:Play()
    end
end

--- 由领取成功的业务回调调用；每轮图标各自播放完毕并释放，连续领取不会截断上一轮。
function MoneyRain.Play()
    local template = FXLoader:PlayerGui("Main.HUD.Wallet.CashStat.Icon")
    local root = UIRoot.Get()
    local screenArea = GuiService:GetInsetArea(Enum.ScreenInsets.None)
    local screenSize = screenArea.Max - screenArea.Min
    local origin = root.AbsolutePosition
    local scale = math.min(screenSize.X / 1280, screenSize.Y / 720)
    for index = 1, 24 do
        local icon = template:Clone()
        icon.Name = "MoneyRain"
        icon.AnchorPoint = Vector2.new(0.5, 0.5)
        local start = screenArea.Min - origin + Vector2.new(
            math.random() * (screenSize.X - 80 * scale) + 40 * scale,
            -math.random(60, 420) * scale)
        icon.Position = UDim2.fromOffset(start.X, start.Y)
        local size = 64 * scale * math.random(65, 115) / 100
        icon.Size = UDim2.fromOffset(size, size)
        icon.Rotation = math.random(-45, 45)
        icon.Active = false
        icon.Interactable = false
        icon.Visible = true
        icon.ZIndex = 20
        icon.Parent = root

        local tween = TweenService:Create(icon,
            TweenInfo.new(math.random(150, 250) / 100, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
                Position = UDim2.fromOffset(start.X + math.random(-100, 100) * scale,
                    screenArea.Max.Y - origin.Y + 100 * scale),
                Rotation = icon.Rotation + math.random(-240, 240),
            })
        --- 下落结束后释放当前轮的临时图标和补间。
        tween.Completed:Once(function()
            tween:Destroy()
            icon:Destroy()
        end)
        tween:Play()
    end
end

return MoneyRain
