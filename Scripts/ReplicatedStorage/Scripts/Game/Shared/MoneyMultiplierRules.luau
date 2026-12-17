-- 未购买时按第 0 档结算，首次购买后进入第 1 档。
local FX = _G.FX
local Numerical = FX.Loader:RequireShared("Scripts.Game.Configs.NumericalConfig")
local Common = _G.GameConfig.CommonConfig
local Curves = Numerical.paidMultiplierCurves
local Rules = {MaxTier = math.min(Common.PaidMultiplierMaxTier, Curves.input.max)}

--- 按玩法表配置计算同服好友加成；好友状态未就绪时不加成。
--- @param friendCount number? 当前同服好友数。
--- @return number 好友提供的额外收益倍率。
function Rules.GetFriendBonus(friendCount)
    return math.min(friendCount or 0, Common.FriendIncomeBonusMaxPlayers) * Common.FriendIncomeBonusPerPlayer
end

--- 按已开放的最高档位限制结算，保留玩家原有档位。
--- @param tier number 玩家持久化档位。
--- @return number 当前倍率。
function Rules.GetMultiplier(tier)
    local curveTier = math.clamp(tier, 0, Rules.MaxTier)
    return FX.CurveSampler:SampleCurveGroupColumn(Curves, "multiplier", curveTier)
end

--- 按目标档位取价格，保留各倍率原定的价格。
--- @param tier number 玩家当前档位。
--- @return number? 达到上限时无下一档价格。
function Rules.GetNextPrice(tier)
    if tier >= Rules.MaxTier then
        return nil
    end
    return FX.CurveSampler:SampleCurveGroupColumn(Curves, "diamondCost", tier + 1)
end

return Rules
