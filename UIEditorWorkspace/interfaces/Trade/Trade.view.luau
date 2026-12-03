--[[
接入契约
  在 Generated 外继承 CTradeView，仅挂载业务子类。OnReady 先调用父方法，
  再准备 State、调用 BindUIData 并 Show。之后每次替换或更新 State 时调用 RefreshUI。
  无 Config。首次刷新可用 {players = {}, listVisible = false}。
  State.players 是按显示顺序排列的数组（可空），每个条目需要唯一的正整数
  userId 和 displayName 字符串。avatarImage（可选 Roblox 图片 URI）缺省时按
  userId 请求 Roblox 头像，canTrade（可选布尔）缺省允许操作。
  State.listVisible 缺省为 false。主界面入口调用 SetListVisible(true) 打开，
  关闭按钮仅关闭列表。列表滚动位置会跨数据刷新及关闭保留。
  必须覆写 OnUIAction("RequestTrade", {userId = number})。接入负责资格、请求与防重。
]]
local FX = _G.FX
local FXLoader = FX.Loader
local View = FX.Class("CTradeView", "CUIView")

View.ScreenGuiName = "TradeGui"
-- 玩家列表由主界面入口独立显隐。
View.OpenAnimation = false

local RowHeight = 60
local RowSpacing = 8

--- 绑定设计节点以及固定按钮。
function View:OnReady()
    local root = FXLoader:PlayerGui("TradeGui")
    self._list = FXLoader:Here(root, "TradePlayerList")
    self._scroll = FXLoader:Here(self._list, "PopupPanelImg.Players")
    self._empty = FXLoader:Here(self._list, "PopupPanelImg.EmptyTxt")
    self._template = FXLoader:Here(root, "Templates.PlayerRowTemplate")
    self._rows = {}
    self._canvasHeight = 0

    local close = FXLoader:Here(self._list, "TitleBox.CloseSurfaceImg.CloseBtn")
    self:TrackConnection(close.Activated:Connect(function()
        self:SetListVisible(false)
    end))
end

--- 主界面入口和关闭按钮调用此方法。
--- @param visible boolean 是否显示玩家列表。
function View:SetListVisible(visible)
    self:GetUIState().listVisible = visible
    self._list.Visible = visible
end

--- 为当前玩家创建一行，后续刷新复用同一个节点和连接。
--- @param userId number Roblox 玩家 UserId。
--- @return table 列表行节点及其显示控件。
function View:_CreateRow(userId)
    local root = self._template:Clone()
    local row = {
        root = root,
        avatar = FXLoader:Here(root, "Avatar"),
        name = FXLoader:Here(root, "PlayerName"),
        button = FXLoader:Here(root, "TradeButton"),
        buttonText = FXLoader:Here(root, "TradeButton.ButtonTxt"),
    }
    row.button.Activated:Connect(function()
        if row.canTrade then
            self:EmitUIAction("RequestTrade", {userId = userId})
        end
    end)

    root.Name = "Player" .. tostring(userId)
    root.Parent = self._scroll
    root.Visible = true
    return row
end

--- 同步有序玩家列表，保留现有滚动位置。
--- @param state table 当前展示数据，字段见文件头。
function View:Render(state)
    local present = {}
    for index, player in ipairs(state.players) do
        local userId = player.userId
        local row = self._rows[userId]
        if not row then
            row = self:_CreateRow(userId)
            self._rows[userId] = row
        end
        present[userId] = true
        row.root.LayoutOrder = index
        row.name.Text = player.displayName
        row.avatar.Image = player.avatarImage or ("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150"):format(userId)
        row.canTrade = player.canTrade ~= false
        self:SetButtonEnabled(row.button, row.canTrade)
        row.buttonText.TextTransparency = if row.canTrade then 0 else 0.5
    end
    for userId, row in pairs(self._rows) do
        if not present[userId] then
            row.root:Destroy()
            self._rows[userId] = nil
        end
    end

    local count = #state.players
    local height = count * RowHeight + math.max(0, count - 1) * RowSpacing
    if self._canvasHeight ~= height then
        self._scroll.CanvasSize = UDim2.fromOffset(0, height)
        self._canvasHeight = height
    end
    self._empty.Visible = count == 0
    self._list.Visible = state.listVisible == true
end

--- 析构时清理克隆行，Destroy 会断开行内按钮连接。
function View:Dtor()
    if self._rows then
        for _, row in pairs(self._rows) do
            row.root:Destroy()
        end
        self._rows = nil
    end
    View.Super.Dtor(self)
end

--- 由业务子类处理动作。
--- @param action string 展示动作。
--- @param payload table 该动作使用的稳定业务标识。
function View:OnUIAction(action, payload)
    error("Trade integration must implement OnUIAction")
end

return View
