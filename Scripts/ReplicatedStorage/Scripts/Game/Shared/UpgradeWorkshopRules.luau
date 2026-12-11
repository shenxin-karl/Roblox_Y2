-- 工坊升级沿用零级存档；采样模拟器时转换为从1开始的等级。
local FX = _G.FX
local Numerical = FX.Loader:RequireShared("Scripts.Game.Configs.NumericalConfig")
local SwordRules = FX.Loader:RequireFromParent(script, "SwordRules")
local Rules = {
    BasePrices = {
        forge = Numerical.forgeUpgradePriceCurve,
        income = Numerical.incomeUpgradePriceCurve,
        strength = Numerical.strengthUpgradePriceCurve,
    },
    FurnaceLevel = 1, -- 当前游戏的熔炉固定为初始等级。
}
local blankLuckOffsetMax = 2
local strengthCurve = Numerical.strengthUpgradeCurves
local initialCartSpeed = FX.CurveSampler:SampleCurveGroupColumn(strengthCurve, "cartSpeed", strengthCurve.input.min)

--- 每两个矿区为一档，按累计权重分摊整档预算，沿用上一档末价作为起价。
--- @return table 显示等级到升一级金币价格的映射。
local function BuildStrengthPrices()
    local prices = {}
    local startLevel = strengthCurve.input.min
    local lastPrice = 0
    local weights = Numerical.strengthUpgradeWeightCurve
    local period = weights.input.max + 1
    local budgets = Rules.BasePrices.strength
    for tier = budgets.input.min, budgets.input.max do
        local endLevel = FX.CurveSampler:SampleCurveGroupColumn(Numerical.mineGateCurves, "requiredStrength", tier * 2)
        local count = endLevel - startLevel
        local budget = FX.CurveSampler:SampleCurve(budgets, tier)
        local base = if lastPrice * count <= budget then lastPrice else 0
        local remaining = budget - base * count
        local weight, totalWeight = 0, 0
        for level = startLevel, endLevel - 1 do
            weight += math.max(0, FX.CurveSampler:SampleCurve(weights, level % period))
            totalWeight += weight
            prices[level] = totalWeight
        end
        local previous = 0
        for level = startLevel, endLevel - 1 do
            local share = if totalWeight > 0 then prices[level] / totalWeight else (level - startLevel + 1) / count
            local cumulative = math.round(remaining * share)
            lastPrice = base + cumulative - previous
            prices[level] = lastPrice
            previous = cumulative
        end
        startLevel = endLevel
    end
    return prices
end

local strengthPrices = BuildStrengthPrices()

--- 各升级项受价格曲线限制，锻炉开放到能产出最后一把配置武器的等级。
--- @param upgradeId string 固定升级 ID。
--- @return number 该项存档等级上限。
function Rules.GetMaxLevel(upgradeId)
    local curveMax = Rules.BasePrices[upgradeId].input.max
    if upgradeId == "forge" then
        return math.min(curveMax, Numerical.forgeQualityCurves.input.max - 1, SwordRules.GetMaxForgeUpgrades())
    elseif upgradeId == "income" then
        return math.min(curveMax, Numerical.incomeUpgradeCurves.input.max - 1)
    end
    return strengthCurve.input.max - 1
end

--- 按购买前的显示等级报价；力量逐级分摊，锻造和收益直接采样。
--- @param upgradeId string 固定升级 ID。
--- @param level number 当前整数等级。
--- @return number 升到下一级的金币消耗。
function Rules.GetPrice(upgradeId, level)
    if upgradeId == "strength" then
        return strengthPrices[level + 1]
    end
    return FX.CurveSampler:SampleCurve(Rules.BasePrices[upgradeId], level + 1)
end

--- 按当前收益升级次数采样对应的收益倍率。
--- @param level number 当前整数等级。
--- @return number 玩家收益倍率，不用于熔炉或锻造等级。
function Rules.GetMultiplier(level)
    local curve = Numerical.incomeUpgradeCurves
    return FX.CurveSampler:SampleCurveGroupColumn(curve, "effect", level + 1)
end

--- 把模拟器车速换算成相对初始车速的倍数，沿用 Roblox 轨道的基准速度。
--- @param level number 存档中的力量升级次数。
--- @return number 前进、倒车和冲刺使用的速度倍率。
function Rules.GetCartSpeedMultiplier(level)
    return FX.CurveSampler:SampleCurveGroupColumn(strengthCurve, "cartSpeed", level + 1) / initialCartSpeed
end

--- 读取此矿区入口要求的矿车力量等级。
--- @param zone number 矿区配置序号。
--- @return number 允许矿车进入该矿区的最低显示等级。
function Rules.GetMineRequiredStrength(zone)
    return FX.CurveSampler:SampleCurveGroupColumn(Numerical.mineGateCurves, "requiredStrength", zone)
end

--- 熔炉与锻造分别从1级起步，存档各自记录已升级次数；不修改已有剑胚。
--- @param level number 存档中的零起点升级等级。
--- @return number 实际熔炉等级或锻造等级。
function Rules.GetLevel(level)
    return level + 1
end

--- 返回最高熔炉可产出的剑胚幸运等级，供 GM 两端使用同一范围。
--- @return number 剑胚幸运等级上限。
function Rules.GetMaxBlankLuckLevel()
    return Rules.FurnaceLevel + blankLuckOffsetMax
end

--- 五档按模拟器权重抽取，低于1的结果夹到1，变异由矿石原样继承。
--- @param furnaceLevel number 本次制作使用的实际熔炉等级 L。
--- @param random Random 服务端持有的随机数发生器。
--- @return number 本次剑胚幸运等级 W，与矿石变异无关。
function Rules.RollBlankLuckLevel(furnaceLevel, random)
    local total, weights = 0, {}
    for offset = -blankLuckOffsetMax, blankLuckOffsetMax do
        local weight = FX.CurveSampler:SampleCurve(Numerical.smeltingLuckWeightCurve, offset + 2)
        weights[offset] = weight
        total += weight
    end
    local roll = random:NextNumber() * total
    for offset = -blankLuckOffsetMax, blankLuckOffsetMax do
        roll -= weights[offset]
        if roll < 0 then
            return math.max(1, furnaceLevel + offset)
        end
    end
    return furnaceLevel + blankLuckOffsetMax
end

return Rules
