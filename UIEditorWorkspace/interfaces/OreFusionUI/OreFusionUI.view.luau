--[[
矿石合成展示契约
  OnReady 前提供 Config = { cost = 3 }，cost 为正整数，生命周期内固定。最小 State = { ores = {}, slots = {} }。加载中或空包传空表。
  ores 为仅含矿石的有序数组，按等级和变异合并，每种一个唯一数字 id。
  Ore = { id:number, grade:number 变异档位, mutation:string 变异名称原文, multiplier:number 收益倍率, level:number, name:string 完整矿石名称原文, badge:string? 变异角标, image:string? 资源地址,
          color:Color3 强调色, count:number 总件数含预选, eligible:boolean 可选 }。
  slots 为 1..cost 到矿石 id 的稀疏表，非空项必须相同且库存充足。成功同时传 before 和 result，结构同 Ore。
  Generated 外只挂载子类，玩家创建前加载。Ctor 先调父方法再提供 Config 和 State。
  OnReady 先父方法，再 BindUIData、Show。订阅一次，状态变化及语言切换时 RefreshUI。
  必须覆写 OnUIAction(action, payload)，不调父方法，无返回值。
  Add {id, slot} 预选，Remove {slot} 撤回，Close {} 清空预选并 Hide。
  Fuse {id} 仅满槽时发送。服务端校验同级同变异、数量和上限，防重复并原子扣发。
  失败同步库存及有效预选，成功清槽并传权威 result。Continue {} 清空 before 和 result 返回。
  结果优先显示。重开 Show 刷新，订阅由 TrackConnection 托管，销毁沿用父 Dtor。
]]
local FX = _G.FX
local FXLoader = FX.Loader
local Text = FXLoader:RequireShared("Scripts.Framework.Shared.Core.FXText")
local TranslationTexts = Text.Define("OreFusion", {
    Level = "Lv. {level:int}",
    BeforeTier = "Before · Tier {tier:int}",
    AfterTier = "After · Tier {tier:int}",
    OneTier = "+1 Tier",
    MoreTiers = "+{count:int} Tiers",
})
local View = FX.Class("COreFusionView", "CUIView")
View.ScreenGuiName = "OreFusionUI"
View.BaseViewTranslationTexts = TranslationTexts

-- 绑定固定窗口和槽位。
function View:OnReady()
    local root = FXLoader:PlayerGui("OreFusionUI")
    self._root = root
    self._main = FXLoader:Here(root, "FusionBox")
    self._result = FXLoader:Here(root, "ResultBox")
    self._bag = FXLoader:Here(self._main, "PopupPanelImg.BagList")
    self._side = FXLoader:Here(self._main, "PopupPanelImg.SlotsImg")
    self._template = FXLoader:Here(root, "Templates.CellBox")
    self._cells = {}
    self._slots = {}
    local cost = self:GetUIConfig().cost
    local scale = math.min(1, 3 / cost)
    for i = 1, math.max(3, cost) do
        local slot
        if i <= 3 then
            slot = FXLoader:Here(self._side, "Slot" .. i .. "Btn")
        else
            slot = self._slots[1]:Clone()
            slot.Name = "Slot" .. i .. "Btn"
            slot.Parent = self._side
        end
        slot.Visible = i <= cost
        if i > cost then
            continue
        end
        slot.MaterialScale.Scale = scale
        slot.Position = UDim2.fromOffset(math.round(181 + ((i - (cost + 1) / 2) * 114 - 51) * scale), math.round(200 - 51 * scale))
        self._slots[i] = slot
        self:TrackConnection(slot.Activated:Connect(function()
            if self:GetUIState().slots[i] then
                self:EmitUIAction("Remove", { slot = i })
            end
        end))
    end
    self:TrackConnection(self._side.ConfirmBtn.Activated:Connect(function()
        local slots = self:GetUIState().slots
        for i = 1, cost do
            if not slots[i] or slots[i] ~= slots[1] then
                return
            end
        end
        self:EmitUIAction("Fuse", { id = slots[1] })
    end))
    self:TrackConnection(self._main.TitleBox.CloseSurfaceImg.CloseBtn.Activated:Connect(function()
        self:EmitUIAction("Close", {})
    end))
    for _, button in ipairs({ self._result.TitleBox.CloseSurfaceImg.CloseBtn, self._result.PopupPanelImg.ConfirmBtn }) do
        self:TrackConnection(button.Activated:Connect(function()
            self:EmitUIAction("Continue", {})
        end))
    end
