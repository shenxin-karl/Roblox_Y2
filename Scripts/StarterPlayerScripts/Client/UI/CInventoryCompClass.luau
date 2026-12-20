-- 项目背包适配：配置、真实格号和操作协议在此接入。
local StarterGui = game:GetService("StarterGui")
local FX = _G.FX
local FXLoader = FX.Loader
FXLoader:RequireShared("Scripts.Framework.Client.Player.FCInventoryCompClass")
local Display = FXLoader:RequireFromParent(script, "CInventoryDisplay")
local Items = FXLoader:RequireShared("Scripts.Game.Configs.ItemConfig")
local SwordRules = FXLoader:RequireShared("Scripts.Game.Shared.SwordRules")
local GameUtility = FXLoader:RequireShared("Scripts.Game.Shared.GameUtility")
local Inventory = FX.Class("CInventoryCompClass", "FCInventoryCompClass")

local Text = FX.Text
local TranslationTexts = Text.Define("Y2InventoryCategories", {
    Ore = "Ore",
    SwordBlank = "Molds",
    ForgedSword = "Forged Swords",
    MutationStone = "Mutation Stones",
    SwordStats = "Lv. {level:int} · {mutation} · {size:int}%\n${income}/s",
    MoldStats = "{mutation} · Luck Lv. {level:int}",
    Stack = "{name} ×{count:int}",
})

--- 成品格与悬浮说明共用单把基础秒收益，等待属性复制完整后再计算。
--- @param tool Tool 已同步的成品剑。
--- @param mutationId string 成品剑的变异编号。
--- @return string? 不含玩家加成的格式化秒收益。
local function getSwordIncome(tool, mutationId)
    local quality = tool:GetAttribute("Quality")
    local level = tool:GetAttribute("WeaponLevel")
    local size = tool:GetAttribute("SizePercent")
    if quality and level and size then
        local income = SwordRules.GetIncome({
            Quality = quality, Level = level, SizePercent = size, MutationId = mutationId,
        })
        return GameUtility.NumberToText(income)
    end
    return nil
end

--- 悬停时读取当前道具的公开属性。
--- @param slot table 当前格的展示快照。
--- @return table 已翻译的名称、说明和图标。
local function describeSlot(slot)
    local tool = slot.token
    local display = Items.Display[tool:GetAttribute("FrameworkItemId")]
    local title = Text.TrSource(tool:GetAttribute("DisplayNameSource") or slot.name)
    if slot.count and slot.count > 1 then
        title = Text.Tr(TranslationTexts.Stack, {name = title, count = slot.count})
    end
    local description = if display and display.Desc then Text.TrSource(display.Desc) else ""
    local mutationId = tool:GetAttribute("MutationId")
    local mutation = mutationId and SwordRules.GetMutation(mutationId)
    if mutation and slot.income then
        description = Text.Tr(TranslationTexts.SwordStats, {
            level = tool:GetAttribute("WeaponLevel"), mutation = Text.TrSource(mutation.MutationName),
            size = tool:GetAttribute("SizePercent"), income = slot.income,
        })
    elseif mutation and slot.itemType == "SwordBlank" then
        local luck = tool:GetAttribute("blankLuckLevel")
        if luck then
            description = Text.Tr(TranslationTexts.MoldStats, {
                level = luck, mutation = Text.TrSource(mutation.MutationName),
            })
        end
    end
    return {Title = title, Description = description, Icon = slot.icon}
end

--- 将本项目的道具类型适配为通用页签规则。
--- @param itemType string ItemConfig 的道具类型，同时用作页签 ID。
--- @return table 对应的筛选页签配置。
local function createTypeTab(itemType)
    return {
        id = itemType,
        label = TranslationTexts[itemType],
        matches = function(slot)
            return slot.itemType == itemType
        end,
    }
end

local BackpackTabs = {
    createTypeTab("Ore"),
    createTypeTab("SwordBlank"),
    createTypeTab("ForgedSword"),
    createTypeTab("MutationStone"),
}

--- 两端使用相同的快捷栏和背包容量。
--- @param owner table 本地玩家对象。
function Inventory:Ctor(owner)
    local config = _G.Provider:GetInventoryConfig()
    Inventory.Super.Ctor(self, owner, config.ShortcutCapacity, config.BackpackCapacity)
    self._badgeConnections = {}
    self._useConnections = {}
