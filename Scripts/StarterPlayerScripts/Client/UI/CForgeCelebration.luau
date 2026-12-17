-- 锻造出炉礼炮：在公共画布两侧喷出彩纸，不占用结果页的交互区域。
local RunService = game:GetService("RunService")
local FX = _G.FX
local FXLoader = FX.Loader
local UIRoot = FXLoader:RequireShared("Scripts.Framework.Client.FCUIRoot")
local ForgeCelebration = {}
local Colors = {
    Color3.fromRGB(255, 209, 49), Color3.fromRGB(255, 78, 111), Color3.fromRGB(66, 225, 255),
    Color3.fromRGB(122, 255, 126), Color3.fromRGB(201, 122, 255),
}

--- 成品到账时播放彩纸礼炮，动画独立于锻造台的关闭过程。
function ForgeCelebration.Play()
    local root = UIRoot.Get()
    local size = math.clamp(root.AbsoluteSize.Y / 50, 8, 20)
    local pieces = {}
    for side = -1, 1, 2 do
        for index = 1, 32 do
            local paper = Instance.new("Frame")
            paper.Name = "ForgeConfetti"
            paper.AnchorPoint = Vector2.new(0.5, 0.5)
            paper.Position = UDim2.fromScale(0.5 + side * 0.5, 0.9)
            paper.BackgroundColor3 = Colors[math.random(#Colors)]
            paper.BorderSizePixel = 0
            paper.Interactable = false
            paper.ZIndex = 20
            paper.Parent = root
            pieces[#pieces + 1] = {
                node = paper, side = side, speed = math.random(12, 65) / 100,
                lift = math.random(195, 285) / 100, spin = math.random(240, 680) * side,
            }
        end
    end

    local elapsed = 0
    local connection
    connection = RunService.RenderStepped:Connect(function(dt)
        elapsed += dt
        if elapsed >= 1.5 then
            connection:Disconnect()
            for index, piece in ipairs(pieces) do
                piece.node:Destroy()
            end
            return
        end
        local travel = 1 - math.exp(-2 * elapsed)
        for index, piece in ipairs(pieces) do
            local paper = piece.node
            paper.Position = UDim2.fromScale(0.5 + piece.side * (0.5 - piece.speed * travel),
                0.9 - piece.lift * elapsed + 2.05 * elapsed * elapsed)
            paper.Rotation = piece.spin * elapsed
            paper.Size = UDim2.fromOffset(size * math.abs(math.cos(math.rad(paper.Rotation))), size * 1.8)
            paper.BackgroundTransparency = math.clamp((elapsed - 1) * 2, 0, 1)
        end
    end)
end

return ForgeCelebration
