-- MiningResult contract: State holds catchId, name/mutation (configuration source text),
-- grade, multiplierText, chanceDenominator, image, canDiscard, pending and keyboardShortcuts.
-- The view emits Keep or Discard with catchId.
local FX = _G.FX
local Loader = FX.Loader
local Text = Loader:RequireShared("Scripts.Framework.Shared.Core.FXText")
local Copy = Text.Define("MiningResult", {NoMutation = "No mutation", ApproxChance = "~1/{count:int}"})
local View = FX.Class("CMiningResultView", "CUIView")
View.ScreenGuiName = "MiningResultUI"
View.OpenAnimation = false
View.ScreenAdaptation = false
View.BaseViewTranslationTexts = Copy

--- 绑定详情节点和操作按钮，并按屏幕大小缩放结算窗口。
function View:BindControls()
    local root = Loader:PlayerGui(self.ScreenGuiName)
    local detailBox = Loader:Here(root, "DetailBox")
    if Instance then
        local detailScale = Loader:Here(detailBox, "ResponsiveScale")
        local function fit()
            local size = root.AbsoluteSize
            if size.X <= 0 or size.Y <= 0 then
                return
            end
            local landscapeScale = math.min(size.X / 1100, size.Y / 720, 1.2)
            detailScale.Scale = if size.X < size.Y then math.min((size.X - 24) / 820, size.Y / 720) else landscapeScale
        end
        self:TrackConnection(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit))
        fit()
    end
    local panel = Loader:Here(detailBox, "PopupPanelImg")
    self._detail = {
        name = Loader:Here(panel, "OreNameTxt"),
        mutation = Loader:Here(panel, "MutationTxt"),
        image = Loader:Here(panel, "OrePreviewBox.OreImg"),
        grade = Loader:Here(panel, "GradeTxt"),
        multiplier = Loader:Here(panel, "MultiplierTxt"),
        chance = Loader:Here(panel, "ChanceTxt"),
    }
    self.KeepBtn = Loader:Here(panel, "KeepBtn")
    self.DiscardBtn = Loader:Here(panel, "DiscardBtn")
    self._shortcuts = {}
    for action, button in pairs({Keep = self.KeepBtn, Discard = self.DiscardBtn}) do
        self._shortcuts[action] = Loader:Here(button, "ShortcutTxt")
        self:TrackConnection(button.Activated:Connect(function()
            self:ActivateResultAction(action)
        end))
    end
end

--- 让按钮和键盘共用请求防重与丢弃权限判断。
--- @param action string 保留或丢弃。
--- @return boolean 是否发出动作。
function View:ActivateResultAction(action)
    local state = self:GetUIState()
    if state and not state.pending and (action == "Keep" or (action == "Discard" and state.canDiscard)) then
        self:EmitUIAction(action, {catchId = state.catchId})
        return true
    end
    return false
end

--- 显示完整矿石详情，并根据当前抓取状态刷新可用操作。
--- @param state table 当前抓取结果。
function View:Render(state, config)
    if not state then
        return
    end
    local detail = self._detail
    detail.name.Text = Text.TrSource(state.name)
    detail.mutation.Text = if state.mutation then Text.TrSource(state.mutation) else Text.Tr(Copy.NoMutation)
    detail.grade.Text = tostring(state.grade)
    detail.multiplier.Text = state.multiplierText or "—"
    detail.chance.Text = if state.chanceDenominator then Text.Tr(Copy.ApproxChance, {count = state.chanceDenominator}) else "—"
    detail.image.Image = state.image or ""
    self._shortcuts.Keep.Visible = state.keyboardShortcuts == true
    self._shortcuts.Discard.Visible = state.keyboardShortcuts == true and state.canDiscard
    self:SetButtonEnabled(self.KeepBtn, not state.pending)
    self:SetButtonEnabled(self.DiscardBtn, not state.pending and state.canDiscard)
end

return View