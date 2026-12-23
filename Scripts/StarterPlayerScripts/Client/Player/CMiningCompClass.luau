-- 公共矿场：显示矿石、倒计时与熔炼界面。
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local FX, FC = _G.FX, _G.FC
local Text = FX.Text
local Settings = FX.Loader:RequireShared("Scripts.Game.Shared.MiningSettings")
local MiningEffects = FX.Loader:RequireFromParent(script, "CMiningEffects")
local SmeltView = FX.Loader:Require(script.Parent.Parent, "UI.CSmeltView")
local TranslationTexts = Text.Define("MiningInteraction", {
    Refreshed = "Ore has refreshed!",
    Drop = "Drop",
    Zone = "Mine Zone {zone:int}",
})
local Comp = FX.Class("CMiningCompClass", "FCUICompClass")

--- 返回矿场界面的组件名。
--- @return string 组件协作名。
function Comp:GetCompName()
    return "CMiningComp"
end

--- 矿室地面比刷矿范围向铁轨多延伸 7 格，入口文字固定朝向轨道。
--- @param floor BasePart 已流入的刷矿地面。
--- @param levelId number 配置中的矿区编号。
--- @return Part 由客户端维护的透明标牌。
local function CreateZoneSign(floor, levelId)
    local sign = Instance.new("Part")
    sign.Name = "MineZoneSign" .. levelId
    sign.Anchored = true
    sign.CanCollide, sign.CanTouch, sign.CanQuery = false, false, false
    sign.Transparency = 1
    sign.Size = Vector3.new(0.1, 7, 44)
    sign.Position = floor.Position + Vector3.new(-floor.Size.X / 2 - 7, 26, 0)

    local surface = Instance.new("SurfaceGui")
    surface.Face = Enum.NormalId.Left
    surface.LightInfluence = 0
    surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
    surface.PixelsPerStud = 24
    surface.Parent = sign

    local label = Instance.new("TextLabel")
    label.AutoLocalize = false
    label.BackgroundTransparency = 1
    label.Size = UDim2.fromScale(0.95, 0.9)
    label.Position = UDim2.fromScale(0.025, 0.05)
    label.Font = Enum.Font.GothamBlack
    label.TextScaled = true
    label.TextColor3 = Color3.fromRGB(255, 219, 86)
    label.Text = Text.Tr(TranslationTexts.Zone, {zone = levelId})
    local outline = Instance.new("UIStroke")
    outline.Thickness = 7
    outline.Parent = label
    label.Parent = surface
    sign.Parent = workspace
    return sign
end

--- 跟随刷矿地面的流入和流出维护入口编号。
function Comp:BindZoneSigns()
    local signs = {}
    self._zoneSigns = signs
    --- @param floor BasePart 已加载的刷矿地面。
    local function AddSign(floor)
        for levelId, config in _G.GameConfig.MineLevelOreData do
            if FX.Loader:FindFromWorkspace(config.ZonePath) == floor then
                signs[floor] = {Part = CreateZoneSign(floor, levelId), LevelId = levelId}
                return
            end
        end
    end
    --- @param floor BasePart 离开客户端的刷矿地面。
    local function RemoveSign(floor)
        if signs[floor] then
            signs[floor].Part:Destroy()
            signs[floor] = nil
        end
    end
    self:TrackConnection(CollectionService:GetInstanceAddedSignal("MineOreFloor"):Connect(AddSign))
    self:TrackConnection(CollectionService:GetInstanceRemovedSignal("MineOreFloor"):Connect(RemoveSign))
    for index, floor in CollectionService:GetTagged("MineOreFloor") do
        AddSign(floor)
    end
end

--- 矿区进度和矿石换批共用快捷栏上方的彩色文字。
function Comp:CreateRefreshNotice()
    local commonUI = self:RequireComponent("CCommonUICompClass")
    self._refreshNoticeArea, self._refreshNotice, self._refreshTextEffect =
        commonUI:CreateBottomNotice(self, "OreRefreshNotice", 0, 80)
    self._refreshNotice.Text = Text.Tr(TranslationTexts.Refreshed)
end

--- 升级期间优先显示最新差值，结束后恢复仍在显示期内的换批提示。
--- @param definition table 矿区进度译文。
--- @param arguments table 剩余等级及矿区编号。
function Comp:ShowMineProgress(definition, arguments)
    self._progressText = definition
    self._progressArgs = arguments
    self._progressUntil = os.clock() + 2
    self._refreshNotice.Text = Text.Tr(definition, arguments)
    self._refreshNotice.Visible = not self._smeltView:IsOpen()
end

--- 连续升级解锁最后一个矿区时，立即撤下旧差值。
function Comp:ClearMineProgress()
    self._progressUntil, self._progressText, self._progressArgs = nil, nil, nil
    self._refreshNotice.Text = Text.Tr(TranslationTexts.Refreshed)
    self._refreshNotice.Visible = not self._smeltView:IsOpen() and os.clock() < (self._refreshNoticeUntil or 0)