end

--- @return string 项目的背包组件协作名称。
function Inventory:GetCompName()
    return "CInventoryComp"
end

--- 矿石显示来源矿区，剑胚沿用熔炼时记录的等级；木棍不占用库存格。
--- @param slots table 以真实格号为键的库存快照。
function Inventory:OnSlotsChanged(slots)
    local displaySlots = {}
    local seenTools = {}
    local usedBackpackSlots = 0
    local commonUI = self:GetOwner():RequireComponent("CCommonUICompClass")
    for grid, slot in pairs(slots) do
        local tool = slot.tool
        commonUI:LocalizeTool(tool)
        seenTools[tool] = true
        if not self._badgeConnections[tool] then
            self._badgeConnections[tool] = tool.AttributeChanged:Connect(function(attribute)
                if attribute == "FrameworkItemId" or attribute == "DisplayNameSource"
                    or attribute == "MutationId" or attribute == "BlankId"
                    or attribute == "WeaponLevel" or attribute == "Quality" or attribute == "SizePercent"
                    or attribute == "StoredMoney" or attribute == "blankLuckLevel"
                    or attribute == "WeaponId" or attribute == "Locked" then
                    self:_QueueRefresh()
                end
            end)
        end
        local itemId = tool:GetAttribute("FrameworkItemId")
        local item = itemId and Items.Data[itemId]
        if item and item.Type == "IncomeCard" and not self._useConnections[tool] then
            self._useConnections[tool] = tool.Activated:Connect(function()
                FX.Network:SendMsgToServer("C2S_ActivateTool", tool)
            end)
        end
        local mutationId = tool:GetAttribute("MutationId")
        local ore = item and item.Type == "Ore"
        local mineLevel = if ore then item.KVTable.LevelId
            elseif item and item.Type == "SwordBlank" then tool:GetAttribute("blankLuckLevel") else nil
        local mutation = if ore then _G.GameConfig.MiningRockData[item.KVTable.MutationGrade]
            else mutationId and SwordRules.GetMutation(mutationId)
        displaySlots[grid] = {
            token = slot.tool,
            name = tool:GetAttribute("DisplayNameSource") or slot.name,
            icon = slot.icon,
            mineLevel = mineLevel,
            income = if item and item.Type == "ForgedSword" and mutation then getSwordIncome(tool, mutationId) else nil,
            badgeIcon = if ore then mutation.OreIconId else mutation and mutation.IconId,
            count = slot.count,
            equipped = slot.equipped,
            itemType = item and item.Type,
        }
        local blankId = tool:GetAttribute("BlankId")
        if blankId and blankId == self._pendingSmeltFocus then
            self._pendingSmeltFocus = nil
            self._focusedSmeltId = blankId
            self._revealSmeltGrid = grid
        end
        displaySlots[grid].focused = blankId ~= nil and blankId == self._focusedSmeltId
        if grid > self._shortcutCapacity then
            usedBackpackSlots += 1
        end
    end
    for tool, connection in pairs(self._badgeConnections) do
        if not seenTools[tool] then
            connection:Disconnect()
            self._badgeConnections[tool] = nil
            local useConnection = self._useConnections[tool]
            if useConnection then
                useConnection:Disconnect()
                self._useConnections[tool] = nil
            end
        end
    end
    self._display:Render(displaySlots, usedBackpackSlots)
    if self._revealSmeltGrid then
        self._display:RevealReceivedGrid(self._revealSmeltGrid)
        self._revealSmeltGrid = nil
    end
    self:GetOwner():RequireComponent("CWeaponMutationCompClass"):OnInventoryChanged(slots)
    self:GetOwner():RequireComponent("COreFusionCompClass"):OnInventoryChanged(slots)
    self:GetOwner():RequireComponent("CSellWeaponsUICompClass"):OnInventoryChanged(slots)
    self:_TryRevealBackpackDrop()
end

