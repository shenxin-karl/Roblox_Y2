-- 乘坐矿车时绑定驾驶输入、镜头和三维速度特效。
local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local FX, FC = _G.FX, _G.FC
local FXLoader = FX.Loader
local Text = FX.Text
local MiningSettings = FXLoader:RequireShared("Scripts.Game.Shared.MiningSettings")
local TranslationTexts = Text.Define("MineRideControls", {
    GateLevel = "Required Lv. {level:int}",
    MineEnd = "The developer is working on an update!",
    Exit = "Get Off",
})
local CMineRideTrapEffects = FXLoader:RequireFromParent(script, "CMineRideTrapEffects")
local ACTION_LEFT = "MineRailLeft"
local ACTION_RIGHT = "MineRailRight"
local ACTION_FORWARD = "MineRailForward"
local ACTION_BACKWARD = "MineRailBackward"
local THROTTLE_KEEPALIVE = 0.2
local JOYSTICK_DEAD_ZONE = 0.22
local STEER_PRESS = 0.5
local STEER_RELEASE = 0.28
local CAMERA_STEP = "MineRideCamera"
local IMPACT_SECONDS = 0.24
local MAX_GATE_FRAGMENTS = 18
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
local speedLimit
local backwardHeld = false
local lastSentAt = 0
local stopRideCamera
local rideHumanoid
local rideSeat
local exitPrompt
local exitPromptOffset = 220
local inputBound = false
local touchMode = "Buttons"
local stickThrottle = 0
local stickSteer = 0
local stickNeedsNeutral = true
local hiddenStick
local buttonFrame
local buttonResizeConnection
local hud

--- 在车身右侧给下车提示预留半个提示框和间距，窄屏时向车身收拢。
--- @param width number 视口中心到限速面板左缘的可用宽度。
function CMineRideControls.SetExitPromptSpace(width)
    exitPromptOffset = math.clamp(width - 100, 0, 220)
    if exitPrompt then
        exitPrompt.UIOffset = Vector2.new(exitPromptOffset, 0)
    end
end

--- 发送手动油门，服务端以非零方向输入中断自动返程。
local function SendThrottle()
    lastSentAt = os.clock()
    FX.Network:SendMsgToServer("C2S_SetMineRideThrottle", throttle, backwardHeld, speedLimit)
end

--- 将本次乘坐的限速随油门发送，停车时等下一次驾驶输入再发送。
--- @param limit number? 自定义速度，留空恢复最大速度。
function CMineRideControls.SetSpeedLimit(limit)
    speedLimit = limit
    if throttle ~= 0 or backwardHeld then
        SendThrottle()
    end
end

--- 汇总驾驶方向，同时按住前进和倒车时优先响应倒车。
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

--- 发起接送前释放已有油门，防止持续发送的旧输入立即中断返程。
function CMineRideControls.StartReturn()
    ClearThrottle()
    FX.Network:SendMsgToServer("C2S_ReturnMineRide")
end

--- 按住时持续驱动，同一方向有多个键时等全部松开才停车。
--- @param actionName string 前进或倒车动作名。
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

--- 绑定驾驶者本地的车轮声、切风线和高速换轨火花。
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
    local rolling = Instance.new("Sound")
    rolling.Name = "MinecartRolling"
    rolling.SoundId = "rbxassetid://110562963452423"
    rolling.Looped = true
    rolling.Volume = 0
    rolling.RollOffMinDistance = 24
    rolling:AddTag("GameSpatialSoundEffect")
    rolling.Parent = anchor
    anchor.Parent = workspace

    local rollLevel = 0
    local rollingActive = false
    local wind = 0
    local sparkSide = 0

    --- 前进和倒车共用轮轨声，过滤停车抖动，横移速度决定哪侧车轮迸出火花。
    --- @param deltaTime number 距上一帧的秒数。
    --- @param cartPose CFrame 当前矿车座位的位置和朝向。
    --- @param forwardSpeed number 车身前进速度，倒车时为负数。
    --- @param lateralSpeed number 车身横移速度，向右为正数。
    local function StepEffects(deltaTime, cartPose, forwardSpeed, lateralSpeed)
        anchor.CFrame = cartPose
        local targetRoll = math.clamp((math.abs(forwardSpeed) - 1) / 64, 0, 1)
        rollLevel += (targetRoll - rollLevel) * (1 - math.exp(-18 * deltaTime))
        if rollLevel > 0.01 then
            rolling.Volume = 0.28 * math.sqrt(rollLevel)
            rolling.PlaybackSpeed = 0.68 + 0.62 * rollLevel
            if not rollingActive then
                rollingActive = true
                rolling:Play()
            end
        elseif rollingActive then
            rollingActive = false
            rolling:Stop()
        end

        local targetWind = math.clamp((forwardSpeed - 14) / 42, 0, 1)
        wind += (targetWind - wind) * (1 - math.exp(-14 * deltaTime))
        local density = wind * WIND_STREAK_COUNT
        local flowSpeed = 0.5 + 2.2 * wind
        local length = cartSize.Z * (0.22 + 0.48 * wind)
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

    --- 下车时随锚点一并回收轮轨声、风线和火花。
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
        end
        local elapsed = now - impactAt
        stepEffects(deltaTime, cartPose, forwardSpeed, velocity:Dot(cartPose.RightVector))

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
    local hide = buttonFrame ~= nil
    if hiddenStick and (not hide or stick ~= hiddenStick) then
        hiddenStick.Visible = true
        hiddenStick = nil
    end
    if hide and stick and stick.Visible then
        stick.Visible = false
        hiddenStick = stick
    end
