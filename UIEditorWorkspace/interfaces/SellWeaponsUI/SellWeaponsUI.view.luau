--[[
出售面板，无 Config。首次可用 self.State = { items = {}, total = "$0" }。
items 按显示顺序列出可卖成品，每项为
{ id="a", name="Iron Sword", level=3, rarity="Rare", mutation="Gold",
  color=Color3.fromRGB(62,161,255), icon="rbxassetid://72237625079956", price="$10" }。
id 为唯一字符串，level 为整数，color 为品质色，icon 与 mutation 可省略，
其他字段为必填英文原文或已格式化的金额字符串，total 为同批武器总价。
游戏端在 Generated 外继承，仅挂载子类。Ctor 先调父类再准备 State。
OnReady 先调父方法，再 BindUIData，靠近摊位后 Show。继承 GetUIState / OnShow。
覆写 BindUIData 时订阅一次并 RefreshUI，结果变化替换 State 后刷新。
必须实现 OnUIAction(action, payload)，无需调用父方法。Sell 传 id，SellAll 传 ids 数组，
接入层确认并防重，由服务器校验、定价和结算。空列表禁用批量操作。关闭仅 Hide。
]]
local FX = _G.FX
local FXLoader = FX.Loader
local Text = FXLoader:RequireShared("Scripts.Framework.Shared.Core.FXText")
local TranslationTexts = Text.Define("SellWeapons", {
    NameLevel = "{name}  Lv. {level:int}",
})
local CSellWeaponsView = FX.Class("CSellWeaponsView", "CUIView")
CSellWeaponsView.BaseViewTranslationTexts = TranslationTexts
CSellWeaponsView.ScreenGuiName = "SellWeaponsUI"

-- 绑定固定节点，批量操作只提交当前显示的 ID。
function CSellWeaponsView:OnReady()
    local root = FXLoader:PlayerGui("SellWeaponsUI")
    self.Panel = FXLoader:Here(root, "PopupPanelImg")
    self.Template = FXLoader:Here(root, "Templates.WeaponImg")
    self.Rows = {}
    self:TrackConnection(FXLoader:Here(root, "TitleBox.CloseSurfaceImg.CloseBtn").Activated:Connect(function()
        self:Hide()
    end))
    self:TrackConnection(self.Panel.SellAllBtn.Activated:Connect(function()
        local ids = {}
        for _, item in ipairs(self:GetUIState().items) do
            table.insert(ids, item.id)
        end
        if #ids > 0 then
            self:EmitUIAction("SellAll", { ids = ids })
        end
    end))
end

-- 重新打开时同步数据。
function CSellWeaponsView:OnShow()
    self:RefreshUI()
end

-- 一个武器实例只绑定一次，删除行时一并释放。
-- @param id string 武器实例标识
-- @return Frame
function CSellWeaponsView:CreateRow(id)
    local node = self.Template:Clone()
    node.Name = "Weapon_" .. id
    node.Parent = self.Panel.WeaponsBox
    local connection = node.SellBtn.Activated:Connect(function()
        self:EmitUIAction("Sell", { id = id })
    end)
    local release = self:TrackCleanup(function()
        connection:Disconnect()
    end)
    self.Rows[id] = { node = node, release = release }
    return node
end

-- 更新列表并保留滚动位置。
-- @param state table 完整出售快照
function CSellWeaponsView:Render(state)
    local count = #state.items
    self.Panel.TotalTxt.Text = state.total
    self.Panel.EmptyTxt.Visible = count == 0
    self:SetButtonEnabled(self.Panel.SellAllBtn, count > 0)
    local active = {}
    for index, item in ipairs(state.items) do
        active[item.id] = true
        local row = self.Rows[item.id]
        local node = row and row.node or self:CreateRow(item.id)
        node.Position = UDim2.fromOffset(5, 4 + (index - 1) * 110)
        node.BackgroundColor3 = item.color
        node.NameTxt.Text = Text.Tr(TranslationTexts.NameLevel, {
            name = Text.TrSource(item.name),
            level = item.level,
        })
        node.RarityTxt.Text = Text.TrSource(item.rarity)
        node.MutationTxt.Text = item.mutation and Text.TrSource(item.mutation) or ""
        node.WeaponIconImg.Image = item.icon or ""
        node.SellBtn.ButtonTxt.Text = item.price
        node.Visible = true
    end
    for id, row in pairs(self.Rows) do
        if not active[id] then
            row.release()
            row.node:Destroy()
            self.Rows[id] = nil
        end
    end
    if self.RowCount ~= count then
        self.Panel.WeaponsBox.CanvasSize = UDim2.fromOffset(0, count * 110)
        self.RowCount = count
    end
end

-- 交易交由游戏子类处理。
-- @param action string Sell 或 SellAll
-- @param payload table 武器标识
function CSellWeaponsView:OnUIAction(action, payload)
    error("SellWeapons requires an action handler")
end

-- 清理仍在列表内的条目。
function CSellWeaponsView:Dtor()
    for _, row in pairs(self.Rows or {}) do
        row.release()
        row.node:Destroy()
    end
    CSellWeaponsView.Super.Dtor(self)
end

return CSellWeaponsView