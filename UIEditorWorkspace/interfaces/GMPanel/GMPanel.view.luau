--[[
【职责】View 管理主菜单、发放表单、矿石选项和输入；发奖与权限由接入层负责。
【Config】oreOptions：按显示顺序排列的 {id: number, name: string}；blankQualityMax：剑胚品质上限。
【State】freeUpgrades、guaranteedForge、resetPending、grantPending：必填布尔值。
【动作】GiveOre {id, quantity}、GiveBlank {quality, quantity} 只在二级菜单确认后派发。
GiveDiamonds {quantity} 同样在二级菜单确认后派发。
SetFreeUpgrades/SetGuaranteedForge {enabled}；其他快捷命令发送 {}。
【接入】先准备 Config/State，再调用父 OnReady，首次展示前 RefreshUI 或 BindUIData。
实现 OnUIAction(action, payload)；可实现 OnInvalidInput(action) 提示无效输入。
发放请求期间设置 grantPending 并刷新，回执后清除；成功或失败均保留当前表单。
]]
local FX = _G.FX
local FXLoader = FX.Loader
local View = FX.Class("CGMPanelView", "CUIView")
View.ScreenGuiName = "GMPanelUI"

local DiamondQuantityMax = 2147483647
local Actions = {
    "SetFreeUpgrades", "SetGuaranteedForge", "GiveBlank", "GiveOre", "GiveSword",
    "GiveDiamonds", "GiveLevelOneSword", "PrepareUpgrade", "BreakSword", "RefreshAllOres", "ResetData",
}

--- 读取必填的正整数，并限制在该字段的有效范围内。
--- @param value string 输入框原文。
--- @param maximum number 允许的最大值。
--- @return number? 合法的整数。
local function ReadInteger(value, maximum)
    local number = tonumber(value:match("^%s*(%d+)%s*$"))
    if number and number >= 1 and number <= maximum then
        return number
    end
    return nil
end

--- 绑定节点，并从设计原型创建配置提供的矿石按钮。
function View:OnReady()
    local root = FXLoader:PlayerGui("GMPanelUI")
    self._main = FXLoader:Here(root, "PopupPanelImg.MainBox")
    self._grant = FXLoader:Here(root, "PopupPanelImg.GrantBox")
    self._oreOptions = FXLoader:Here(self._grant, "OreOptionsBox")
    self._heading = FXLoader:Here(self._grant, "HeadingTxt")
    self._quality = FXLoader:Here(self._grant, "QualityInput")
    self._qualityHint = FXLoader:Here(self._grant, "QualityHintTxt")
    self._quantity = FXLoader:Here(self._grant, "QuantityInput")
    self._submit = FXLoader:Here(self._grant, "SubmitBtn")
    self._diamondsButton = FXLoader:Here(self._main, "GiveDiamondsBtn")
    self._resetButton = FXLoader:Here(self._main, "ResetDataBtn")
    self._freeText = FXLoader:Here(self._main, "SetFreeUpgradesBtn.ButtonTxt")
    self._forgeText = FXLoader:Here(self._main, "SetGuaranteedForgeBtn.ButtonTxt")
    for index, action in ipairs(Actions) do
        local button = FXLoader:Here(self._main, action .. "Btn")
        self:TrackConnection(button.Activated:Connect(function()
            self:ExecuteCommand(action)
        end))
    end
    local template = FXLoader:Here(self._grant, "Templates.OreOptionBtn")
    self._oreButtons = {}
    for index, option in ipairs(self:GetUIConfig().oreOptions) do
        local button = template:Clone()
        button.Name = "Ore" .. option.id
        button.LayoutOrder = index
        FXLoader:Here(button, "ButtonTxt").Text = option.name
        button.Parent = self._oreOptions
        self._oreButtons[option.id] = button
        self:TrackCleanup(function()
            button:Destroy()
        end)
        self:TrackConnection(button.Activated:Connect(function()
            self._selectedOre = option.id
            self:RefreshUI()
        end))
    end
    self:TrackConnection(self._submit.Activated:Connect(function()
        self:SubmitGrant()
    end))
    self:TrackConnection(FXLoader:Here(self._grant, "BackBtn").Activated:Connect(function()
        self._grantAction = nil
        self:RefreshUI()
    end))
    self:TrackConnection(FXLoader:Here(root, "TitleBox.CloseSurfaceImg").Activated:Connect(function()
        self._grantAction = nil
        self:RefreshUI()
        self:Hide()
    end))