end

--- 分开读取油门和换轨，斜推可持续加速，横向回正后可再次换轨。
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
            stickThrottle = if math.abs(forward) >= JOYSTICK_DEAD_ZONE then math.sign(forward) else 0
            if math.abs(horizontal) < STEER_RELEASE then
                stickSteer = 0
            elseif math.abs(horizontal) >= STEER_PRESS and stickSteer ~= math.sign(horizontal) then
                stickSteer = math.sign(horizontal)
                FX.Network:SendMsgToServer("C2S_SwitchMineRail", stickSteer)
            end
        end
    end
    UpdateThrottle()
end

--- 触屏方向键由矿车控制器持有，避免系统切换首选输入时隐藏整组操作。
local function CreateTouchButtons()
    local frame = Instance.new("Frame")
    frame.Name = "MineRideDirections"
    frame.AnchorPoint = Vector2.new(0, 1)
    frame.Size = UDim2.fromOffset(158, 158)
    frame.BackgroundTransparency = 1
    frame.ZIndex = 5
    local scale = Instance.new("UIScale", frame)

    --- 在钱包右侧留出独立的触控区域，小屏按可用高度缩放。
    local function Layout()
        local size = hud.AbsoluteSize
        local hudScale = math.min(size.X / 1280, size.Y / 720, 1.25)
        scale.Scale = math.clamp(size.Y / 360, 0.75, 1.15)
        frame.Position = UDim2.new(0, 246 * hudScale + 12, 1, -18)
    end
    buttonResizeConnection = hud:GetPropertyChangedSignal("AbsoluteSize"):Connect(Layout)
    Layout()

    --- 方向按下即响应，油门以每根手指分别记录，允许同时换轨。
    --- @param action string 矿车驾驶动作。
    --- @param arrow string 非语言方向符号。
    --- @param x number 按钮横向位置。
    --- @param y number 按钮纵向位置。
    local function AddButton(action, arrow, x, y)
        local button = Instance.new("TextButton")
        button.Name = action
        button.Position = UDim2.fromOffset(x, y)
        button.Size = UDim2.fromOffset(50, 50)
        button.BackgroundColor3 = Color3.fromRGB(15, 38, 73)
        button.BackgroundTransparency = 0.18
        button.AutoLocalize = false
        button.Text = arrow
        button.TextSize = 26
        button.TextColor3 = Color3.new(1, 1, 1)
        button.Font = Enum.Font.GothamBold
        button.ZIndex = 6
        Instance.new("UICorner", button).CornerRadius = UDim.new(0, 14)
        local edge = Instance.new("UIStroke", button)
        edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        edge.Color = Color3.fromRGB(184, 232, 255)
        edge.Thickness = 2
        --- 仅接管当前面板的触摸和模拟器点击，前进键按下时立即通知引导。
        --- @param input InputObject 当前手指或模拟器鼠标。
        button.InputBegan:Connect(function(input)
            local kind = input.UserInputType
            if (kind ~= Enum.UserInputType.Touch and kind ~= Enum.UserInputType.MouseButton1)
                or UserInputService:GetFocusedTextBox() or frame ~= buttonFrame then
                return
            end
            if action == ACTION_LEFT or action == ACTION_RIGHT then
                SwitchRail(action, Enum.UserInputState.Begin)
            else
                local inputs = if action == ACTION_FORWARD then forwardInputs else backwardInputs
                inputs[if kind == Enum.UserInputType.Touch then input else kind] = true
                UpdateThrottle()
                if action == ACTION_FORWARD and rideSeat and not rideSeat:GetAttribute("AutoReturning") then
                    FC.PlayerObject:PublishEvent("MineRideTouchForward")
                end
            end
        end)
        button.Parent = frame
    end
    AddButton(ACTION_FORWARD, "▲", 54, 0)
    AddButton(ACTION_LEFT, "◀", 0, 54)
    AddButton(ACTION_RIGHT, "▶", 108, 54)
    AddButton(ACTION_BACKWARD, "▼", 54, 108)
    buttonFrame = frame
    frame.Parent = hud
