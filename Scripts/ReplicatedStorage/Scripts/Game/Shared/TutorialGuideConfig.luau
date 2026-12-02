-- 引导目标与主漏斗的稳定编号。
local Tutorial = {
    Version = "Y2_V2",
    RequiredOre = 1,
    InitialSlots = _G.GameConfig.CommonConfig.BaseInitialSlots,
    Funnel = {
        {"1", "首次进入游戏"},
        {"FirstSeat", "首次坐上矿场座位"},
        {"FirstFire", "首次发射抓爪"},
        {"FirstCatch", "首次抓到矿石"},
        {"FirstKeep", "首次保留矿石"},
        {"3", "首次把矿石带回基地"},
        {"4", "获得第一个模具"},
        {"5", "首次放入自制模具"},
        {"FirstStrike", "首次敲打自制武器"},
        {"6", "获得第一把自制武器"},
        {"7", "摆放第一把自制武器"},
        {"8", "领取首笔槽位收益"},
        {"9", "首次升级自制武器"},
        {"10", "首次升级熔炉幸运"},
        {"11", "解锁新槽位并完成首轮"},
    },
    FollowUpFunnel = {
        {"11", "完成首轮引导"},
        {"FollowUpSeat", "再次坐上矿场座位"},
        {"FollowUpFire", "再次发射抓爪"},
        {"FollowUpCatch", "再次抓到矿石"},
        {"FollowUpKeep", "再次保留矿石"},
        {"FollowUpOre", "再次把矿石带回基地"},
        {"SecondMold", "获得第二个模具"},
        {"SecondForge", "再次放入自制模具"},
        {"12", "获得第二把自制武器"},
        {"SecondPlaced", "槽内有两把自制武器"},
        {"13", "再次升级自制武器"},
        {"Placed3", "槽内有三把自制武器"},
        {"Placed4", "槽内有四把自制武器"},
        {"Placed5", "槽内有五把自制武器"},
        {"18", "六槽填满自制武器"},
    },
}

--- 赠送剑胚和初始赠剑没有当前玩家的完整打造来源。
--- @param sword table? 槽位或背包内保存的成品属性。
--- @param userId number 当前玩家。
--- @return boolean 是否由本人制胚并锻造。
function Tutorial.IsSelfMade(sword, userId)
    return sword ~= nil and sword.MakerUserId == userId and type(sword.ForgeRoundId) == "string"
end

return Tutorial
