-- 项目支付扩展入口；支付回执由 FS.ShopService 唯一接管。
local HttpService = game:GetService("HttpService")
local FX, FS = _G.FX, _G.FS
local Fields = _G.PlayerDataConfig
local Multiplier = FX.Loader:RequireShared("Scripts.Game.Shared.MoneyMultiplierRules")
local Service = {}
-- 弹窗没有收据编号，确认行为与真实履约使用不同漏斗。
local Names = {"看到商品价格", "发起购买", "交易已完成"}
local PromptNames = {"看到商品价格", "打开购买弹窗", "弹窗返回确认"}
local AttemptsByPlayer = setmetatable({}, {__mode = "k"})
local ReceivedByPlayer = setmetatable({}, {__mode = "k"})

--- 上报同一购买尝试的实际步骤。
--- @param analytics table 玩家统计组件。
--- @param attempt table 此次尝试的服务端快照。
--- @param step number 已处理的节点。
local function Report(analytics, attempt, step)
    local robux = attempt.Currency == "Robux"
    analytics:NamedFunnel(robux and "Y2_RobuxPrompt_V3" or "Y2_DiamondPurchase_V2", attempt.Id,
        step, robux and PromptNames[step] or Names[step], attempt.Segment)
end

--- 记录经过商品白名单和服务端价格确认的展示或客户端动作。
--- @param analytics table 玩家统计组件。
--- @param action string 统计回执动作。
--- @param product number Robux 商品 ID，非正值表示倍率档位。
--- @param entry string 已接入的商店入口。
--- @param visit number? 商店本次打开的序号，倍率购买不使用。
local function Track(analytics, action, product, entry, visit)
    local currency, price
    if product > 0 and entry == "CurrencyShop" then
        if type(visit) ~= "number" or visit % 1 ~= 0 or visit < 1 or visit > 2147483647 then
            return
        end
        local goods = _G.Provider:GetGoodsConfig(product)
        if goods then
            currency, price = "Robux", goods.Price
        end
    elseif product == -analytics:GetNumber(Fields.PaidMultiplierTier) and (entry == "HUD" or entry == "CurrencyShop") then
        currency, price = "Diamond", Multiplier.GetNextPrice(-product)
    end
    if not price then
        return
    end
    local player = analytics:GetPlayerObject()
    local attempts = AttemptsByPlayer[player]
    if not attempts then
        attempts = {}
        AttemptsByPlayer[player] = attempts
    end
    local attempt = attempts[product]
    if action == "Seen" then
        if not attempt or (currency == "Robux" and visit > attempt.Visit)
            or (currency == "Diamond" and not attempt.Requested and (attempt.Entry ~= entry or os.clock() - attempt.Clock >= 30)) then
            attempt = {Id = HttpService:GenerateGUID(false), Currency = currency,
                Segment = tostring(product) .. "/" .. entry, Entry = entry, Visit = visit, Clock = os.clock()}
            attempts[product] = attempt
            Report(analytics, attempt, 1)
            analytics:Event("PurchaseQuote", price, attempt.Segment)
        end
    elseif currency ~= "Robux" or not attempt or attempt.Visit ~= visit then
        return
    elseif action == "Request" and not attempt.Requested then
        attempt.Requested = true
        if not attempt.Opened then
            attempt.Opened = true
            Report(analytics, attempt, 2)
        end
    elseif action == "Confirmed" and attempt.Requested then
        attempt.Requested = false
        if not attempt.Confirmed then
            attempt.Confirmed = true
            Report(analytics, attempt, 3)
        end
    -- 框架将预检和弹窗封装在同一次调用中，任一阶段抛错时都还没有 Request。
    elseif (action == "Canceled" and attempt.Requested)
        or ((action == "CallFailed" or action == "PreflightRejected") and not attempt.Requested) then
        analytics:Event("Purchase" .. action, nil, attempt.Segment)
        attempt.Requested = false
    end
end

--- 取本次确认页绑定的倍率报价，不接受客户端指定价格。
--- @param player table 服务端玩家对象。
--- @param expectedTier number 请求的稳定档位。
--- @return table? 当前尝试。
function Service.GetMultiplierAttempt(player, expectedTier)
    local attempts = AttemptsByPlayer[player]
    return attempts and attempts[-expectedTier]
end

--- 用权威钻石扣款结果结束倍率尝试。
--- @param player table 服务端玩家对象。
--- @param expectedTier number 请求的档位。
--- @param result string 服务端已完成的结算结果。
--- @param attempt table? 本次兑换前捕获的报价。
function Service.ReportMultiplier(player, expectedTier, result, attempt)
    if not attempt or attempt.Requested then
        return
    end
    local analytics = player:RequireComponent("SAnalyticsComp")
    attempt.Requested = true
    Report(analytics, attempt, 2)
    if result == "Purchased" then
        Report(analytics, attempt, 3)
    else
        analytics:Event("Purchase" .. result, nil, attempt.Segment)
    end
    AttemptsByPlayer[player][-expectedTier] = nil
end

--- 注册展示统计及已保存的真实收据回调，不接管支付。
function Service.Init()
    FX.Network:RegClientMsgCallback("C2S_CommerceAnalytics", function(userId, action, product, entry, visit)
        if type(product) ~= "number" or product % 1 ~= 0 or type(entry) ~= "string" then
            return
        end
        local player = FS.PlayerManager:GetPlayerObject(userId)
        if player then
            Track(player:RequireComponent("SAnalyticsComp"), action, product, entry, visit)
        end
    end)
    --- 以平台收据号作为履约漏斗会话，重试和跨服补发沿用同一标识。
    --- @param player table 已加载的玩家对象。
    --- @param purchaseId string 平台收据号，仅用作漏斗会话。
    --- @param productId number 平台商品编号。
    FS.ShopService.OnReceiptAnalyticsReceived = function(player, purchaseId, productId)
        local received = ReceivedByPlayer[player]
        if not received then
            received = {}
            ReceivedByPlayer[player] = received
        end
        if not received[purchaseId] then
            received[purchaseId] = player:RequireComponent("SAnalyticsComp"):NamedFunnel("Y2_RobuxFulfillment",
                purchaseId, 1, "收到付款凭证", tostring(productId))
        end
    end
    --- 事务内只取已发放的首笔钻石快照，避免保存等待期间的其他消费改变余额。
    --- @param player table 当前玩家对象。
    --- @param receipt table 平台付款凭证。
    --- @return table 本次提交的统计快照。
    FS.ShopService.CaptureReceiptAnalytics = function(player, receipt)
        local goods = _G.Provider:GetGoodsConfig(receipt.ProductId)
        local diamonds
        if goods and (goods.BuyHandler == "DiamondPack" or goods.BuyHandler == "WeeklyDiamondPass") then
            diamonds = goods.NumberArray[1]
        end
        local record = {Product = receipt.ProductId,
            Diamonds = diamonds, Balance = player:GetNumber(Fields.Diamonds)}
        -- 和奖励一起提交，收据去重表仍只保存永久布尔标记。
        if not game:GetService("RunService"):IsStudio() then
            player:SetTableFields(Fields.PendingReceiptAnalytics, {[receipt.PurchaseId] = record})
        end
        return {Id = receipt.PurchaseId}
    end
    --- 跨服补发缺少曝光上下文时仍统计到账，不虚构购买步骤。
    --- @param player table 保存成功的玩家对象。
    --- @param record table 对应收据的发放快照。
    FS.ShopService.OnReceiptAnalyticsSaved = function(player, record)
        player:RequireComponent("SAnalyticsComp"):ReportSavedReceipts(record.Id)
    end
end

return Service
