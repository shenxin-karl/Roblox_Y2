--[[
武器图鉴接入契约

Config.items 为连续数组，按武器品质升序排列，每 8 把一组，可传 {}。
  id: string，必填，唯一稳定的武器 ID，不含点。数值 ID 先转为字符串。
  forgeLevel: number?，首次开放等级，超过现有上限的条目排在末尾并留空。rarity: {Name: string, Top: Color3, Bottom: Color3}，品质名称与渐变。
  name: string，必填，名称原文。
  icon: string?，Roblox 图片地址，省略或空字符串时使用问号。
  lockedIcon: string?，可选的专用剪影地址。省略或为空时将 icon 染成深灰色以区别于纯黑背景。
  cashReward: number，必填，单把武器的一次性现金奖励，非负整数。
State.entries 为按武器 ID 索引的字典，必填，每个配置项均须有记录。
  entry.status: "Locked" | "Claimable" | "Claimed"，必填。
  entry.bestMutation: string? 英文变异名，entry.maxSizePercent: number? 体型百分数，缺失显示破折号。
  点击卡片只切换详情，优先选中首个可领取条目；刷新时保留有效选择。
  已收集数包含 Claimable 与 Claimed；只有 Claimable 可提交领取。
  空配置或加载时使用 items={}、entries={}。

最小数据示例（在接入类调用父构造后赋值）：
  self.Config = { items = {} }
  self.State = { entries = {} }

游戏子类在 Generated 之外继承 CCollectionView。OnReady 调用父方法并绑定
  数据或订阅，之后通过 Show / Hide 控制显隐。OnShow 会 RefreshUI。
  更新 Config / State 的完整快照后调用 RefreshUI（包括领取结果、收集变化、
  或语言切换）。GetUIConfig / GetUIState 默认读取 self.Config / self.State。
  以下 FormatNumber 可接入游戏的大数字格式，默认直接转为字符串。
必须覆写 OnUIAction(action: string, payload: table)。
  Close -> {}，接入层调用 Hide。
  Claim -> { weaponId: string }。客户端接入发送领取请求。
  服务器校验武器收集与领取记录，原子地保存领取记录并发放现金。
  收到服务器结果后刷新状态。View 只展示状态、发送动作与清理克隆。
]]

local FX = _G.FX
local FXLoader = FX.Loader
local Text = FXLoader:RequireShared("Scripts.Framework.Shared.Core.FXText")
local CCollectionView = FX.Class("CCollectionView", "CUIView")

local TranslationTexts = Text.Define("CollectionUI", {
    CollectedCount = "{count:int}/{total:int} collected",
    ForgeLevel = "Forge Lv. {level:int}",
    ForgeRange = "Forge\nLv. {first:int}–{last:int}",
    ForgePlus = "Forge\nLv. {level:int}+",
    Upcoming = "Coming soon",
    Common = "Common",
    Uncommon = "Uncommon",
    Rare = "Rare",
    Epic = "Epic",
    Legendary = "Legendary",
    Mythic = "Mythic",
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
        textureTransparency = 0.72,
    },
    Claimable = {
        button = Color3.fromRGB(103, 237, 20),
        edge = Color3.fromRGB(34, 90, 7),
        label = Color3.fromRGB(255, 255, 255),
        textureTransparency = 0,
    },
    Claimed = {
        button = Color3.fromRGB(99, 128, 121),
        edge = Color3.fromRGB(38, 62, 54),
        label = Color3.fromRGB(235, 247, 239),
        textureTransparency = 0.5,
    },
}

local Columns = 4
local GroupSize = Columns * 2
local ColumnStep = 151
local RowStep = 150
local ViewportHeight = 538
local CanvasWidth = 752

-- 绑定现有节点及关闭动作。
function CCollectionView:OnReady()
    local root = FXLoader:PlayerGui("CollectionUI")
    self.List = FXLoader:Here(root, "PopupPanelImg.ItemListBox")
    self.CountTxt = FXLoader:Here(root, "TitleBox.CountTxt")
    self.Template = FXLoader:Here(root, "Templates.ItemRowImg")
    self._groupTemplate = FXLoader:Here(root, "Templates.ForgeGroupImg")
    self._groups = {}
    self.Rows = {}
    self.CanvasHeight = ViewportHeight

    local detail = FXLoader:Here(root, "PopupPanelImg.DetailImg")
    self._detail = detail
    self._detailGradient = FXLoader:Here(detail, "DetailGradient")
    self._halo = FXLoader:Here(detail, "HaloImg")
    self._rarity = FXLoader:Here(detail, "RarityTxt")
    self._burst = FXLoader:Here(detail, "BurstImg")
    self._weapon = FXLoader:Here(detail, "WeaponImg")
    self._unknown = FXLoader:Here(detail, "UnknownTxt")
    self._name = FXLoader:Here(detail, "WeaponNameTxt")
    self._reward = FXLoader:Here(detail, "RewardTxt")
    self._mutation = FXLoader:Here(detail, "MutationImg.ValueTxt")
    self._size = FXLoader:Here(detail, "SizeImg.ValueTxt")
    self._claim = FXLoader:Here(detail, "ClaimBtn")
    self._label = FXLoader:Here(self._claim, "ButtonTxt")
    self._edge = FXLoader:Here(self._claim, "BottomEdgeImg")

    -- 领取时重新检查当前选中条目的资格。
    self:TrackConnection(self._claim.Activated:Connect(function()
        local id = self._selectedId
        local entry = self:GetUIState().entries[id]
        if entry and entry.status == "Claimable" then
            self:EmitUIAction("Claim", { weaponId = id })
        end
    end))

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

