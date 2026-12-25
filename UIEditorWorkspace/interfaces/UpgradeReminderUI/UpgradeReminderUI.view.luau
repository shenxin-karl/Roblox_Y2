--[[
升级提醒，继承 CUpgradeReminderView，只挂载业务子类。无 Config。
OnReady 先父绑定，初始 Hide。供数后 State = {upgradeId="forge",level=2,price="1K"}，
可选 maxCount 为可升次数整数，至少两级时同时传入已格式化总价 maxPrice。前三个字段必填，分别为 forge/income/strength/carry、当前显示等级整数和已格式化价格。
首次 Show 自动刷新，续升替换 State 并 RefreshUI，不重复 Show。
业务计时调用 SetRemaining(fraction: number)，范围 0..1，到期或资格丢失 Hide。
须实现 OnUIAction(action, payload)，Upgrade 和 UpgradeMax 带 upgradeId，Close 带空表。
业务负责资格与请求防重，View 只展示。继承 Dtor 清理连接。
]]
local FX = _G.FX
local FXLoader = FX.Loader
local Text = FXLoader:RequireShared("Scripts.Framework.Shared.Core.FXText")
local CUpgradeReminderView = FX.Class("CUpgradeReminderView", "CUIView")
CUpgradeReminderView.OpenAnimation = false

local TranslationTexts = Text.Define("UpgradeReminder", {
    Forge = "Forge Level",
    Income = "Income Multiplier",
    Strength = "Minecart Strength",
    Carry = "Ore Capacity",
    Levels = "{current:int} → {nextLevel:int}",
})

-- 绑定固定图标和操作，关闭也通知业务终止倒计时。
function CUpgradeReminderView:OnReady()
    local root = FXLoader:PlayerGui("UpgradeReminderUI")
    local panel = FXLoader:Here(root, "PopupPanelImg")
    self._panel = panel
    self._fill = FXLoader:Here(panel, "ProgressBarImg.ProgressFillImg")
    self._name = FXLoader:Here(panel, "NameTxt")
    self._levels = FXLoader:Here(panel, "LevelTxt")
    self._price = FXLoader:Here(panel, "PriceTxt")
    self._icons = {}
    for _, key in ipairs({"Forge", "Income", "Strength", "Carry"}) do
        self._icons[string.lower(key)] = {
            image = FXLoader:Here(panel, "IconSurfaceImg." .. key .. "IconImg"),
            title = TranslationTexts[key],
        }
    end
    self._single = FXLoader:Here(panel, "UpgradeBtn")
    self._multi = FXLoader:Here(panel, "UpgradeMaxBtn")
    self._count = FXLoader:Here(self._multi, "CountImg.CountTxt")
    self._multiText = FXLoader:Here(self._multi, "ButtonTxt")
    self:TrackConnection(self._multi.Activated:Connect(function()
        self:EmitUIAction("UpgradeMax", {upgradeId = self:GetUIState().upgradeId})
    end))
    self:TrackConnection(self._single.Activated:Connect(function()
        self:EmitUIAction("Upgrade", {upgradeId = self:GetUIState().upgradeId})
    end))
    self:TrackConnection(FXLoader:Here(panel, "TitleBox.CloseSurfaceImg.CloseBtn").Activated:Connect(function()
        self:EmitUIAction("Close", {})
    end))
end

-- 进度独立于报价，刷新价格时不重播入场。
-- @param fraction number 剩余时间占比。
function CUpgradeReminderView:SetRemaining(fraction)
    self._fill.Size = UDim2.new(fraction, 0, 1, 0)
    local slide = math.max(0, 1 - (1 - fraction) * 30)
    -- 屏幕变化时基类会重排位置，不能把上一帧的动画偏移叠加到新位置。
    local panel = self._panel
    if panel.Position ~= self._slidePosition then
        self._restPosition = panel.Position
    end
    local rest = self._restPosition
    local size = panel.AbsoluteSize
    local height = size and size.Y or panel.Size.Y.Offset
    -- 横屏小视口给下移的导航留空，入场从屏幕上边缘外开始。
    local top = math.max(rest.Y.Offset, 64)
    local y = top - (top + height + 4) * slide * slide
    panel.Position = UDim2.new(rest.X.Scale, rest.X.Offset, 0, y)
    self._slidePosition = panel.Position
end

function CUpgradeReminderView:OnShow()
    self:RefreshUI()
end

-- @param state table 当前升级报价。
function CUpgradeReminderView:Render(state)
    if not state or not state.upgradeId then
        return
    end
    for id, icon in pairs(self._icons) do
        icon.image.Visible = id == state.upgradeId
    end
    self._name.Text = Text.Tr(self._icons[state.upgradeId].title)
    self._levels.Text = Text.Tr(TranslationTexts.Levels, {current = state.level, nextLevel = state.level + 1})
    local multi = (state.maxCount or 0) >= 2
    self._multi.Visible = multi
    self._single.Position = UDim2.new(0, multi and 221 or 341, 0, 99)
    if multi then
        self._count.Text = "+" .. tostring(state.maxCount)
        self._multiText.Text = "$" .. state.maxPrice
    end
    self._price.Text = "$" .. state.price
end

return CUpgradeReminderView
