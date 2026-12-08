-- 武器品质、逐锤概率与收益规则；静态武器映射来自 XLSX，成长曲线来自模拟器。
local FX = _G.FX
local Config = _G.GameConfig.CommonConfig
local Numerical = FX.Loader:RequireShared("Scripts.Game.Configs.NumericalConfig")
local SmeltRules = FX.Loader:RequireFromParent(script, "SmeltRules")
local Rules = {ItemId = 1003, BlankItemId = Config.SwordBlankItemId, MaxForgeStep = 8}
local QualityPerForgeUpgrade = 4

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

--- 从合并矿石配置查找武器词条对应的变异。
--- @param mutationId string 武器词条中的变异 ID。
--- @return table? 对应矿石配置；未知 ID 返回 nil。
function Rules.GetMutation(mutationId)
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
    if not mutation or type(blankLuckLevel) ~= "number" or blankLuckLevel < 1
        or blankLuckLevel >= math.huge or blankLuckLevel % 1 ~= 0 then
        return nil
    end
    return {MutationId = mutationId, blankLuckLevel = blankLuckLevel, Quality = extra.Quality,
        SizePercent = SmeltRules.GetSizePercent(extra.SizePercent),
        MakerUserId = extra.MakerUserId, ForgeRoundId = extra.ForgeRoundId, AfterTutorial = extra.AfterTutorial}
end

--- 校验背包与槽位之间转移的武器成长，拒绝损坏存档参与交易。
--- @param sword table? 武器成长数据。
--- @return boolean 等级和累计金币是否有效。
function Rules.IsValid(sword)
    return type(sword) == "table" and type(sword.Level) == "number"
        and sword.Level >= 1 and sword.Level % 1 == 0 and sword.Level < math.huge
        and type(sword.StoredMoney) == "number" and sword.StoredMoney >= 0
        and sword.StoredMoney < math.huge and Rules.GetTraits(sword) ~= nil
        and type(sword.Quality) == "number" and _G.GameConfig.WeaponData[sword.Quality] ~= nil
        and Rules.GetIncome(sword) < math.huge
        and Rules.GetUpgradePrice(sword.Level) < math.huge
end

--- 基础秒收益按品质计算，再乘武器等级、变异和体型；玩家倍率由调用方加入。
--- @param sword table 含 Quality、Level、MutationId 和可选 SizePercent 的成品属性。
--- @return number 未格式化的单把秒收益。
function Rules.GetIncome(sword)
    local mutationMultiplier = Rules.GetMutation(sword.MutationId).mutationMultiplier
    local sizeMultiplier = SmeltRules.GetSizeIncomeMultiplier(sword.SizePercent)
    return Config.SwordIncomeCoefficient ^ sword.Quality
        * FX.CurveSampler:SampleCurveGroupColumn(Numerical.swordUpgradeCurves, "levelMultiplier", sword.Level)
        * mutationMultiplier * sizeMultiplier
end

--- 连续武器品质必须覆盖每个锻造等级完整的 +0 到 +8 区间。
--- @return number 武器资源支持的最多锻造升级次数。
function Rules.GetMaxForgeUpgrades()
    return math.floor((#_G.GameConfig.WeaponData - Rules.MaxForgeStep) / QualityPerForgeUpgrade)
end

--- 已购锻造升级每级抬高四档品质，开局最低品质为 1。
--- @param forgeLevel number 开锻时的锻造等级，从 1 开始。
--- @param forgeStep number 本轮成功锤击次数，从 0 开始。
--- @return number 对应的成品武器品质。
function Rules.GetForgeQuality(forgeLevel, forgeStep)
    return math.max(1, (forgeLevel - 1) * QualityPerForgeUpgrade + forgeStep)
end

--- 锻造起始品质与剑胚幸运等级无关。
--- @param forgeLevel number 实际锻造等级。
--- @return number 剑胚上台后的起始品质。
function Rules.GetStartingQuality(forgeLevel)
    return Rules.GetForgeQuality(forgeLevel, 0)
end

--- 预览和结算共用同一次成功锤击的品质换算。
--- @param data table 当前锻造记录。
--- @return number 下一次成功对应的成品品质。
function Rules.GetNextForgeQuality(data)
    return Rules.GetForgeQuality(data.forgeLevel, data.ForgeStep + 1)
end

--- 从模拟器导出的武器升级曲线读取当前等级对应费用。
--- @param level number 升级前剑的等级。
--- @return number 升到下一级需要的金币数。
function Rules.GetUpgradePrice(level)
    return FX.CurveSampler:SampleCurveGroupColumn(Numerical.swordUpgradeCurves, "upgradeCost", level)
end

--- 线性费用用等差求和和二分搜索，避免大额余额时逐级循环卡住服务器。
--- @param level number 当前武器等级。
--- @param balance number 当前可用金币。
--- @return number? 最高可负担等级，若费用曲线不再是线性整数则不做批量结算。
--- @return number? 升到该等级的总价。
function Rules.GetAffordableUpgrade(level, balance)
    local group = Numerical.swordUpgradeCurves
    local column = group.columns[1]
    local formula = column.formula
    if column.key ~= "upgradeCost" or formula.kind ~= "Power"
        or formula.power.kind ~= "constant" or formula.power.value ~= 1
        or formula.multiplier.kind ~= "constant" or formula.multiplier.value <= 0
        or formula.multiplier.value % 1 ~= 0 or formula.base % 1 ~= 0
        or group.input.max ~= nil or group.input.min ~= 1 then
        return nil
    end
    local step = formula.multiplier.value
    local firstPrice = Rules.GetUpgradePrice(level)
    local low, high = 0, math.max(0, 9007199254740991 - level)
    while low < high do
        local count = low + math.ceil((high - low) / 2)
        local total = count * (firstPrice + (count - 1) * step / 2)
        if total <= balance then
            low = count
        else
            high = count - 1
        end
    end
    return level + low, low * (firstPrice + (low - 1) * step / 2)
end

--- 按锻造设计返回单锤百分比；剑胚幸运等级只在成功与破损之间转移概率，变异不参与。
--- @param data table 当前未满档的锻造记录。
--- @param guaranteed boolean? 当前是否为保证成功的首轮引导锤击或调试锤击。
--- @return table success、unchanged、broken、destroy 四项百分比。
function Rules.GetForgeProbabilities(data, guaranteed)
    if guaranteed then
        return {success = 100, unchanged = 0, broken = 0, destroy = 0}
    end
    local step = data.ForgeStep
    local index = step + 1
    local success = ({94, 93, 91, 88, 70, 50, 30, 10})[index]
    local unchanged = ({5, 5, 5, 5, 5, 15, 25, 40})[index]
    local destroy = ({0, 0, 0, 0, 3, 5, 10, 15})[index]
    if step >= 4 then
        local luckDifference = math.clamp(data.blankLuckLevel - data.forgeLevel, -10, 10)
        success = luckDifference > 0 and math.min(success * (1 + 0.2 * luckDifference), 100 - unchanged - destroy)
            or success * (1 + 0.05 * luckDifference)
    end
    return {success = success, unchanged = unchanged, broken = 100 - unchanged - destroy - success, destroy = destroy}
end

--- 出售仅回收武器自身一分钟收益和未领金币，不受玩家及付费倍率影响。
--- @param sword table 已校验的成品属性。
--- @return number 本次回收金币。
function Rules.GetSellPrice(sword)
    return Rules.GetIncome(sword) * Config.SwordSellIncomeSeconds + sword.StoredMoney
end

return Rules
