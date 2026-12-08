-- 公共矿场：显示矿石、倒计时与熔炼界面。
local RunService = game:GetService("RunService")
local FX, FC = _G.FX, _G.FC
local Text = FX.Text
local Settings = FX.Loader:RequireShared("Scripts.Game.Shared.MiningSettings")
local MiningEffects = FX.Loader:RequireFromParent(script, "CMiningEffects")
local SmeltView = FX.Loader:Require(script.Parent.Parent, "UI.CSmeltView")
local UIRoot = FX.Loader:RequireShared("Scripts.Framework.Client.FCUIRoot")
local TextPrompt = FX.Loader:RequireShared("Scripts.Framework.Client.FCTextPrompt")
local TranslationTexts = Text.Define("MiningInteraction", {
    Refreshed = "Ore has refreshed!",
})
local Comp = FX.Class("CMiningCompClass", "FCUICompClass")

--- 返回矿场界面的组件名。
--- @return string 组件协作名。
function Comp:GetCompName()
    return "CMiningComp"
end

--- 在共享画布底部显示 Y1 的彩色提示，留出快捷栏空间。
function Comp:CreateRefreshNotice()
    local label = Instance.new("TextLabel")
    label.Name = "OreRefreshNotice"
    label.AnchorPoint = Vector2.new(0.5, 1)
    label.Position = UDim2.new(0.5, 0, 1, -78)
    label.Size = UDim2.new(0.9, 0, 0, 80)
    label.BackgroundTransparency = 1
    label.Font = Enum.Font.GothamBold
    label.TextWrapped = true
    label.TextYAlignment = Enum.TextYAlignment.Bottom
    label.TextSize = 28
    label.AutoLocalize = false
    label.Text = Text.Tr(TranslationTexts.Refreshed)
    label.Visible = false
    label.Parent = UIRoot.Get()
    local stroke = Instance.new("UIStroke")
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
    stroke.Color = Color3.new(0, 0, 0)
    stroke.Thickness = 3
    stroke.Parent = label
    self._refreshNotice = label
    self._refreshTextEffect = TextPrompt.AttachGradient(label)
end

--- 初始化矿石表现、熔炼界面及同服刷新提示。
function Comp:OnReady()
    self._effects = MiningEffects.New(self)
    self._smeltView = SmeltView.New(self)
    self._countdown = FX.Loader:PlayerGui("Main.HUD.Wallet.RefreshStat.Countdown")
    self:CreateRefreshNotice()
    self:TrackConnection(RunService.RenderStepped:Connect(function()
        self._effects:UpdateBelt()
    end))
    self:TrackConnection(FC.Localization.Changed:Connect(function()
        self._refreshNotice.Text = Text.Tr(TranslationTexts.Refreshed)
        self._effects:RefreshOreLanguage()
        self:Refresh()
    end))
    local elapsed = 0
    --- 限制倒计时刷新频率；矿石外观仍按帧跟随。
    --- @param deltaTime number 本帧经过秒数。
    self:TrackConnection(RunService.Heartbeat:Connect(function(deltaTime)
        self._effects:Update()
        elapsed += deltaTime
        if elapsed >= 0.1 then
            elapsed = 0
            self:Refresh()
        end
    end))
    self:Refresh()
end

--- 原生 Tool 名称来自配置翻译，堆叠数仅显示整数，不复制私有背包数据。
function Comp:RefreshToolNames()
    local player = self:GetPlayerNode()
    local containers = {player:FindFirstChildOfClass("Backpack"), player.Character}
    for index = 1, 2 do
        local container = containers[index]
        if container then
            for childIndex, tool in ipairs(container:GetChildren()) do
                local itemId = tool:GetAttribute("FrameworkItemId")
                local display = itemId and _G.ItemConfig.Display[itemId]
                if tool:IsA("Tool") and display then
                    local name = Text.TrSource(display.Name)
                    local count = tool:GetAttribute("FrameworkStackCount") or 1
                    if count > 1 then
                        name ..= " ×" .. count
                    end
                    if tool.Name ~= name then
                        tool.Name = name
                    end
                    local description = Text.TrSource(display.Desc)
                    if tool.ToolTip ~= description then
                        tool.ToolTip = description
                    end
                end
            end
        end
    end
end

--- 刷新公共倒计时和换批提示，并保持背包道具名称本地化。
function Comp:Refresh()
    local now = os.clock()
    local deadline = workspace:GetAttribute(Settings.RefreshAttribute)
    if deadline and self._miningDeadline and deadline > self._miningDeadline then
        self._refreshNoticeUntil = now + 4
    end
    self._miningDeadline = deadline
    self._refreshNotice.Visible = not self._smeltView:IsOpen()
        and self._refreshNoticeUntil ~= nil and now < self._refreshNoticeUntil
    if deadline then
        local seconds = math.max(0, math.ceil(deadline - workspace:GetServerTimeNow()))
        self._countdown.Text = string.format("%02d:%02d", math.floor(seconds / 60), seconds % 60)
    else
        self._countdown.Text = ""
    end
    self:RefreshToolNames()
end

--- 清理矿场提示、熔炼界面、特效及监听。
function Comp:Dtor()
    if self._smeltView then
        self._smeltView:Destroy()
    end
    if self._effects then
        self._effects:Destroy()
    end
    Comp.Super.Dtor(self)
    if self._refreshTextEffect then
        self._refreshTextEffect:Destroy()
        self._refreshNotice:Destroy()
    end
end

return Comp
