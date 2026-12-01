-- MiningResult contract: State holds catchId, name/mutation (configuration source text),
-- grade, multiplierText, chanceDenominator, image, detail, canDiscard, pending and keyboardShortcuts.
-- The view emits Keep/Discard/Continue with catchId; only the server changes the phase.
local FX = _G.FX
local Loader = FX.Loader
local Text = Loader:RequireShared("Scripts.Framework.Shared.Core.FXText")
local Copy = Text.Define("MiningResult", {NoMutation = "No mutation", ApproxChance = "~1/{count:int}"})
local View = FX.Class("CMiningResultView", "CUIView")
View.ScreenGuiName = "MiningResultUI"
View.OpenAnimation = false
View.ScreenAdaptation = false
View.BaseViewTranslationTexts = Copy

function View:OnReady()
    local root = Loader:PlayerGui(self.ScreenGuiName)
    self.ChoiceBox = Loader:Here(root, "ChoiceBox")
    self.DetailBox = Loader:Here(root, "DetailBox")
    -- Fit to the authored cards on narrow displays; the base scaler assumes a full 1280px canvas.
    if Instance then
        local choiceScale = Loader:Here(self.ChoiceBox, "ResponsiveScale")
        local detailScale = Loader:Here(self.DetailBox, "ResponsiveScale")
        local function fit()
            local size = root.AbsoluteSize
            if size.X <= 0 or size.Y <= 0 then
                return
            end
            local landscapeScale = math.min(size.X / 1100, size.Y / 720, 1.2)
            local factor = if size.X < size.Y then math.min((size.X - 24) / 820, size.Y / 720) else landscapeScale
            choiceScale.Scale, detailScale.Scale = factor, factor
        end
        self:TrackConnection(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit))
        fit()
    end
    self._pages = {}
    for _, box in ipairs({self.ChoiceBox, self.DetailBox}) do
        local panel = Loader:Here(box, "PopupPanelImg")
        self._pages[box] = {
            name = Loader:Here(panel, "OreNameTxt"),
            mutation = Loader:Here(panel, "MutationTxt"),
            image = Loader:Here(panel, "OrePreviewBox.OreImg"),
        }
    end
    local detail = self._pages[self.DetailBox]
    detail.grade = Loader:Here(self.DetailBox, "PopupPanelImg.GradeTxt")
    detail.multiplier = Loader:Here(self.DetailBox, "PopupPanelImg.MultiplierTxt")
    detail.chance = Loader:Here(self.DetailBox, "PopupPanelImg.ChanceTxt")
    self.KeepBtn = Loader:Here(self.ChoiceBox, "PopupPanelImg.KeepBtn")
    self.DiscardBtn = Loader:Here(self.ChoiceBox, "PopupPanelImg.DiscardBtn")
    self.ContinueBtn = Loader:Here(self.DetailBox, "PopupPanelImg.ContinueBtn")
    self._buttons = {Keep = self.KeepBtn, Discard = self.DiscardBtn, Continue = self.ContinueBtn}
    self._shortcuts = {}
    for action, button in pairs(self._buttons) do
        self._shortcuts[action] = Loader:Here(button, "ShortcutTxt")
        self:TrackConnection(button.Activated:Connect(function()
            self:ActivateResultAction(action)
        end))
    end
end

-- Pointer and keyboard activations share the same action guards.
function View:ActivateResultAction(action)
    local state = self:GetUIState()
    if state and not state.pending and (action == "Continue") == state.detail
        and (action ~= "Discard" or state.canDiscard) then
        self:EmitUIAction(action, {catchId = state.catchId})
        return true
    end
    return false
end

function View:Render(state)
    if not state then
        return
    end
    local page = self._pages[if state.detail then self.DetailBox else self.ChoiceBox]
    self.ChoiceBox.Visible, self.DetailBox.Visible = not state.detail, state.detail
    page.name.Text = Text.TrSource(state.name)
    page.mutation.Text = if state.mutation then Text.TrSource(state.mutation) else Text.Tr(Copy.NoMutation)
    if state.detail then
        page.grade.Text = tostring(state.grade)
        page.multiplier.Text = state.multiplierText or "—"
        page.chance.Text = if state.chanceDenominator then Text.Tr(Copy.ApproxChance, {count = state.chanceDenominator}) else "—"
    end
    page.image.Image = state.image or ""
    self._shortcuts.Keep.Visible = state.keyboardShortcuts == true and not state.detail
    self._shortcuts.Discard.Visible = state.keyboardShortcuts == true and not state.detail and state.canDiscard
    self._shortcuts.Continue.Visible = state.keyboardShortcuts == true and state.detail
    self:SetButtonEnabled(self.KeepBtn, not state.pending and not state.detail)
    self:SetButtonEnabled(self.DiscardBtn, not state.pending and not state.detail and state.canDiscard)
    self:SetButtonEnabled(self.ContinueBtn, not state.pending and state.detail)
end

return View