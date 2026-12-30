--[[
接入契约
  State 为 nil 时禁用动作；打开前设置完整 State 并 RefreshUI，再 Show。
  State = {id = 123, playerName = "Luna", itemName = "Mold", mutationName = "Frost",
      luckLevel = 5, icon = "", formattedCost = "5"}
  id 为接收方 UserId（number）；itemName 与 mutationName 为配置原文。
  luckLevel 为整数；icon 为资源 URI，空字符串显示设计图标。formattedCost 为已格式化的钻石数，nil 表示免费。
  业务子类必须处理 OnUIAction("Send" 或 "Cancel", {id = State.id})，关闭按钮等同 Cancel。
  提交或取消时清空 State 并 Hide，拒绝动画期间的重复动作；语言刷新时调用 RefreshUI。
]]
local FX = _G.FX
local FXLoader = FX.Loader
local Text = FXLoader:RequireShared("Scripts.Framework.Shared.Core.FXText")
local TranslationTexts = Text.Define("SwordGiftSend", {
    LuckLevel = "Lv. {level:int}",
    Free = "Free. Delivered when they accept.",
    Paid = "{cost} diamonds. Charged when they accept.",
})
local View = FX.Class("CSwordGiftSendView", "CUIView")
View.BaseViewTranslationTexts = TranslationTexts

--- 缓存设计节点并为每个按钮绑定一次动作。
function View:BindControls()
    local root = FXLoader:PlayerGui("SwordGiftSendUI")
    local panel = FXLoader:Here(root, "PopupPanelImg")
    self._playerName = FXLoader:Here(panel, "PlayerImg.PlayerNameTxt")
    self._itemName = FXLoader:Here(panel, "SwordCardImg.SwordNameTxt")
    self._mutation = FXLoader:Here(panel, "SwordCardImg.MutationValueTxt")
    self._luck = FXLoader:Here(panel, "SwordCardImg.LuckValueTxt")
    local icon = FXLoader:Here(panel, "SwordCardImg.SwordIconImg")
    self._icon = FXLoader:Here(icon, "ItemIconImg")
    self._fallback = {}
    for index, node in ipairs(icon:GetChildren()) do
        if node:IsA("Frame") then
            table.insert(self._fallback, node)
        end
    end
    self._help = FXLoader:Here(panel, "GiftHelpTxt")
    self._confirm = FXLoader:Here(panel, "ConfirmBtn")
    self._cancel = FXLoader:Here(panel, "CancelBtn")
    self._close = FXLoader:Here(root, "TitleBox.CloseSurfaceImg.CloseBtn")
    for button, action in pairs({[self._confirm] = "Send", [self._cancel] = "Cancel", [self._close] = "Cancel"}) do
        self:TrackConnection(button.Activated:Connect(function()
            local state = self:GetUIState()
            if state then
                self:EmitUIAction(action, {id = state.id})
            end
        end))
    end
end

--- 更新当前确认内容。关闭动画期间保留最后一帧并禁用按钮。
--- @param state table? 当前赠送快照，字段见文件头。
function View:Render(state, config)
    self:SetButtonEnabled(self._confirm, state ~= nil)
    self:SetButtonEnabled(self._cancel, state ~= nil)
    self:SetButtonEnabled(self._close, state ~= nil)
    if not state then
        return
    end
    self._playerName.Text = state.playerName
    self._itemName.Text = Text.TrSource(state.itemName)
    self._mutation.Text = Text.TrSource(state.mutationName)
    self._luck.Text = Text.Tr(TranslationTexts.LuckLevel, {level = state.luckLevel})
    local hasIcon = state.icon ~= ""
    self._icon.Image = state.icon
    self._icon.Visible = hasIcon
    for index, node in ipairs(self._fallback) do
        node.Visible = not hasIcon
    end
    self._help.Text = if state.formattedCost then Text.Tr(TranslationTexts.Paid, {cost = state.formattedCost})
        else Text.Tr(TranslationTexts.Free)
end

--- 动作由业务接入处理。
--- @param action string 按钮动作。
--- @param payload table 当前赠送的稳定 ID。
function View:OnUIAction(action, payload)
    error("Sword gift integration must implement OnUIAction")
end

return View
