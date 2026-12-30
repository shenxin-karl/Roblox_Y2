--[[
通用确认窗接入契约
State.request 为待确认的操作，关闭时为 nil。title、message 和可选的 notice 接收 Text.Define 文案定义。
业务子类先准备 State，由 OnReady 自动调用 BindUIData。打开前设置 request、RefreshUI 并 Show。
Confirm、Cancel 和 Close 发出同一个 request；接入层先清除请求并关闭窗口，只在 Confirm 时回调业务。
]]
local FX = _G.FX
local FXLoader = FX.Loader
local Text = FX.Loader:RequireShared("Scripts.Framework.Shared.Core.FXText")
local View = FX.Class("CConfirmDialogView", "CUIView")
View.ScreenGuiName = "ConfirmDialogUI"

--- 绑定弹窗节点与确认、取消、关闭操作。
function View:BindControls()
    local root = FXLoader:PlayerGui(self.ScreenGuiName)
    self._titleTxt = FXLoader:Here(root, "TitleBox.TitleTxt")
    self._questionTxt = FXLoader:Here(root, "PopupPanelImg.MessageImg.QuestionTxt")
    self._noticeTxt = FXLoader:Here(root, "PopupPanelImg.MessageImg.NoticeTxt")
    self._confirmBtn = FXLoader:Here(root, "PopupPanelImg.ConfirmBtn")
    self._cancelBtn = FXLoader:Here(root, "PopupPanelImg.CancelBtn")
    self._closeBtn = FXLoader:Here(root, "TitleBox.CloseSurfaceImg.CloseBtn")
    self:_BindAction(self._confirmBtn, "Confirm")
    self:_BindAction(self._cancelBtn, "Cancel")
    self:_BindAction(self._closeBtn, "Close")
end

--- 将待确认操作随动作发出，关闭动画期间忽略后续点击。
--- @param button GuiButton 操作按钮。
--- @param action string 展示动作名。
function View:_BindAction(button, action)
    self:TrackConnection(button.Activated:Connect(function()
        local request = self:GetUIState().request
        if request then
            self:EmitUIAction(action, request)
        end
    end))
end

--- 显示操作文案，关闭动画期间保留文案并禁用按钮。
--- @param state table 当前确认窗状态。
function View:Render(state, config)
    local request = state.request
    if request then
        self._titleTxt.Text = Text.Tr(request.title)
        self._questionTxt.Text = Text.Tr(request.message)
        self._noticeTxt.Text = if request.notice then Text.Tr(request.notice) else ""
    end
    local enabled = request ~= nil
    self:SetButtonEnabled(self._confirmBtn, enabled)
    self:SetButtonEnabled(self._cancelBtn, enabled)
    self:SetButtonEnabled(self._closeBtn, enabled)
end

return View