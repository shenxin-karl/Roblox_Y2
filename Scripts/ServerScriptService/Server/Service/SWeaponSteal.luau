-- 偷取按交易号恢复；共享流水只协调状态，玩家资产只通过公开档案接口修改。
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local FX, FS = _G.FX, _G.FS
local Text = FX.Text
local Fields = _G.PlayerDataConfig
local Rules = FX.Loader:RequireShared("Scripts.Game.Shared.SwordRules")
local Config = FX.Loader:Require(script.Parent.Parent, "Config.StorageConfig")
local useMemory = RunService:IsStudio() and Config.StudioMemory
local store = not useMemory and DataStoreService:GetDataStore(Config.DataStoreName .. "_WeaponSteal")
local journal = {}
local quotes = setmetatable({}, {__mode = "k"})
local Transfer = {}
local TranslationTexts = Text.Define("WeaponStealResult", {
    Purchased = "The weapon was added to your backpack.",
    Stolen = "Your weapon was stolen.",
    Cancelled = "The weapon purchase was cancelled. No Diamonds were spent.",
    BackpackFull = "Your backpack is full. No Diamonds were spent.",
    InsufficientDiamonds = "You do not have enough Diamonds.",
    DeliveryFailed = "The weapon could not be delivered. No Diamonds were spent.",
})

--- 按成品自身等级报价；中间四档为联调价，发布前须确认。
--- @param level number 已校验的武器等级。
--- @return number 单次钻石价格。
local function Price(level)
    if level >= 32 then
        return 6888
    elseif level >= 20 then
        return 3880
    elseif level >= 15 then
        return 1680
    elseif level >= 10 then
        return 680
    elseif level >= 5 then
        return 180
    end
    return 20
end

--- 只读取共享流水；读到旧值最多延后推进，写入仍通过 CAS 核对。
--- @param id string 交易号。
--- @return boolean, string? 查询是否成功及已知状态。
local function Read(id)
    if useMemory then
        return true, journal[id]
    end
    return pcall(store.GetAsync, store, id)
end

--- 单笔流水只允许从指定状态推进；提交成交时在每次存储回调中复核会话。
--- @param id string 交易号。
--- @param expected string? 允许推进的原状态。
--- @param nextState any 要提交的状态。
--- @param canAdvance function? 执行状态转换前的无等待复核。
--- @return (string | table)? 已知状态；存储超时或错误返回 nil，不推断失败。
local function Advance(id, expected, nextState, canAdvance)
    local function Update(current)
        local status = if type(current) == "table" then current.Status else current
        return if status == expected and (not canAdvance or canAdvance()) then nextState else current
    end
    if useMemory then
        journal[id] = Update(journal[id])
        return journal[id]
    end
    local ok, state = pcall(store.UpdateAsync, store, id, Update)
    if not ok then
        warn("[WeaponSteal] Journal update will retry", id, state)
        return nil
    end
    return state
end

--- 新交易只允许原来同服的两个会话在报价到期前成交，重连不续接未成交的交易。
--- @param trade table 买家待定购买或原主暂存记录。
--- @return boolean 是否仍可成交。
local function BothOnline(trade)
    local storage = FS.PlayerKVDataManager
    return os.time() < trade.Expires and storage:IsSessionActive(trade.BuyerId, trade.BuyerSession)
        and storage:IsSessionActive(trade.OwnerId, trade.OwnerSession)
end

--- 报价及成交前共用准入校验，拒绝安全槽位并核对双方会话和买家距离。
--- @param buyer table 已认证的买家。
--- @param ownerId number 目标基地所有者。
--- @param slotId number 槽位编号。
--- @param placementId string 报价所绑定的入槽标识。
--- @return table?, table?, string? 当前原主、武器、原主档案会话。
local function Target(buyer, ownerId, slotId, placementId)
    if Rules.IsSafeSlot(slotId) then
        return nil
    end
    if ownerId == buyer:GetPlayerId() or not FS.PlayerKVDataManager:GetSessionToken(buyer:GetPlayerId()) then
        return nil
    end
    local owner = FS.PlayerManager:GetPlayerObject(ownerId)
    local session = FS.PlayerKVDataManager:GetSessionToken(ownerId)
    local slots = owner and owner:GetComponent("SSlotSwordComp")
    local buyerSlots = buyer:GetComponent("SSlotSwordComp")
    if not session or not slots or not buyerSlots or owner:GetTableView(Fields.WeaponSteal).Escrow then
        return nil
    end
    local sword, currentId, anchor = slots:GetWeaponTarget(slotId)
    if not sword or sword.Locked or placementId ~= currentId or not buyerSlots:IsNear(anchor, 6) then
        return nil
    end
    return owner, sword, session
