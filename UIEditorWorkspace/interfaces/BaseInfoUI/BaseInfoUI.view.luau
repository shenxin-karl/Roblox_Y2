--[[
基地信息只读列表。无 Config，无网络动作。最小 State = {slots = {}}。
slots 为已解锁槽位数组，空槽仅含唯一整数 Slot。有武器时还需
{Slot=1, Quality=3, name="Novice Iron Sword", icon="rbxassetid://72237625079956",
 Income=42, incomeText="42", TotalIncome=84, totalIncomeText="84", Mutation=1, Size=100, Bonus=1, bonusText="1"}。
Quality 为品质序号，Size 为百分数，Mutation、Bonus 分别为变异和体型倍率。
Income 为品质曲线值乘两项倍率的每秒金额，不含等级与玩家加成。
TotalIncome 为计入武器等级后的秒收益，不含玩家加成。
incomeText、totalIncomeText、bonusText 由接入层用 GameUtility.NumberToText 格式化，不带单位。
名称用配置原文，icon 可省略。
在 Generated 外继承并只挂载子类。Ctor 先调父构造再准备 State，在 BindUIData 中订阅，再由基地入口 Show。数据同步时替换 State 并 RefreshUI。打开默认按槽号显示总收益，两种收益排序均从高到低。切换排序选中首项，同值按槽号升序。
点击卡片仅切换详情，收入排序空槽最后。关闭仅 Hide。
]]
local FX = _G.FX
local FXLoader = FX.Loader
local Text = FXLoader:RequireShared("Scripts.Framework.Shared.Core.FXText")
local TranslationTexts = Text.Define("BaseInfo", {
    Empty = "Empty slot",
    Income = "${value}/s",
    Count = "{used:int} / {count:int} slots filled",
    Lowest = "Lowest",
    Detail = "Slot {slot:int}   •   ★ {quality:int}",
})
local View = FX.Class("CBaseInfoView", "CUIView")
View.ScreenGuiName = "BaseInfoUI"
View.BaseViewTranslationTexts = TranslationTexts
local orders = {"Slot", "Base", "Total"}

-- 切换排序时同时定位到第一张卡片。
function View:BindControls()
    local root = FXLoader:PlayerGui("BaseInfoUI")
    self._panel = FXLoader:Here(root, "PopupPanelImg")
    self._list = FXLoader:Here(self._panel, "ItemListBox")
    self._template = FXLoader:Here(root, "Templates.ItemRowImg")
    self._count = FXLoader:Here(root, "TitleBox.CountTxt")
    self._rows = {}
    self._order = "Slot"
    self:TrackConnection(FXLoader:Here(root, "TitleBox.CloseSurfaceImg.CloseBtn").Activated:Connect(function()
        self:Hide()
    end))
    for index, order in ipairs(orders) do
        local button = FXLoader:Here(self._panel, order .. "Btn")
        self:TrackConnection(button.Activated:Connect(function()
            self:ChangeOrder(order)
        end))
    end
end

-- 每次打开恢复基地槽位顺序。
function View:OnShow()
    self._order = "Slot"
    self._selected = nil
    self._list.CanvasPosition = Vector2.new(0, 0)
end

-- 显式切换时重置滚动，普通数据更新保留位置。
-- @param order string Slot、Base 或 Total
function View:ChangeOrder(order)
    self._order = order
    self._selected = nil
    self:RefreshUI()
    self._list.CanvasPosition = Vector2.new(0, 0)
end

-- 每个槽位独立绑定，排序不改变点击目标。
-- @param id number 原槽号
-- @return table 卡片与解绑方法
function View:CreateCard(id)
    local node = self._template:Clone()
    node.Name = "Slot" .. tostring(id)
    node.Parent = self._list
    local connection = node.SelectBtn.Activated:Connect(function()
        self._selected = id
        self:RefreshUI()
    end)
    local release = self:TrackCleanup(function()
        connection:Disconnect()
    end)
    local card = {node = node, release = release}
    self._rows[id] = card
    return card
end

