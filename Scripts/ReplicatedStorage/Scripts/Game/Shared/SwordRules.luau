-- 武器品质、逐锤概率与收益规则；静态武器映射来自 XLSX，成长曲线来自模拟器。
local FX = _G.FX
local Config = _G.GameConfig.CommonConfig
local Numerical = FX.Loader:RequireShared("Scripts.Game.Configs.NumericalConfig")
local SmeltRules = FX.Loader:RequireFromParent(script, "SmeltRules")
local Rules = {ItemId = 1003, BlankItemId = Config.SwordBlankItemId, StartingQuality = 1}
local forgeCurve = Numerical.forgeQualityCurves
-- 旧版存档允许 100%～300%，收窄新熔炼区间时仍需识别已经发放的武器。
local storedMinSize = math.min(100, SmeltRules.Zones[1].MinSize)
local storedMaxSize = math.max(300, SmeltRules.MaxSizePercent)

--- 首级曲线的基准点为 0，实际武器品质从 1 开始。
--- @param forgeLevel number 开锻时的锻造等级。
--- @return number 本轮品质下限。
function Rules.GetForgeQualityFloor(forgeLevel)
    return math.max(Rules.StartingQuality, FX.CurveSampler:SampleCurveGroupColumn(forgeCurve, "qualityBase", forgeLevel))
end

--- 剑胚与锻造等级取较低档，幸运和多重都在冲档起点关闭。
--- @param data table 开锻时记录的剑胚等级和锻造等级。
--- @return number 本轮冲档起点。
function Rules.GetForgeThreshold(data)
    return Rules.GetForgeQualityFloor(math.min(data.forgeLevel, data.blankLuckLevel))
end

--- GM 可用初始剑胚测试幸运首锤，普通锻造仍受冲档起点限制。
--- @param data table 本轮锻造记录。
--- @param forceLucky boolean 是否启用 GM 强制幸运首锤。
--- @return number 本锤触发幸运结果的百分比。
function Rules.GetLuckyStrikePercent(data, forceLucky)
    if data.HammerCount ~= 0 or (not forceLucky and data.Quality >= Rules.GetForgeThreshold(data)) then
        return 0
    end
    return if forceLucky then 100 else Numerical.luckyFirstStrikePercent
end

--- 幸运占据抽样区间的前段，多重按剩余区间分配，达到或越过门槛的概率归普通 +1。
--- @param data table 本轮品质、剑胚幸运等级与开锻等级。
--- @param roll number 本锤未触发幸运的原始百分比抽样。
--- @param luckyPercent number 本锤幸运概率。
--- @return number 本锤成功时应提升的品质档数。
function Rules.GetForgeGain(data, roll, luckyPercent)
    local gap = Rules.GetForgeThreshold(data) - data.Quality
    if gap <= 2 then
        return 1
    end
    local curve = Numerical.forgeMultiCurves
    local rates = FX.CurveSampler:SampleCurveGroup(curve, math.min(data.forgeLevel, curve.input.max))
    roll -= luckyPercent
    -- 按模拟器的 gainN 列顺序抽取，N 为本锤提升的品质档数。
    for index, column in ipairs(curve.columns) do
        local gain = tonumber(string.match(column.key, "^gain(%d+)$"))
        if gain < gap then
            roll -= (100 - luckyPercent) * rates[column.key] / 100
            if roll < 0 then
                return gain
            end
        end
    end
    return 1
end

--- 前三层的第 9、10 个槽位保护其中的武器，槽位编号沿楼层连续排列。
--- @param slotId number? 基地全局槽位编号。
--- @return boolean 是否为安全槽位。
function Rules.IsSafeSlot(slotId)
    local slotsPerFloor = Config.BaseSlotsPerFloor
    if not slotId or slotId < 1 or slotId % 1 ~= 0 or slotId > 3 * slotsPerFloor then
        return false
    end
    local slotOnFloor = (slotId - 1) % slotsPerFloor + 1
    return slotOnFloor == 9 or slotOnFloor == 10
end

--- 从矿石配置查找武器变异，旧存档中的 Gold 按现行烈焰解析。
--- @param mutationId string 武器词条中的变异 ID。
--- @return table? 对应矿石配置；未知 ID 返回 nil。
function Rules.GetMutation(mutationId)
    if mutationId == "Gold" then
        mutationId = "Flame"
    end
    for grade, rockType in pairs(_G.GameConfig.MiningRockData) do
        if rockType.MutationId == mutationId then
            return rockType
        end
    end
    return nil
end

--- 从道具配置解析变异石的目标词条，其他道具不参与变异。
--- @param itemId number 背包道具配置 ID。
--- @return table? 目标变异配置。
function Rules.GetStoneMutation(itemId)
    local item = _G.ItemConfig.Data[itemId]
    if item and item.Type == "MutationStone" and item.KVTable then
        return Rules.GetMutation(item.KVTable.MutationId)
    end
    return nil
end