end

--- 将完整成品制作成背包奖励；偷取前的已累计金币不随武器转移。
--- @param sword table 原主槽位中的完整成品。
--- @return table 框架奖励计划。
local function Rewards(sword)
    local traits = Rules.GetTraits(sword)
    traits.Level, traits.StoredMoney = sword.Level, 0
    return {{Type = "Item", ItemId = sword.ItemId, Count = 1, ExtraData = traits}}
end

--- 创建短期、单次使用的服务端报价；客户端只回传随机凭证。
--- @param buyer table 已认证的买家。
--- @param ownerId number 原主身份。
--- @param slotId number 目标槽位。
--- @param placementId string 本次入槽标识。
--- @return string, table? 结果及新报价。
function Transfer.Quote(buyer, ownerId, slotId, placementId)
    if buyer:GetTableView(Fields.WeaponSteal).Purchase then
        return "Processing"
    end
    local owner, sword, session = Target(buyer, ownerId, slotId, placementId)
    if not owner then
        return "Unavailable"
    end
    local offer = {Token = HttpService:GenerateGUID(false), Price = Price(sword.Level),
        Owner = owner, OwnerId = ownerId, OwnerSession = session, SlotId = slotId,
        PlacementId = placementId, Expires = os.time() + 30}
    quotes[buyer] = offer
    return "Quoted", {Token = offer.Token, Price = offer.Price}
end

--- 注册待购买后先保存买家恢复指针；等待期间的换槽、上锁、升级和会话变化须重验。
--- @param buyer table 已认证的买家。
--- @param token string 玩家确认过的报价凭证。
--- @return string, table? 结果及跨档时的新报价。
function Transfer.Confirm(buyer, token)
    local offer = quotes[buyer]
    local buyerId = buyer:GetPlayerId()
    local storage = FS.PlayerKVDataManager
    local buyerSession = storage:GetSessionToken(buyerId)
    local state = buyer:GetTable(Fields.WeaponSteal)
    if state.Purchase then
        return "Processing"
    end
    if not buyerSession or not offer or token ~= offer.Token or offer.Expires <= os.time() then
        return "Unavailable"
    end
    quotes[buyer] = nil
    local ownerId = offer.OwnerId
    local function Revalidate()
        local owner, sword, session = Target(buyer, ownerId, offer.SlotId, offer.PlacementId)
        if owner ~= offer.Owner or session ~= offer.OwnerSession then
            return nil
        end
        return sword
    end
    local sword = Revalidate()
    if not sword then
        return "Unavailable"
    elseif Price(sword.Level) ~= offer.Price then
        return Transfer.Quote(buyer, ownerId, offer.SlotId, offer.PlacementId)
    elseif buyer:GetNumber(Fields.Diamonds) < offer.Price then
        return "InsufficientDiamonds"
    elseif not buyer:RequireComponent("FSRewardComp"):CanAddRewards(Rewards(sword)) then
        return "BackpackFull"
    end
    local purchase = {Id = token, Price = offer.Price, Expires = offer.Expires,
        BuyerId = buyerId, BuyerSession = buyerSession, OwnerId = ownerId, OwnerSession = offer.OwnerSession}
    state.Purchase = purchase
    if not buyer:SetTable(Fields.WeaponSteal, state) then
        return "Unavailable"
    elseif not storage:Save(buyerId, buyerSession) or not storage:IsSessionActive(buyerId, buyerSession)
        or purchase.Expires <= os.time() then
        return "Processing"
    end
    -- 从此处到暂存无 yield：竞争者、上锁、升级与卸下只能在这段之前或之后发生。
    sword = Revalidate()
    local outcome
    if not sword then
        outcome = "Unavailable"
    elseif Price(sword.Level) ~= offer.Price then
        outcome = "Requote"
    elseif buyer:GetNumber(Fields.Diamonds) < offer.Price then
        outcome = "InsufficientDiamonds"
    elseif not buyer:RequireComponent("FSRewardComp"):CanAddRewards(Rewards(sword)) then
        outcome = "BackpackFull"
    end
    if not outcome then
        local owner = offer.Owner
        local slots = owner:RequireComponent("SSlotSwordComp")
        slots:Accrue()
        local base = owner:GetTable(Fields.BaseData)
        local slotKey = tostring(offer.SlotId)
        local ownerState = owner:GetTable(Fields.WeaponSteal)
        ownerState.Escrow = {Id = token, SlotKey = slotKey, Sword = base.SlotData[slotKey], Expires = offer.Expires,
            BuyerId = buyerId, BuyerSession = buyerSession, OwnerId = ownerId, OwnerSession = offer.OwnerSession}
        base.SlotData[slotKey] = nil
        if owner:RunDataTransaction(function()
            return owner:SetTable(Fields.WeaponSteal, ownerState) and owner:SetTable(Fields.BaseData, base)
                and slots:WriteIncomeSnapshot()
        end) then
            return "Processing"
        end
        outcome = "Unavailable"
    end
    -- 此路径未写原主暂存；清除买家指针不可能令武器或钻石丢失。
    state = buyer:GetTable(Fields.WeaponSteal)
    state.Purchase = nil
    buyer:SetTable(Fields.WeaponSteal, state)
    if outcome == "Requote" then
        return Transfer.Quote(buyer, ownerId, offer.SlotId, offer.PlacementId)
    end
    return outcome
