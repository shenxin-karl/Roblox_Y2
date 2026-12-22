-- 基地客户端处理槽位说明、本人解锁提示和锁图标。
local CollectionService = game:GetService("CollectionService")
local FX, FC = _G.FX, _G.FC
local FXLoader = FX.Loader
local Text = FX.Text
local GameUtility = FXLoader:RequireShared("Scripts.Game.Shared.GameUtility")
local SwordRules = FXLoader:RequireShared("Scripts.Game.Shared.SwordRules")
local WorkshopRules = FXLoader:RequireShared("Scripts.Game.Shared.UpgradeWorkshopRules")
local ForgeCelebration = FXLoader:Require(script.Parent.Parent, "UI.CForgeCelebration")
local Fields = _G.PlayerDataConfig
local Comp = FX.Class("CBaseCompClass", "FCPlayerCompClass")
local TranslationTexts = Text.Define("BaseInteraction", {
    UnlockSlot = "Unlock Sword Slot {slot:int}",
    UpgradeBase = "Upgrade Base",
    BaseInfo = "Base Info",
    SlotProgress = "{count:int} / {limit:int} Slots",
    Max = "MAX",
    Info = "Info",
    SafeSlotInfo = "Safe slot: Weapons placed here cannot be stolen by other players.",
})

--- 复用通用交互栏和框架数据订阅，支持流式加载及翻译刷新。
--- @param owner table 当前客户端玩家对象。
function Comp:Ctor(owner)
    Comp.Super.Ctor(self, owner)
    self._prompts = {}
    self._signs = {}
    self._playerGui = self:GetPlayerNode():WaitForChild("PlayerGui")
    self:TrackConnection(CollectionService:GetInstanceAddedSignal("BaseUpgradeSign"):Connect(function(sign)
        self:TrackSign(sign)
    end))
    self:TrackConnection(CollectionService:GetInstanceRemovedSignal("BaseUpgradeSign"):Connect(function(sign)
        self:RemoveSign(sign)
    end))
    for index, sign in ipairs(CollectionService:GetTagged("BaseUpgradeSign")) do
        self:TrackSign(sign)
    end
    self._slots = {}
    self._slotLocks = {}
    self._safeSlotPrompts = {}
    self._interactions = self:RequireComponent("CInteractionUI")
    self:TrackConnection(CollectionService:GetInstanceAddedSignal("BaseDisplaySlot"):Connect(function(slot)
        self:TrackSlot(slot)
    end))
    self:TrackConnection(CollectionService:GetInstanceRemovedSignal("BaseDisplaySlot"):Connect(function(slot)
        self:RemoveSlot(slot)
    end))
    for index, slot in ipairs(CollectionService:GetTagged("BaseDisplaySlot")) do
        self:TrackSlot(slot)
    end
    --- 接收晚复制的交互节点并立即更新本地显示。
    --- @param prompt ProximityPrompt 带基地解锁标记的新提示。
    self:TrackConnection(CollectionService:GetInstanceAddedSignal("BaseUpgradePrompt"):Connect(function(prompt)
        self._prompts[prompt] = true
        self:RefreshPrompt(prompt)
    end))
    --- 服务端释放基地或流出场景后不再保留提示引用。
    --- @param prompt ProximityPrompt 已移出当前客户端的提示。
    self:TrackConnection(CollectionService:GetInstanceRemovedSignal("BaseUpgradePrompt"):Connect(function(prompt)
        self._prompts[prompt] = nil
    end))
    for index, prompt in ipairs(CollectionService:GetTagged("BaseUpgradePrompt")) do
        self._prompts[prompt] = true
        self:RefreshPrompt(prompt)
    end
    --- 服务端确认解锁后刷新展示台并播放彩纸，首次加载已有进度时只刷新。
    --- @param data table 当前基地数据。
    --- @param previous table? 同步前的基地数据。
    self:WatchDataChanged(Fields.BaseData, function(data, previous)
        self:RefreshPrompts()
        self:RefreshSlots()
        if previous and data.UnlockedSlotCount > previous.UnlockedSlotCount then
            ForgeCelebration.Play()
        end
    end)
    --- 等待分配与分配成功共用同一套提示显隐规则。
    self:WatchDataChanged(Fields.BaseId, function()
        self:RefreshPrompts()
        self:RefreshSlots()
    end)
    --- 收款或消费后只更新本人牌子的购买状态。
    self:WatchDataChanged(Fields.Money, function()
        for sign in pairs(self._signs) do
            if sign:GetAttribute("OwnerUserId") == self:GetPlayerId() then
                self:RefreshSign(sign)
            end
        end
    end)
    --- 语言改变时只重译文案，不改变购买资格或服务器进度。
    self:TrackConnection(FC.Localization.Changed:Connect(function()
        self:RefreshPrompts()
        for sign in pairs(self._signs) do
            self:RefreshSign(sign)
        end
        for slot, prompt in pairs(self._safeSlotPrompts) do
            self._interactions:SetState(prompt, Text.Tr(TranslationTexts.Info), true, true)
        end
    end))
end

