-- 熔炉试玩的判定区按指针行进顺序排列，末端回到第一区。
local Rules = {
    SweepSeconds = 2,
    Zones = {
        {Weight = 55, MinSize = 100, MaxSize = 149},
        {Weight = 28, MinSize = 150, MaxSize = 199},
        {Weight = 12, MinSize = 200, MaxSize = 249},
        {Weight = 5, MinSize = 250, MaxSize = 300},
    },
}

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
    if type(sizePercent) == "number" and sizePercent >= 100 and sizePercent <= 300 and sizePercent % 1 == 0 then
        return sizePercent
    end
    return 100
end

--- 将同步时钟转为从起点到终点的循环进度。
--- @param origin number 当前熔炼轮次的扫条时间原点。
--- @param now number 当前帧或点击的服务器同步时间。
--- @return number [0, 1) 内的指针位置。
function Rules.GetProgress(origin, now)
    return ((now - origin) / Rules.SweepSeconds) % 1
end

--- 边界点归入下一个区，回卷后的零点归入第一区。
--- @param progress number 循环指针位置。
--- @return number 从小到大排列的体型区序号。
function Rules.GetZoneIndex(progress)
    for index, zone in ipairs(Rules.Zones) do
        if progress < zone.Upper then
            return index
        end
    end
    return #Rules.Zones
end

return Rules
