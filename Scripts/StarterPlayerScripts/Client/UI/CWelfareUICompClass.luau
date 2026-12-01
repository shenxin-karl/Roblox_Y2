-- 福利中心只展示同步档案；每日、签到和在线奖励由服务端领取。
local FX, FC = _G.FX, _G.FC
local Loader = FX.Loader
local Fields = _G.PlayerDataConfig
local Welfare = Loader:RequireShared("Scripts.Game.Shared.WelfareRules")
local Utility = Loader:RequireShared("Scripts.Game.Shared.GameUtility")
local SwordRules = Loader:RequireShared("Scripts.Game.Shared.SwordRules")
Loader:RequireFromParent(script, "Generated.CWelfareView")
local Component = FX.Class("CWelfareUICompClass", "CWelfareView")
local Text = FX.Text
local TranslationTexts = Text.Define("Y2Welfare", {ClaimFailed = "A reward could not be claimed. Please try again."})

--- 绑定生成按钮与档案订阅，初次加入时保持隐藏。
function Component:OnReady()
    Component.Super.OnReady(self)
    self:Hide()
    for index, field in ipairs({Fields.WelfareData, Fields.WelfareTasks}) do
        self:WatchDataChanged(field, function()
            self:UpdateWelfare()
        end)
    end
    self:TrackConnection(FC.Localization.Changed:Connect(function()
        self:UpdateWelfare()
    end))
end

--- 由同步档案生成 View 需要的分组、资格和剩余领取次数。
function Component:UpdateWelfare()
    local data = self:GetTable(Fields.WelfareData)
    local tasks = self:GetTable(Fields.WelfareTasks)
    local passes = {}
    for index, goodsId in ipairs(Welfare.PassIds) do
        local product = _G.GoodsConfig.GoodsData[goodsId]
        local pass = data.Passes[tostring(goodsId)]
        passes[index] = {name = product.Name, amount = product.NumberArray[2],
            remaining = pass and pass.Remaining or 0, claimedToday = pass ~= nil and pass.LastClaimDay >= data.Day}
    end
    self.Config = {
        diamonds = {rewardId = "daily_diamonds", loginAmount = Welfare.DailyAmount, passes = passes},
        groups = Welfare.Groups,
    }
    local amount = data.Day >= 0 and Welfare.GetDailyAmount(data) or 0
    local diamondStatus = data.Day < 0 and "Locked" or (amount > 0 and "Claimable" or "Claimed")
    local onlineMinutes = data.OnlineSeconds / 60
    local entries = {}
    for index, group in ipairs(Welfare.Groups) do
        local groupEntries = {}
        entries[group.kind] = groupEntries
        local kind = group.kind
        local claims = if kind == "online" then data.OnlineClaims elseif kind == "signin" then data.SignInClaims
            elseif tasks.Day == data.Day then tasks.Claims else {}
        for itemIndex, item in ipairs(group.items) do
            local current = kind == "task" and Welfare.GetTaskProgress(tasks, data.Day, item.id) or nil
            local ready = (kind == "online" and onlineMinutes >= item.minutes)
                or (kind == "signin" and data.SignInDay >= item.day)
                or (kind == "task" and current >= item.target)
            groupEntries[item.id] = {
                status = claims[item.id] and "Claimed" or (ready and "Claimable" or "Locked"),
                current = current,
            }
        end
    end
    self.State = {diamonds = {amount = amount, status = diamondStatus},
        onlineMinutes = onlineMinutes, signInDay = data.SignInDay, entries = entries}
    self:RefreshUI()
end

--- 使用 View 的奖励原型；模具显示名独立于发奖 ID。
--- @param reward table 福利规则中定义的奖励。
--- @return table View 所需的名称、图标类别和可选道具图。
function Component:GetRewardDisplay(reward)
    if reward.type == "Blank" then
        local item = _G.ItemConfig.Display[SwordRules.BlankItemId]
        local icon = _G.GameConfig.WeaponData[1].BlankIconId or item.IconId
        local name = if reward.id == "Lucky Sword Blank" then "Lucky Mold" else item.Name
        return {name = name, icon = "Egg", image = icon}
    elseif reward.type == "Item" then
        local item = _G.ItemConfig.Display[reward.id]
        return {name = item.Name, icon = "Egg", image = item.IconId}
    end
    return {name = reward.id, icon = reward.id == "Money" and "Coin" or "Gem"}
end

--- @param amount number 原始奖励数量。
--- @return string 统一缩写后的展示值。
function Component:FormatNumber(amount)
    return Utility.NumberToText(amount)
end

--- 独立提交每条领取，服务端确认重复领取时等待已有档案同步。
--- @param action string Claim 或 ClaimDiamonds。
--- @param payload table View 提供的奖励 ID 与可选分类。
function Component:OnUIAction(action, payload)
    if action ~= "Claim" and action ~= "ClaimDiamonds" then
        return
    end
    local kind = action == "ClaimDiamonds" and "diamonds" or payload.kind
    local id = payload.rewardId
    local entry = kind == "diamonds" and self.State.diamonds or self.State.entries[kind][id]
    if entry.status ~= "Claimable" then
        return
    end
    task.defer(function()
        if not self:GetOwner() then
            return
        end
        local ok, claimed, reason = pcall(FX.Network.InvokeServer, FX.Network, "C2S_ClaimWelfare", kind, id)
        local owner = self:GetOwner()
        if owner and (not ok or (not claimed and reason ~= "AlreadyClaimed")) then
            local current = kind == "diamonds" and self.State.diamonds or self.State.entries[kind][id]
            if current.status == "Claimable" then
                owner:RequireComponent("CCommonUICompClass"):ShowLocalizedTips(TranslationTexts.ClaimFailed)
            end
        end
    end)
end

return Component
