-- 服务端记录真实在服时间和领取标记；周卡余次跨日保留。
local FX, FS = _G.FX, _G.FS
local Fields = _G.PlayerDataConfig
local PlaytimeRanking = _G.Provider:GetRankingEnum()[2]
local Rules = FX.Loader:RequireShared("Scripts.Game.Shared.WelfareRules")
local SwordRules = FX.Loader:RequireShared("Scripts.Game.Shared.SwordRules")
local Workshop = FX.Loader:RequireShared("Scripts.Game.Shared.UpgradeWorkshopRules")
local Component = FX.Class("SWelfareCompClass", "FSPlayerCompClass")
local GroupService = game:GetService("GroupService")
local Players = game:GetService("Players")

--- @return string 玩家福利组件协作名。
function Component:GetCompName()
    return "SWelfareComp"
end

--- 由成功的服务端玩法累计今日任务。
--- @param id string 服务器内部的任务 ID。
function Component:AdvanceTask(id)
    local day = Rules.GetDay(os.time())
    local data = Rules.AdvanceTask(self:GetTable(Fields.WelfareTasks), day, id)
    if data then
        self:SetTable(Fields.WelfareTasks, data)
    end
end

--- 登录和跨日时已有的同服玩家各算一次，之后每次进服单独记录。
--- @param day number 当前 UTC 日序号。
function Component:ResetFriendEntries(day)
    self._friendDay = day
    self._friendEntries = {}
    for index, player in ipairs(Players:GetPlayers()) do
        if player.UserId ~= self:GetPlayerId() then
            table.insert(self._friendEntries, player.UserId)
        end
    end
end

--- 好友缓存未就绪时保留进服记录，同一好友重进可累计，持续同服不重复计数。
--- @param day number 当前 UTC 日序号。
function Component:UpdateFriendTask(day)
    if self._friendDay ~= day then
        self:ResetFriendEntries(day)
    end
    local entries = self._friendEntries
    if #entries == 0 then
        return
    end
    local userId = self:GetPlayerId()
    local tasks
    for index, otherId in ipairs(entries) do
        local isFriend = FS.FriendService:IsFriend(userId, otherId)
        if isFriend == nil then
            return
        end
        if isFriend then
            local updated = Rules.AdvanceTask(tasks or self:GetTable(Fields.WelfareTasks), day, "invite")
            if not updated then
                break
            end
            tasks = updated
        end
    end
    if not tasks or self:SetTable(Fields.WelfareTasks, tasks) then
        table.clear(entries)
    end
end

--- 直接从当前展示台重新计算，避免使用上一秒的离线快照。
--- @return number 当前基地每秒金币产出。
function Component:GetBaseIncome()
    local rate = 0
    local base = self:GetTableView(Fields.BaseData)
    for slot, sword in base.SlotData do
        if base.UnlockedSlots[slot] and SwordRules.IsValid(sword) then
            rate += SwordRules.GetIncome(sword)
        end
    end
    return rate * Workshop.GetMultiplier(self:GetTableView(Fields.UpgradeWorkshop).income)
        * self:RequireComponent("SSlotSwordComp"):GetPaidMultiplier()
end

--- 领取时按服务端力量解析矿石，其他道具按配置 ID 发放。
--- @param reward table 福利配置中的奖励条目。
--- @return table 奖励组件可发放的单条奖励。
function Component:ResolveReward(reward)
    if reward.type == "Ore" then
        local upgrades = self:GetTableView(Fields.UpgradeWorkshop)
        return {Type = "Item", ItemId = Rules.GetRewardOreId(reward, upgrades.strength), Count = reward.amount}
    elseif reward.type == "Item" then
        return {Type = "Item", ItemId = reward.id, Count = reward.amount}
    end
    return {Type = "Money", Currency = reward.id, Count = reward.amount}
end

