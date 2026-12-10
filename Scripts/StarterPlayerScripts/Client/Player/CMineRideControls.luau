-- 乘坐矿车时绑定驾驶输入、镜头和三维速度特效。
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local FX, FC = _G.FX, _G.FC
local FXLoader = FX.Loader
local Text = FX.Text
local CMineRideTrapEffects = FXLoader:RequireFromParent(script, "CMineRideTrapEffects")
local TranslationTexts = Text.Define("MineRide", {
    Reverse = "Reverse",
})
local ACTION_LEFT = "MineRailLeft"
local ACTION_RIGHT = "MineRailRight"
local ACTION_FORWARD = "MineRailForward"
local ACTION_BACKWARD = "MineRailBackward"
local ACTION_TURN = "MineRailTurn"
local TURN_KEY = Enum.KeyCode.R
local THROTTLE_KEEPALIVE = 0.2
local JOYSTICK_DEAD_ZONE = 0.35
local CAMERA_STEP = "MineRideCamera"
local IMPACT_SECONDS = 0.24
local CHARGE_EFFECT_SECONDS = 0.95
local WIND_STREAK_COUNT = 18
local WIND_COLOR = ColorSequence.new(Color3.fromRGB(212, 242, 255), Color3.fromRGB(130, 199, 239))
local WIND_TRANSPARENCY = NumberSequence.new({
    NumberSequenceKeypoint.new(0, 1),
    NumberSequenceKeypoint.new(0.2, 0.18),
    NumberSequenceKeypoint.new(0.62, 0.42),
    NumberSequenceKeypoint.new(1, 1),
})
local CMineRideControls = {}
local forwardInputs = {}
local backwardInputs = {}
local throttle = 0
local backwardHeld = false
local lastSentAt = 0
local stopRideCamera
local rideHumanoid
local rideSeat
local turnGui
local inputBound = false
local touchMode = "Buttons"
local stickThrottle = 0
local stickSteer = 0
local stickNeedsNeutral = true
local hiddenStick

--- 发送手动油门和实际后退状态，后退可在油门抵消时取消返程。
local function SendThrottle()
    lastSentAt = os.clock()
    FX.Network:SendMsgToServer("C2S_SetMineRideThrottle", throttle, backwardHeld)
end

--- 汇总驾驶方向，并单独跟踪后退按键和后拉摇杆是否已松开。
local function UpdateThrottle()
    local backwardPressed = next(backwardInputs) ~= nil
    local nextBackwardHeld = backwardPressed or stickThrottle == -1
    local forwardPressed = next(forwardInputs) ~= nil or stickThrottle == 1
    local nextThrottle = if forwardPressed and not nextBackwardHeld then 1 else 0
    if throttle ~= nextThrottle or backwardHeld ~= nextBackwardHeld then
        throttle, backwardHeld = nextThrottle, nextBackwardHeld
        SendThrottle()
    end
end

--- 清除已按方向，失焦或下车时通知服务端停车。
local function ClearThrottle()
    table.clear(forwardInputs)
    table.clear(backwardInputs)
    stickThrottle = 0
    stickSteer = 0
    stickNeedsNeutral = true
    UpdateThrottle()
end

--- 按住时持续驱动，同一方向有多个键时等全部松开才停车。
--- @param actionName string 前进或刹车动作名。
--- @param inputState Enum.UserInputState 按键或触屏事件阶段。
--- @param inputObject InputObject 触发该动作的输入。
--- @return Enum.ContextActionResult 已消费当前方向输入。
local function Drive(actionName, inputState, inputObject)
    local inputs = if actionName == ACTION_FORWARD then forwardInputs else backwardInputs
    if inputState == Enum.UserInputState.Begin and not UserInputService:GetFocusedTextBox() then
        inputs[inputObject.KeyCode] = true
    elseif inputState == Enum.UserInputState.End then
        inputs[inputObject.KeyCode] = nil
    elseif inputState == Enum.UserInputState.Cancel then
        table.clear(inputs)
    end
    UpdateThrottle()
    return Enum.ContextActionResult.Sink
end

