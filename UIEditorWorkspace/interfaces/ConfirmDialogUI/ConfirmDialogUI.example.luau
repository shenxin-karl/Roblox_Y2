local FX = _G.FX
local Text = FX.Loader:RequireShared("Scripts.Framework.Shared.Core.FXText")
local Preview = FX.Class("CConfirmDialogPreview", "CConfirmDialogView")
local TranslationTexts = Text.Define("ConfirmDialogPreview", {
    Title = "Confirm Mutation",
    Message = "Use this mutation stone?",
    Notice = "The weapon's base income per second will decrease.",
})
local Request = {
    title = TranslationTexts.Title,
    message = TranslationTexts.Message,
    notice = TranslationTexts.Notice,
}

--- 展示变异收益下降时的确认文案。
function Preview:OnReady()
    self.State = { request = Request }
    Preview.Super.OnReady(self)
    self:BindUIData()
    self:Show()
end

--- 记录模拟动作并关闭弹窗。
--- @param action string Confirm、Cancel 或 Close。
--- @param request table 当前模拟请求。
function Preview:OnUIAction(action, request)
    assert(request == Request, "Unexpected confirmation request")
    self.State.request = nil
    self:RefreshUI()
    self:Hide()
    print(action, if action == "Confirm" then 1 else 0)
end

return Preview