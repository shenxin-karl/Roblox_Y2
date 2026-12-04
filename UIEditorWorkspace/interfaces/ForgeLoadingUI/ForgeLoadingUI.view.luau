local FX = _G.FX
local FXLoader = FX.Loader
local CForgeLoadingView = FX.Class("CForgeLoadingView", "CUIView")

-- 加载页按画面比例铺满，显隐由加载流程控制。
CForgeLoadingView.OpenAnimation = false
CForgeLoadingView.ScreenAdaptation = false

local hitTimes = { 1, 2.7, 4.4, 6.1 }
local sizes = { 1, 1.2, 1.5, 1.9, 2.4 }
local colors = {
    Color3.fromRGB(255, 152, 55), Color3.fromRGB(99, 204, 255),
    Color3.fromRGB(209, 126, 255), Color3.fromRGB(255, 225, 98),
}
local aspect = 3.3422

-- 玩家数据接入方在节点就绪后调用 StartForgeLoop；握手完成时调用 StopForgeLoop 和 Hide。
-- State 可初始化为 {}；只有掌握真实完成比例时才填写 Progress 并 RefreshUI。
CForgeLoadingView.ScreenGuiName = "ForgeLoadingUI"

-- 绑定进度与固定特效节点。
function CForgeLoadingView:OnReady()
    local root = FXLoader:PlayerGui("ForgeLoadingUI")
    local scene = FXLoader:Here(root, "ForgeSceneBox")
    self._skip = FXLoader:Here(root, "LoadingBox.SkipBtn")
    self._sword = FXLoader:Here(scene, "SwordImg")
    self._hammer = FXLoader:Here(scene, "HammerImg")
    self._ring = FXLoader:Here(scene, "ImpactRingImg")
    self._stroke = FXLoader:Here(self._ring, "RingStroke")
    self._sparks = {}
    for i = 1, 10 do
        self._sparks[i] = FXLoader:Here(scene, "Spark" .. i .. "Img")
    end
    self:SetForgeTime(0)
    self._fill = FXLoader:Here(root, "LoadingBox.ProgressBarImg.ProgressFillImg")
    self._amount = FXLoader:Here(root, "LoadingBox.ProgressBarImg.ProgressTxt")
end

-- 节点全部就绪后由宿主绑定；跳过只发送展示动作。
function CForgeLoadingView:BindUIData()
    CForgeLoadingView.Super.BindUIData(self)
    self:TrackConnection(self._skip.Activated:Connect(function()
        self:EmitUIAction("Skip", {})
    end))
end

-- 根据循环内的时间重建姿态；跳帧和预览定位均可直接采样。
-- @param elapsed number 已显示秒数。
function CForgeLoadingView:SetForgeTime(elapsed)
    local time = elapsed % 8
    local stage = 0
    for i, hit in ipairs(hitTimes) do
        if time >= hit then
            stage = i
        end
    end
    local age = stage > 0 and time - hitTimes[stage] or 8
    local size = sizes[stage + 1]
    local bounce = math.clamp(age / 0.20, 0, 1)
    size *= 1 + 0.08 * math.sin(math.pi * bounce)
    local fade = math.clamp((time - 7.35) / 0.29, 0, 1)
    if time >= 7.64 then
        size = 1
        fade = math.clamp((8 - time) / 0.36, 0, 1)
    end
    self._sword.Size = UDim2.fromScale(0.235 * size, 0.29 * size)
    self._sword.Position = UDim2.fromScale(0.5, 0.473 - 0.056 * size)
    self._sword.ImageTransparency = fade
    local nextHit = hitTimes[stage + 1]
    local swing = (1 - math.clamp(age / 0.42, 0, 1)) ^ 2
    if nextHit and nextHit - time <= 0.30 then
        swing = (1 - (nextHit - time) / 0.30) ^ 2
    end
    -- 固定柄端旋转；握柄高度随剑面缓移，命中帧锤面与刃面相接。
    local nextSize = sizes[math.min(stage + 2, #sizes)]
    local reach = size + (nextSize - size) * swing
    if age < 0.42 or not nextHit then
        reach = size
    end
    local contactY = 0.473 - 0.109 * reach
    local angle = math.rad(-5 - 17 * swing)
    local impact = math.rad(-22)
    local pivotX = 0.49 + 0.098 * math.cos(impact) - 0.065 / aspect * math.sin(impact)
    local pivotY = contactY + 0.098 * aspect * math.sin(impact) + 0.065 * math.cos(impact)
    self._hammer.Rotation = math.deg(angle)
    self._hammer.Position = UDim2.fromScale(
        pivotX - 0.050 * math.cos(angle) + 0.111 / aspect * math.sin(angle),
        pivotY - 0.050 * aspect * math.sin(angle) - 0.111 * math.cos(angle)
    )
    local flight = age / (0.30 + stage * 0.05)
    self._ring.Visible = (stage >= 3 and flight < 1) or fade > 0
    if self._ring.Visible then
        local radius = fade > 0 and 0.13 + fade * 0.47 or 0.03 + flight * 0.30
        self._ring.Position = UDim2.fromScale(0.49, contactY)
        self._ring.Size = UDim2.fromScale(radius / aspect, radius)
        self._stroke.Color = colors[stage]
        self._stroke.Transparency = fade > 0 and 1 - fade or flight
    end
    for i, spark in ipairs(self._sparks) do
        spark.Visible = stage > 0 and flight < 1 and i <= 2 + 2 * stage
        if spark.Visible then
            local ray = math.rad(-164 + (i - 1) * 147 / (1 + 2 * stage))
            local distance = (0.025 + flight * 0.23) * (0.8 + (i % 3) * 0.1)
            spark.Position = UDim2.fromScale(0.49 + math.cos(ray) * distance / aspect,
                contactY + math.sin(ray) * distance + 0.07 * flight ^ 2)
            spark.Rotation = math.deg(ray)
            spark.BackgroundColor3 = colors[stage]
            spark.BackgroundTransparency = flight
        end
    end
end

-- 仅游戏宿主调用；同一轮加载可多次请求启动。
function CForgeLoadingView:StartForgeLoop()
    if self._frameConnection then
        return
    end
    local elapsed = 0
    self:SetForgeTime(0)
    self._frameConnection = game:GetService("RunService").RenderStepped:Connect(function(delta)
        elapsed += delta
        self:SetForgeTime(elapsed)
    end)
end

-- 握手完成或页面销毁时立即停止帧回调。
function CForgeLoadingView:StopForgeLoop()
    if self._frameConnection then
        self._frameConnection:Disconnect()
        self._frameConnection = nil
    end
end

function CForgeLoadingView:Dtor()
    self:StopForgeLoop()
    CForgeLoadingView.Super.Dtor(self)
end

-- 用加载方提供的真实进度刷新。未知进度时只显示加载提示。
-- @param state table 可提供 Progress（0 到 1 的比例）。更新后调用 RefreshUI。
function CForgeLoadingView:Render(state)
    local progress = state.Progress
    if type(progress) ~= "number" then
        self._fill.Visible = false
        self._amount.Text = ""
        return
    end

    progress = math.clamp(progress, 0, 1)
    self._fill.Size = UDim2.fromScale(progress, 1)
    self._fill.Visible = progress > 0
    self._amount.Text = string.format("%d%%", math.floor(progress * 100))
end

return CForgeLoadingView