--- 将按下的左右方向交给服务端，换轨资格与目标由服务端判定。
--- @param actionName string 矿车换轨动作名。
--- @param inputState Enum.UserInputState 按键或触屏事件阶段。
--- @return Enum.ContextActionResult 已消费当前方向输入。
local function SwitchRail(actionName, inputState)
    if inputState == Enum.UserInputState.Begin and not UserInputService:GetFocusedTextBox() then
        FX.Network:SendMsgToServer("C2S_SwitchMineRail", if actionName == ACTION_LEFT then -1 else 1)
    end
    return Enum.ContextActionResult.Sink
end

--- 按钮和快捷键共用掉头请求，输入文字或下车后不发送。
local function RequestTurn()
    if rideHumanoid and not UserInputService:GetFocusedTextBox() then
        FX.Network:SendMsgToServer("C2S_TurnMineRide")
    end
end

--- 只在快捷键按下时掉头，松开时不重复请求。
--- @param actionName string 矿车掉头动作名。
--- @param inputState Enum.UserInputState 按键事件阶段。
--- @return Enum.ContextActionResult 已消费当前掉头输入。
local function TurnCart(actionName, inputState)
    if inputState == Enum.UserInputState.Begin then
        RequestTurn()
    end
    return Enum.ContextActionResult.Sink
end

--- 创建电脑和触屏共用的掉头按钮，乘车时由控制脚本显示。
--- @param playerGui PlayerGui 本地玩家界面容器。
--- @return ScreenGui 乘车时显示的掉头界面。
local function CreateTurnGui(playerGui)
    local gui = Instance.new("ScreenGui")
    gui.Name = "MineRideTurnUI"
    gui.ResetOnSpawn = false
    gui.Enabled = false

    local layout = Instance.new("Frame")
    layout.Name = "TurnLayout"
    layout.AnchorPoint = Vector2.new(1, 1)
    layout.Size = UDim2.fromOffset(208, 96)
    layout.BackgroundTransparency = 1
    layout.Parent = gui

    local scale = Instance.new("UIScale")
    scale.Parent = layout

    --- 触屏上缩小按钮，并把它放在跳跃键上方、避开右侧主界面入口。
    local function UpdateTurnLayout()
        local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
        local portrait = gui.AbsoluteSize.X < gui.AbsoluteSize.Y
        scale.Scale = if touch then 0.5 else 1
        layout.Position = if touch then UDim2.new(1, -12, 1, if portrait then -218 else -114)
            else UDim2.new(1, -36, 1, -162)
    end

    UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(UpdateTurnLayout)
    gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(UpdateTurnLayout)
    UpdateTurnLayout()

    local button = Instance.new("TextButton")
    button.Name = "TurnButton"
    button.Size = UDim2.fromScale(1, 1)
    button.BackgroundColor3 = Color3.new(1, 1, 1)
    button.BorderSizePixel = 0
    button.Text = ""
    button.Parent = layout

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 18)
    corner.Parent = button

    local gradient = Instance.new("UIGradient")
    gradient.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 238, 157)),
        ColorSequenceKeypoint.new(0.35, Color3.fromRGB(255, 209, 75)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(239, 149, 37)),
    })
    gradient.Rotation = 90
    gradient.Parent = button

    local inkColor = Color3.fromRGB(58, 36, 22)
    local outline = Instance.new("UIStroke")
    outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    outline.Color = inkColor
    outline.Thickness = 4
    outline.Parent = button

    local label = Instance.new("TextLabel")
    label.Name = "TurnLabel"
    label.AutoLocalize = false
    label.BackgroundTransparency = 1
    label.Position = UDim2.fromOffset(14, 0)
    label.Size = UDim2.new(1, -28, 1, 0)
    label.Font = Enum.Font.GothamBold
    label.TextColor3 = inkColor
    label.TextScaled = true
    label.Parent = button

    local textSize = Instance.new("UITextSizeConstraint")
    textSize.MaxTextSize = 30
    textSize.Parent = label

    --- 云端译文加载完成或玩家切换语言时刷新按钮文案。
    local function UpdateTurnText()
        label.Text = Text.Tr(TranslationTexts.Reverse)
    end

    FC.Localization.Changed:Connect(UpdateTurnText)
    UpdateTurnText()
    button.Activated:Connect(RequestTurn)
    gui.Parent = playerGui
    return gui
