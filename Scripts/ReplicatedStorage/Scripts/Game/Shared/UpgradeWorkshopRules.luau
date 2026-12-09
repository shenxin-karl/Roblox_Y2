-- 工坊升级沿用零级存档；采样模拟器时转换为从1开始的等级。
local FX = _G.FX
local Numerical = FX.Loader:RequireShared("Scripts.Game.Configs.NumericalConfig")
local SwordRules = FX.Loader:RequireFromParent(script, "SwordRules")
local Rules = {
    BasePrices = {
        forge = {curve = Numerical.upgradePriceCurves, column = "forgingPrice"},
        income = {curve = Numerical.upgradePriceCurves, column = "basePrice"},
        strength = {curve = Numerical.strengthUpgradeCurves, column = "upgradeCost"},
    },
    FurnaceLevel = Numerical.smeltingUpgradeCurves.input.min,
}
local blankLuckOffsetMax = 2
local speedCurve = Numerical.speedUpgradeCurves
local initialCartSpeed = FX.CurveSampler:SampleCurveGroupColumn(speedCurve, "effect", speedCurve.input.min)

--- 各升级项受价格曲线限制，锻造还须覆盖每轮完整的武器品质区间。
--- @param upgradeId string 固定升级 ID。
--- @return number 该项存档等级上限。
function Rules.GetMaxLevel(upgradeId)
    local curveMax = Rules.BasePrices[upgradeId].curve.input.max
    if upgradeId == "forge" then
        return math.min(curveMax, Numerical.forgeQualityCurves.input.max - 1, SwordRules.GetMaxForgeUpgrades())
    elseif upgradeId == "income" then
        return math.min(curveMax, Numerical.incomeUpgradeCurves.input.max - 1)
    end
    return curveMax - 1
end

--- 力量按目标等级报价，其余条目按购买前的显示等级报价。
--- @param upgradeId string 固定升级 ID。
--- @param level number 当前整数等级。
--- @return number 升到下一级的金币消耗。
function Rules.GetPrice(upgradeId, level)
    local price = Rules.BasePrices[upgradeId]
    local sampleLevel = level + (if upgradeId == "strength" then 2 else 1)
    return FX.CurveSampler:SampleCurveGroupColumn(price.curve, price.column, sampleLevel)
end

--- 旧档的超上限等级保留，收益效果取模拟器曲线的最后一档。
--- @param level number 当前整数等级。
--- @return number 玩家收益倍率，不用于熔炉或锻造等级。
function Rules.GetMultiplier(level)
    local curve = Numerical.incomeUpgradeCurves
    return FX.CurveSampler:SampleCurveGroupColumn(curve, "effect", math.min(level + 1, curve.input.max))
end

--- 把模拟器车速换算成相对初始车速的倍数，沿用 Roblox 轨道的基准速度。
--- 曲线只接受整数档位，在相邻车速之间插值以保留力量升级的连续收益。
--- @param level number 存档中的力量升级次数，完整力量区间映射到车速曲线区间。
--- @return number 前进、倒车和冲刺使用的速度倍率。
function Rules.GetCartSpeedMultiplier(level)
    local progress = math.clamp(level / Rules.GetMaxLevel("strength"), 0, 1)
    local input = speedCurve.input
    local sampleLevel = input.min + (input.max - input.min) * progress
    local lowerLevel = math.floor(sampleLevel)
    local lowerSpeed = FX.CurveSampler:SampleCurveGroupColumn(speedCurve, "effect", lowerLevel)
    local upperSpeed = FX.CurveSampler:SampleCurveGroupColumn(speedCurve, "effect", math.ceil(sampleLevel))
    return (lowerSpeed + (upperSpeed - lowerSpeed) * (sampleLevel - lowerLevel)) / initialCartSpeed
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
