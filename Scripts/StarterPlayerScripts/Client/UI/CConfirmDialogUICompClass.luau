-- 通用操作确认：同一时间保留一个请求，确认后只消费一次。
local FX, FC = _G.FX, _G.FC
local FXLoader = FX.Loader
FXLoader:RequireFromParent(script, "Generated.CConfirmDialogView")
local Comp = FX.Class("CConfirmDialogUICompClass", "CConfirmDialogView")

--- 初始化空请求，并在玩家切换语言后刷新文案。
function Comp:OnReady()
    if self._bound then
        return
    end
    self.State = {}
    Comp.Super.OnReady(self)
    self:BindUIData()
    self:Hide()
    self:TrackConnection(FC.Localization.Changed:Connect(function()
        self:RefreshUI()
    end))
    self._bound = true
end

--- 固定待确认的操作，避免弹窗打开期间被其他操作替换。
--- @param request table 标题、正文及可选补充说明的文案定义。
--- @param confirm function 确认后重新校验并提交的回调。
function Comp:Open(request, confirm)
    if self.State.request then
        return
    end
    self.State.request = request
    self._confirm = confirm
    self:RefreshUI()
    self:Show()
end

--- 先清空请求并关闭窗口，再按动作决定是否提交。
--- @param action string Confirm、Cancel 或 Close。
--- @param request table View 发出的当前确认请求。
function Comp:OnUIAction(action, request)
    if self.State.request ~= request then
        return
    end
    local confirm = self._confirm
    self._confirm = nil
    self.State.request = nil
    self:RefreshUI()
    self:Hide()
    if action == "Confirm" then
        confirm()
    end
end

return Comp