end

--- 绑定驾驶者视角的切风线和高速换轨火花。
--- @param seat BasePart 用作特效坐标原点的矿车座位。
--- @param cart Model 本地玩家乘坐的矿车车身。
--- @return function 根据实际车速和驾驶状态更新乘车特效。
--- @return function 下车时移除本地特效。
local function BindRideEffects(seat, cart)
    local cartSize = cart:GetExtentsSize()
    local random = Random.new()
    local anchor = Instance.new("Part")
    anchor.Name = "MineRideSpeedEffects"
    anchor.Anchored = true
    anchor.CanCollide = false
    anchor.CanTouch = false
    anchor.CanQuery = false
    anchor.CastShadow = false
    anchor.Transparency = 1
    anchor.CFrame = seat.CFrame

    local streaks = table.create(WIND_STREAK_COUNT)
    for index = 1, WIND_STREAK_COUNT do
        local side = if index % 2 == 0 then 1 else -1
        local head = Instance.new("Attachment", anchor)
        local tail = Instance.new("Attachment", anchor)
        local beam = Instance.new("Beam")
        beam.Attachment0 = head
        beam.Attachment1 = tail
        beam.FaceCamera = true
        beam.Segments = 5
        beam.LightInfluence = 0
        beam.LightEmission = 0.65
        beam.Color = WIND_COLOR
        beam.Transparency = WIND_TRANSPARENCY
        beam.Enabled = false
        beam.Parent = anchor
        streaks[index] = {
            beam = beam,
            head = head,
            tail = tail,
            side = side,
            offset = Vector3.new(side * cartSize.X * random:NextNumber(0.56, 0.86),
                cartSize.Y * random:NextNumber(-0.18, 0.68), -cartSize.Z * 1.4),
            phase = random:NextNumber(),
            flow = random:NextNumber(0.85, 1.15),
        }
    end
    local sparks = { [-1] = {}, [1] = {} }
    for wheelIndex, wheel in cart:GetChildren() do
        if wheel.Name ~= "Wheel" or not wheel:IsA("BasePart") then
            continue
        end
        local wheelOffset = seat.CFrame:PointToObjectSpace(wheel.Position)
        local side = if wheelOffset.X > 0 then 1 else -1
        local contact = Instance.new("Attachment")
        contact.Name = "MineRideWheelSparks"
        contact.CFrame = CFrame.lookAlong(wheelOffset - Vector3.yAxis * (wheel.Size.Y / 2 - 0.15),
            Vector3.new(-side * 0.24, -0.25, -1))
        contact.Parent = anchor
        local emitter = Instance.new("ParticleEmitter")
        emitter.Enabled = false
        emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
        emitter.EmissionDirection = Enum.NormalId.Back
        emitter.Orientation = Enum.ParticleOrientation.VelocityParallel
        emitter.LightEmission = 1
        emitter.Color = ColorSequence.new(Color3.fromRGB(255, 228, 149), Color3.fromRGB(255, 102, 35))
        emitter.Lifetime = NumberRange.new(0.15, 0.28)
        emitter.Speed = NumberRange.new(12, 24)
        emitter.SpreadAngle = Vector2.new(20, 20)
        emitter.Acceleration = Vector3.new(0, -28, 0)
        emitter.Size = NumberSequence.new(0.25, 0.05)
        emitter.Transparency = NumberSequence.new(0, 1)
        emitter.Parent = contact
        table.insert(sparks[side], emitter)
    end
    anchor.Parent = workspace

    local wind = 0
    local sparkSide = 0

    --- 实际前进速度控制风线的数量和流速，横移速度决定哪侧车轮迸出火花。
    --- @param deltaTime number 距上一帧的秒数。
    --- @param cartPose CFrame 当前矿车座位的位置和朝向。
    --- @param forwardSpeed number 车身前进速度，倒车时为负数。
    --- @param lateralSpeed number 车身横移速度，向右为正数。
    --- @param charging boolean 是否正在反弹后的冲门窗口内。
    local function StepEffects(deltaTime, cartPose, forwardSpeed, lateralSpeed, charging)
        anchor.CFrame = cartPose
        local boost = if charging then 0.38 * math.clamp((forwardSpeed - 12) / 30, 0, 1) else 0
        local targetWind = math.clamp((forwardSpeed - 14) / 42 + boost, 0, 1)
        wind += (targetWind - wind) * (1 - math.exp(-14 * deltaTime))
        local density = wind * WIND_STREAK_COUNT
        local flowSpeed = 0.5 + 2.2 * wind
        local length = cartSize.Z * (0.22 + 0.48 * wind + boost)
        for index, streak in streaks do
            local show = math.clamp(density - index + 1, 0, 1)
            streak.beam.Enabled = wind > 0.01 and show > 0
            if streak.beam.Enabled then
                local phase = (streak.phase + deltaTime * flowSpeed * streak.flow) % 1
                streak.phase = phase
                local tip = streak.offset + Vector3.new(streak.side * phase, 0, cartSize.Z * 2.7 * phase)
                local width = (0.07 + 0.055 * wind) * show * math.min(phase * 7, (1 - phase) * 5, 1)
                streak.head.Position = tip
                streak.tail.Position = tip + Vector3.new(streak.side * 0.35, 0, length * streak.flow)
                streak.beam.Width0 = width
                streak.beam.Width1 = width * 0.25
            end
        end

        if forwardSpeed < 20 or math.abs(lateralSpeed) < 1.5 then
            sparkSide = 0
        elseif forwardSpeed >= 24 and math.abs(lateralSpeed) >= 3.5 then
            local side = math.sign(lateralSpeed)
            if side ~= sparkSide then
                sparkSide = side
                for emitterIndex, emitter in sparks[side] do
                    emitter:Emit(8)
                end
            end
        end
    end

    --- 下车时回收驾驶者本地的风线和火花。
    local function StopEffects()
        anchor:Destroy()
    end

    return StepEffects, StopEffects