--- 登录时同步已在服的好友，并开始累计在线时间。
function Component:OnPlayerLogin()
    self._lastUpdate = os.time()
    self:UpdateClock(self._lastUpdate)
    local day = Rules.GetDay(self._lastUpdate)
    self:ResetFriendEntries(day)
    self:TrackConnection(Players.PlayerAdded:Connect(function(player)
        local joinedDay = Rules.GetDay(os.time())
        if joinedDay ~= self._friendDay then
            -- 新一天的首个进服事件已在当前玩家列表中。
            self:ResetFriendEntries(joinedDay)
        elseif player.UserId ~= self:GetPlayerId() then
            table.insert(self._friendEntries, player.UserId)
        end
    end))
    self:UpdateFriendTask(day)
end

--- 日福利和月榜共用实际在服时钟；跨月的一次计时按 UTC 月初拆分。
--- @param now number 当前服务端 Unix 秒。
function Component:UpdateClock(now)
    local data = self:GetTable(Fields.WelfareData)
    local day = Rules.GetDay(now)
    if now > self._lastUpdate then
        local ranking = FS.RankingManager:GetRanking(PlaytimeRanking)
        local date = os.date("!*t", now)
        local monthStart = day * 86400 - (date.day - 1) * 86400
        if self._lastUpdate < monthStart then
            ranking:AddOnlineSeconds(self:GetPlayerId(), monthStart - self._lastUpdate, monthStart - 1)
        end
        local currentSeconds = now - math.max(self._lastUpdate, monthStart)
        if currentSeconds > 0 then
            ranking:AddOnlineSeconds(self:GetPlayerId(), currentSeconds, now)
        end
    end
    local elapsed = now - math.max(self._lastUpdate, day * 86400)
    local newDay = day > data.Day
    if not newDay and elapsed <= 0 then
        return
    end
    if newDay then
        data.Day = day
        data.OnlineSeconds = 0
        data.OnlineClaims = {}
    end
    data.OnlineSeconds += math.max(0, elapsed)
    self._lastUpdate = now
    self:SetTable(Fields.WelfareData, data)
end

--- 好友状态按秒检查，在线计时每五秒同步一次。
--- @param serverTime number 框架更新时戳；日切使用 Unix 时间。
function Component:OnUpdate(serverTime)
    local now = os.time()
    if not self._lastUpdate then
        return
    end
    self:UpdateFriendTask(Rules.GetDay(now))
    if now - self._lastUpdate >= 5 then
        self:UpdateClock(now)
    end
end

--- 离服前保存不足一个更新周期的在线时间。
function Component:OnPlayerLogout()
    if self._lastUpdate then
        self:UpdateClock(os.time())
        self._lastUpdate = nil
    end
end

--- 福利矿石直接入包，在奖励事务内记录来源，保留玩家实际采矿的独立标记。
--- @param reward table 已解析的奖励条目。
--- @param source string 服务端已校验的福利类型。
--- @return boolean 奖励和首次入包时间是否均已写入。
function Component:GrantWelfareReward(reward, source)
    if not self:RequireComponent("FSRewardComp"):AddRewards({reward}) then
        return false
    end
    if reward.Type == "Item" and Rules.GetGiftOre(reward.ItemId) then
        local progress = self:GetTableView(Fields.TutorialProgress)
        if not progress.FirstGiftOreAt and not progress.Reached["3"] and not progress.Reached["11"] then
            return self:SetTableFields(Fields.TutorialProgress, {FirstGiftOreAt = os.time(), FirstOreSource = source})
        end
    end
    return true
end