--- 初始化背包和快捷栏，接管原生背包界面。
function Inventory:OnReady()
    if self._totalCapacity == 0 then
        return
    end
    local playerGui = FXLoader:Player("PlayerGui")
    local root = playerGui:WaitForChild("SvnHotbar", 5)
    if not root then
        warn("[Inventory] StarterGui.SvnHotbar is unavailable")
        return
    end
    self._rootNode = root
    self._display = Display.new(root, {
        shortcutCapacity = self._shortcutCapacity,
        backpackCapacity = self._backpackCapacity,
        backpackTabs = BackpackTabs,
        describeSlot = describeSlot,
    }, function(grid, expectedSlot)
        self:_SelectGrid(grid, expectedSlot.token)
    end, function(sourceGrid, targetGrid, expectedSlot, reveal)
        self:_SwapGrid(sourceGrid, targetGrid, expectedSlot.token, reveal)
    end)
    self:OnSlotsChanged({})
    self:StartInventorySync()
    self:WatchDataChanged(_G.PlayerDataConfig.SmeltDelivery, function(delivery)
        if delivery.BlankId then
            self._pendingSmeltFocus = delivery.BlankId
            self:_QueueRefresh()
        end
    end)
    self._nativeBackpackEnabled = StarterGui:GetCoreGuiEnabled(Enum.CoreGuiType.Backpack)
    StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
    self:Show()
end

--- 点击或按键选择快捷格时，由服务端装备或卸下道具。
--- @param grid number 真实格号。
--- @param expectedTool Tool 按下时看到的道具。
function Inventory:_SelectGrid(grid, expectedTool)
    local slot = self:GetSlot(grid)
    if not slot or slot.tool ~= expectedTool then
        return
    end
    self._focusedSmeltId = nil
    self:_QueueRefresh()
    if grid <= self._shortcutCapacity then
        FX.Network:SendMsgToServer("C2S_SelectInventoryGrid", grid, slot.tool)
    end
end

--- 拖拽从显示索引还原为真实格号，发送两端道具供服务端核对。
--- @param sourceGrid number 来源格。
--- @param targetGrid number 目标格。
--- @param expectedTool Tool 按下时看到的源道具。
--- @param reveal function? 确认目标道具已复制到本地后显示该道具。
function Inventory:_SwapGrid(sourceGrid, targetGrid, expectedTool, reveal)
    local source = self:GetSlot(sourceGrid)
    if not source or source.tool ~= expectedTool then
        return
    end
    local target = self:GetSlot(targetGrid)
    self._pendingBackpackDrop = nil
    if not reveal or target then
        FX.Network:SendMsgToServer("C2S_SwapInventoryGrid", sourceGrid, targetGrid, source.tool, target and target.tool)
        return
    end

    local pending = {
        sourceGrid = sourceGrid,
        targetGrid = targetGrid,
        itemId = source.tool:GetAttribute("FrameworkItemId"),
        reveal = reveal,
    }
    self._pendingBackpackDrop = pending
    -- RPC 与 Tool 复制可能先后到达，两端都确认后才切页。
    local ok, committed = pcall(FX.Network.InvokeServer, FX.Network, "C2S_SwapInventoryGrid",
        sourceGrid, targetGrid, source.tool, nil)
    if self._pendingBackpackDrop ~= pending then
        return
    end
    if not ok or not committed then
        self._pendingBackpackDrop = nil
        return
    end
    pending.committed = true
    self:_TryRevealBackpackDrop()
    if self._pendingBackpackDrop == pending then
        task.delay(5, function()
            if self._pendingBackpackDrop == pending then
                self._pendingBackpackDrop = nil
            end
        end)
    end
end

--- 目标 Tool 可能是服务端重建的；用已确认的换格和复制后的格子内容判断。
function Inventory:_TryRevealBackpackDrop()
    local pending = self._pendingBackpackDrop
    if not pending or not pending.committed or self:GetSlot(pending.sourceGrid) then
        return
    end
    local target = self:GetSlot(pending.targetGrid)
    if target and target.tool:GetAttribute("FrameworkItemId") == pending.itemId then
        self._pendingBackpackDrop = nil
        pending.reveal()
    end
end

--- 先停止展示和输入，再由基类解除数据监听。
function Inventory:Dtor()
    self._pendingBackpackDrop = nil
    for tool, connection in pairs(self._badgeConnections) do
        connection:Disconnect()
    end
    for tool, connection in pairs(self._useConnections) do
        connection:Disconnect()
    end
    if self._display then
        self:Hide()
        self._display:Destroy()
        StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, self._nativeBackpackEnabled)
    end
    Inventory.Super.Dtor(self)
end

return Inventory
