-- 熔炉判定区按体型从小到大排列，指针在两端折返。
local Rules = {
    SweepSeconds = 2,
    MaxSizeDiamondCost = _G.GoodsConfig.GemGoodsData[203].Price,
    Zones = {
        {Weight = 55, MinSize = 100, MaxSize = 149},
        {Weight = 28, MinSize = 150, MaxSize = 199},
        {Weight = 12, MinSize = 200, MaxSize = 249},
        {Weight = 5, MinSize = 250, MaxSize = 300},
    },
}
Rules.MaxSizePercent = Rules.Zones[#Rules.Zones].MaxSize

local totalWeight = 0
for _, zone in ipairs(Rules.Zones) do
    assert(zone.Weight > 0, "Smelt zone weights must be positive")
    totalWeight += zone.Weight
end
local cumulativeWeight = 0
for _, zone in ipairs(Rules.Zones) do
    zone.Lower = cumulativeWeight / totalWeight
    cumulativeWeight += zone.Weight
    zone.Upper = cumulativeWeight / totalWeight
end

--- 旧剑胚和旧成品没有体型记录，按原始大小计算。
--- @param sizePercent any 保存的武器体型。
--- @return number 有效的体型百分数。
function Rules.GetSizePercent(sizePercent)
    if type(sizePercent) == "number" and sizePercent >= 100 and sizePercent <= Rules.MaxSizePercent and sizePercent % 1 == 0 then
        return sizePercent
    end
    return 100
end

--- 体型百分数用于模型缩放；收益加成按较缓的曲线计算。
--- @param sizePercent number? 保存的武器体型百分数。
--- @return number 体型对武器秒收益的倍率。
function Rules.GetSizeIncomeMultiplier(sizePercent)
    return 1 + (Rules.GetSizePercent(sizePercent) - 100) / 400
end

--- 将同步时钟转为端点连续、等速往返的进度。
--- @param origin number 当前熔炼轮次的扫条时间原点。
--- @param now number 当前帧或点击的服务器同步时间。
--- @return number [0, 1] 内的指针位置。
function Rules.GetProgress(origin, now)
    local phase = ((now - origin) / Rules.SweepSeconds) % 2
    return 1 - math.abs(1 - phase)
end

--- 区间分界归入更高一档，终点仍归最高档。
--- @param progress number 往返指针位置。
--- @return number 从小到大排列的体型区序号。
function Rules.GetZoneIndex(progress)
    for index, zone in ipairs(Rules.Zones) do
        if progress < zone.Upper then
            return index
        end
    end
    return #Rules.Zones
end

--- 以面板实际显示的整数百分数切档，避免数字与档名错一帧。
--- @param sizePercent number 当前展示的整数体型百分数。
--- @return number 从普通到完美的体型档位。
function Rules.GetSizeZoneIndex(sizePercent)
    for index, zone in ipairs(Rules.Zones) do
        if sizePercent <= zone.MaxSize then
            return index
        end
    end
    return #Rules.Zones
end

return Rules
