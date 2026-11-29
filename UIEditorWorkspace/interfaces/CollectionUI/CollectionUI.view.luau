--[[
武器图鉴接入契约

Config.items 为连续数组，顺序即展示顺序，可传 {}。
  id: string，必填，唯一稳定的武器 ID，不含点。数值 ID 先转为字符串。
  name: string，必填，名称原文。
  icon: string?，Roblox 图片地址，省略或空字符串时使用问号。
  lockedIcon: string?，可选的专用剪影地址。省略或为空时将 icon 染成黑色。
  cashReward: number，必填，单把武器的一次性现金奖励，非负整数。
State.entries 为按武器 ID 索引的字典，必填，每个配置项均须有记录。
  entry.status: "Locked" | "Claimable" | "Claimed"，必填。
  已收集数包含 Claimable 与 Claimed；只有 Claimable 可提交领取。
  空配置或加载时使用 items={}、entries={}。

最小数据示例（在接入类调用父构造后赋值）：
  self.Config = { items = { { id = "3", name = "Novice Iron Sword", cashReward = 100 } } }
  self.State = { entries = { ["3"] = { status = "Claimable" } } }

游戏子类在 Generated 之外继承 CCollectionView。OnReady 调用父方法并绑定
  数据或订阅，之后通过 Show / Hide 控制显隐。OnShow 会 RefreshUI。
  更新 Config / State 的完整快照后调用 RefreshUI（包括领取结果、收集变化、
  或语言切换）。GetUIConfig / GetUIState 默认读取 self.Config / self.State。
  以下 FormatNumber 可接入游戏的大数字格式，默认直接转为字符串。
必须覆写 OnUIAction(action: string, payload: table)。
  Close -> {}，接入层调用 Hide。
  Claim -> { weaponId: string }。接入层防重并请求服务器。
  服务器校验武器收集与领取记录，原子地保存领取记录并发放现金。
  收到服务器结果后刷新状态。View 只展示状态、发送动作与清理克隆。
]]

local FX = _G.FX
local FXLoader = FX.Loader
local Text = FXLoader:RequireShared("Scripts.Framework.Shared.Core.FXText")
local CCollectionView = FX.Class("CCollectionView", "CUIView")

local TranslationTexts = Text.Define("CollectionUI", {
    CollectedCount = "{count:int}/{total:int} collected",
    Locked = "Not collected",
    Claimable = "Claim",
    Claimed = "Claimed",
})

CCollectionView.BaseViewTranslationTexts = TranslationTexts

local StatusStyles = {
    Locked = {
        button = Color3.fromRGB(54, 69, 70),
        edge = Color3.fromRGB(31, 43, 44),
        label = Color3.fromRGB(191, 205, 203),
        card = Color3.fromRGB(30, 45, 46),
        textureTransparency = 0.72,
    },
    Claimable = {
        button = Color3.fromRGB(103, 237, 20),
        edge = Color3.fromRGB(34, 90, 7),
        label = Color3.fromRGB(255, 255, 255),
        card = Color3.fromRGB(38, 58, 58),
        textureTransparency = 0,
    },
    Claimed = {
        button = Color3.fromRGB(99, 128, 121),
        edge = Color3.fromRGB(38, 62, 54),
        label = Color3.fromRGB(235, 247, 239),
        card = Color3.fromRGB(38, 58, 58),
        textureTransparency = 0.5,
    },
}

local Columns = 4
local ColumnStep = 186
local RowStep = 177
local ViewportHeight = 348
local CanvasWidth = 748
local RowInset = 2

-- 绑定现有节点及关闭动作。
function CCollectionView:OnReady()
    local root = FXLoader:PlayerGui("CollectionUI")
    self.List = FXLoader:Here(root, "PopupPanelImg.ItemListBox")
    self.CountTxt = FXLoader:Here(root, "TitleBox.CountTxt")
    self.Template = FXLoader:Here(root, "Templates.ItemRowImg")
    self.Rows = {}
    self.CanvasHeight = ViewportHeight

    local closeBtn = FXLoader:Here(root, "TitleBox.CloseSurfaceImg.CloseBtn")
    self:TrackConnection(closeBtn.Activated:Connect(function()
        self:EmitUIAction("Close", {})
    end))
end

-- 显示窗口时读取最新完整快照。
function CCollectionView:OnShow()
    self:RefreshUI()