-- 按当前显示口径比较未缩写的收益。并列最低全部标记，空槽不参与。
-- @param state table 完整槽位数据
function View:Render(state, config)
    local slots = table.clone(state.slots)
    local incomeKey = self._order == "Base" and "Income" or "TotalIncome"
    local textKey = self._order == "Base" and "incomeText" or "totalIncomeText"
    local used = 0
    local lowest = math.huge
    local active = {}
    for index, item in ipairs(slots) do
        active[item.Slot] = true
        if item[incomeKey] then
            used += 1
            lowest = math.min(lowest, item[incomeKey])
        end
    end
    table.sort(slots, function(left, right)
        local a, b = left[incomeKey], right[incomeKey]
        if self._order == "Slot" or a == b then
            return left.Slot < right.Slot
        end
        if a == nil or b == nil then
            return b == nil
        end
        return a > b
    end)
    for index, order in ipairs(orders) do
        self._panel[order .. "Btn"].BackgroundColor3 = order == self._order
            and Color3.fromRGB(36, 156, 181) or Color3.fromRGB(51, 76, 109)
    end
    if not active[self._selected] then
        self._selected = slots[1] and slots[1].Slot
    end
    local detail = self._panel.DetailImg
    detail.Visible = #slots > 0
    for index, item in ipairs(slots) do
        local card = self._rows[item.Slot] or self:CreateCard(item.Slot)
        local node = card.node
        local selected = self._selected == item.Slot
        local filled = item[incomeKey] ~= nil
        node.Position = UDim2.fromOffset(7 + (index - 1) % 4 * 184, 6 + math.floor((index - 1) / 4) * 236)
        node.UIStroke.Color = selected and Color3.fromRGB(255, 220, 45) or Color3.fromRGB(7, 12, 23)
        node.UIStroke.Thickness = selected and 5 or 2
        node.Gradient.Enabled = filled
        node.BackgroundColor3 = filled and Color3.fromRGB(200, 232, 255) or Color3.fromRGB(50, 64, 83)
        node.SlotTxt.Text = "#" .. tostring(item.Slot)
        node.LowTxt.Text = used > 1 and item[incomeKey] == lowest and Text.Tr(TranslationTexts.Lowest) or ""
        node.ItemIconImg.Image = item.icon or ""
        node.ItemIconImg.Visible = node.ItemIconImg.Image ~= ""
        node.UnknownTxt.Visible = not node.ItemIconImg.Visible
        node.ItemNameTxt.Text = filled and Text.TrSource(item.name) or Text.Tr(TranslationTexts.Empty)
        node.IncomeTxt.Text = filled and Text.Tr(TranslationTexts.Income, {value = item[textKey]}) or "—"
        node.Visible = true
        if selected then
            detail.WeaponImg.Image = node.ItemIconImg.Image
            detail.WeaponImg.Visible = node.ItemIconImg.Visible
            detail.UnknownTxt.Visible = node.UnknownTxt.Visible
            detail.WeaponNameTxt.Text = node.ItemNameTxt.Text
            detail.RarityTxt.Text = filled and Text.Tr(TranslationTexts.Detail, {
                slot = item.Slot, quality = item.Quality,
            }) or node.SlotTxt.Text
            detail.RewardTxt.Text = node.IncomeTxt.Text
            detail.MutationImg.ValueTxt.Text = filled and "×" .. tostring(item.Mutation) or "—"
            detail.SizeImg.ValueTxt.Text = filled and tostring(item.Size) .. "%" or "—"
            detail.BonusImg.ValueTxt.Text = filled and "×" .. item.bonusText or "—"
        end
    end
    for id, card in pairs(self._rows) do
        if not active[id] then
            card.release()
            card.node:Destroy()
            self._rows[id] = nil
        end
    end
    if self._length ~= #slots then
        self._list.CanvasSize = UDim2.fromOffset(0, math.ceil(#slots / 4) * 236)
        self._length = #slots
    end
    self._count.Text = Text.Tr(TranslationTexts.Count, {used = used, count = #slots})
end

-- 释放卡片及其点击连接。
function View:Dtor()
    for id, card in pairs(self._rows or {}) do
        card.release()
        card.node:Destroy()
    end
    View.Super.Dtor(self)
end

return View
