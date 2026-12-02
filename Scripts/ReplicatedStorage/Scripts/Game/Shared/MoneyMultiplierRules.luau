-- 存档档位 1 对应原有的 2 倍收益，后续各档沿用 Y2 收益曲线。
local FX = _G.FX
local Numerical = FX.Loader:RequireShared("Scripts.Game.Configs.NumericalConfig")
local Common = _G.GameConfig.CommonConfig
local Rules = {MaxTier = 8}

--- 按玩法表配置计算同服好友加成；好友状态未就绪时不加成。
--- @param friendCount number? 当前同服好友数。
--- @return number 好友提供的额外收益倍率。
function Rules.GetFriendBonus(friendCount)
    return math.min(friendCount or 0, Common.FriendIncomeBonusMaxPlayers) * Common.FriendIncomeBonusPerPlayer
end

--- 取当前槽位收益倍率，最高 256 倍。
--- @param tier number 玩家持久化档位。
--- @return number 当前倍率。
function Rules.GetMultiplier(tier)
    local curveTier = math.clamp(tier, 1, Rules.MaxTier)
    return FX.CurveSampler:SampleCurveGroupColumn(Numerical.paidMultiplierCurves, "multiplier", curveTier)
end

--- 按目标档位取价格，保留各倍率原定的价格。
--- @param tier number 玩家当前档位。
--- @return number? 达到上限时无下一档价格。
function Rules.GetNextPrice(tier)
    if tier >= Rules.MaxTier then
        return nil
    end
    return FX.CurveSampler:SampleCurveGroupColumn(Numerical.paidMultiplierCurves, "diamondCost", tier + 1)
end

return Rules
