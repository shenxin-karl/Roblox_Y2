-- 剑胚接收确认框接入：动作交由赠送入口组件处理。
local FX = _G.FX
local FXLoader = FX.Loader
FXLoader:RequireFromParent(script, "Generated.CSwordGiftReceiveView")
local Comp = FX.Class("CSwordGiftReceiveUICompClass", "CSwordGiftReceiveView")

--- 转发对当前赠送请求的接受或拒绝操作。
--- @param action string 接受或拒绝。
--- @param payload table 包含服务端赠送令牌。
function Comp:OnUIAction(action, payload)
    self:GetOwner():RequireComponent("CWeaponActionsComp"):HandleReceiveAction(action, payload.id)
end

return Comp