end

-- 重开时按最新数据展示。
function View:OnShow()
    self:RefreshUI()
end

-- 每种矿石绑定一次，点击补首个空位，拖动只认落点。
-- @param id number 矿石标识
-- @return table 克隆和释放方法
function View:_CreateCell(id)
    local cell = self._template:Clone()
    cell.Name = "Ore" .. id
    cell.Parent = self._bag
    cell.Visible = true
    local button = cell.OreBtn
    local detector = button.UIDragDetector
    -- 游戏端只接收拖动事件，原格固定在滚动列表中。
    if game then
        detector.ResponseStyle = Enum.UIDragDetectorResponseStyle.CustomOffset
    end
    local origin = button.Position
    local row = { cell = cell }
    local connections = {}
    -- 点击补首个空位，拖动由落点决定。
    local function addFirst()
        if row.dragging or not row.enabled then
            return
        end
        for i = 1, #self._slots do
            if not self:GetUIState().slots[i] then
                self:EmitUIAction("Add", { id = id, slot = i })
                return
            end
        end
    end
    local dragStart
    connections[1] = button.Activated:Connect(function()
        if not game then
            addFirst()
        end
    end)
    local preview
    -- 预览使用整张卡片，脱离背包裁剪，保留角标和文字的相对层级。
    connections[2] = detector.DragStart:Connect(function(point)
        dragStart = point
        row.dragging = true
        preview = button:Clone()
        preview.Name = "DragPreviewBtn"
        preview.UIDragDetector:Destroy()
        self:SetButtonEnabled(preview, false)
        preview.AnchorPoint = Vector2.new(0.5, 0.5)
        preview.ZIndex = 25
        for _, child in ipairs(preview:GetChildren()) do
            if child:IsA("ImageLabel") or child:IsA("TextLabel") then
                child.ZIndex += preview.ZIndex
            end
        end
        preview.Visible = false
        preview.Parent = self._main
    end)
    -- UIEditor 仅支持默认偏移，移动时同步还原原格位置。
    connections[3] = detector.DragContinue:Connect(function(point)
        if game then
            point -= game:GetService("GuiService"):GetGuiInset()
            local size = self._main.AbsoluteSize
            local start = self._main.AbsolutePosition
            preview.Position = UDim2.fromScale((point.X - start.X) / size.X, (point.Y - start.Y) / size.Y)
        else
            button.Position = origin
            preview.Position = UDim2.fromOffset(math.round(point.X), math.round(point.Y))
        end
        preview.Visible = true
    end)
    -- 松手、取消或库存移除时清理预览。
    local function clearPreview()
        if preview then
            preview:Destroy()
            preview = nil
        end
        row.dragging = false
    end
    connections[4] = detector.DragEnd:Connect(function(point)
        clearPreview()
        button.Position = origin
        if not row.enabled then
            return
        end
        if game then
            if (point - dragStart).Magnitude <= 7 then
                addFirst()
                return
            end
            point -= game:GetService("GuiService"):GetGuiInset()
        end
        for _, hit in ipairs(self._root.Parent:GetGuiObjectsAtPosition(point.X, point.Y)) do
            for i, slot in ipairs(self._slots) do
                if hit == slot and not self:GetUIState().slots[i] then
                    self:EmitUIAction("Add", { id = id, slot = i })
                    return
                end
            end
        end
    end)
    row.release = self:TrackCleanup(function()
        clearPreview()
        for _, connection in ipairs(connections) do
            connection:Disconnect()
        end
        cell:Destroy()
    end)
    return row
end

-- 统一刷新矿石图标、名称和等级。
-- @param panel GuiObject 矿石容器
-- @param ore table 见 Ore
-- @param reward boolean 是否显示完整奖励名称
local function renderOre(panel, ore, reward)
    panel.OreImg.Image = ore.image or "rbxassetid://86795093617566"
    panel.OreImg.Visible = true
    panel.BadgeImg.Visible = ore.badge ~= nil
    panel.BadgeImg.Image = ore.badge or ""
    if reward then
        panel.NameTxt.Text = Text.TrSource(ore.name) .. (if ore.count > 1 then " ×" .. ore.count else "")
        panel.AfterMutationTxt.Text = Text.TrSource(ore.mutation)
        panel.AfterMutationTxt.TextColor3 = ore.color
        panel.AfterMultiplierTxt.Text = tostring(math.round(ore.multiplier * 100)) .. "%"
    else
        panel.MultiplierTxt.Text = tostring(math.round(ore.multiplier * 100)) .. "%"
    end
    panel.LevelTxt.Text = Text.Tr(TranslationTexts.Level, { level = ore.level })
