-- 矿石合成：生成界面负责选矿和结果，独立扫条只提交定格时间。
local CollectionService = game:GetService("CollectionService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local FX, FC = _G.FX, _G.FC
local Loader, Text = FX.Loader, FX.Text
local Settings = Loader:RequireShared("Scripts.Game.Shared.MiningSettings")
Loader:RequireFromParent(script, "Generated.COreFusionView")
local Comp = FX.Class("COreFusionCompClass", "COreFusionView")
local Items, Rocks, Ratings = _G.ItemConfig, _G.GameConfig.MiningRockData, _G.GameConfig.OreFusionData
local TranslationTexts = Text.Define("OreFusionGame", {
    Aim = 'Hit <font color="#92FF53">Green</font> for <font color="#FFDA49">Max Luck!</font>',
    Guaranteed = "Max mutation guaranteed!",
    Tap = "Confirm to stop the marker!",
    Confirm = "Confirm",
    Tier = "{mutation} · {multiplier}×",
    Failed = "Fusion failed. Check your ore, bag space and distance to the stall.",
    Timeout = "No response. Check your inventory before trying again.",
})

--- 按背包物品编号构建展示数据，结果不依赖背包同步顺序。
--- @param id number 矿石道具编号。
--- @param count number 持有数量。
--- @return table 选矿和结果共用的矿石。
local function makeOre(id, count)
    local data, display = Items.Data[id].KVTable, Items.Display[id]
    local grade = data.MutationGrade
    return {id = id, count = count, level = data.LevelId, grade = grade, image = display.IconId,
        name = Items.Display[Settings.OreItems[data.LevelId][1]].Name, mutation = Rocks[grade].OreMutationName,
        badge = Rocks[grade].OreIconId, multiplier = Rocks[grade].mutationMultiplier,
        eligible = grade < #Settings.OreItems[data.LevelId],
        color = Color3.fromHSV((grade - 1) / #Settings.OreItems[data.LevelId], 0.5, 1)}
end

--- 接收真实库存前使用空快照。
--- @param owner table 客户端玩家对象。
function Comp:Ctor(owner)
    Comp.Super.Ctor(self, owner)
    self._requestId = 0
    self.Config = {cost = Settings.FusionCost}
    self.State = {ores = {}, slots = {}}
end

--- 叠加同类堆栈，库存减少时仅撤回超出数量的预选。
--- @param slots table 按格号同步的背包。
function Comp:OnInventoryChanged(slots)
    local ores, counts = {}, {}
    for _, slot in pairs(slots) do
        local id = slot.tool:GetAttribute("FrameworkItemId")
        if Items.Data[id] and Items.Data[id].Type == "Ore" then
            counts[id] = (counts[id] or 0) + slot.count
        end
    end
    for id, count in pairs(counts) do
        local ore = makeOre(id, count)
        if ore.eligible then
            table.insert(ores, ore)
        end
    end
    table.sort(ores, function(a, b)
        return a.id < b.id
    end)
    self.State.ores = ores
    for i = 1, Settings.FusionCost do
        local id = self.State.slots[i]
        if id and (counts[id] or 0) > 0 then
            counts[id] -= 1
        else
            self.State.slots[i] = nil
        end
    end
    if self:GetRootNode().Enabled then
        self:RefreshUI()
    end
end

--- 依据当前评价或提示刷新独立扫条文案。
function Comp:RefreshTiming()
    local panel = self._timing.Tap.Panel
    local rock = Rocks[self._grade]
    panel.Rating.Text = if self._rating then Text.TrSource(Ratings[self._rating].Name)
        else Text.Tr(if self._guaranteed then TranslationTexts.Tap else TranslationTexts.Aim)
    panel.Luck.Visible = self._guaranteed
    panel.Luck.Text = Text.Tr(TranslationTexts.Guaranteed)
    panel.ConfirmBtn.Label.Text = Text.Tr(TranslationTexts.Confirm)
    panel.ConfirmBtn.Visible = self._rating == nil
    panel.MutationImg.Visible = rock.OreIconId ~= nil
    panel.MutationImg.Image = rock.OreIconId or ""
    panel.Tier.Text = Text.Tr(TranslationTexts.Tier, {
        mutation = Text.TrSource(rock.OreMutationName), multiplier = tostring(rock.mutationMultiplier),
    })
end

--- 只限制等待回执的时间，不限制玩家瞄准时间。
function Comp:WatchFusionReply()
    local requestId = self._pending
    local waiting = {}
    self._waiting = waiting
    task.delay(8, function()
        if self._waiting == waiting then
            self._waiting = nil
            FX.Network:SendMsgToServer("C2S_CancelFusion", requestId)
            self:Complete(nil, TranslationTexts.Timeout)
        end
    end)
end

--- 清理本轮指针和凭证，失败时保留仍有效的选矿。
--- @param result number? 服务端确认的成品编号。
--- @param failure table? 失败提示。
function Comp:Complete(result, failure)
    self._timing.Enabled = false
    self._pending, self._token, self._rating = nil, nil, nil
    if result then
        self.State.slots = {}
        self.State.before = makeOre(self._inputId, Settings.FusionCost)
        self.State.result = makeOre(result, Settings.FusionOutput)
    else
        self:GetOwner():RequireComponent("CCommonUICompClass"):ShowLocalizedTips(failure or TranslationTexts.Failed)
    end
    self._inputId = nil
    self:Show()
end

--- 确认时立即定格并显示本地评价，服务端只接收凭证和这一帧的时间。
function Comp:StopNeedle()
    if self._moving and self._frame >= self._start then
        self._moving = false
        self._rating = Settings.GetFusionRating(self._start, self._frame).Id
        self._confirmedAt = os.clock()
        self:RefreshTiming()
        self:WatchFusionReply()
        FX.Network:SendMsgToServer("C2S_FinishFusion", self._token, self._frame)
    end
end

--- 幸运事件为一次提升至少两档，按每档总权重归一化。
--- @param row table 评价配置。
--- @return number 跳档概率。
local function extraChance(row)
    local extra = row.PlusTwo + row.PlusThree
    return extra / (row.PlusOne + extra)
end

--- 绑定摊位、独立小游戏和服务器回执，界面重开不重复注册。
function Comp:OnReady()
    Comp.Super.OnReady(self)
    self:BindUIData()
    self:Hide()
    self._timing = Loader:PlayerGui("FusionTimingUI")
    local tap = self._timing.Tap
    local bar = tap.Panel.Bar
    local tier = tap.Panel.Tier
    --- 让变异角标跟随译文实际宽度。
    local function alignMutation()
        tap.Panel.MutationImg.Position = UDim2.new(0.5, -tier.TextBounds.X / 2 - 4, tier.Position.Y.Scale, 0)
    end
    self:TrackConnection(tier:GetPropertyChangedSignal("TextBounds"):Connect(alignMutation))
    alignMutation()
    local baseChance = extraChance(Ratings[1])
    -- 每个可见色段取内外半径的中点，左右共用相对普通档的幸运倍率。
    for i, row in ipairs(Ratings) do
        local zone = bar["Zone" .. i]
        zone.Size = UDim2.fromScale(row.Radius / 50, zone.Size.Y.Scale)
        local nextRow = Ratings[i + 1]
        local offset = if nextRow then (row.Radius + nextRow.Radius) / 200 * bar.Size.X.Scale else 0
        local luck = if baseChance > 0 then tostring(math.round(extraChance(row) / baseChance * 100) / 100) .. "×"
            else math.round(extraChance(row) * 100) .. "%"
        for side = 1, if nextRow then 2 else 1 do
            local index = if side == 1 then i else 2 * #Ratings - i
            local label = tap.Panel["Chance" .. index]
            label.Text = luck
            label.Position = UDim2.fromScale(0.5 + (if side == 1 then -offset else offset), label.Position.Y.Scale)
        end
    end
    local highlighted
    --- 按定格判定使用的同一帧高亮，左右同档只突出指针所在的一侧。
    local function showNeedle()
        local progress = Settings.GetFusionProgress(self._start, self._frame)
        bar.Needle.Position = UDim2.fromScale(progress, 0.5)
        local id = Settings.GetFusionRating(self._start, self._frame).Id
        local index = if progress < 0.5 then id else 2 * #Ratings - id
        if highlighted == index then
            return
        end
        highlighted = index
        for i = 1, 2 * #Ratings - 1 do
            local label = tap.Panel["Chance" .. i]
            label.Emphasis.Scale = if i == index then 1.09 else 1
            label.LuckImg.ImageTransparency = if i == index or i == #Ratings then 0 else 0.12
        end
    end
    local main = Loader:PlayerGui("Main")
    --- 原生提示跟随主界面显隐，摊位重新流入时同样生效。
    local function refreshPrompt()
        for _, prompt in ipairs(CollectionService:GetTagged("OreFusionPrompt")) do
            prompt.Enabled = main.Enabled
        end
    end
    self:TrackConnection(main:GetPropertyChangedSignal("Enabled"):Connect(refreshPrompt))
    self:TrackConnection(CollectionService:GetInstanceAddedSignal("OreFusionPrompt"):Connect(refreshPrompt))
    refreshPrompt()
    self:TrackConnection(ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
        if player.UserId == self:GetPlayerId() and prompt:HasTag("OreFusionPrompt") and not self._pending then
            self:Show()
        end
    end))
    self:TrackConnection(FC.Localization.Changed:Connect(function()
        if self._timing.Enabled then
            self:RefreshTiming()
        end
        self:RefreshUI()
    end))
    self:TrackConnection(tap.Panel.ConfirmBtn.Activated:Connect(function()
        self:StopNeedle()
    end))
    FX.Network:RegServerMsgCallback("S2C_FusionStarted", function(requestId, token, start)
        if not self._waiting or self._pending ~= requestId or self._token then
            return
        end
        self._waiting = nil
        if not token then
            self:Complete()
            return
        end
        self._token, self._start = token, start
        self._frame = math.max(start, workspace:GetServerTimeNow())
        self:Hide()
        self:RefreshTiming()
        showNeedle()
        self._timing.Enabled = true
        self._moving = true
        local connection
        connection = RunService.RenderStepped:Connect(function()
            if not self._moving then
                connection:Disconnect()
                return
            end
            self._frame = workspace:GetServerTimeNow()
            showNeedle()
        end)
    end)
    FX.Network:RegServerMsgCallback("S2C_FusionResult", function(token, rating, result)
        if not self._waiting or not token or token ~= self._token or self._moving then
            return
        end
        self._waiting = nil
        self._moving = false
        if not result then
            self:Complete()
            return
        end
        self._rating = rating
        self:RefreshTiming()
        local remaining = 0.24 - (os.clock() - self._confirmedAt)
        if remaining > 0 then
            task.wait(remaining)
        end
        for grade = self._grade + 1, Items.Data[result].KVTable.MutationGrade do
            if self._token ~= token then
                return
            end
            self._grade = grade
            self:RefreshTiming()
            task.wait(0.18)
        end
        if self._token == token then
            self:Complete(result)
        end
    end)
    self:TrackCleanup(function()
        self._waiting = nil
        self._moving, self._token, self._pending = false, nil, nil
        self._timing.Enabled = false
        FX.Network:UnRegServerMsgCallback("S2C_FusionStarted")
        FX.Network:UnRegServerMsgCallback("S2C_FusionResult")
    end)
end

--- 仅满槽后发起一轮，等待期间禁止重复提交。
--- @param action string 生成界面动作。
--- @param payload table 物品或槽位。
function Comp:OnUIAction(action, payload)
    if self._pending then
        return
    end
    local state = self.State
    if action == "Add" then
        state.slots[payload.slot] = payload.id
    elseif action == "Remove" then
        state.slots[payload.slot] = nil
    elseif action == "Close" then
        state.slots = {}
        self:Hide()
    elseif action == "Continue" then
        state.before = nil
        state.result = nil
    elseif action == "Fuse" then
        self._requestId += 1
        self._pending = self._requestId
        self._inputId = payload.id
        local data = Items.Data[payload.id].KVTable
        self._grade = data.MutationGrade
        self._guaranteed = self._grade + 1 == #Settings.OreItems[data.LevelId]
        for i = 1, 2 * #Ratings - 1 do
            self._timing.Tap.Panel["Chance" .. i].Visible = not self._guaranteed
        end
        self:WatchFusionReply()
        FX.Network:SendMsgToServer("C2S_StartFusion", payload.id, self._pending)
    end
    self:RefreshUI()
end

return Comp