--- 校验剑胚或成品词条；变异与剑胚幸运等级独立保存，缺失时不补默认属性。
--- @param extra table? 背包或槽位中保存的武器属性。
--- @return table? 有效的变异和剑胚幸运等级，损坏属性返回 nil。
function Rules.GetTraits(extra)
    if type(extra) ~= "table" then
        return nil
    end
    local mutationId = extra.MutationId
    local mutation = Rules.GetMutation(mutationId)
    local blankLuckLevel = extra.blankLuckLevel
    local size = extra.SizePercent
    if not mutation or type(blankLuckLevel) ~= "number" or blankLuckLevel < 1
        or blankLuckLevel >= math.huge or blankLuckLevel % 1 ~= 0
        or type(size) ~= "number" or size < storedMinSize or size > storedMaxSize or size % 1 ~= 0 then
        return nil
    end
    return {MutationId = mutationId, blankLuckLevel = blankLuckLevel, Quality = extra.Quality,
        SizePercent = size,
        WeaponId = extra.WeaponId, MakerUserId = extra.MakerUserId, ForgeRoundId = extra.ForgeRoundId,
        AfterTutorial = extra.AfterTutorial}
end

--- 校验背包与槽位之间转移的武器成长，拒绝损坏存档参与交易。
--- @param sword table? 武器成长数据。
--- @return boolean 等级和累计金币是否有效。
function Rules.IsValid(sword)
    return type(sword) == "table" and type(sword.WeaponId) == "string" and #sword.WeaponId == 36
        and type(sword.Level) == "number"
        and sword.Level >= 1 and sword.Level % 1 == 0 and sword.Level < math.huge
        and type(sword.StoredMoney) == "number" and sword.StoredMoney >= 0
        and sword.StoredMoney < math.huge and Rules.GetTraits(sword) ~= nil
        and type(sword.Quality) == "number" and _G.GameConfig.WeaponData[sword.Quality] ~= nil
        and Rules.GetIncome(sword) < math.huge
        and Rules.GetUpgradePrice(sword.Level, sword.Quality) < math.huge
end

--- 只按品质取基础秒收益，不叠加等级、变异、体型或玩家倍率。
--- @param quality number 武器品质。
--- @return number 品质基础秒收益。
local function GetBaseIncome(quality)
    return FX.CurveSampler:SampleCurve(Numerical.swordQualityIncomeCurve, quality)
end

--- 每种武器首次解锁图鉴可领取一分钟基础收益。
--- @param quality number 武器品质。
--- @return number 一次性金币奖励。
function Rules.GetCollectionReward(quality)
    return GetBaseIncome(quality) * 60
end

--- 基地比较与实际结算共用品质曲线和两项固有倍率。
--- @param sword table 含 Quality、MutationId 和 SizePercent 的成品属性。
--- @return number 品质对应的每秒收益。
--- @return number 变异收益倍率。
--- @return number 体型收益倍率。
function Rules.GetIncomeFactors(sword)
    local mutationMultiplier = Rules.GetMutation(sword.MutationId).mutationMultiplier
    local sizeMultiplier = SmeltRules.GetSizeIncomeMultiplier(sword.SizePercent)
    return GetBaseIncome(sword.Quality), mutationMultiplier, sizeMultiplier
end

--- 实际秒收益按品质计算，再乘武器等级、变异和体型；玩家倍率由调用方加入。
--- @param sword table 含 Quality、Level、MutationId 和 SizePercent 的成品属性。
--- @return number 未格式化的单把秒收益。
function Rules.GetIncome(sword)
    local qualityIncome, mutationMultiplier, sizeMultiplier = Rules.GetIncomeFactors(sword)
    return qualityIncome
        * FX.CurveSampler:SampleCurveGroupColumn(Numerical.swordUpgradeCurves, "levelMultiplier", sword.Level)
        * mutationMultiplier * sizeMultiplier
end

--- 锻造等级开放到首次覆盖最高武器品质为止。
--- @return number 武器资源支持的最多锻造升级次数。
function Rules.GetMaxForgeUpgrades()
    for level = forgeCurve.input.min, forgeCurve.input.max do
        if FX.CurveSampler:SampleCurveGroupColumn(forgeCurve, "qualityCap", level) >= #_G.GameConfig.WeaponData then
            return level - 1
        end
    end
    return forgeCurve.input.max - 1
end