end

--- 乘车期间在本地隐藏站台车辆和它们的上车提示，覆盖乘车途中加载的站台部件。
--- @param lanes Folder 当前矿车所在路线的轨道容器。
--- @return function 下车时恢复站台车辆和上车提示。
local function HideStationCarts(lanes)
    local originalValues = {}

    --- 保存站台节点的原值，只处理站台车辆的车身和上车提示。
    --- @param node Instance 轨道中已加载的节点。
    local function HideNode(node)
        if originalValues[node] ~= nil or not (node:IsA("BasePart") or node:IsA("ProximityPrompt")) then
            return
        end
        local cart = node:FindFirstAncestor("Cart")
        local lane = cart and cart.Parent
        if not lane or lane.Parent ~= lanes then
            return
        end
        if node:IsA("BasePart") then
            originalValues[node] = node.LocalTransparencyModifier
            node.LocalTransparencyModifier = 1
        else
            originalValues[node] = node.Enabled
            node.Enabled = false
        end
    end

    --- 下车或站台节点卸载时恢复先前记录的本地属性。
    --- @param node Instance 可能已隐藏的站台节点。
    local function RestoreNode(node)
        local originalValue = originalValues[node]
        if originalValue == nil then
            return
        end
        originalValues[node] = nil
        if node:IsA("BasePart") then
            node.LocalTransparencyModifier = originalValue
        else
            node.Enabled = originalValue
        end
    end

    local added = lanes.DescendantAdded:Connect(HideNode)
    local removing = lanes.DescendantRemoving:Connect(RestoreNode)
    for laneIndex, lane in lanes:GetChildren() do
        local cart = lane:FindFirstChild("Cart")
        if cart then
            for nodeIndex, node in cart:GetDescendants() do
                HideNode(node)
            end
        end
    end

    return function()
        added:Disconnect()
        removing:Disconnect()
        for node in originalValues do
            RestoreNode(node)
        end
    end
end

