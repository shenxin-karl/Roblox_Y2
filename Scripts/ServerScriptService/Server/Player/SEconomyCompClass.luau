-- 武器出售、离线领取与同服矿石赠送；物品和货币只经公开接口与奖励事务提交。
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local FX = _G.FX
local Fields = _G.PlayerDataConfig
local Rules = FX.Loader:RequireShared("Scripts.Game.Shared.SwordRules")
local Welfare = FX.Loader:RequireShared("Scripts.Game.Shared.WelfareRules")
local Utility = FX.Loader:RequireShared("Scripts.Game.Shared.GameUtility")
local Config = _G.GameConfig.CommonConfig
local Text = FX.Text
local TranslationTexts = Text.Define("WeaponEconomy", {
    Sold = "Sale complete! You received ${value}.",
    Offline = "Claimed ${value} offline income.",
    GiftSent = "Ore sent to {name}.",
    PaidGiftSent = "Ore sent to {name} for {value} diamonds.",
    GiftReceived = "Received ore from {name}.",
    GiftRequested = "Gift request sent to {name}. Waiting for their reply.",
    GiftBusy = "A gift request is already pending. Please wait for it to finish.",
    GiftDeclined = "{name} declined your gift.",
    GiftExpired = "The gift request expired.",
    GiftUnavailable = "This gift request is no longer available.",
    GiftItemChanged = "The ore offered for this gift is no longer available.",
    GiftBackpackFull = "The recipient's backpack is full. The ore was not transferred.",
    GiftCostChanged = "The gift cost changed. Please confirm the new cost.",
    GiftInsufficientDiamonds = "You need {value} diamonds to send this gift.",
    GiftFailed = "Couldn't complete the gift. Please try again.",
    Failed = "Action failed. Check your equipped item, distance and backpack space.",
})
local Comp = FX.Class("SEconomyCompClass", "FSPlayerCompClass")

--- 返回协议管理器使用的协作名。
--- @return string 经济组件名。
function Comp:GetCompName()
    return "SEconomyComp"
end

--- 登录后启用交互，所有待确认赠送仅属于当前在线会话。
function Comp:OnPlayerLogin()
    self._active, self._lastRequest = true, -math.huge
end

--- 所有经济请求共用短节流，离服或旧会话不能继续处理。
--- @return boolean 本次请求是否可处理。
function Comp:CanRequest()
    if not self._active or os.clock() - self._lastRequest < 0.4 then
        return false
    end
    self._lastRequest = os.clock()
    return true
end

--- 只在黄色摊位范围内受理，按武器实例核对报价后一次性扣物和入账。
--- @param quotes any 永久武器编号到报价的映射，格号和结算金额由服务端确定。
--- @return boolean 是否整批成交。
function Comp:Sell(quotes)
    if not self:CanRequest() or type(quotes) ~= "table" then
        return false
    end
    local prompt = CollectionService:GetTagged("WeaponSellPrompt")[1]
    local character = self:GetPlayerNode().Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if not prompt or not humanoid or humanoid.Health <= 0 or not humanoid.RootPart
        or (humanoid.RootPart.Position - prompt.Parent.Position).Magnitude > prompt.MaxActivationDistance then
        return false
    end
    local grids = self:RequireComponent("FSInventoryComp"):GetBackpackWeaponGrids()
    local items = self:GetTable(Fields.Inventory)
    local paidMultiplier = self:RequireComponent("SSlotSwordComp"):GetPaidMultiplier()
    local total = 0
    for id, quote in pairs(quotes) do
        local key = grids[id]
        local item = key and items[key]
        if not item or type(quote) ~= "table"
            or item.itemId ~= Rules.ItemId or item.stackCount ~= 1 or not Rules.IsValid(item.extraData)
            or item.extraData.WeaponId ~= id or item.extraData.Locked
            or item.extraData.Level ~= quote.level or item.extraData.blankLuckLevel ~= quote.luck then
            return false
        end
        local price = Rules.GetSellPrice(item.extraData, paidMultiplier)
        if price ~= quote.price then
            return false
        end
        total += price
        items[key] = nil
    end
    if total <= 0 or total >= math.huge then
        return false
    end
    local success = self:GetPlayerObject():RunDataTransaction(function()
        return self:SetTable(Fields.Inventory, items)
            and self:RequireComponent("FSRewardComp"):AddRewards({{Type = "Money", Currency = "Money", Count = total}})
    end)
    if success then
        self:GetPlayerObject():ShowLocalizedTips(TranslationTexts.Sold, {value = Utility.NumberToText(total)})
    end
    return success