--- 校验当天唯一可领的格子，将奖励与进度一起提交。
--- @param id string 客户端请求的签到格 ID。
--- @param day number 服务端计算的 UTC 日序号。
--- @return boolean 是否已发奖并记录签到。
--- @return string? 重复领取时返回 AlreadyClaimed。
function Component:ClaimSignIn(id, day)
    local data = self:GetTable(Fields.SevenDaySignIn)
    local item = Rules.GetClaimableSignIn(data, day)
    if not item or item.id ~= id then
        return false, (data.LastClaimDay == day or data.ClaimedCount >= #Rules.SignInItems) and "AlreadyClaimed" or nil
    end
    local reward = self:ResolveReward(item.reward)
    data.ClaimedCount = item.day
    data.LastClaimDay = day
    return self:GetPlayerObject():RunDiamondTransaction("TimedReward", "SignIn", function()
        return self:GrantWelfareReward(reward, "signin")
            and self:SetTable(Fields.SevenDaySignIn, data)
    end)
end

--- 宝箱和福利页共用永久标记。查群组列表后重新读取福利，避免覆盖等待期间的进度。
function Component:ClaimGroupReward()
    if self:GetTableView(Fields.WelfareData).GroupClaimed then
        return false, "AlreadyClaimed"
    end
    if self._checkingGroup or os.clock() < (self._nextGroupCheck or 0) then
        return false
    end
    local userId = self:GetPlayerId()
    local player = self:GetPlayerObject()
    local storage = FS.PlayerKVDataManager
    local session = storage:GetSessionToken(userId)
    self._checkingGroup = true
    self._nextGroupCheck = os.clock() + 1
    local ok, groups = pcall(GroupService.GetGroupsAsync, GroupService, userId)
    self._checkingGroup = nil
    if not ok or not storage:IsSessionActive(userId, session) or FS.PlayerManager:GetPlayerObject(userId) ~= player then
        return false
    end
    for _, group in ipairs(groups) do
        if group.Id == Rules.GroupId then
            local data = self:GetTable(Fields.WelfareData)
            if data.GroupClaimed then
                return false, "AlreadyClaimed"
            end
            data.GroupClaimed = true
            local config = Rules.GroupReward
            local reward = {Type = config.Type, Currency = config.Id, Count = config.Count}
            return player:RunDiamondTransaction("Gameplay", "GroupReward", function()
                return self:GrantWelfareReward(reward, "group") and self:SetTable(Fields.WelfareData, data)
            end)
        end
    end
    return false, "JoinGroup"
end

--- 服务端按稳定奖励 ID 判断领取资格，并单独标记已结算的重复领取。
--- @param kind any diamonds、signin、online 或 task。
--- @param id any 配置内的奖励 ID。
--- @return boolean 本次是否实际领取。
--- @return string? 已领取时返回 AlreadyClaimed。
function Component:Claim(kind, id)
    if not self._lastUpdate or type(id) ~= "string" then
        return false
    end
    local player = self:GetPlayerObject()
    local now = os.time()
    self:UpdateClock(now)
    if kind == "group" and id == "group_gift" then
        return self:ClaimGroupReward()
    end
    if kind == "signin" then
        return self:ClaimSignIn(id, Rules.GetDay(now))
    end
    local data = self:GetTable(Fields.WelfareData)
    local tasks = self:GetTable(Fields.WelfareTasks)
    local reward
    if kind == "diamonds" and id == "daily_diamonds" then
        local amount = Rules.GetDailyAmount(data)
        if amount <= 0 then
            return false, data.DailyClaimDay == data.Day and "AlreadyClaimed" or nil
        end
        reward = {Type = "Money", Currency = "Diamonds", Count = amount}
        data.DailyClaimDay = data.Day
        for key, pass in pairs(data.Passes) do
            if pass.Remaining > 0 and pass.LastClaimDay < data.Day then
                pass.Remaining -= 1
                pass.LastClaimDay = data.Day
            end
        end
    elseif kind == "online" or kind == "task" then
        local claims = kind == "online" and data.OnlineClaims or tasks.Claims
        if claims[id] and (kind ~= "task" or tasks.Day == data.Day) then
            return false, "AlreadyClaimed"
        end
        for index, group in ipairs(Rules.Groups) do
            if group.kind ~= kind then
                continue
            end
            for itemIndex, item in ipairs(group.items) do
                if item.id == id then
                    if (kind == "online" and data.OnlineSeconds >= item.minutes * 60)
                        or (kind == "task" and Rules.GetTaskProgress(tasks, data.Day, id) >= item.target) then
                        reward = self:ResolveReward(item.reward)
                        claims[id] = true
                    end
                    break
                end
            end
            break
        end
    end
    if not reward then
        return false
    end
    local field, snapshot = Fields.WelfareData, data
    if kind == "task" then
        field, snapshot = Fields.WelfareTasks, tasks
    end
    local transaction = kind == "task" and "Gameplay" or "TimedReward"
    return player:RunDiamondTransaction(transaction, "Welfare_" .. kind, function()
        return self:GrantWelfareReward(reward, kind) and self:SetTable(field, snapshot)
    end)
end

return Component