--- 管理乘车镜头、车身特效和站台车辆显示，被等级门槛挡住时只播放撞击反馈。
--- @param seat BasePart 本地玩家乘坐的矿车座位。
--- @param cart Model 本地玩家乘坐的矿车车身。
--- @param lanes Folder 当前矿车所在路线的轨道容器。
--- @return function 下车时清理车身特效、解绑镜头更新并恢复原视野和站台车辆。
local function BindRideCamera(seat, cart, lanes)
    local stepEffects, stopEffects = BindRideEffects(seat, cart)
    local restoreStationCarts = HideStationCarts(lanes)
    local activeCamera
    local baseFov
    local appliedFov
    local speedFov = 0
    local lastImpact = seat:GetAttribute("MineGateImpact")
    local impactAt = -math.huge
    local charging = false

    --- 只回收矿车最后一次写入的视野，保留其他镜头系统刚设置的值。
    local function RestoreFov()
        if activeCamera and activeCamera.FieldOfView == appliedFov then
            activeCamera.FieldOfView = baseFov
        end
        activeCamera = nil
    end

    RunService:BindToRenderStep(CAMERA_STEP, Enum.RenderPriority.Camera.Value + 1, function(deltaTime)
        local cartPose = seat.CFrame
        local velocity = seat.AssemblyLinearVelocity
        local forwardSpeed = velocity:Dot(cartPose.LookVector)
        local impact = seat:GetAttribute("MineGateImpact")
        local now = os.clock()
        if impact ~= lastImpact then
            lastImpact = impact
            impactAt = now
            charging = impact ~= nil and impact.X < 0 and impact.Z == 0
        end
        local elapsed = now - impactAt
        charging = charging and throttle > 0 and elapsed < CHARGE_EFFECT_SECONDS
        stepEffects(deltaTime, cartPose, forwardSpeed, velocity:Dot(cartPose.RightVector),
            charging and elapsed >= IMPACT_SECONDS)

        local camera = workspace.CurrentCamera
        if camera ~= activeCamera or (camera and camera.CameraType == Enum.CameraType.Scriptable) then
            RestoreFov()
        end
        if not camera or camera.CameraType == Enum.CameraType.Scriptable then
            return
        end
        if not activeCamera or camera.FieldOfView ~= appliedFov then
            baseFov = camera.FieldOfView
            activeCamera = camera
        end

        speedFov += (math.min(math.abs(forwardSpeed) * 0.22, 14) - speedFov) * (1 - math.exp(-16 * deltaTime))

        local impactFov = 0
        if impact and elapsed < IMPACT_SECONDS then
            local broken = impact.X > 0
            local envelope = (1 - elapsed / IMPACT_SECONDS) ^ 2 * impact.Y
            local kick = math.cos(elapsed * 42) * envelope
            impactFov = (if broken then 5 else -2.5) * envelope
            camera.CFrame *= CFrame.new(0, math.sin(elapsed * 42) * envelope * 0.25, (if broken then -0.65 else 0.42) * kick)
        end
        camera.FieldOfView = math.clamp(baseFov + speedFov + impactFov, 1, 120)
        appliedFov = camera.FieldOfView
    end)

    return function()
        RunService:UnbindFromRenderStep(CAMERA_STEP)
        restoreStationCarts()
        stopEffects()
        RestoreFov()
    end
end

--- 方向键模式只隐藏原生移动控件，保留跳跃键，下车或切回摇杆时恢复。
local function UpdateThumbstickVisibility()
    local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
    local touchGui = playerGui and playerGui:FindFirstChild("TouchGui")
    local touchFrame = touchGui and touchGui:FindFirstChild("TouchControlFrame")
    local stick = touchFrame and (touchFrame:FindFirstChild("DynamicThumbstickFrame")
        or touchFrame:FindFirstChild("ThumbstickFrame"))
    local hide = rideHumanoid ~= nil and touchMode == "Buttons"
    if hiddenStick and (not hide or stick ~= hiddenStick) then
        hiddenStick.Visible = true
        hiddenStick = nil
    end
    if hide and stick and stick.Visible then
        stick.Visible = false
        hiddenStick = stick
    end
end