end

-- 将奖励金额转换为展示文本，接入类可覆写。
-- @param value number 现金数量。
-- @return string 金额文本。
function CCollectionView:FormatNumber(value)
    return tostring(value)
end

-- 以稳定武器 ID 克隆卡片，并随卡片释放领取连接。
-- @param weaponId string 武器配置 ID。
-- @return table 卡片节点、子节点引用和释放方法。
function CCollectionView:CreateRow(weaponId)
    local node = self.Template:Clone()
    node.Name = "Item_" .. weaponId
    node.Parent = self.List
    node.Visible = true

    local claimBtn = FXLoader:Here(node, "ClaimBtn")
    local row = {
        node = node,
        name = FXLoader:Here(node, "ItemNameTxt"),
        icon = FXLoader:Here(node, "ItemIconImg"),
        unknown = FXLoader:Here(node, "UnknownTxt"),
        cash = FXLoader:Here(node, "CashAmountTxt"),
        claimBtn = claimBtn,
        claimTxt = FXLoader:Here(claimBtn, "ButtonTxt"),
        claimEdge = FXLoader:Here(claimBtn, "BottomEdgeImg"),
    }

    -- 读取当前状态，向接入层发送该卡片的稳定武器 ID。
    local connection = claimBtn.Activated:Connect(function()
        local entry = self:GetUIState().entries[weaponId]
        if entry and entry.status == "Claimable" then
            self:EmitUIAction("Claim", { weaponId = weaponId })
        end
    end)
    row.release = self:TrackCleanup(function()
        connection:Disconnect()
        node:Destroy()
    end)

    return row
end

-- 刷新四列卡片、奖励状态与收集进度，保留当前滚动位置。
-- @param state table 文件头定义的完整状态。
function CCollectionView:Render(state)
    local config = self:GetUIConfig()
    local kept = {}
    local collectedCount = 0

    for index, item in ipairs(config.items) do
        local status = state.entries[item.id].status
        local style = StatusStyles[status]
        local locked = status == "Locked"
        local row = self.Rows[item.id]

        if not row then
            row = self:CreateRow(item.id)
            self.Rows[item.id] = row
        end
        kept[item.id] = true

        local slot = index - 1
        row.node.Position = UDim2.fromOffset(
            RowInset + (slot % Columns) * ColumnStep,
            RowInset + math.floor(slot / Columns) * RowStep
        )
        row.node.BackgroundColor3 = style.card

        local icon = item.icon or ""
        local iconColor = Color3.new(1, 1, 1)
        if locked then
            if item.lockedIcon and item.lockedIcon ~= "" then
                icon = item.lockedIcon
            else
                iconColor = Color3.new(0, 0, 0)
            end
        else
            collectedCount += 1
        end
        row.name.Text = locked and "???" or Text.TrSource(item.name)
        row.icon.Image = icon
        row.icon.ImageColor3 = iconColor
        row.icon.Visible = icon ~= ""
        row.unknown.Visible = icon == ""

        row.cash.Text = "+" .. self:FormatNumber(item.cashReward)
        row.claimBtn.BackgroundColor3 = style.button
        row.claimBtn.ImageTransparency = style.textureTransparency
        row.claimEdge.BackgroundColor3 = style.edge
        row.claimTxt.TextColor3 = style.label
        row.claimTxt.Text = Text.Tr(TranslationTexts[status])
        self:SetButtonEnabled(row.claimBtn, status == "Claimable")
    end

    for id, row in pairs(self.Rows) do
        if not kept[id] then
            row.release()
            self.Rows[id] = nil
        end
    end

    local canvasHeight = math.max(ViewportHeight, math.ceil(#config.items / Columns) * RowStep - 7)
    if canvasHeight ~= self.CanvasHeight then
        self.List.CanvasSize = UDim2.fromOffset(CanvasWidth, canvasHeight)
        self.CanvasHeight = canvasHeight
    end

    self.CountTxt.Text = Text.Tr(TranslationTexts.CollectedCount, {
        count = collectedCount,
        total = #config.items,
    })
end

-- 接入层必须处理关闭与领取。
-- @param action string Close 或 Claim。
-- @param payload table 关闭为空表，领取包含 weaponId。
function CCollectionView:OnUIAction(action, payload)
    error("Collection integration must implement OnUIAction")
end

return CCollectionView