-- 以稳定武器 ID 克隆卡片，并随卡片释放选择连接。
-- @param weaponId string 武器配置 ID。
-- @return table 卡片节点、子节点引用和释放方法。
function CCollectionView:CreateRow(weaponId)
    local node = self.Template:Clone()
    node.Name = "Item_" .. weaponId
    node.Parent = self.List
    node.Visible = true

    local selectBtn = FXLoader:Here(node, "SelectBtn")
    local row = {
        node = node,
        name = FXLoader:Here(node, "ItemNameTxt"),
        icon = FXLoader:Here(node, "ItemIconImg"),
        unknown = FXLoader:Here(node, "UnknownTxt"),
        badge = FXLoader:Here(node, "BadgeImg"),
        gradient = FXLoader:Here(node, "Gradient"),
        border = FXLoader:Here(node, "UIStroke"),
    }

    -- 选中卡片不触发领取。
    local connection = selectBtn.Activated:Connect(function()
        self._selectedId = weaponId
        self:RefreshUI()
    end)
    row.release = self:TrackCleanup(function()
        connection:Disconnect()
        node:Destroy()
    end)

    return row
end

-- 详情与列表共用名称和剪影，切换时清除不可见记录。
-- @param row table 当前选中卡片。
-- @param entry table 当前武器的收集记录。
-- @param cashReward number 选中武器的一次性奖励。
function CCollectionView:RenderDetail(row, entry, cashReward)
    local status = entry.status
    local style = StatusStyles[status]
    local unlocked = status ~= "Locked"
    self._weapon.Image = row.icon.Image
    self._weapon.ImageColor3 = row.icon.ImageColor3
    self._weapon.Visible = row.icon.Visible
    self._unknown.Visible = row.unknown.Visible
    self._name.Text = row.name.Text
    self._rarity.Text = Text.Tr(TranslationTexts[row.rarity.Name])
    self._rarity.TextColor3 = row.rarity.Top
    self._detail.BackgroundColor3 = row.node.BackgroundColor3
    self._detailGradient.Enabled = unlocked
    self._halo.Visible = unlocked
    self._burst.Visible = unlocked
    self._burst.ImageColor3 = row.rarity.Top
    self._reward.Text = "+" .. self:FormatNumber(cashReward)
    self._mutation.Text = unlocked and entry.bestMutation and Text.TrSource(entry.bestMutation) or "—"
    self._size.Text = unlocked and entry.maxSizePercent and ("×" .. tostring(entry.maxSizePercent / 100)) or "—"
    self._claim.BackgroundColor3 = style.button
    self._claim.ImageTransparency = style.textureTransparency
    self._edge.BackgroundColor3 = style.edge
    self._label.TextColor3 = style.label
    self._label.Text = Text.Tr(TranslationTexts[status])
    self:SetButtonEnabled(self._claim, status == "Claimable")
end

-- 按首张卡片序号复用分区，各组只统计收集数，不参与奖励结算。
-- @param first number 首张卡片序号。
-- @return table 分组实例与进度控件。
function CCollectionView:GetGroup(first)
    local group = self._groups[first]
    if group then
        return group
    end
    local node = self._groupTemplate:Clone()
    node.Name = "Forge_" .. tostring(first)
    node.Parent = self.List
    node.Visible = true
    group = {
        node = node,
        level = FXLoader:Here(node, "LevelImg.LevelTxt"),
        percent = FXLoader:Here(node, "LevelImg.PercentTxt"),
        progress = FXLoader:Here(node, "ProgressBarImg.ProgressTxt"),
        fill = FXLoader:Here(node, "ProgressBarImg.ProgressFillImg"),
    }
    group.release = self:TrackCleanup(function()
        node:Destroy()
    end)
    self._groups[first] = group
    return group
end

