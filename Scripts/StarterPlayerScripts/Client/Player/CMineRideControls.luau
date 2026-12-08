-- 矿车方向键和触屏箭头只在玩家坐进矿车后接管输入。
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local FX = _G.FX
local ACTION_LEFT = "MineRailLeft"
local ACTION_RIGHT = "MineRailRight"
local ACTION_FORWARD = "MineRailForward"
local ACTION_BACKWARD = "MineRailBackward"
local THROTTLE_KEEPALIVE = 0.2
local CMineRideControls = {}
local forwardInputs = {}
local backwardInputs = {}
local throttle = 0
local lastSentAt = 0

--- 只发送方向状态和续期，无需逐帧同步输入。
local function SendThrottle()
    lastSentAt = os.clock()
    FX.Network:SendMsgToServer("C2S_SetMineRideThrottle", throttle)
end

--- 清除已按方向，失焦或下车时通知服务端停车。
local function ClearThrottle()
    table.clear(forwardInputs)
    table.clear(backwardInputs)
    if throttle ~= 0 then
        throttle = 0
        SendThrottle()
    end
end

--- 按住时持续驱动，同一方向有多个键时等全部松开才停车。
--- @param actionName string 前进或倒车动作名。
--- @param inputState Enum.UserInputState 按键或触屏事件阶段。
--- @param inputObject InputObject 触发该动作的输入。
--- @return Enum.ContextActionResult 已消费当前方向输入。
local function Drive(actionName, inputState, inputObject)
    local inputs = if actionName == ACTION_FORWARD then forwardInputs else backwardInputs
    if inputState == Enum.UserInputState.Begin then
        inputs[inputObject.KeyCode] = true
    elseif inputState == Enum.UserInputState.End then
        inputs[inputObject.KeyCode] = nil
    elseif inputState == Enum.UserInputState.Cancel then
        table.clear(inputs)
    end
    local nextThrottle = (if next(forwardInputs) then 1 else 0) - (if next(backwardInputs) then 1 else 0)
    if throttle ~= nextThrottle then
        throttle = nextThrottle
        SendThrottle()
    end
    return Enum.ContextActionResult.Sink
end

--- 将按下的左右方向交给服务端，换轨资格与目标由服务端判定。
--- @param actionName string 矿车换轨动作名。
--- @param inputState Enum.UserInputState 按键或触屏事件阶段。
--- @return Enum.ContextActionResult 已消费当前方向输入。
local function SwitchRail(actionName, inputState)
    if inputState == Enum.UserInputState.Begin then
        FX.Network:SendMsgToServer("C2S_SwitchMineRail", if actionName == ACTION_LEFT then -1 else 1)
    end
    return Enum.ContextActionResult.Sink
end

--- 在上车时绑定按键和触屏箭头，下车时恢复通用输入。
--- @param seat BasePart? 当前座位。
local function UpdateControls(seat)
    ClearThrottle()
    ContextActionService:UnbindAction(ACTION_LEFT)
    ContextActionService:UnbindAction(ACTION_RIGHT)
    ContextActionService:UnbindAction(ACTION_FORWARD)
    ContextActionService:UnbindAction(ACTION_BACKWARD)
    if not seat or not seat:GetAttribute("MineRideSeat") then
        return
    end

    local priority = Enum.ContextActionPriority.High.Value
    ContextActionService:BindActionAtPriority(ACTION_LEFT, SwitchRail, true, priority,
        Enum.KeyCode.A, Enum.KeyCode.Left, Enum.KeyCode.DPadLeft)
    ContextActionService:BindActionAtPriority(ACTION_RIGHT, SwitchRail, true, priority,
        Enum.KeyCode.D, Enum.KeyCode.Right, Enum.KeyCode.DPadRight)
    ContextActionService:BindActionAtPriority(ACTION_FORWARD, Drive, true, priority,
        Enum.KeyCode.W, Enum.KeyCode.Up, Enum.KeyCode.DPadUp)
    ContextActionService:BindActionAtPriority(ACTION_BACKWARD, Drive, true, priority,
        Enum.KeyCode.S, Enum.KeyCode.Down, Enum.KeyCode.DPadDown)
    ContextActionService:SetTitle(ACTION_LEFT, "◀")
    ContextActionService:SetTitle(ACTION_RIGHT, "▶")
    ContextActionService:SetTitle(ACTION_FORWARD, "▲")
    ContextActionService:SetTitle(ACTION_BACKWARD, "▼")
end

--- 跟踪本地玩家的座位，重生后重新监听新角色。
function CMineRideControls.Init()
    local player = Players.LocalPlayer
    local seatedConnection
    UserInputService.WindowFocusReleased:Connect(ClearThrottle)
    UserInputService.TextBoxFocused:Connect(ClearThrottle)
    RunService.Heartbeat:Connect(function()
        if throttle ~= 0 and os.clock() - lastSentAt >= THROTTLE_KEEPALIVE then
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
        seatedConnection = humanoid.Seated:Connect(function(active, seat)
            UpdateControls(if active then seat else nil)
        end)
        UpdateControls(humanoid.SeatPart)
    end

    player.CharacterAdded:Connect(AttachCharacter)
    player.CharacterRemoving:Connect(function()
        if seatedConnection then
            seatedConnection:Disconnect()
            seatedConnection = nil
        end
        UpdateControls(nil)
    end)
    if player.Character then
        AttachCharacter(player.Character)
    end
end

return CMineRideControls