--- 最高锻造等级以实际配置的最后一把剑封顶。
--- @param forgeLevel number 开锻时的锻造等级，从 1 开始。
--- @return number 自动出炉的品质。
function Rules.GetForgeQualityCap(forgeLevel)
    return math.min(FX.CurveSampler:SampleCurveGroupColumn(forgeCurve, "qualityCap", forgeLevel), #_G.GameConfig.WeaponData)
end

--- 预览和结算共用同一次成功锤击的品质换算。
--- @param data table 当前锻造记录。
--- @return number 下一次成功对应的成品品质。
function Rules.GetNextForgeQuality(data)
    return data.Quality + 1
end

--- 按模拟器规则，将品质基础收益乘以当前等级费用系数后向下取整。
--- @param level number 升级前剑的等级。
--- @param quality number 武器品质。
--- @return number 升到下一级需要的金币数。
function Rules.GetUpgradePrice(level, quality)
    local qualityIncome = GetBaseIncome(quality)
    local cost = FX.CurveSampler:SampleCurveGroupColumn(Numerical.swordUpgradeCurves, "upgradeCost", level)
    return math.max(1, math.floor(qualityIncome * cost))
end

--- 按同一品质逐级累加实际报价，保留每一级独立取整的结果。
--- @param level number 当前武器等级。
--- @param quality number 武器品质。
--- @param count number 本次最多购买级数。
--- @return number 目标等级。
--- @return number 此次累计费用。
function Rules.GetUpgradeTarget(level, quality, count)
    local total = 0
    for step = 1, count do
        local price = Rules.GetUpgradePrice(level, quality)
        if total + price >= math.huge or Rules.GetUpgradePrice(level + 1, quality) >= math.huge then
            break
        end
        total += price
        level += 1
    end
    return level, total
end

--- 不同剑胚的冲档区间长度不同，首锤和满档前最后一锤分别对应消失曲线的两端。
--- @param quality number 锤击前品质。
--- @param threshold number 本轮冲档起点。
--- @param cap number 本轮自动出炉品质。
--- @return number 按冲档进度线性插值的消失率。
local function GetDestroyPercent(quality, threshold, cap)
    local curve = Numerical.forgeHammerCurves
    local position = (quality - threshold) * curve.input.max / (cap - 1 - threshold)
    local low, high = math.floor(position), math.ceil(position)
    local from = FX.CurveSampler:SampleCurveGroupColumn(curve, "destroy", low)
    if low == high then
        return from
    end
    local to = FX.CurveSampler:SampleCurveGroupColumn(curve, "destroy", high)
    return from + (to - from) * (position - low)
end

--- 冲档前必升品。冲档后先预留破损率，再把超过单锤上限的成功率转为不变。
--- @param data table 当前未满档的锻造记录。
--- @param guaranteed boolean? 当前是否为保证成功的首轮引导锤击或调试锤击。
--- @return table? 可锤击时返回 success、unchanged、broken、destroy 四项百分比。
function Rules.GetForgeProbabilities(data, guaranteed)
    local cap = Rules.GetForgeQualityCap(data.forgeLevel)
    if data.Quality < Rules.StartingQuality or data.Quality >= cap then
        return nil
    end
    local threshold = Rules.GetForgeThreshold(data)
    if guaranteed or data.Quality < threshold then
        return {success = 100, unchanged = 0, broken = 0, destroy = 0}
    end

    local level, blank = data.forgeLevel, data.blankLuckLevel
    local base = FX.CurveSampler:SampleCurveGroupColumn(forgeCurve, "qualityBase", level)
    local unchanged = FX.CurveSampler:SampleCurveGroupColumn(Numerical.forgeHammerCurves, "unchanged",
        math.max(0, data.Quality - base))
    local destroy = GetDestroyPercent(data.Quality, threshold, cap)
    -- 同级匹配，首级期望仍从曲线基准 0 起算。
    local center = FX.CurveSampler:SampleCurveGroupColumn(forgeCurve, "qualityBase", math.min(blank, level))
        + Numerical.forgeExpectedGain
    local curve = Numerical.forgeRateCurve
    local weight = FX.CurveSampler:SampleCurve(curve, math.clamp(data.Quality - center, curve.input.min, curve.input.max))
    local rate = weight * (100 - unchanged) / 100
    if blank < level and Rules.GetNextForgeQuality(data) > Rules.GetForgeQualityCap(blank) then
        rate = math.max(Numerical.forgeOverMin, rate * (Numerical.forgeDecay / 100) ^ (level - blank))
    else
        local bonus = Numerical.forgeBlankBonus
        if blank >= level then
            bonus = math.clamp((blank - level) * bonus, 0, Numerical.forgeBonusCap)
        end
        rate = math.max(Numerical.forgeMinSuccess, rate + bonus)
    end
    local available = 100 - unchanged - destroy
    local adjusted = math.min(rate, available - Numerical.forgeMinBroken)
    local success = math.min(Numerical.forgeMaxSuccess, adjusted)
    return {success = success, unchanged = unchanged + (adjusted - success),
        broken = available - adjusted, destroy = destroy}
end

--- 出售折算收益只叠加钻石倍率，未领金币按原额返还。
--- @param sword table 已校验的成品属性。
--- @param paidMultiplier number 出售时的钻石倍率。
--- @return number 本次回收金币。
function Rules.GetSellPrice(sword, paidMultiplier)
    return Rules.GetIncome(sword) * paidMultiplier * Config.SwordSellIncomeSeconds + sword.StoredMoney
end

return Rules