-- 每组按实际数量换行，更新进度时保留滚动位置。
-- @param items table 按品质排列的武器配置。
-- @param entries table 按武器 ID 索引的收集记录。
function CCollectionView:LayoutGroups(items, entries)
    local kept = {}
    local top = 4
    local first = 1
    while first <= #items do
        local group = self:GetGroup(first)
        kept[first] = true
        local count = 0
        local total = math.min(GroupSize, #items - first + 1)
        for offset = 0, total - 1 do
            local id = items[first + offset].id
            if entries[id].status ~= "Locked" then
                count += 1
            end
            self.Rows[id].node.Position = UDim2.fromOffset(
                136 + (offset % Columns) * ColumnStep,
                top + 8 + math.floor(offset / Columns) * RowStep
            )
        end
        local height = 194 + (math.ceil(total / Columns) - 1) * RowStep
        group.node.Position = UDim2.fromOffset(4, top)
        group.node.Size = UDim2.fromOffset(736, height)
        local startLevel = items[first].forgeLevel
        local endLevel = items[first + total - 1].forgeLevel
        if not startLevel then
            group.level.Text = Text.Tr(TranslationTexts.Upcoming)
        elseif not endLevel then
            group.level.Text = Text.Tr(TranslationTexts.ForgePlus, { level = startLevel })
        elseif startLevel == endLevel then
            group.level.Text = Text.Tr(TranslationTexts.ForgeLevel, { level = startLevel })
        else
            group.level.Text = Text.Tr(TranslationTexts.ForgeRange, { first = startLevel, last = endLevel })
        end
        group.progress.Text = tostring(count) .. "/" .. tostring(total)
        group.percent.Text = tostring(math.floor(count * 100 / total)) .. "%"
        group.fill.Size = UDim2.fromScale(count / total, 1)
        group.fill.Visible = count > 0
        top += height + 12
        first += total
    end
    for groupStart, group in pairs(self._groups) do
        if not kept[groupStart] then
            group.release()
            self._groups[groupStart] = nil
        end
    end
    local canvasHeight = math.max(ViewportHeight, top - 8)
    if canvasHeight ~= self.CanvasHeight then
        self.List.CanvasSize = UDim2.fromOffset(CanvasWidth, canvasHeight)
        self.CanvasHeight = canvasHeight
    end
end

-- 刷新品质卡片、单件领取状态与收集进度。
-- @param state table 文件头定义的完整状态。
function CCollectionView:Render(state)
    local config = self:GetUIConfig()
    local kept = {}
    local collectedCount = 0
    local selected
    local firstClaimable
    local firstUnlocked

    for index, item in ipairs(config.items) do
        local status = state.entries[item.id].status
        local locked = status == "Locked"
        local row = self.Rows[item.id]

        if not row then
            row = self:CreateRow(item.id)
            self.Rows[item.id] = row
        end
        kept[item.id] = true
        if self._selectedId == item.id then
            selected = item
        end
        if status == "Claimable" and not firstClaimable then
            firstClaimable = item
        end
        if not locked and not firstUnlocked then
            firstUnlocked = item
        end

        row.badge.Visible = status == "Claimable"
        row.node.BackgroundColor3 = locked and Color3.new(0, 0, 0) or Color3.new(1, 1, 1)
        row.gradient.Enabled = not locked
        if row.rarity ~= item.rarity then
            row.rarity = item.rarity
            -- App 使用起止色，Roblox 使用原生色序列。
            if ColorSequence then
                row.gradient.Color = ColorSequence.new(item.rarity.Top, item.rarity.Bottom)
            else
                row.gradient.ColorStart = item.rarity.Top
                row.gradient.ColorEnd = item.rarity.Bottom
            end
        end

        local icon = item.icon or ""
        local iconColor = Color3.new(1, 1, 1)
        if locked then
            if item.lockedIcon and item.lockedIcon ~= "" then
                icon = item.lockedIcon
            else
                iconColor = Color3.fromRGB(90, 90, 90)
            end
        else
            collectedCount += 1
        end
        row.name.Text = locked and "???" or Text.TrSource(item.name)
        row.icon.Image = icon
        row.icon.ImageColor3 = iconColor
        row.icon.Visible = icon ~= ""
        row.unknown.Visible = icon == ""

    end

    selected = selected or firstClaimable or firstUnlocked or config.items[1]
    self._selectedId = selected and selected.id
    self._detail.Visible = selected ~= nil
    if selected then
        self:RenderDetail(self.Rows[selected.id], state.entries[selected.id], selected.cashReward)
    end

    for id, row in pairs(self.Rows) do
        if not kept[id] then
            row.release()
            self.Rows[id] = nil
        else
            local active = id == self._selectedId
            row.border.Color = active and Color3.fromRGB(255, 227, 38) or (row.gradient.Enabled and row.rarity.Top or Color3.new(0, 0, 0))
            row.border.Thickness = active and 4 or 2
        end
    end

    self:LayoutGroups(config.items, state.entries)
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
