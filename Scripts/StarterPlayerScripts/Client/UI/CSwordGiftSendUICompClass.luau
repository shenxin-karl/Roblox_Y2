-- 剑胚发送确认框接入：动作交由赠送入口组件处理。
local FX = _G.FX
local FXLoader = FX.Loader
FXLoader:RequireFromParent(script, "Generated.CSwordGiftSendView")
local Comp = FX.Class("CSwordGiftSendUICompClass", "CSwordGiftSendView")

--- 转发对当前接收方的发送或取消操作。
--- @param action string 发送或取消。
--- @param payload table 包含接收方 UserId。
function Comp:OnUIAction(action, payload)
    self:GetOwner():RequireComponent("CWeaponActionsComp"):HandleSendAction(action, payload.id)
end

return Comp