end

--- 清空已领取的收益，保留下一段离线使用的时间戳和秒收益。
--- @param data table 当前离线收益副本。
--- @return boolean 是否已写入玩家数据。
function Comp:ClearOfflineIncome(data)
    data.Pending = 0
    data.PendingActualSeconds, data.PendingEarnedSeconds = nil, nil
    return self:SetTable(Fields.OfflineIncome, data)
end

--- 金币入账与待领额清零在一个玩家事务中完成；重试不会重复领取。
--- @param boosted boolean 是否消耗钻石按配置倍率领取金币。
--- @return boolean 是否成功扣费并领取本次收益。
--- @return boolean? 是否因钻石不足被拒绝；其他失败不设置此标记。
function Comp:ClaimOffline(boosted)
    if not self:CanRequest() then
        return false
    end
    local data = self:GetTable(Fields.OfflineIncome)
    local amount = data.Pending
    if amount <= 0 then
        return false
    end
    local costs = {}
    if boosted then
        local diamondCost = Config.OfflineDoubleClaimDiamondCost
        if diamondCost > 0 then
            if self:GetNumber(Fields.Diamonds) < diamondCost then
                return false, true
            end
            costs = {{Type = "Money", Currency = "Diamonds", Count = diamondCost}}
        end
        amount *= Config.OfflineClaimMultiplier
    end
    local success = self:GetPlayerObject():RunDiamondTransaction("ContextualPurchase", "OfflineBoost", function()
        return self:ClearOfflineIncome(data)
            and self:RequireComponent("FSRewardComp"):ExchangeRewards(costs,
                {{Type = "Money", Currency = "Money", Count = amount}})
    end)
    if success then
        self:GetPlayerObject():ShowLocalizedTips(TranslationTexts.Offline, {value = Utility.NumberToText(amount)})
    end
    return success
end

--- 只允许当前服务器中仍绑定原玩家对象的在线会话参与赠送。
--- @return boolean 当前玩家是否可以参与赠送。
function Comp:IsGiftOnline()
    local node = self:GetPlayerNode()
    return self._active and node ~= nil and node.Parent == Players
        and Players:GetPlayerByUserId(node.UserId) == node
        and _G.SPlayerObjectManager:GetPlayerObject(node.UserId) == self:GetPlayerObject()
end

