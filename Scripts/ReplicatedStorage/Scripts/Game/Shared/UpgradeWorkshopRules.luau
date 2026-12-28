-- 工坊各项从 1 级起算，存档和升级请求记录已升级次数。
local FX = _G.FX
local Numerical = FX.Loader:RequireShared("Scripts.Game.Configs.NumericalConfig")
local SwordRules = FX.Loader:RequireFromParent(script, "SwordRules")
local Rules = {
    BasePrices = {
        forge = Numerical.forgeUpgradePriceCurve,
        income = Numerical.incomeUpgradePriceCurve,
        strength = Numerical.strengthUpgradePriceCurve,
        carry = Numerical.carryUpgradePriceCurve,
    },
}
local strengthCurve = Numerical.strengthUpgradeCurves
-- 存档只记购买次数，模拟器的初始力量已占用对应等级的报价。
local initialStrength = Numerical.initialStrengthLevel
-- 服务端巡航基速与工坊倍率共用曲线起点。
Rules.BaseCartSpeed = FX.CurveSampler:SampleCurveGroupColumn(strengthCurve, "cartSpeed", strengthCurve.input.min)


--- 平滑全部档位的对数涨幅，返回每笔目标价格的自然对数。
local function Smooth(tiers, count, steps)
    local x, y, z, weights = {}, {}, {}, {}
    for _, t in ipairs(tiers) do
        for i = t.first, t.last do
            x[i], y[i] = t.mean, t.mean
        end
    end

    for step = 0, steps - 1 do
        for i = 1, count do
            z[i] = y[i]
        end
        -- 统一处理相邻三笔，包含所有跨档位置。
        for i = 2, count - 1 do
            local d = (y[i-1] - 2*y[i] + y[i+1]) / 16
            z[i-1] = z[i-1] - d
            z[i] = z[i] + 2*d
            z[i+1] = z[i+1] - d
        end
        for i = 2, count do
            local gap = math.log(1 + math.exp(-z[i-1]))
            local diff = (z[i-1] + gap - z[i]) / 2
            if diff > 0 then
                z[i-1], z[i] = z[i-1] - diff, z[i] + diff
            end
        end

        -- 按各笔在总价中的权重修正预算偏差。
        for _, t in ipairs(tiers) do
            local sum, squares = 0, 0
            for i = t.first, t.last do
                z[i] = math.max(0, math.min(t.limit, z[i]))
                local w = math.exp(z[i] - t.mean)
                weights[i] = w
                sum, squares = sum + w, squares + w*w
            end
            local err = math.log(sum / t.n)
            for i = t.first, t.last do
                z[i] = z[i] - err * weights[i] * sum / squares
            end
        end
        local momentum = math.min(0.99, step / (step + 3))
        for i = 1, count do
            y[i] = z[i] + momentum * (z[i] - x[i])
        end
        x, z = z, x
    end
    return x
end

--- 按力量等级范围均分预算档，使用各档能精确结算的金币单位。
--- @return table 升级次数加一到金币报价的映射。
local function BuildStrengthPrices()
    local budgets = Rules.BasePrices.strength
    local count = strengthCurve.input.max - strengthCurve.input.min
    local n = count / (budgets.input.max - budgets.input.min + 1)
    assert(n >= 1 and n % 1 == 0, "力量升级次数须能等分到各档")
    local tiers = {}
    for tier = budgets.input.min, budgets.input.max do
        local total = FX.CurveSampler:SampleCurve(budgets, tier)
        assert(total > 0 and total % 1 == 0, "力量预算须为正整数")
        local unit = 1
        while total / unit >= 2^53 do
            unit *= 2
        end
        local mean = math.log(total / n)
        local first = #tiers * n + 1
        table.insert(tiers, {
            first = first, last = first + n - 1, n = n,
            unit = unit, extra = total / unit - n * (n + 1) / 2,
            mean = mean, limit = mean + math.log(n),
        })
    end

    local x = Smooth(tiers, count, math.min(12000, 6*n*n + 100))
    local prices, last = {}, 0
    for k, t in ipairs(tiers) do
        local grid = 2^math.max(0, math.floor(t.mean / math.log(2)) - 28)
        local left = t.extra
        local nextTier = tiers[k+1]
        local cap = left
        if nextTier then
            cap = math.ceil((math.floor(nextTier.extra / n) + 1) * nextTier.unit / t.unit) - 1 - n
        end
        local q = math.floor(last / t.unit)
        assert(q <= math.floor(left / n) and cap >= math.ceil(left / n), "力量预算无法递增，检查档位 " .. k)
        for j = 1, n do
            local m = n - j + 1
            local target = math.round(math.exp(x[t.first+j-1]) / grid) * grid / t.unit - j
            q = math.max(q, left - (m-1)*cap, math.min(target, math.floor(left / m)))
            last = (j + q) * t.unit
            prices[t.first+j-1] = last
            left -= q
        end
    end
    return prices
end

local strengthPrices = BuildStrengthPrices()

--- 各升级项受价格曲线限制，锻造等级开放到能产出最后一把配置武器为止。
--- @param upgradeId string 固定升级 ID。
--- @return number 该项存档等级上限。
function Rules.GetMaxLevel(upgradeId)
    local curveMax = Rules.BasePrices[upgradeId].input.max
    if upgradeId == "forge" then
        return math.min(curveMax, Numerical.forgeQualityCurves.input.max - 1, SwordRules.GetMaxForgeUpgrades())
    elseif upgradeId == "income" then
        return math.min(curveMax, Numerical.incomeUpgradeCurves.input.max - 1)
    elseif upgradeId == "carry" then
        return curveMax
    end
    return strengthCurve.input.max - initialStrength