end

--- 重新绑定输入，让模式切换立即生效并清掉切换前的油门。
local function BindRideInput()
    ClearThrottle()
    if buttonFrame then
        buttonResizeConnection:Disconnect()
        buttonResizeConnection = nil
        buttonFrame:Destroy()
        buttonFrame = nil
    end
    if inputBound then
        ContextActionService:UnbindAction(ACTION_LEFT)
        ContextActionService:UnbindAction(ACTION_RIGHT)
        ContextActionService:UnbindAction(ACTION_FORWARD)
        ContextActionService:UnbindAction(ACTION_BACKWARD)
        inputBound = false
    end
    if rideHumanoid and touchMode == "Buttons" and UserInputService.TouchEnabled then
        CreateTouchButtons()
    end
    UpdateThumbstickVisibility()
    if not rideHumanoid then
        return
    end

    local priority = Enum.ContextActionPriority.High.Value
    ContextActionService:BindActionAtPriority(ACTION_LEFT, SwitchRail, false, priority,
        Enum.KeyCode.A, Enum.KeyCode.Left, Enum.KeyCode.DPadLeft)
    ContextActionService:BindActionAtPriority(ACTION_RIGHT, SwitchRail, false, priority,
        Enum.KeyCode.D, Enum.KeyCode.Right, Enum.KeyCode.DPadRight)
    ContextActionService:BindActionAtPriority(ACTION_FORWARD, Drive, false, priority,
        Enum.KeyCode.W, Enum.KeyCode.Up, Enum.KeyCode.DPadUp)
    ContextActionService:BindActionAtPriority(ACTION_BACKWARD, Drive, false, priority,
        Enum.KeyCode.S, Enum.KeyCode.Down, Enum.KeyCode.DPadDown)
    inputBound = true
    -- 上车前已按住方向键时不会再收到 Begin，接管输入时补读当前状态。
    if not UserInputService:GetFocusedTextBox() then
        for index, key in {Enum.KeyCode.W, Enum.KeyCode.Up, Enum.KeyCode.S, Enum.KeyCode.Down} do
            if UserInputService:IsKeyDown(key) then
                local inputs = if key == Enum.KeyCode.W or key == Enum.KeyCode.Up then forwardInputs else backwardInputs
                inputs[key] = true
            end
        end
        UpdateThrottle()
    end
end

--- 切换语言时同步刷新当前乘客的原生提示。
local function RefreshExitText()
    if exitPrompt then
        exitPrompt.ActionText = Text.Tr(TranslationTexts.Exit)
    end
end

--- 等座位与轨道层级都复制后再绑定乘车控制和本人专用的下车提示，离座时清理。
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
    speedLimit = nil
    if exitPrompt then
        exitPrompt:Destroy()
        exitPrompt = nil
    end
    FC.PlayerObject:PublishEvent("MineRideSeatChanged")
    if stopRideCamera then
        stopRideCamera()
        stopRideCamera = nil
    end
    rideHumanoid = if rideSeat then humanoid else nil
    BindRideInput()
    if rideSeat then
        exitPrompt = Instance.new("ProximityPrompt")
        exitPrompt.Name = "ExitMineRide"
        exitPrompt.UIOffset = Vector2.new(exitPromptOffset, 0)
        exitPrompt.AutoLocalize = false
        exitPrompt.KeyboardKeyCode = Enum.KeyCode.E
        exitPrompt.HoldDuration = MiningSettings.MineRideHoldSeconds
        exitPrompt.RequiresLineOfSight = false
        RefreshExitText()
        exitPrompt.Triggered:Connect(function()
            if rideSeat == seat and humanoid.SeatPart == seat then
                FX.Network:SendMsgToServer("C2S_ExitMineRide")
            end
        end)
        exitPrompt.Parent = rideSeat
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

--- 普通门显示放行等级，终点封门显示更新说明，兼容矿区流式加载。
--- @param label TextLabel 矿石门墙面文字。
local function RefreshGateLevel(label)
    label.TextColor3 = Color3.fromRGB(45, 155, 255)
    label.Outline.Color = Color3.new(0, 0, 0)
    local level = label:GetAttribute("RequiredStrength")
    label.Text = if level then Text.Tr(TranslationTexts.GateLevel, {level = level}) else Text.Tr(TranslationTexts.MineEnd)
end

--- 切换语言时刷新当前已加载的门。
local function RefreshGateLevels()
    for index, label in CollectionService:GetTagged("MineGateLevel") do
        RefreshGateLevel(label)
    end