end

--- 沿用快捷栏上方的缩放容器，只提交点击时角色身上的矿石。
function Comp:CreateDropButton()
    local base = Instance.new("Frame")
    base.Name = "DropOre"
    base.Visible = false
    base.AnchorPoint = Vector2.new(0.5, 1)
    base.Position = UDim2.new(0.5, 0, 1, -6)
    base.Size = UDim2.fromOffset(210, 66)
    base.BackgroundColor3 = Color3.fromRGB(156, 10, 12)
    base.BorderSizePixel = 0
    base.ZIndex = 3
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 13)
    corner.Parent = base
    local outline = Instance.new("UIStroke")
    outline.Color = Color3.new(0, 0, 0)
    outline.Thickness = 3
    outline.Parent = base

    local button = Instance.new("TextButton")
    -- 悬停时连同底座和黑边一起缩放，避免按钮面溢出。
    button:SetAttribute("HoverTargetParent", true)
    button.AutoButtonColor = false
    button.Size = UDim2.new(1, 0, 1, -6)
    button.ZIndex = 4
    button.BackgroundColor3 = Color3.new(1, 1, 1)
    button.AutoLocalize = false
    button.Text = ""
    corner:Clone().Parent = button
    local gradient = Instance.new("UIGradient")
    gradient.Rotation = 90
    gradient.Color = ColorSequence.new(Color3.fromRGB(255, 122, 122), Color3.fromRGB(255, 39, 39))
    gradient.Parent = button
    button.Parent = base

    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.AnchorPoint = Vector2.new(0.5, 0.5)
    label.Position = UDim2.fromScale(0.5, 0.5)
    label.Size = UDim2.fromScale(0.9, 0.6)
    label.ZIndex = 5
    label.Font = Enum.Font.GothamBlack
    label.TextColor3 = Color3.new(1, 1, 1)
    label.TextScaled = true
    label.AutoLocalize = false
    label.Text = Text.Tr(TranslationTexts.Drop)
    outline:Clone().Parent = label
    label.Parent = button
    self._dropLabel = label
    self._dropArea = base
    base.Parent = self._refreshNoticeArea
    self:TrackConnection(button.Activated:Connect(function()
        local character = self:GetPlayerNode().Character
        local visual = character and character:FindFirstChild("CarriedOre")
        if visual then
            FX.Network:SendMsgToServer("C2S_DropCarriedOre", visual)
        end
    end))
end

--- 仅在客户端更新无碰撞矿石的焊接偏移，让所有玩家看到同步的环绕和浮动。
local function UpdateOreOrbits()
    local time = workspace:GetServerTimeNow()
    local orbit = CFrame.Angles(0, time % 10 * math.pi / 5, 0)
        * CFrame.new(3, 0.8 + math.sin(time * 2) * 0.25, 0)
    for _, weld in CollectionService:GetTagged("CarriedOreOrbit") do
        weld.C0 = CFrame.Angles(0, weld:GetAttribute("OrbitAngle") or 0, 0) * orbit
    end
end

--- 四足守卫的骨骼局部朝向不同，缓存模型横轴在各关节空间中的方向。
--- @param body MeshPart 随矿层整体流入的守卫网格。
--- @return table 当前步态和各关节的旋转数据。
local function BindGuard(body)
    local rig = {Pose = body:GetAttribute("GuardPose")}
    for index, joint in {11, 12, 24, 25, 2, 3, 19, 20, 9} do
        local bone = body:FindFirstChild("joint" .. joint, true)
        rig[index] = {
            Bone = bone,
            Axis = bone.WorldCFrame:VectorToObjectSpace(body.CFrame.RightVector),
        }
    end
    return rig
end

--- 每帧从绑定姿势旋转，避免反复叠加导致关节漂移。
--- @param joint table 骨骼与局部旋转轴。
--- @param angle number 摆动弧度。
local function Bend(joint, angle)
    joint.Bone.Transform = CFrame.fromAxisAngle(joint.Axis, angle)
end

--- 对角腿同步迈步，前扑时双前腿前伸、后腿蹬地，头部随击飞时机下压。
--- @param rigs table 按当前已加载网格缓存的骨骼数据。
--- @param deltaTime number 本帧间隔秒数。
local function UpdateGuards(rigs, deltaTime)
    local blend = 1 - math.exp(-32 * deltaTime)
    for body, rig in rigs do
        local pose = rig.Pose:Lerp(body:GetAttribute("GuardPose"), blend)
        rig.Pose = pose
        local step = pose.X * 0.52
        local leftLift = math.max(0, pose.Y) * 0.48
        local rightLift = math.max(0, -pose.Y) * 0.48
        local reach = pose.Z * 0.32
        Bend(rig[1], step + leftLift * 0.5 + reach)
        Bend(rig[2], -leftLift)
        Bend(rig[3], -step + rightLift * 0.5 + reach)
        Bend(rig[4], -rightLift)
        Bend(rig[5], -step - rightLift * 0.5 - reach)
        Bend(rig[6], rightLift)
        Bend(rig[7], step - leftLift * 0.5 - reach)
        Bend(rig[8], leftLift)
        Bend(rig[9], -pose.Z * 0.24 - pose.X * pose.X * 0.06)
    end
