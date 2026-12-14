-- 全地图防踢出：平台确认空闲后，每轮只发一次重进请求。
local FX = _G.FX
local Input = game:GetService("UserInputService")
local Comp = FX.Class("CIdleRejoinCompClass", "FCPlayerCompClass")

--- 返回玩家组件名。
--- @return string 组件协作名。
function Comp:GetCompName()
    return "CIdleRejoinComp"
end

--- 用真实输入计时，忽略手柄摇杆漂移。
function Comp:OnReady()
    self._lastInput = os.clock()
    self:TrackConnection(self:GetPlayerNode().Idled:Connect(function()
        self._idle = true
    end))
    self:TrackConnection(Input.InputBegan:Connect(function()
        self:RecordInput()
    end))
    --- 只处理玩家主动移动的输入设备。
    --- @param input InputObject 当前输入。
    self:TrackConnection(Input.InputChanged:Connect(function(input)
        local kind = input.UserInputType
        if kind == Enum.UserInputType.MouseMovement or kind == Enum.UserInputType.MouseWheel
            or kind == Enum.UserInputType.Touch or (kind.Name:find("Gamepad") and input.Position.Magnitude > 0.2) then
            self:RecordInput()
        end
    end))
end

--- 恢复操作时取消等待中的重进和重试。
function Comp:RecordInput()
    self._lastInput = os.clock()
    self._idle = false
    if self._requested then
        self._requested = false
        FX.Network:SendMsgToServer("C2S_IdleRejoin", "Cancel")
    end
end

--- 平台事件只确认空闲，时长按本地单调时钟计算。
--- @param serverTime number 框架每秒传入的时间。
function Comp:OnUpdate(serverTime)
    if self._idle and not self._requested and os.clock() - self._lastInput >= 15 * 60 then
        self._requested = true
        FX.Network:SendMsgToServer("C2S_IdleRejoin", "Request")
    end
end

return Comp
