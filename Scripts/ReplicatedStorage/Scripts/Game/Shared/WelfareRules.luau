-- Y2 签到、在线奖励与每日任务。
local FX = _G.FX
local Numerical = FX.Loader:RequireShared("Scripts.Game.Configs.NumericalConfig")
local Activity = FX.Loader:RequireShared("Scripts.Game.Configs.ActivityConfig")
local Workshop = FX.Loader:RequireFromParent(script, "UpgradeWorkshopRules")
local Mining = FX.Loader:RequireFromParent(script, "MiningSettings")
local Common = _G.GameConfig.CommonConfig

--- 将活动表转换为发奖与福利界面共用的条目，保留原领取 ID。
--- @param rows table 按序号导出的活动记录。
--- @return table 对应福利分类的条目列表。
local function BuildItems(rows)
    local items = {}
    for index, entry in ipairs(rows) do
        local reward = entry.Reward
        items[index] = {
            id = entry.Id or tostring(entry.Index), day = entry.LoginDays, minutes = entry.Minutes,
            title = entry.Title, target = entry.Target,
            reward = {type = reward.Type, id = reward.Id, amount = reward.Count,
                levelOffset = reward.LevelOffset},
        }
    end
    return items
end

local SignInItems = BuildItems(Activity.LoginMilestoneData)
local OnlineItems = BuildItems(Activity.OnlineRewardData)
local DailyTasks = BuildItems(Activity.DailyTaskData)
local passIds = {}
for id, goods in pairs(_G.GoodsConfig.GoodsData) do
    if goods.BuyHandler == "WeeklyDiamondPass" then
        table.insert(passIds, id)
    end
end
table.sort(passIds)

local Rules = {
    GroupId = Activity.CommonConfig.RewardGroupId,
    GroupReward = Activity.CommonConfig.GroupRewardChestReward,
    DailyAmount = Numerical.dailyDiamondReward,
    PassIds = passIds,
    SignInItems = SignInItems,
    Groups = {
        {kind = "signin", page = "SignInBox", columns = 3, gapX = 9, gapY = 12, items = SignInItems},
        {kind = "online", page = "OnlineBox", columns = 3, gapX = 16, gapY = 12, items = OnlineItems},
        {kind = "task", page = "TasksBox", columns = 1, gapX = 0, gapY = 9, items = DailyTasks},
    },
}

--- 奖励原矿决定变异档位，预览和发奖共用当前力量可达矿区及等级上限。
--- @param reward table 活动表中的矿石奖励。
--- @param strength number 玩家力量升级次数。
--- @return number 对应等级与变异的背包道具编号。
function Rules.GetRewardOreId(reward, strength)
    local level = Workshop.GetMaxReachableMineLevel(strength)
    local grade = _G.ItemConfig.Data[reward.id].KVTable.MutationGrade
    return Mining.OreItems[math.min(level + reward.levelOffset, #_G.GameConfig.MineLevelOreData)][grade]
end

--- 按 UTC 日切换签到、在线进度和钻石领取。
--- @param timestamp number Unix 秒。
--- @return number UTC 日序号。
function Rules.GetDay(timestamp)
    return math.floor(timestamp / 86400)
end

--- 漏签不消耗格数；同一个 UTC 日只开放一次领取。
--- @param data table 七日签到存档。
--- @param day number 当前 UTC 日序号。
--- @return table? 当前可领档位，今日已领或领满时返回 nil。
function Rules.GetClaimableSignIn(data, day)
    if day < 0 or data.LastClaimDay >= day then
        return nil
    end
    return Rules.SignInItems[data.ClaimedCount + 1]
end

--- 计算今日可领取的登录钻石及已激活的两张周卡。
--- @param data table 玩家福利存档。
--- @return number 今日可领取数量。
function Rules.GetDailyAmount(data)
    local amount = data.DailyClaimDay == data.Day and 0 or Rules.DailyAmount
    for key, pass in pairs(data.Passes) do
        if pass.Remaining > 0 and pass.LastClaimDay < data.Day then
            amount += pass.DailyAmount
        end
    end
    return amount
end

--- 跨日后任务进度从零开始。
--- @param data table 玩家每日任务存档。
--- @param day number 当前福利 UTC 日。
--- @param id string 任务 ID。
--- @return number 当前进度。
function Rules.GetTaskProgress(data, day, id)
    return data.Day == day and (data.Progress[id] or 0) or 0
end

--- 矿石道具编号唯一确定矿区等级和变异，赠送不检查收件人的解锁进度。
--- @param itemId number? 背包道具编号。
--- @return table? 当前矿区配置内可赠送的矿石属性。
function Rules.GetGiftOre(itemId)
    local item = itemId and _G.ItemConfig.Data[itemId]
    local ore = item and item.Type == "Ore" and item.KVTable
    if ore and _G.GameConfig.MineLevelOreData[ore.LevelId] and _G.GameConfig.MiningRockData[ore.MutationGrade] then
        return ore
    end
    return nil
end

--- 赠送次数按 UTC 日独立累计。
--- @param data table 玩家每日任务存档。
--- @param day number 当前 UTC 日。
--- @return number 当天累计赠送次数。
local function GetGiftCount(data, day)
    if data.Day ~= day then
        return 0
    end
    return data.GiftCount or 0
end

--- 免费次数与每日任务目标分别由玩法表和活动表配置。
--- @param data table 玩家每日任务存档。
--- @param day number 当前 UTC 日。
--- @return number 本次赠送应扣的钻石数，免费时为零。
function Rules.GetGiftCost(data, day)
    return if GetGiftCount(data, day) >= Common.DailyFreeGiftCount then Common.GiftDiamondCost else 0
end

--- 任务按配置目标封顶；赠送次数独立累计，任务完成后仍可用于计费。
--- @param data table 玩家每日任务存档副本。
--- @param day number 当前 UTC 日。
--- @param id string 可信玩法事件对应的任务 ID。
--- @return table? 有新进度时返回更新后的快照。
function Rules.AdvanceTask(data, day, id)
    local current = Rules.GetTaskProgress(data, day, id)
    local advance = false
    for index, item in ipairs(DailyTasks) do
        if item.id == id then
            advance = current < item.target
            break
        end
    end
    local isGift = id == "gift"
    if not advance and not isGift then
        return nil
    end
    local giftCount = if isGift then GetGiftCount(data, day) else nil
    if data.Day ~= day then
        data = {Day = day, Progress = {}, Claims = {}}
    end
    if giftCount then
        data.GiftCount = giftCount + 1
    end
    if advance then
        data.Progress[id] = current + 1
    end
    return data
end

return Rules