end

--- 只隐藏本人已打破的门，首次破门抽样生成物理碎石，流式加载时不重播。
--- @param model Model 整体加载的轨道矿门。
--- @param playEffect boolean? 本次是否刚刚撞破。
local function RefreshMineGate(model, playEffect)
    local hit = Players.LocalPlayer:GetAttribute("MineGateBroken" .. model.Name)
    if not hit then
        return
    end
    local barrier = FXLoader:Here(model, "Barrier")
    local wall = FXLoader:Here(model, "StoneBlocks")
    barrier.CanCollide = false
    barrier.CanQuery = false
    FXLoader:Here(barrier, "GateHUD").Enabled = false
    local stones = wall:GetChildren()
    for index, stone in stones do
        stone.LocalTransparencyModifier = 1
    end
    if not playEffect then
        return
    end

    local impact = FXLoader:Here(barrier, "Impact")
    impact.Position = Vector3.new(hit.X, hit.Y, barrier.Size.Z / 2)
    impact.BreakSound:Play()
    local strength = hit.Z
    impact.Dust:Emit(math.round(42 * strength))
    local direction = barrier.CFrame.LookVector
    local random = Random.new()
    local side = direction:Cross(Vector3.yAxis)
    -- 随机无放回抽样，避免高速连续过门时整面墙同时进入物理模拟。
    for index = 1, math.min(#stones, MAX_GATE_FRAGMENTS) do
        local chosen = random:NextInteger(index, #stones)
        stones[index], stones[chosen] = stones[chosen], stones[index]
        local fragment = stones[index]:Clone()
        fragment.Name = "StoneFragment"
        fragment.LocalTransparencyModifier = 0
        fragment.Size *= random:NextNumber(0.45, 0.93)
        fragment.CanCollide = false
        fragment.CanTouch = false
        fragment.CanQuery = false
        fragment.Anchored = false
        fragment.Parent = workspace
        fragment.AssemblyLinearVelocity = direction * (random:NextNumber(26, 44) * strength)
            + side * random:NextNumber(-17, 17) + Vector3.yAxis * random:NextNumber(7, 24)
        fragment.AssemblyAngularVelocity = Vector3.new(random:NextNumber(-9, 9), random:NextNumber(-8, 8), random:NextNumber(-9, 9))
        Debris:AddItem(fragment, 2.4)
    end
end

--- 初始化矿石门等级显示，跟踪本地玩家座位并在重生后重新监听角色。
function CMineRideControls.Init()
    hud = FXLoader:PlayerGui("Main.HUD")
    CMineRideTrapEffects.Init()
    CollectionService:GetInstanceAddedSignal("MineGateLevel"):Connect(RefreshGateLevel)
    FC.Localization.Changed:Connect(RefreshGateLevels)
    FC.Localization.Changed:Connect(RefreshExitText)
    RefreshGateLevels()
    local player = Players.LocalPlayer
    CollectionService:GetInstanceAddedSignal("MineRideGate"):Connect(RefreshMineGate)
    for index, model in CollectionService:GetTagged("MineRideGate") do
        RefreshMineGate(model)
    end
    player.AttributeChanged:Connect(function(name)
        if not name:match("^MineGateBroken") then
            return
        end
        for index, model in CollectionService:GetTagged("MineRideGate") do
            if name == "MineGateBroken" .. model.Name then
                RefreshMineGate(model, true)
                return
            end
        end
    end)
    local seatedConnection
    local seatAttributeConnection
    local seatAncestryConnection
    UserInputService.WindowFocusReleased:Connect(ClearThrottle)
    UserInputService.TextBoxFocused:Connect(ClearThrottle)
    UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(BindRideInput)
    --- 手指移出按钮再松开也要释放该方向，保留其他手指和键盘输入。
    --- @param input InputObject 已结束的触摸或鼠标输入。
    UserInputService.InputEnded:Connect(function(input)
        local key = if input.UserInputType == Enum.UserInputType.Touch then input else input.UserInputType
        if forwardInputs[key] or backwardInputs[key] then
            forwardInputs[key], backwardInputs[key] = nil, nil
            UpdateThrottle()
        end
    end)
    --- 驾驶按键由动作绑定处理，其他未被界面消费的按键也可中断接送。
    --- @param input InputObject 本次新按下的按键。
    --- @param processed boolean 是否已由界面或驾驶动作处理。
    UserInputService.InputBegan:Connect(function(input, processed)
        if not processed and input.KeyCode ~= Enum.KeyCode.Unknown and not UserInputService:GetFocusedTextBox()
            and rideSeat and rideSeat:GetAttribute("AutoReturning") then
            FX.Network:SendMsgToServer("C2S_ReturnMineRide", true)
        end
    end)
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