--- 核对赠送方确认过的价格，记录背包格和矿石编号并等待接收方确认。
--- @param targetId any 客户端选择的接收者 UserId。
--- @param expected any 赠送方确认的矿石编号和价格，仅用于检测变化。
function Comp:OfferGift(targetId, expected)
    if not self:CanRequest() or type(targetId) ~= "number" or targetId % 1 ~= 0 or targetId == self:GetPlayerId() then
        return
    end
    local player = _G.SPlayerObjectManager:GetPlayerObject(targetId)
    local other = player and player:GetComponent("SEconomyComp")
    local inventory = self:RequireComponent("FSInventoryComp")
    local grid = inventory:GetEquippedGrid()
    local items = self:GetTableView(Fields.Inventory)
    local item = grid and items[tostring(grid)]
    local senderPlayer = self:GetPlayerObject()
    if not other or not self:IsGiftOnline() or not other:IsGiftOnline() then
        senderPlayer:ShowLocalizedTips(TranslationTexts.GiftUnavailable)
        return
    end
    if not item or not Welfare.GetGiftOre(item.itemId) or item.stackCount < 1 then
        senderPlayer:ShowLocalizedTips(TranslationTexts.Failed)
        return
    end
    if type(expected) ~= "table" or expected.oreItemId ~= item.itemId then
        senderPlayer:ShowLocalizedTips(TranslationTexts.GiftItemChanged)
        return
    end
    if self._outgoing or self._offer or other._outgoing or other._offer then
        senderPlayer:ShowLocalizedTips(TranslationTexts.GiftBusy)
        return
    end
    local cost = Welfare.GetGiftCost(self:GetTableView(Fields.WelfareTasks), Welfare.GetDay(os.time()))
    if expected.cost ~= cost then
        senderPlayer:ShowLocalizedTips(TranslationTexts.GiftCostChanged)
        return
    end
    if self:GetNumber(Fields.Diamonds) < cost then
        senderPlayer:ShowLocalizedTips(TranslationTexts.GiftInsufficientDiamonds, {value = Utility.NumberToText(cost)})
        return
    end
    local offer = {Token = HttpService:GenerateGUID(false), Sender = self, Receiver = other, Grid = grid,
        OreItemId = item.itemId,
        Cost = cost, Expires = os.clock() + 30}
    self._outgoing, other._offer = offer, offer
    offer.Timeout = FX.Task:Delay(30, function()
        if self._outgoing == offer and other._offer == offer then
            self._outgoing, other._offer = nil, nil
            senderPlayer:ShowLocalizedTips(TranslationTexts.GiftExpired)
            player:ShowLocalizedTips(TranslationTexts.GiftExpired)
        end
    end)
    FX.Network:SendMsgToClient(targetId, "S2C_RawSwordOffer", offer.Token, self:GetPlayerNode().DisplayName,
        offer.OreItemId)
    senderPlayer:ShowLocalizedTips(TranslationTexts.GiftRequested, {name = other:GetPlayerNode().DisplayName})
end