--- 返回客户端基地交互的稳定协作名。
--- @return string 组件名称。
function Comp:GetCompName()
    return "CBaseComp"
end

--- 升级牌按服务端进度展示价格，升级音效由槽位解锁同步触发。
--- @param sign Model 原子流送的升级牌。
function Comp:TrackSign(sign)
    if self._signs[sign] then
        return
    end
    -- SurfaceGui 放入 PlayerGui 后才能接收鼠标和触屏输入。
    local face = sign.Board.Face:Clone()
    face.Adornee = sign.Board
    face.Enabled = true
    local view = {Face = face}
    self._signs[sign] = view
    -- 查看本人基地不依赖下一槽位价格，满级后仍可打开。
    if sign:GetAttribute("OwnerUserId") == self:GetPlayerId() then
        local info = self:RequireComponent("CBaseInfoUICompClass")
        local screen = info:GetRootNode()
        local prompt = Instance.new("ProximityPrompt")
        prompt.Name = "BaseInfo"
        prompt.Style = Enum.ProximityPromptStyle.Default
        prompt.KeyboardKeyCode = Enum.KeyCode.E
        prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
        prompt.RequiresLineOfSight = false
        prompt.AutoLocalize = false
        prompt.Enabled = not screen.Enabled
        prompt.Triggered:Connect(function(player)
            if player == self:GetPlayerNode() and not screen.Enabled then
                info:Show()
            end
        end)
        -- 原生提示独立于交互栏，弹窗关闭后恢复。
        view.InfoChanged = screen:GetPropertyChangedSignal("Enabled"):Connect(function()
            prompt.Enabled = not screen.Enabled
        end)
        view.InfoPrompt = prompt
        prompt.Parent = sign.Board
    end
    view.Changed = sign.AttributeChanged:Connect(function()
        self:RefreshSign(sign)
    end)
    face.PriceBar:SetAttribute("UsesOwnClickSound", true)
    face.PriceBar.Activated:Connect(function()
        if view.SlotId and self._signs[sign] == view then
            FX.Network:SendMsgToServer("C2S_UpgradeBase", view.SlotId)
        end
    end)
    self:RefreshSign(sign)
    face.Parent = self._playerGui
end

--- 牌子流出或基地释放时停止监听。
--- @param sign Model 不再显示的升级牌。
function Comp:RemoveSign(sign)
    local view = self._signs[sign]
    if view then
        view.Changed:Disconnect()
        if view.InfoPrompt then
            view.InfoChanged:Disconnect()
            view.InfoPrompt:Destroy()
        end
        view.Face:Destroy()
        self._signs[sign] = nil
    end
end

--- 主人未满级时可点击灰色按钮，由服务端校验余额并提示所需金额。
--- @param sign Model 服务端克隆的升级牌。
function Comp:RefreshSign(sign)
    local rules = _G.GameConfig.CommonConfig
    local view = self._signs[sign]
    local face = view.Face
    if view.InfoPrompt then
        view.InfoPrompt.ActionText = Text.Tr(TranslationTexts.BaseInfo)
    end
    local slotId = sign:GetAttribute("NextSlot")
    face.Title.Text = Text.Tr(TranslationTexts.UpgradeBase)
    face.Slots.Text = Text.Tr(TranslationTexts.SlotProgress, {
        count = sign:GetAttribute("UnlockedSlotCount"),
        limit = rules.BaseSlotsPerFloor * rules.BaseMaxFloors,
    })
    local price = slotId and WorkshopRules.GetSlotUnlockPrice(slotId)
    local canClick = price ~= nil and sign:GetAttribute("OwnerUserId") == self:GetPlayerId()
    local canUpgrade = canClick and self:GetNumber(Fields.Money) >= price
    local button = face.PriceBar
    button.Price.Text = price and "$" .. GameUtility.NumberToText(price) or Text.Tr(TranslationTexts.Max)
    view.SlotId = canClick and slotId or nil
    sign.Alert.Face.Enabled = canUpgrade
    button.Interactable = canClick
    face.Active = canClick
    button.Shine.Enabled = canUpgrade
    button.BackgroundColor3 = canUpgrade and Color3.new(1, 1, 1) or Color3.fromRGB(132, 132, 132)
    for index, child in ipairs(button:GetChildren()) do
        if child.Name == "Stud" then
            child.Visible = canUpgrade
        end
    end
end

--- 仅显示本人所选未解锁展示台的价格，金额沿用钱包的 $ 格式。
--- @param prompt ProximityPrompt 服务端创建并标记的解锁交互。
function Comp:RefreshPrompt(prompt)
    local slotId = prompt:GetAttribute("SlotId")
    local data = self:GetTable(Fields.BaseData)
    local config = _G.GameConfig.BaseSlotData[slotId]
    prompt.Enabled = prompt:GetAttribute("OwnerUserId") == self:GetPlayerId()
        and self:GetNumber(Fields.BaseId) > 0 and config ~= nil
        and not data.UnlockedSlots[tostring(slotId)]
    if prompt.Enabled then
        prompt.AutoLocalize = false
        prompt.ActionText = Text.Tr(TranslationTexts.UnlockSlot, {slot = slotId})
        prompt.ObjectText = "$" .. GameUtility.NumberToText(WorkshopRules.GetSlotUnlockPrice(slotId))
    end
