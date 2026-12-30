--[[
【Config】oreOptions 为 {id, name} 数组；blankQualityMax、cartLevelMax 为显示等级上限。
【State】freeUpgrades、guaranteedForge、resetPending、grantPending 为布尔值。luckyForgeMode 为当前分镜名或 Off。
【动作】GiveBlank {quality, quantity}、GiveOre {id, quantity}、GiveDiamonds {quantity}、
SetCartPower {level}、SetMoney {amount} 使用各自的输入框；剑胚品质和矿石从选择器读取。SetLuckyForge 循环发送 {mode}，其他开关发送 {enabled}，其他按钮发送 {}。
接入层准备 Config/State，由 OnReady 首次刷新，实现 OnUIAction 和输入错误提示。
]]
local FX = _G.FX
local FXLoader = FX.Loader
local View = FX.Class("CGMPanelView", "CUIView")
View.ScreenGuiName = "GMPanelUI"

local LuckyModes = {"Off", "Random", "Rainbow", "Thunder", "Solar", "BlackHole"}
local LuckyLabels = {
    Off = "关闭", Random = "随机", Rainbow = "彩虹", Thunder = "雷霆", Solar = "太阳", BlackHole = "黑洞",
}
local DiamondQuantityMax = 2147483647
local MoneyAmountMax = 9007199254740991
local Pages = {
    Grant = {"GiveBlank", "GiveOre", "GiveDiamonds", "GiveLevelOneSword"},
    Forge = {"SetFreeUpgrades", "SetGuaranteedForge", "SetLuckyForge", "GiveSword", "PrepareUpgrade", "BreakSword"},
    Manage = {"SetCartPower", "RefreshAllOres", "SetMoney", "ResetData"},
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

--- 解析整数和科学计数法，先在十进制数字上检查精度，再转成 number。
--- @param value string 金币输入框原文。
--- @return number? 可精确表示的非负整数。
local function ReadMoneyAmount(value)
    local input = value:match("^%s*(.-)%s*$")
    local mantissa, exponent = input:match("^([%d.]+)[eE]([+-]?%d+)$")
    local whole, fraction = (mantissa or input):match("^(%d+)%.?(%d*)$")
    if not whole then
        return nil
    end

    local digits = (whole .. fraction):gsub("^0+", "")
    if digits == "" then
        return 0
    end
    local shift = (tonumber(exponent) or 0) - #fraction
    local length = #digits + shift
    if length < 1 or length > 16 then
        return nil
    end
    if shift < 0 then
        if digits:sub(length + 1):find("[1-9]") then
            return nil
        end
        digits = digits:sub(1, length)
    else
        digits ..= string.rep("0", shift)
    end
    local amount = tonumber(digits)
    if amount <= MoneyAmountMax then
        return amount
    end
    return nil
end

local ParameterActions = {GiveOre = true, GiveBlank = true, GiveDiamonds = true, SetCartPower = true}

--- 绑定分页、独立输入框和循环选择器，切页保留输入。
function View:BindControls()
    local root = FXLoader:PlayerGui("GMPanelUI")
    local main = FXLoader:Here(root, "PopupPanelImg.MainBox")
    self._buttons = {}
    local pages, tabs = {}, {}
    local function selectPage(selected)
        for name, page in pairs(pages) do
            page.Visible = name == selected
            tabs[name].BackgroundColor3 = if page.Visible then Color3.fromRGB(103, 237, 20) else Color3.fromRGB(99, 128, 121)
        end
    end
    for name, actions in pairs(Pages) do
        local page = FXLoader:Here(main, name .. "Box")
        pages[name] = page
        tabs[name] = FXLoader:Here(main, name .. "TabBtn")
        self:TrackConnection(tabs[name].Activated:Connect(function()
            selectPage(name)
        end))
        for _, action in ipairs(actions) do
            local button = FXLoader:Here(page, action .. "Btn")
            self._buttons[action] = button
            self:TrackConnection(button.Activated:Connect(function()
                self:ExecuteCommand(action)
            end))
        end
    end
    selectPage("Grant")
    self._quantity = FXLoader:Here(pages.Grant, "Param2Input")
    self._diamonds = FXLoader:Here(pages.Grant, "Param1Input")
    self._cart = FXLoader:Here(pages.Manage, "Param3Input")
    self._money = FXLoader:Here(pages.Manage, "MoneyAmountInput")
    -- UIEditor 预览不支持此属性，真实输入框聚焦时保留已输入的内容。
    if game then
        for _, input in ipairs({self._quantity, self._diamonds, self._cart, self._money}) do
            input.ClearTextOnFocus = false
        end
    end
    self._selection = {Blank = 1, Ore = 1}
    local config = self:GetUIConfig()
    for kind, maximum in pairs({Blank = config.blankQualityMax, Ore = #config.oreOptions}) do
        local label = FXLoader:Here(pages.Grant, kind .. "ValueTxt")
        local function update(step)
            if maximum == 0 then
                label.Text = "—"
                return
            end
            local index = (self._selection[kind] - 1 + step) % maximum + 1
            self._selection[kind] = index
            label.Text = if kind == "Blank" then tostring(index) else config.oreOptions[index].name
        end
        update(0)
        for suffix, step in pairs({Prev = -1, Next = 1}) do
            local arrow = FXLoader:Here(pages.Grant, kind .. suffix .. "Btn")
            self:TrackConnection(arrow.Activated:Connect(function()
                update(step)
            end))
        end
    end
    self:TrackConnection(FXLoader:Here(root, "TitleBox.CloseSurfaceImg").Activated:Connect(function()
        self:Hide()
    end))
end

--- 请求处理期间锁定对应按钮。
--- @param state table 服务端同步的开关和请求状态。
function View:Render(state, config)
    for action in pairs(ParameterActions) do
        self:SetButtonEnabled(self._buttons[action], not state.grantPending)
    end
    self._buttons.SetLuckyForge.ButtonTxt.Text = LuckyLabels[state.luckyForgeMode]
    self:SetButtonEnabled(self._buttons.ResetData, not state.resetPending)
    for action, field in pairs({SetFreeUpgrades = "freeUpgrades", SetGuaranteedForge = "guaranteedForge"}) do
        self._buttons[action].ButtonTxt.Text = state[field] and "开启" or "关闭"
    end
end

--- 按当前按钮校验所需参数；其他输入框不参与该命令。
--- @param action string 当前命令名。
function View:ExecuteCommand(action)
    local state = self:GetUIState()
    if ParameterActions[action] and state.grantPending then
        return
    end
    local config = self:GetUIConfig()
    local payload = {}
    if action == "GiveOre" or action == "GiveBlank" then
        local second = self._quantity.Text
        payload.quantity = if second:match("^%s*$") then 10 else ReadInteger(second, 100)
        if action == "GiveOre" then
            local option = config.oreOptions[self._selection.Ore]
            payload.id = option and option.id
        else
            payload.quality = self._selection.Blank
        end
        if not payload.quantity or (action == "GiveOre" and not payload.id)
            or (action == "GiveBlank" and not payload.quality) then
            self:OnInvalidInput(action)
            return
        end
    elseif action == "GiveDiamonds" then
        local first = self._diamonds.Text
        payload.quantity = if first:match("^%s*$") then 100 else ReadInteger(first, DiamondQuantityMax)
        if not payload.quantity then
            self:OnInvalidInput(action)
            return
        end
    elseif action == "SetCartPower" then
        payload.level = ReadInteger(self._cart.Text, config.cartLevelMax)
        if not payload.level then
            self:OnInvalidInput(action)
            return
        end
    elseif action == "SetMoney" then
        local amount = ReadMoneyAmount(self._money.Text)
        if not amount then
            self:OnInvalidInput(action)
            return
        end
        payload.amount = amount
    elseif action == "SetFreeUpgrades" then
        payload.enabled = not state.freeUpgrades
    elseif action == "SetGuaranteedForge" then
        payload.enabled = not state.guaranteedForge
    elseif action == "SetLuckyForge" then
        local index = table.find(LuckyModes, state.luckyForgeMode)
        payload.mode = LuckyModes[index % #LuckyModes + 1]
    end
    self:EmitUIAction(action, payload)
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