--- 接受后复核双方在线状态、原背包格和报价，立即交付一次。
--- @param token any 服务端生成并发给本接收者的赠送令牌。
--- @param accepted any 接收者的明确确认或拒绝。
function Comp:ReplyGift(token, accepted)
    if not self._active or type(token) ~= "string" or type(accepted) ~= "boolean" then
        return
    end
    local offer = self._offer
    local receiverPlayer = self:GetPlayerObject()
    if not offer or offer.Token ~= token then
        if accepted then
            receiverPlayer:ShowLocalizedTips(TranslationTexts.GiftUnavailable)
        end
        return
    end
    self._offer = nil
    local sender = offer.Sender
    if sender._outgoing ~= offer then
        receiverPlayer:ShowLocalizedTips(TranslationTexts.GiftUnavailable)
        return
    end
    sender._outgoing = nil
    FX.Task:Cancel(offer.Timeout)
    local senderPlayer = sender:GetPlayerObject()
    if not sender:IsGiftOnline() or not self:IsGiftOnline() then
        receiverPlayer:ShowLocalizedTips(TranslationTexts.GiftUnavailable)
        return
    end
    if offer.Expires <= os.clock() then
        senderPlayer:ShowLocalizedTips(TranslationTexts.GiftExpired)
        receiverPlayer:ShowLocalizedTips(TranslationTexts.GiftExpired)
        return
    end
    if not accepted then
        senderPlayer:ShowLocalizedTips(TranslationTexts.GiftDeclined, {name = self:GetPlayerNode().DisplayName})
        return
    end
    local items = sender:GetTableView(Fields.Inventory)
    local item = items[tostring(offer.Grid)]
    if not item or item.itemId ~= offer.OreItemId or not Welfare.GetGiftOre(item.itemId) or item.stackCount < 1 then
        senderPlayer:ShowLocalizedTips(TranslationTexts.GiftItemChanged)
        receiverPlayer:ShowLocalizedTips(TranslationTexts.GiftItemChanged)
        return
    end
    local day = Welfare.GetDay(os.time())
    local tasks = sender:GetTable(Fields.WelfareTasks)
    local cost = Welfare.GetGiftCost(tasks, day)
    local diamonds = sender:GetNumber(Fields.Diamonds)
    if cost ~= offer.Cost or diamonds < cost then
        senderPlayer:ShowLocalizedTips(cost ~= offer.Cost and TranslationTexts.GiftCostChanged
            or TranslationTexts.GiftInsufficientDiamonds, {value = Utility.NumberToText(cost)})
        receiverPlayer:ShowLocalizedTips(TranslationTexts.GiftUnavailable)
        return
    end
    local reward = self:RequireComponent("FSRewardComp")
    local rewards = {{Type = "Item", ItemId = offer.OreItemId, Count = 1}}
    if not reward:CanAddRewards(rewards) then
        senderPlayer:ShowLocalizedTips(TranslationTexts.GiftBackpackFull)
        receiverPlayer:ShowLocalizedTips(TranslationTexts.GiftBackpackFull)
        return
    end
    local inventory = sender:RequireComponent("FSInventoryComp")
    local progress = Welfare.AdvanceTask(tasks, day, "gift")
    -- 框架事务只覆盖单人。两次提交间不让出执行权，扣款失败则恢复接收方原背包。
    local before = self:GetTable(Fields.Inventory)
    local received = receiverPlayer:RunDataTransaction(function()
        return reward:AddRewards(rewards)
    end)
    local sent = received and senderPlayer:RunDiamondTransaction("Gameplay", "OreGift", function()
        return inventory:RemoveItemFromGridId(offer.Grid, 1)
            and (not progress or sender:SetTable(Fields.WelfareTasks, progress))
            and (cost == 0 or sender:RequireComponent("FSRewardComp"):ConsumeRewards({
                {Type = "Money", Currency = "Diamonds", Count = cost},
            }))
    end)
    if not sent then
        if received and not self:SetTable(Fields.Inventory, before) then
            warn("[OreGift] Inventory rollback failed", token, sender:GetPlayerId(), self:GetPlayerId())
        end
        senderPlayer:ShowLocalizedTips(TranslationTexts.GiftFailed)
        receiverPlayer:ShowLocalizedTips(TranslationTexts.GiftFailed)
        return
    end
    local tutorial = self:GetTableView(Fields.TutorialProgress)
    if not tutorial.FirstGiftOreAt and not tutorial.Reached["3"] and not tutorial.Reached["11"] then
        self:SetTableFields(Fields.TutorialProgress, {FirstGiftOreAt = os.time()})
    end
    senderPlayer:ShowLocalizedTips(cost == 0 and TranslationTexts.GiftSent or TranslationTexts.PaidGiftSent,
        {name = self:GetPlayerNode().DisplayName, value = Utility.NumberToText(cost)})
    receiverPlayer:ShowLocalizedTips(TranslationTexts.GiftReceived, {name = sender:GetPlayerNode().DisplayName})
end

--- 离服时按普通倍率领取剩余收益，并取消旧会话的赠送。
function Comp:OnPlayerLogout()
    self._active = false
    -- 离服时在线事务已停用，在最终保存前同步发奖，失败时保留待领记录。
    local offline = self:GetTable(Fields.OfflineIncome)
    if offline.Pending > 0 and self:RequireComponent("FSRewardComp"):AddRewards({
        {Type = "Money", Currency = "Money", Count = offline.Pending},
    }) then
        self:ClearOfflineIncome(offline)
    end
    if self._outgoing and self._outgoing.Receiver._offer == self._outgoing then
        local receiver = self._outgoing.Receiver
        FX.Task:Cancel(self._outgoing.Timeout)
        receiver._offer = nil
        FX.Network:SendMsgToClient(receiver:GetPlayerId(), "S2C_RawSwordOffer", self._outgoing.Token)
        receiver:GetPlayerObject():ShowLocalizedTips(TranslationTexts.GiftUnavailable)
    end
    if self._offer and self._offer.Sender._outgoing == self._offer then
        local sender = self._offer.Sender
        FX.Task:Cancel(self._offer.Timeout)
        sender._outgoing = nil
        sender:GetPlayerObject():ShowLocalizedTips(TranslationTexts.GiftUnavailable)
    end
    self._outgoing, self._offer = nil, nil
end

return Comp