end

--- 先保存可退款的扣钻和待发武器，再与原主争用唯一成交/撤销决议。
--- @param buyer table 当前可写的买家对象。
--- @param session string 本次恢复任务所属的买家档案会话。
--- @param purchase table 买家待定购买记录。
local function ResumeOnlineBuyer(buyer, session, purchase)
    local id = buyer:GetPlayerId()
    local storage = FS.PlayerKVDataManager
    local ok, state = Read(purchase.Id)
    if not ok or not storage:IsSessionActive(id, session) then
        return
    end
    local data = buyer:GetTable(Fields.WeaponSteal)
    if not data.Purchase or data.Purchase.Id ~= purchase.Id then
        return
    end
    purchase = data.Purchase
    local reward = buyer:RequireComponent("FSRewardComp")
    local costs = {{Type = "Money", Currency = "Diamonds", Count = purchase.Price}}
    local ready = type(state) == "table" and state.Status == "Ready"
    if (not state or ready) and not BothOnline(purchase) then
        state = Advance(purchase.Id, ready and "Ready" or nil, "Cancelled")
    elseif ready then
        local rewards = Rewards(state.Sword)
        if not purchase.Sword and not reward:CanConsumeRewards(costs) then
            state = Advance(purchase.Id, "Ready", "InsufficientDiamonds")
        elseif not reward:CanAddRewards(rewards) then
            state = Advance(purchase.Id, "Ready", "BackpackFull")
        else
            if not purchase.Sword then
                purchase.Sword = state.Sword
                if not buyer:RunDataTransaction(function()
                    return reward:ConsumeRewards(costs) and buyer:SetTable(Fields.WeaponSteal, data)
                end) then
                    return
                end
            end
            if not storage:Save(id, session) or not storage:IsSessionActive(id, session) then
                return
            end
            if reward:CanAddRewards(rewards) then
                state = Advance(purchase.Id, "Ready", "Committed", function()
                    return BothOnline(purchase)
                end)
            else
                state = Advance(purchase.Id, "Ready", "BackpackFull")
            end
        end
    end
    if type(state) ~= "string" or not storage:IsSessionActive(id, session) then
        return
    end

    data = buyer:GetTable(Fields.WeaponSteal)
    if not data.Purchase or data.Purchase.Id ~= purchase.Id then
        return
    end
    purchase = data.Purchase
    data.Purchase = nil
    local committed = state == "Committed"
    local success = buyer:RunDataTransaction(function()
        if committed then
            return reward:AddRewards(Rewards(purchase.Sword)) and buyer:SetTable(Fields.WeaponSteal, data)
        end
        return (not purchase.Sword or reward:AddRewards(costs)) and buyer:SetTable(Fields.WeaponSteal, data)
    end)
    if success then
        buyer:ShowLocalizedTips(TranslationTexts[if committed then "Purchased" else state])
    end
end