--- 将原生触屏移动向量投影回屏幕方向，横向拨动每次只触发一次换轨。
local function StepThumbstick()
    local camera = workspace.CurrentCamera
    if not rideHumanoid or touchMode ~= "Joystick" or not camera
        or UserInputService.PreferredInput ~= Enum.PreferredInput.Touch or UserInputService:GetFocusedTextBox() then
        stickThrottle = 0
        stickSteer = 0
        stickNeedsNeutral = true
        UpdateThrottle()
        return
    end

    local move = rideHumanoid.MoveDirection
    if move.Magnitude < JOYSTICK_DEAD_ZONE then
        stickNeedsNeutral = false
        stickSteer = 0
        stickThrottle = 0
    elseif not stickNeedsNeutral then
        local right = camera.CFrame.RightVector * Vector3.new(1, 0, 1)
        if right.Magnitude > 1e-4 then
            right = right.Unit
            local horizontal = move:Dot(right)
            local forward = move:Dot(Vector3.yAxis:Cross(right))
            if math.abs(horizontal) > math.abs(forward) then
                stickThrottle = 0
                if stickSteer == 0 then
                    stickSteer = math.sign(horizontal)
                    FX.Network:SendMsgToServer("C2S_SwitchMineRail", stickSteer)
                end
            else
                stickThrottle = math.sign(forward)
            end
        end
    end
    UpdateThrottle()
end

--- 重新绑定输入，让模式切换立即生效并清掉切换前的油门。
local function BindRideInput()
    ClearThrottle()
    if inputBound then
        ContextActionService:UnbindAction(ACTION_LEFT)
        ContextActionService:UnbindAction(ACTION_RIGHT)
        ContextActionService:UnbindAction(ACTION_FORWARD)
        ContextActionService:UnbindAction(ACTION_BACKWARD)
        ContextActionService:UnbindAction(ACTION_TURN)
        inputBound = false
    end
    UpdateThumbstickVisibility()
    if not rideHumanoid then
        return
    end

    local priority = Enum.ContextActionPriority.High.Value
    local showButtons = touchMode == "Buttons"
    ContextActionService:BindActionAtPriority(ACTION_LEFT, SwitchRail, showButtons, priority,
        Enum.KeyCode.A, Enum.KeyCode.Left, Enum.KeyCode.DPadLeft)
    ContextActionService:BindActionAtPriority(ACTION_RIGHT, SwitchRail, showButtons, priority,
        Enum.KeyCode.D, Enum.KeyCode.Right, Enum.KeyCode.DPadRight)
    ContextActionService:BindActionAtPriority(ACTION_FORWARD, Drive, showButtons, priority,
        Enum.KeyCode.W, Enum.KeyCode.Up, Enum.KeyCode.DPadUp)
    ContextActionService:BindActionAtPriority(ACTION_BACKWARD, Drive, showButtons, priority,
        Enum.KeyCode.S, Enum.KeyCode.Down, Enum.KeyCode.DPadDown)
    ContextActionService:BindActionAtPriority(ACTION_TURN, TurnCart, false, priority, TURN_KEY)
    inputBound = true
    if not showButtons or not UserInputService.TouchEnabled then
        return
    end
    ContextActionService:SetTitle(ACTION_LEFT, "◀")
    ContextActionService:SetTitle(ACTION_RIGHT, "▶")
    ContextActionService:SetTitle(ACTION_FORWARD, "▲")
    ContextActionService:SetTitle(ACTION_BACKWARD, "▼")

    task.defer(function()
        local leftButton = ContextActionService:GetButton(ACTION_LEFT)
        local frame = leftButton and leftButton.Parent
        if not frame or not rideHumanoid or touchMode ~= "Buttons" then
            return
        end

        -- 原生触屏按钮以右侧容器为参照。换算到屏幕左侧，并给 HUD 侧栏与钱包留出空间。
        local leftScale = frame.AnchorPoint.X - frame.Position.X.Scale / frame.Size.X.Scale
        local leftOffset = 120 - frame.Position.X.Offset
        ContextActionService:SetPosition(ACTION_FORWARD, UDim2.new(leftScale, leftOffset + 52, 1, -206))
        ContextActionService:SetPosition(ACTION_LEFT, UDim2.new(leftScale, leftOffset, 1, -154))
        ContextActionService:SetPosition(ACTION_RIGHT, UDim2.new(leftScale, leftOffset + 104, 1, -154))
        ContextActionService:SetPosition(ACTION_BACKWARD, UDim2.new(leftScale, leftOffset + 52, 1, -102))
    end)
end