end

--- 玩家进度、分配结果或语言变化时刷新已登记提示，不扫描整个场景。
function Comp:RefreshPrompts()
    for prompt in pairs(self._prompts) do
        self:RefreshPrompt(prompt)
    end
end

--- 登记展示台，台面流入后补齐说明按钮和锁图标。
--- @param slot Model 服务端标记的展示台。
function Comp:TrackSlot(slot)
    if self._slots[slot] then
        return
    end
    self._slots[slot] = slot.DescendantAdded:Connect(function()
        self:RefreshSafeSlotPrompt(slot)
        self:RefreshSlot(slot)
    end)
    self:RefreshSafeSlotPrompt(slot)
    self:RefreshSlot(slot)
end

--- 在安全展台流送到客户端后登记说明；说明与该槽位的其他操作共同显示。
--- @param slot Model 服务端标记的基地槽位。
function Comp:RefreshSafeSlotPrompt(slot)
    local slotId = slot:GetAttribute("SlotId")
    if not SwordRules.IsSafeSlot(slotId) then
        return
    end
    local top = FXLoader:Find(slot, "StandardDisplay.DisplayTop")
    local baseId = slot:GetAttribute("BaseId")
    if not top or not baseId then
        return
    end
    local previous = self._safeSlotPrompts[slot]
    if previous then
        if previous.Parent == top then
            return
        end
        previous:Destroy()
    end

    local prompt = Instance.new("ProximityPrompt")
    prompt.Name = "SafeSlotInfo"
    prompt.MaxActivationDistance = 6
    prompt.RequiresLineOfSight = false
    prompt.AutoLocalize = false
    local targetId = string.format("SwordSlot:%d:%d", baseId, slotId)
    self._interactions:Register(prompt, targetId, "SafeSlotInfo", 40, Enum.KeyCode.F, function()
        self:RequireComponent("CCommonUICompClass"):ShowBottomNotice(TranslationTexts.SafeSlotInfo)
    end, Enum.KeyCode.ButtonY)
    self._interactions:SetState(prompt, Text.Tr(TranslationTexts.Info), true, true)
    self._safeSlotPrompts[slot] = prompt
    prompt.Parent = top
end

--- 仅在本人未解锁的展示台上方显示锁，图标独立于场景模型。
--- @param slot Model 待更新的展示台。
--- @param reset boolean? 移除或销毁时清除锁图标。
function Comp:RefreshSlot(slot, reset)
    local baseId = self:GetNumber(Fields.BaseId)
    local ownSlot = baseId > 0 and slot:GetAttribute("BaseId") == baseId
    local locked = not reset and ownSlot
        and not self:GetTable(Fields.BaseData).UnlockedSlots[tostring(slot:GetAttribute("SlotId"))]
    local top = locked and FXLoader:Find(slot, "StandardDisplay.DisplayTop")
    local lock = self._slotLocks[slot]
    if not top then
        if lock then
            self._slotLocks[slot] = nil
            lock:Destroy()
        end
        return
    end
    if not lock then
        lock = Instance.new("BillboardGui")
        lock.Name = "SlotLock"
        lock.Size = UDim2.fromScale(2, 2)
        lock.MaxDistance = 80
        lock.ResetOnSpawn = false
        local icon = Instance.new("TextLabel")
        icon.Name = "Icon"
        icon.AutoLocalize = false
        icon.BackgroundTransparency = 1
        icon.Size = UDim2.fromScale(1, 1)
        icon.TextScaled = true
        icon.Text = "🔒"
        icon.Parent = lock
        self._slotLocks[slot] = lock
    end
    lock.Adornee = top
    lock.StudsOffsetWorldSpace = Vector3.new(0, top.Size.Y / 2 + 1.6, 0)
    lock.Parent = self._playerGui
end

--- 玩家基地或解锁进度同步后刷新锁图标，不扫描整个场景。
function Comp:RefreshSlots()
    for slot in pairs(self._slots) do
        self:RefreshSlot(slot)
    end
end

--- 展示台流出或移除时释放说明按钮、监听和锁图标。
--- @param slot Model 不再跟踪的展示台。
function Comp:RemoveSlot(slot)
    local prompt = self._safeSlotPrompts[slot]
    if prompt then
        self._safeSlotPrompts[slot] = nil
        prompt:Destroy()
    end
    local connection = self._slots[slot]
    if connection then
        connection:Disconnect()
        self._slots[slot] = nil
        self:RefreshSlot(slot, true)
    end
end

--- 组件销毁时恢复展示台显示，不影响其他玩家看到的场景。
function Comp:Dtor()
    for sign in pairs(self._signs) do
        self:RemoveSign(sign)
    end
    for slot in pairs(self._slots) do
        self:RemoveSlot(slot)
    end
    Comp.Super.Dtor(self)
end

return Comp
