local FX = _G.FX
local Preview = FX.Class("CMiningResultPreview", "CMiningResultView")

function Preview:OnReady()
    Preview.Super.OnReady(self)
    self.State = {
        catchId = "preview", name = "Astral Iron Ore", mutation = "Astral", grade = 6,
        image = "rbxassetid://106401756309045", keyboardShortcuts = true,
        multiplierText = "×8", chanceDenominator = 98, canDiscard = true, pending = false,
    }
    self:BindUIData()
    self:Show()
end

--- 模拟收到任一结算动作后关闭详情窗口。
function Preview:OnUIAction()
    self:Hide()
end

return Preview