end

--- 初始化矿石表现、守卫骨骼、放下操作、熔炼界面及同服刷新提示。
function Comp:OnReady()
    self._effects = MiningEffects.New(self)
    self._smeltView = SmeltView.New(self)
    self._countdown = FX.Loader:PlayerGui("Main.HUD.Wallet.RefreshStat.Countdown")
    self:CreateRefreshNotice()
    self:CreateDropButton()
    self:BindZoneSigns()
    self:TrackConnection(RunService.PreSimulation:Connect(UpdateOreOrbits))
    local rigs = {}
    --- 流式加载只为进入场景的守卫绑定一次骨骼。
    --- @param body MeshPart 新加载的守卫网格。
    local function AddGuard(body)
        rigs[body] = BindGuard(body)
    end
    self:TrackConnection(CollectionService:GetInstanceAddedSignal("MineGuardBody"):Connect(AddGuard))
    --- @param body MeshPart 离开场景的守卫网格。
    self:TrackConnection(CollectionService:GetInstanceRemovedSignal("MineGuardBody"):Connect(function(body)
        rigs[body] = nil
    end))
    for index, body in CollectionService:GetTagged("MineGuardBody") do
        AddGuard(body)
    end
    --- @param deltaTime number 本次模拟前的帧间隔。
    self:TrackConnection(RunService.PreSimulation:Connect(function(deltaTime)
        UpdateGuards(rigs, deltaTime)
    end))
    self:TrackConnection(RunService.RenderStepped:Connect(function()
        self._effects:UpdateBelt()
    end))
    self:TrackConnection(FC.Localization.Changed:Connect(function()
        for floor, sign in self._zoneSigns do
            sign.Part.SurfaceGui.TextLabel.Text = Text.Tr(TranslationTexts.Zone, {zone = sign.LevelId})
        end
        self._dropLabel.Text = Text.Tr(TranslationTexts.Drop)
        self._refreshNotice.Text = Text.Tr(self._progressText or TranslationTexts.Refreshed, self._progressArgs)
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

--- 按矿洞刷矿时间更新倒计时、换批提示和掉落矿石。
function Comp:Refresh()
    local now = os.clock()
    local serverTime = workspace:GetServerTimeNow()
    for _, drop in CollectionService:GetTagged("TimedOreDrop") do
        local expiresAt = drop:GetAttribute("OreExpiresAt")
        if expiresAt and drop.PrimaryPart then
            self._effects:UpdateDropHud(drop, math.max(0, math.ceil(expiresAt - serverTime)))
        end
    end
    local character = self:GetPlayerNode().Character
    local root = character and character.PrimaryPart
    local levelId = 1
    if root then
        for floor, sign in pairs(self._zoneSigns) do
            if Settings.IsInMineZone(floor, root.Position) then
                levelId = sign.LevelId
                break
            end
        end
    end
    local deadline = workspace:GetAttribute(Settings.MineLevelRefreshAttribute .. levelId)
    if self._miningLevelId ~= levelId then
        self._refreshNoticeUntil = nil
    elseif deadline and self._miningDeadline and deadline > self._miningDeadline then
        self._refreshNoticeUntil = now + 4
    end
    self._miningLevelId = levelId
    self._miningDeadline = deadline
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    self._dropArea.Visible = not self._smeltView:IsOpen() and humanoid ~= nil
        and character:FindFirstChild("CarriedOre") ~= nil
        and humanoid.RootPart ~= nil and not humanoid.SeatPart
        and Settings.GetOreDropPosition(character, humanoid.RootPart) ~= nil
    if self._progressUntil and now >= self._progressUntil then
        self:ClearMineProgress()
    end
    self._refreshNotice.Position = UDim2.new(0.5, 0, 1, if self._dropArea.Visible then -80 else 0)
    self._refreshNotice.Visible = not self._smeltView:IsOpen()
        and (self._progressUntil ~= nil or now < (self._refreshNoticeUntil or 0))
    if deadline then
        local seconds = math.max(0, math.ceil(deadline - serverTime))
        self._countdown.Text = string.format("%02d:%02d", math.floor(seconds / 60), seconds % 60)
    else
        self._countdown.Text = ""
    end
end

--- 清理矿场提示、熔炼界面、特效及监听。
function Comp:Dtor()
    for floor, sign in self._zoneSigns or {} do
        sign.Part:Destroy()
    end
    if self._smeltView then
        self._smeltView:Destroy()
    end
    if self._effects then
        self._effects:Destroy()
    end
    Comp.Super.Dtor(self)
    if self._refreshTextEffect then
        self._refreshTextEffect:Destroy()
        self._refreshNoticeArea:Destroy()
    end
end

return Comp