--- 恢复买家一侧；旧记录可能已经入包，必须按原协议恢复，不可直接撤销。
--- @param buyer table 本次档案会话的买家。
--- @param session string 工作开始时的会话。
local function ResumeBuyer(buyer, session)
    local purchase = buyer:GetTable(Fields.WeaponSteal).Purchase
    if not purchase then
        return
    end
    if purchase.BuyerId then
        ResumeOnlineBuyer(buyer, session, purchase)
        return
    end
    local id = buyer:GetPlayerId()
    local storage = FS.PlayerKVDataManager
    local terminal = purchase.Result
    if not terminal then
        local ok, state = Read(purchase.Id)
        if not ok or not storage:IsSessionActive(id, session) then
            return
        end
        if not state and os.time() >= purchase.Expires then
            state = Advance(purchase.Id, nil, "Cancelled")
            if not storage:IsSessionActive(id, session) then
                return
            end
        end
        if state == "Cancelled" then
            terminal = state
        elseif type(state) == "table" and state.Status == "Ready" then
            local reward = buyer:RequireComponent("FSRewardComp")
            local rewards = Rewards(state.Sword)
            local costs = {{Type = "Money", Currency = "Diamonds", Count = purchase.Price}}
            local data = buyer:GetTable(Fields.WeaponSteal)
            local result = "Purchased"
            if not reward:CanConsumeRewards(costs) then
                result = "InsufficientDiamonds"
            elseif not reward:CanAddRewards(rewards) then
                result = "BackpackFull"
            end
            data.Purchase.Result = result
            if not buyer:RunDataTransaction(function()
                return buyer:SetTable(Fields.WeaponSteal, data)
                    and (result ~= "Purchased" or reward:ExchangeRewards(costs, rewards))
            end) then
                if not storage:IsSessionActive(id, session) then
                    return
                end
                result = "DeliveryFailed"
                data.Purchase.Result = result
                if not buyer:SetTable(Fields.WeaponSteal, data) then
                    return
                end
            end
            terminal = result
        end
    end
    if not terminal then
        return
    end
    if terminal ~= "Cancelled" then
        if not storage:Save(id, session) or not storage:IsSessionActive(id, session)
            or Advance(purchase.Id, "Ready", terminal) ~= terminal
            or not storage:IsSessionActive(id, session) then
            return
        end
    end
    local data = buyer:GetTable(Fields.WeaponSteal)
    if data.Purchase and data.Purchase.Id == purchase.Id then
        data.Purchase = nil
        if buyer:SetTable(Fields.WeaponSteal, data) then
            buyer:ShowLocalizedTips(TranslationTexts[terminal])
        end
    end
end

--- 原主先保存暂存武器；成交结算后提示被偷，撤销时恢复到原槽。
--- @param owner table 本次档案会话的原主。
--- @param session string 工作开始时的会话。
local function ResumeOwner(owner, session)
    local escrow = owner:GetTable(Fields.WeaponSteal).Escrow
    if not escrow then
        return
    end
    local id = owner:GetPlayerId()
    local storage = FS.PlayerKVDataManager
    local ok, state = Read(escrow.Id)
    if not ok or not storage:IsSessionActive(id, session) then
        return
    end
    local ready = type(state) == "table" and state.Status == "Ready"
    if escrow.BuyerId and (not state or ready) and not BothOnline(escrow) then
        state = Advance(escrow.Id, ready and "Ready" or nil, "Cancelled")
    elseif not state then
        if os.time() >= escrow.Expires then
            state = Advance(escrow.Id, nil, "Cancelled")
        elseif storage:Save(id, session) and storage:IsSessionActive(id, session) then
            state = Advance(escrow.Id, nil, {Status = "Ready", Sword = escrow.Sword}, function()
                return not escrow.BuyerId or BothOnline(escrow)
            end)
        end
    end
    if not state or type(state) == "table" or not storage:IsSessionActive(id, session) then
        return
    end
    local data = owner:GetTable(Fields.WeaponSteal)
    data.Escrow = nil
    if state == "Purchased" or state == "Committed" then
        local settled = owner:RunDataTransaction(function()
            return owner:SetTable(Fields.WeaponSteal, data)
                and (escrow.Sword.StoredMoney == 0 or owner:AddNumber(Fields.Money, escrow.Sword.StoredMoney))
        end)
        if settled then
            owner:ShowLocalizedTips(TranslationTexts.Stolen)
        end
    else
        local base = owner:GetTable(Fields.BaseData)
        if base.SlotData[escrow.SlotKey] then
            return
        end
        base.SlotData[escrow.SlotKey] = escrow.Sword
        owner:RunDataTransaction(function()
            return owner:SetTable(Fields.BaseData, base) and owner:SetTable(Fields.WeaponSteal, data)
                and owner:RequireComponent("SSlotSwordComp"):WriteIncomeSnapshot()
        end)
    end
end

--- 只轮询有未决操作的档案，由玩家组件保证同会话单工作器。
--- @param player table 当前服务端玩家。
--- @param session string 本次工作所属档案会话。
function Transfer.Resume(player, session)
    ResumeBuyer(player, session)
    if FS.PlayerKVDataManager:IsSessionActive(player:GetPlayerId(), session) then
        ResumeOwner(player, session)
    end
end

return Transfer
