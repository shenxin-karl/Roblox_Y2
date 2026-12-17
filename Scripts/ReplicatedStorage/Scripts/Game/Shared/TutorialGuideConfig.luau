-- 引导目标与主漏斗的稳定编号。
local Tutorial = {
    Version = "Y2_V2",
    RequiredOre = 1,
    InitialSlots = _G.GameConfig.CommonConfig.BaseInitialSlots,
    FollowUpWeaponGoal = 6, -- 第 18 步的六槽统计口径独立于初始开放槽位数。
    Funnel = {
        {"1", "首次进入游戏"},
        {"FirstPickup", "首次搬起矿石"},
        {"3", "首次把矿石带回基地"},
        {"FirstSmelt", "首次开始熔炉判定"},
        {"FirstJudged", "首次完成熔炉判定"},
        {"4", "获得第一个模具"},
        {"5", "首次放入自制模具"},
        {"FirstStrike", "首次敲打自制武器"},
        {"6", "获得第一把自制武器"},
        {"7", "摆放第一把自制武器"},
        {"8", "领取首笔槽位收益"},
        {"9", "首次升级自制武器"},
        {"Unlock", "首次解锁新槽位"},
        {"11", "升级矿车动力并完成首轮"},
    },
    FollowUpFunnel = {
        {"11", "完成首轮引导"},
        {"FollowUpPickup", "再次搬起矿石"},
        {"FollowUpOre", "再次把矿石带回基地"},
        {"FollowUpSmelt", "再次开始熔炉判定"},
        {"FollowUpJudged", "再次完成熔炉判定"},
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

--- 首次交矿前的自动返程只接送一次，隐藏教学不改变接送资格。
--- @param progress table 当前玩家的进度。
--- @return boolean 当前是否仍在首次搬运教学。
function Tutorial.CanReturnHome(progress)
    local reached = progress.Reached
    return not progress.ReturnedHome and not reached["3"] and not reached["6"] and not reached["11"]
        and not reached["7"] and not progress.PlacedSelfMade and not progress.OwnedSelfMade and progress.Crafted == 0
end

--- 教学资格独立于旧漏斗的单领、自制升级和点击顺序。
--- @param progress table 已提交的玩家进度。
--- @return boolean 已实际收过槽位收益。
function Tutorial.HasCollected(progress)
    return progress.Collected == true or progress.Reached["8"] ~= nil
end

--- @param progress table 已提交的玩家进度。
--- @return boolean 任意武器已升级。
function Tutorial.HasUpgraded(progress)
    return (progress.WeaponUpgrades or 0) > 0 or progress.Reached["9"] ~= nil
end

--- @param progress table 已提交的玩家进度。
--- @return boolean 已具备首轮动力教学资格。
function Tutorial.NeedsStrengthUpgrade(progress)
    local reached = progress.Reached
    return reached["11"] == nil and reached["10"] == nil and progress.FirstSlot ~= nil
        and (progress.PlacedSelfMade or reached["7"] ~= nil)
        and Tutorial.HasCollected(progress) and Tutorial.HasUpgraded(progress)
end

return Tutorial