end

-- 更新预选和列表，保留滚动位置。
-- @param state table 见文件头
function View:Render(state)
    self._main.Visible = state.result == nil
    self._result.Visible = state.result ~= nil
    if state.result then
        local panel = self._result.PopupPanelImg
        local before = state.before
        local gain = state.result.grade - before.grade
        panel.BeforeTxt.Text = Text.Tr(TranslationTexts.BeforeTier, { tier = before.grade })
        panel.AfterTxt.Text = Text.Tr(TranslationTexts.AfterTier, { tier = state.result.grade })
        panel.TierGainTxt.Text = if gain == 1 then Text.Tr(TranslationTexts.OneTier)
            else Text.Tr(TranslationTexts.MoreTiers, { count = gain })
        panel.BeforeOreImg.Visible = true
        panel.BeforeOreImg.Image = before.image or "rbxassetid://86795093617566"
        panel.BeforeBadgeImg.Visible = before.badge ~= nil
        panel.BeforeBadgeImg.Image = before.badge or ""
        panel.BeforeMutationTxt.Text = Text.TrSource(before.mutation)
        panel.BeforeMutationTxt.TextColor3 = before.color
        panel.BeforeMultiplierTxt.Text = tostring(math.round(before.multiplier * 100)) .. "%"
        renderOre(panel, state.result, true)
    end
    local byId = {}
    local cost = #self._slots
    local selected
    local count = 0
    for i = 1, cost do
        if state.slots[i] then
            selected = state.slots[i]
            count += 1
        end
    end
    for index, ore in ipairs(state.ores) do
        local id = ore.id
        byId[id] = ore
        local row = self._cells[id] or self:_CreateCell(id)
        self._cells[id] = row
        row.cell.LayoutOrder = index
        row.cell.Visible = not selected or selected == id
        local button = row.cell.OreBtn
        local left = ore.count - (if selected == id then count else 0)
        row.enabled = ore.eligible and left > 0 and count < cost and (not selected or selected == id)
        self:SetButtonEnabled(button, row.enabled)
        button.UIDragDetector.Enabled = row.enabled
        renderOre(button, ore, false)
        button.AmountTxt.Text = "×" .. left
        button.UIStroke.Color = ore.color
        button.OreImg.ImageTransparency = if row.enabled then 0 else 0.58
    end
    for id, row in pairs(self._cells) do
        if not byId[id] then
            row.release()
            self._cells[id] = nil
        end
    end
    local height = if selected then 90 else math.ceil(#state.ores / 4) * 96
    if selected and not self._filtered then
        self._scroll = self._bag.CanvasPosition
        self._bag.CanvasPosition = Vector2.new(0, 0)
    end
    if self._height ~= height then
        self._bag.CanvasSize = UDim2.fromOffset(0, height)
        self._height = height
    end
    if not selected and self._filtered then
        self._bag.CanvasPosition = self._scroll
    end
    self._filtered = selected ~= nil
    for i, slot in ipairs(self._slots) do
        local ore = byId[state.slots[i]]
        slot.PlusTxt.Visible = not ore
        slot.RemoveTxt.Visible = ore ~= nil
        slot.OreImg.Visible = ore ~= nil
        slot.BadgeImg.Visible = false
        slot.LevelTxt.Visible = ore ~= nil
        slot.MultiplierTxt.Visible = ore ~= nil
        if ore then
            renderOre(slot, ore, false)
        end
    end
    self._side.UndoTxt.Visible = count > 0
    self._side.CountTxt.Text = count .. " / " .. cost
    self:SetButtonEnabled(self._side.ConfirmBtn, count == cost)
    self._side.ConfirmBtn.BackgroundColor3 = if count == cost then Color3.fromRGB(103, 237, 20) else Color3.fromRGB(99, 128, 121)
    self._side.ConfirmBtn.BottomEdgeImg.BackgroundColor3 = if count == cost then Color3.fromRGB(34, 90, 7) else Color3.fromRGB(38, 62, 54)
end

return View