end

--- 按购买前的升级次数报价；力量逐级分摊，其余直接采样。
--- @param upgradeId string 固定升级 ID。
--- @param level number 当前整数等级。
--- @return number 升到下一级的金币消耗。
function Rules.GetPrice(upgradeId, level)
    if upgradeId == "strength" then
        return strengthPrices[initialStrength + level + 1]
    end
    return FX.CurveSampler:SampleCurve(Rules.BasePrices[upgradeId], level + 1)
end

--- 逐级累加报价，锻造免费和动力补贴都只影响首级。
--- @param upgradeId string 工坊项目。
--- @param level number 已购买次数。
--- @param money number 可用余额。
--- @param free boolean 是否免费升级。
--- @param subsidized boolean? 当前项目是否已解锁教学优惠。
--- @param limit number? 本次最多购买次数，默认到满级。
--- @return number 可购买次数。
--- @return number 合计费用。
--- @return number 下一级单价。
function Rules.GetOffer(upgradeId, level, money, free, subsidized, limit)
    local remaining = Rules.GetMaxLevel(upgradeId) - level
    local count = math.min(remaining, limit or remaining)
    if count <= 0 then
        return 0, 0, 0
    end
    if free then
        return count, 0, 0
    end
    local first = Rules.GetPrice(upgradeId, level)
    if subsidized and upgradeId == "forge" and level == 0 then
        first = 0
    elseif subsidized and upgradeId == "strength" and level == 0 then
        first = math.min(first, money)
    end
    if first > money then
        return 0, 0, first
    end
    local total = first
    for offset = 1, count - 1 do
        local nextTotal = total + Rules.GetPrice(upgradeId, level + offset)
        if nextTotal > money then
            return offset, total, first
        end
        total = nextTotal
    end
    return count, total, first
end

--- 按目标槽位编号采样解锁价格，初始开放的槽位也占用曲线编号。
--- @param slotId number 展示台的全局槽位编号。
--- @return number 解锁该槽位所需的金币。
function Rules.GetSlotUnlockPrice(slotId)
    local curve = Numerical.slotUnlockCurve
    assert(slotId >= curve.input.min and slotId <= curve.input.max, "槽位编号超出解锁曲线范围")
    return FX.CurveSampler:SampleCurve(curve, slotId)
end

--- 按当前收益升级次数采样对应的收益倍率。
--- @param level number 当前整数等级。
--- @return number 玩家收益倍率，不用于熔炉或锻造等级。
function Rules.GetMultiplier(level)
    local curve = Numerical.incomeUpgradeCurves
    return FX.CurveSampler:SampleCurveGroupColumn(curve, "effect", level + 1)
end

--- 把模拟器车速换算成相对曲线起点的倍数。
--- @param level number 存档中的力量升级次数。
--- @return number 前进、倒车和冲刺使用的速度倍率。
function Rules.GetCartSpeedMultiplier(level)
    local strength = initialStrength + level
    return FX.CurveSampler:SampleCurveGroupColumn(strengthCurve, "cartSpeed", strength) / Rules.BaseCartSpeed
end

--- 将模拟器的力量门槛换算成工坊显示等级，初始力量无需购买。
--- @param zone number 矿区配置序号。
--- @return number 允许矿车进入该矿区的最低显示等级。
function Rules.GetMineRequiredStrength(zone)
    local required = FX.CurveSampler:SampleCurveGroupColumn(Numerical.mineGateCurves, "requiredStrength", zone)
    return Rules.GetLevel(math.max(0, required - initialStrength))
end

--- 从首个矿区逐门判断，福利矿石和矿车通行共用力量门槛。
--- @param strength number 存档中的力量升级次数。
--- @return number 当前力量可到达的最高矿区编号。
function Rules.GetMaxReachableMineLevel(strength)
    local level = Rules.GetLevel(strength)
    local zones = _G.GameConfig.MineLevelData
    for zone = 2, #zones do
        if zones[zone].GateTemplate and level < Rules.GetMineRequiredStrength(zone) then
            return zone - 1
        end
    end
    return #zones
end

--- 三项以最低大级为准，先到下一档的项目等待其余两项；携带量独立。
--- @param upgradeId string 工坊项目。
--- @param levels table 四项已购买次数。
--- @return number 本轮允许达到的最高购买次数。
--- @return number? 三项共同的下一目标大级，独立项目和最后一轮无目标。
function Rules.GetRoundLimit(upgradeId, levels)
    local maximum = Rules.GetMaxLevel(upgradeId)
    if upgradeId == "carry" then
        return maximum
    end
    local tier = math.min(Rules.GetMaxReachableMineLevel(levels.strength),
        Rules.GetLevel(levels.forge), Rules.GetLevel(levels.income))
    if tier >= #_G.GameConfig.MineLevelData then
        return maximum
    end
    local target = tier + 1
    local limit = if upgradeId == "strength" then Rules.GetMineRequiredStrength(target) - 1 else target - 1
    return math.min(maximum, limit), target
end

--- 将工坊存档的升级次数换算为从 1 级起步的显示等级。
--- @param level number 存档中的零起点升级等级。
--- @return number 工坊显示等级。
function Rules.GetLevel(level)
    return level + 1
end

--- 剑胚继承矿石等级，GM 两端使用当前矿区的等级范围。
--- @return number 剑胚幸运等级上限。
function Rules.GetMaxBlankLuckLevel()
    return #_G.GameConfig.MineLevelOreData
end

return Rules
