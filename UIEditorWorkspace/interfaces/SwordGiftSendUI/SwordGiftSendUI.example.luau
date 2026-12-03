local FX = _G.FX
local Preview = FX.Class("CSwordGiftSendPreview", "CSwordGiftSendView")

--- 绑定节点后展示一次模拟赠送。
function Preview:OnReady()
    Preview.Super.OnReady(self)
    self.State = {
        id = 123,
        playerName = "Luna",
        itemName = "Mold",
        mutationName = "Frost",
        luckLevel = 5,
        icon = "",
        formattedCost = "5",
    }
    self:BindUIData()
    self:Show()
end

--- 核对动作和身份，再消费当前模拟赠送。
--- @param action string 确认或取消。
--- @param payload table 当前赠送的稳定 ID。
function Preview:OnUIAction(action, payload)
    assert(action == "Send" or action == "Cancel")
    assert(self.State and payload.id == self.State.id)
    self.State = nil
    self:RefreshUI()
    self:Hide()
end

return Preview
