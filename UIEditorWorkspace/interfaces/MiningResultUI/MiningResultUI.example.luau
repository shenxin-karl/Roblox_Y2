local FX = _G.FX
local Preview = FX.Class("CMiningResultPreview", "CMiningResultView")

function Preview:OnReady()
    Preview.Super.OnReady(self)
    self.State = {
        catchId = "preview", name = "Astral Iron Ore", mutation = "Astral", grade = 6,
        image = "rbxassetid://106401756309045", keyboardShortcuts = true,
        multiplierText = "×8", chanceDenominator = 98, detail = false, canDiscard = true, pending = false,
    }
    self:BindUIData()
    self:Show()
end

function Preview:OnUIAction(action)
    if action == "Keep" then
        self.State.detail = true
        self:RefreshUI()
    else
        self:Hide()
    end
end

return Preview