--- 等座位与轨道层级都复制后再绑定乘车控制，离开层级时立即清理。
--- @param humanoid Humanoid? 当前角色。
--- @param seat BasePart? 当前座位。
local function UpdateControls(humanoid, seat)
    local cart = seat and seat.Parent
    local lane = cart and cart.Parent
    local lanes = lane and lane.Parent
    local nextSeat = if lanes and lanes.Name == "Lanes" and lanes:IsDescendantOf(workspace)
        and seat:GetAttribute("MineRideSeat") then seat else nil
    if rideSeat == nextSeat then
        return
    end
    rideSeat = nextSeat
    FC.PlayerObject:PublishEvent("MineRideSeatChanged")
    if stopRideCamera then
        stopRideCamera()
        stopRideCamera = nil
    end
    rideHumanoid = if rideSeat then humanoid else nil
    turnGui.Enabled = rideHumanoid ~= nil
    BindRideInput()
    if rideSeat then
        stopRideCamera = BindRideCamera(rideSeat, cart, lanes)
    end
end

--- 让主界面复用驾驶控制已识别的矿车座位。
--- @return boolean 当前是否乘坐矿车。
function CMineRideControls.IsRiding()
    return rideSeat ~= nil
end

--- 设置页加载或切换后应用选择，尚未上车时仅记录偏好。
--- @param mode string Buttons 或 Joystick。
function CMineRideControls.SetTouchMode(mode)
    if touchMode ~= mode then
        touchMode = mode
        if rideHumanoid then
            BindRideInput()
        end
    end
end

--- 跟踪本地玩家的座位，重生后重新监听新角色。
function CMineRideControls.Init()
    CMineRideTrapEffects.Init()
    local player = Players.LocalPlayer
    turnGui = CreateTurnGui(FXLoader:Player("PlayerGui"))
    local seatedConnection
    local seatAttributeConnection
    local seatAncestryConnection
    UserInputService.WindowFocusReleased:Connect(ClearThrottle)
    UserInputService.TextBoxFocused:Connect(ClearThrottle)
    RunService.Heartbeat:Connect(function()
        if rideHumanoid then
            UpdateThumbstickVisibility()
            StepThumbstick()
        end
        if (throttle ~= 0 or backwardHeld) and os.clock() - lastSentAt >= THROTTLE_KEEPALIVE then
            SendThrottle()
        end
    end)

    --- 等待角色完成初始化后监听矿车座位。
    --- @param character Model 当前的本地角色。
    local function AttachCharacter(character)
        local humanoid = character:WaitForChild("Humanoid", 10)
        if not humanoid or player.Character ~= character then
            return
        end
        if seatedConnection then
            seatedConnection:Disconnect()
        end
        --- 座位引用、矿车标记和层级可能分批复制，任意一项变化后重新确认。
        local function RefreshSeat()
            if seatAttributeConnection then
                seatAttributeConnection:Disconnect()
                seatAttributeConnection = nil
            end
            if seatAncestryConnection then
                seatAncestryConnection:Disconnect()
                seatAncestryConnection = nil
            end
            local seat = humanoid.SeatPart
            if seat then
                if not seat:GetAttribute("MineRideSeat") then
                    seatAttributeConnection = seat:GetAttributeChangedSignal("MineRideSeat"):Connect(RefreshSeat)
                end
                seatAncestryConnection = seat.AncestryChanged:Connect(RefreshSeat)
            end
            UpdateControls(humanoid, seat)
        end

        seatedConnection = humanoid:GetPropertyChangedSignal("SeatPart"):Connect(RefreshSeat)
        RefreshSeat()
    end

    player.CharacterAdded:Connect(AttachCharacter)
    player.CharacterRemoving:Connect(function()
        if seatedConnection then
            seatedConnection:Disconnect()
            seatedConnection = nil
        end
        if seatAttributeConnection then
            seatAttributeConnection:Disconnect()
            seatAttributeConnection = nil
        end
        if seatAncestryConnection then
            seatAncestryConnection:Disconnect()
            seatAncestryConnection = nil
        end
        UpdateControls(nil, nil)
    end)
    if player.Character then
        AttachCharacter(player.Character)
    end
end

--- 读取驾驶教学应对应的触屏布局。
--- @return string 当前布局名。
function CMineRideControls.GetTouchMode()
    return touchMode
end

return CMineRideControls