end

--- 切换同一窗口中的页面，不改变其他 GM 状态。
--- @param state table 权威开关与请求状态。
function View:Render(state)
    local action = self._grantAction
    local isOre = action == "GiveOre"
    local isBlank = action == "GiveBlank"
    local isDiamonds = action == "GiveDiamonds"
    self._main.Visible = action == nil
    self._grant.Visible = action ~= nil
    self._oreOptions.Visible = isOre
    self._quality.Visible = isBlank
    self._qualityHint.Visible = isBlank
    self._heading.Text = if isOre then "发放矿石 · 选择矿石类型"
        elseif isDiamonds then "获得钻石" else "发放剑胚"
    self._qualityHint.Text = string.format("品质（幸运等级）范围：1–%d", self:GetUIConfig().blankQualityMax)
    for oreId, button in pairs(self._oreButtons) do
        button.BackgroundColor3 = if oreId == self._selectedOre then Color3.fromRGB(103, 237, 20)
            else Color3.fromRGB(99, 128, 121)
    end
    self:SetButtonEnabled(self._submit,
        not state.grantPending and (isBlank or isDiamonds or (isOre and self._selectedOre ~= nil)))
    self:SetButtonEnabled(self._diamondsButton, not state.grantPending)
    self:SetButtonEnabled(self._resetButton, not state.resetPending)
    self._freeText.Text = state.freeUpgrades and "开启" or "关闭"
    self._forgeText.Text = state.guaranteedForge and "开启" or "关闭"
end

--- 发放入口仅打开表单；其他命令沿用主菜单行为。
--- @param action string 命令名。
function View:ExecuteCommand(action)
    local state = self:GetUIState()
    if action == "GiveOre" or action == "GiveBlank" or action == "GiveDiamonds" then
        self._grantAction = action
        self._selectedOre = nil
        local isDiamonds = action == "GiveDiamonds"
        self._quantity.PlaceholderText = if isDiamonds then "钻石数量" else "数量（1–100）"
        self._quantity.Text = if isDiamonds then "100" else "10"
        self._quality.Text = ""
        self:RefreshUI()
    elseif action == "SetFreeUpgrades" then
        self:EmitUIAction(action, {enabled = not state.freeUpgrades})
    elseif action == "SetGuaranteedForge" then
        self:EmitUIAction(action, {enabled = not state.guaranteedForge})
    else
        self:EmitUIAction(action, {})
    end
end

--- 校验输入并派发当前发放请求，不在展示层发奖。
function View:SubmitGrant()
    local action = self._grantAction
    if not action or self:GetUIState().grantPending then
        return
    end
    local quantityText = self._quantity.Text
    local isDiamonds = action == "GiveDiamonds"
    local maximum = if isDiamonds then DiamondQuantityMax else 100
    local defaultQuantity = if isDiamonds then 100 else 10
    local quantity = if quantityText:match("^%s*$") then defaultQuantity else ReadInteger(quantityText, maximum)
    if isDiamonds and quantity then
        self:EmitUIAction(action, {quantity = quantity})
        return
    end
    if action == "GiveOre" and quantity and self._selectedOre then
        self:EmitUIAction(action, {id = self._selectedOre, quantity = quantity})
        return
    end
    if action == "GiveBlank" and quantity then
        local quality = ReadInteger(self._quality.Text, self:GetUIConfig().blankQualityMax)
        if quality then
            self:EmitUIAction(action, {quality = quality, quantity = quantity})
            return
        end
    end
    self:OnInvalidInput(action)
end

--- 将无效输入交给接入层提示。
--- @param action string 当前发放命令。
function View:OnInvalidInput(action)
    warn("GM invalid input: " .. action)
end

--- 由项目接入处理权限、发奖与回执。
--- @param action string 稳定命令名。
--- @param payload table 命令参数。
function View:OnUIAction(action, payload)
    error("GM integration must implement OnUIAction")
end

return View
