-- 服务端根据已提交的玩法结果计算教程和有序漏斗。
local HttpService = game:GetService("HttpService")
local AnalyticsService = game:GetService("AnalyticsService")
local FX, FS = _G.FX, _G.FS
local Fields = _G.PlayerDataConfig
local Tutorial = FX.Loader:RequireShared("Scripts.Game.Shared.TutorialGuideConfig")
local Sword = FX.Loader:RequireShared("Scripts.Game.Shared.SwordRules")
local Workshop = FX.Loader:RequireShared("Scripts.Game.Shared.UpgradeWorkshopRules")
local MoneyMultiplier = FX.Loader:RequireShared("Scripts.Game.Shared.MoneyMultiplierRules")
local Comp = FX.Class("SAnalyticsCompClass", "FSPlayerCompClass")
local Version = tostring(game.PlaceVersion)
local MilestoneNotices = {"6", "8", "9", "Unlock", "11", "12", "13", "18", "ForgeUpgrade", "IncomeUpgrade", "Mutation", "GateBroken"}

--- 返回业务组件协作名。
--- @return string 组件名。
function Comp:GetCompName()
    return "SAnalyticsComp"
end

--- 开始本次统计会话，首次到访创建贯穿两轮的漏斗标识。
function Comp:StartSession()
    self._session = HttpService:GenerateGUID(false)
    local progress = self:GetTable(Fields.TutorialProgress)
    if not progress.FirstAt then
        progress.FirstAt = os.time()
        progress.FirstSession = self._session
        progress.FunnelVersion = Tutorial.Version
        progress.Reached["1"] = progress.FirstAt
        self:SetTable(Fields.TutorialProgress, progress)
        self:Event("FirstJoin", progress.FirstAt)
    end
    self._tutorialSession = progress.FirstSession
    self:SendTutorialFunnels(progress, os.time())
    --- 只从已提交的进度差异读取槽位事件和首次达成的里程碑。
    --- @param current table 新进度。
    --- @param previous table 原进度。
    self:WatchDataChanged(Fields.TutorialProgress, function(current, previous)
        if previous and current.FirstSession == previous.FirstSession then
            task.defer(function()
                if self._session and current.FirstSession == self._tutorialSession then
                    if not current.Hidden then
                        local playerId = self:GetPlayerId()
                        if current.Reached["4"] and not previous.Reached["4"] then
                            FX.Network:SendMsgToClient(playerId, "S2C_TutorialMilestone", "FirstMold")
                            FX.Network:SendMsgToClient(playerId, "S2C_TutorialMilestone", "MoldSize")
                        end
                        if current.Reached.SecondPlaced and not previous.Reached.SecondPlaced then
                            FX.Network:SendMsgToClient(playerId, "S2C_TutorialMilestone", "SecondPlaced")
                        elseif current.Reached["11"] and not current.Reached["18"] then
                            for count = 3, Tutorial.InitialSlots do
                                local key = "Placed" .. count
                                if current.Reached[key] and not previous.Reached[key] then
                                    FX.Network:SendMsgToClient(playerId, "S2C_TutorialMilestone", "PlacementCount", count)
                                end
                            end
                        end
                        for index, step in ipairs(MilestoneNotices) do
                            if current.Reached[step] and not previous.Reached[step] then
                                FX.Network:SendMsgToClient(playerId, "S2C_TutorialMilestone", step)
                            end
                        end
                    end
                    self:ObserveSlotResults(current, previous)
                    if current.Placements ~= previous.Placements or current.Unlocks ~= previous.Unlocks then
                        self:OnUpdate(os.time())
                    end
                end
            end)
        end
    end)
end

--- GM 清档后在当前玩家会话重新开始引导，避免重复计入首登漏斗。
function Comp:RestartTutorial()
    self._target, self._shownStep, self._noSlot = nil, nil, nil
    self._nextFunnelReport, self._offlineStep, self._offlineVariant = nil, nil, nil
    self._guideRevision = (self._guideRevision or 0) + 1
    local now = os.time()
    local progress = table.clone(Fields.TutorialProgress.DefVal)
    progress.FirstAt = now
    progress.FirstSession = HttpService:GenerateGUID(false)
    progress.Reached = {["1"] = now}
    self._tutorialSession = progress.FirstSession
    self:SetTable(Fields.TutorialProgress, progress)
    self:OnUpdate(now)
end

--- 原始事件携带本次会话与版本；数值默认是发生时间。
--- @param name string 稳定的事件名。
--- @param value number? 发生时间或事件值。
--- @param detail string? 具体结果或业务关联标识。
function Comp:Event(name, value, detail)
    local player = self:GetPlayerNode()
    if self._session and player and player.Parent then
        FS.AnalyticsManager:Custom(player, "Y2_" .. name, value or os.time(),
            {Tutorial.Version .. "/" .. Version, self._session, detail or "Success"})
    end
end

--- 按实际发生时刻记录事件，并保存首次满足的里程碑。
--- @param name string 稳定的事件名。
--- @param step (number|string)? 已完成的引导里程碑。
--- @param detail string? 具体结果。
function Comp:Record(name, step, detail)
    self:Event(name, nil, detail)
    if step then
        local progress = self:GetTable(Fields.TutorialProgress)
        local key = tostring(step)
        if not progress.Reached[key] then
            progress.Reached[key] = os.time()
            self:SetTable(Fields.TutorialProgress, progress)
        end
    end
end

--- 按首轮完成时间区分两轮采矿成果，重复操作不重复写入漏斗。
--- @param action string 已由服务端确认的采矿动作。
function Comp:MiningAction(action)
    local reached = self:GetTableView(Fields.TutorialProgress).Reached
    local follow = reached["11"] ~= nil
    local key = if action == "Ore" then (if follow then "FollowUpOre" else "3")
        else (if follow then "FollowUp" else "First") .. action
    if not reached[key] then
        self:Record("Mine" .. action, key)
    end
end

--- 判断当前是否已经完成六槽目标，供新开轮次记录归属。
--- @return boolean 全部目标是否完成。
function Comp:IsComplete()
    return self:GetTableView(Fields.TutorialProgress).Reached["18"] ~= nil
end

--- 只在模具实际交付后记录前两次入包。
--- @param blank table 实际入包的模具。
--- @return boolean 本次交付是否有引导反馈。
function Comp:MoldDelivered(blank)
    self:Event("BlankSmelted", nil, blank.BlankId)
    local progress = self:GetTable(Fields.TutorialProgress)
    if progress.Reached.SecondMold or progress.Reached["18"] then
        return false
    end
    local first = not progress.Reached["4"]
    progress.Reached[if first then "4" else "SecondMold"] = os.time()
    return self:SetTable(Fields.TutorialProgress, progress) and self._session ~= nil and not progress.Hidden
end

--- 自制模具被锻造台接收才推进对应轮次的教程漏斗。
--- @param data table 已提交的锻造状态。
function Comp:ForgeStarted(data)
    local step
    if data.MakerUserId == self:GetPlayerId() then
        local crafted = self:GetTableView(Fields.TutorialProgress).Crafted
        step = if crafted == 0 then 5 elseif crafted == 1 then "SecondForge" else nil
    end
    self:Record("ForgeStarted", step, (data.BlankId or "Gift") .. "/" .. data.RoundId)
    if data.AfterTutorial then
        self:Event("PostTutorialForgeStarted", nil, data.RoundId)
        self:AdvancePostTutorial(2, "开始新一轮锻造", data.RoundId)
    end
    self:AdvanceOffline("再次开始锻造", 4)
end

--- 一轮只在本人制作的成品实际进包后计数。
--- @param data table 刚刚交付的锻造状态。
--- @return boolean? 本次交付是否有引导反馈。
function Comp:ForgeDelivered(data)
    self:Event("WeaponDelivered", nil, data.RoundId .. "/" .. data.FinishMode)
    if data.AfterTutorial then
        self:Event("PostTutorialWeaponDelivered", nil, data.RoundId)
        self:AdvancePostTutorial(3, "获得新武器", data.RoundId)
    end
    if data.MakerUserId ~= self:GetPlayerId() then
        return
    end
    local progress = self:GetTable(Fields.TutorialProgress)
    if progress.LastCraftRound == data.RoundId then
        return
    end
    progress.LastCraftRound = data.RoundId
    progress.Crafted += 1
    local index = progress.Crafted
    if index == 1 then
        progress.FirstRound = data.RoundId
        progress.Reached["6"] = os.time()
    elseif index == 2 then
        progress.SecondRound = data.RoundId
        progress.Reached["12"] = os.time()
    elseif index <= 6 then
        progress.Reached[tostring(index + 11)] = os.time()
    end
    return self:SetTable(Fields.TutorialProgress, progress) and index <= 2 and not progress.Hidden
end

--- 记录工坊实际购买结果，首次锻造或倍率升级触发情境反馈。
--- @param id string 工坊项目 ID。
--- @param level number 扣费前等级。
--- @param count number 本次购买的等级数。
function Comp:WorkshopUpgraded(id, level, count)
    local milestone = if id == "income" then "IncomeUpgrade" elseif id == "forge" then "ForgeUpgrade" else nil
    self:Record("WorkshopUpgrade", milestone, id .. "/" .. level .. "/" .. (level + count))
    if self:IsComplete() then
        self:FirstPostUpgrade(id)
    end
end

--- 分类型只记录达标后的第一笔金币升级。
--- @param kind string 升级类别。
function Comp:FirstPostUpgrade(kind)
    local progress = self:GetTable(Fields.TutorialProgress)
    progress.PostUpgrades = progress.PostUpgrades or {}
    if not progress.PostUpgrades[kind] then
        progress.PostUpgrades[kind] = true
        self:SetTable(Fields.TutorialProgress, progress)
        self:Event("PostTutorialUpgrade", nil, kind)
    end
end

--- 从已提交奖励读出放置、领取、升级、解锁的事实。
--- @param current table 新进度。
--- @param previous table 原进度。
function Comp:ObserveSlotResults(current, previous)
    if current.LastPlacement and (current.Placements or 0) > (previous.Placements or 0) then
        local result = current.LastPlacement
        self:Event(result.AfterTutorial and "PostTutorialWeaponPlaced" or "WeaponPlaced", result.At,
            result.Round .. "/" .. result.Slot)
        if result.AfterTutorial then
            self:AdvancePostTutorial(4, "放置新武器", result.Round)
        end
    end
    if current.FirstCollection and not previous.FirstCollection then
        local result = current.FirstCollection
        self:Event("FirstHomemadeCollection", current.Reached["8"],
            result.Round .. "/" .. result.Slot .. "/" .. result.Amount)
    end
    if current.LastUpgrade and (current.WeaponUpgrades or 0) > (previous.WeaponUpgrades or 0) then
        local result = current.LastUpgrade
        self:Event("WeaponUpgrade", result.At, result.Round .. "/" .. result.From .. "/" .. result.To)
        if previous.Reached["18"] then
            self:FirstPostUpgrade("weapon")
        end
    end
    if current.LastUnlock and (current.Unlocks or 0) > (previous.Unlocks or 0) then
        self:Event("SlotUnlocked", current.LastUnlock.At, tostring(current.LastUnlock.Slot))
    end
end

--- 达标后只跟踪新开的轮次；入槽必须匹配一次已交付的成品。
--- @param step number 漏斗节点。
--- @param label string 节点名称。
--- @param round string 锻造轮次标识。
function Comp:AdvancePostTutorial(step, label, round)
    local progress = self:GetTable(Fields.TutorialProgress)
    if not progress.PostStep or progress.PostStep + 1 ~= step
        or (step == 4 and progress.PostRound ~= round) then
        return
    end
    progress.PostStep = step
    if step == 3 then
        progress.PostRound = round
    end
    self:SetTable(Fields.TutorialProgress, progress)
    self:NamedFunnel("Y2_AfterTutorial", progress.FirstSession, step, label, progress.PostVariant)
end

--- 首日、首次会话和后续引导各自按连续步骤上报，避免平台自动补齐未完成的步骤。
--- @param progress table 当前可编辑的引导进度。
--- @param now number 当前服务器 Unix 秒。
function Comp:SendTutorialFunnels(progress, now)
    if progress.FunnelVersion ~= Tutorial.Version or now < (self._nextFunnelReport or 0) then
        return
    end
    local player = self:GetPlayerNode()
    local fields = {Tutorial.Version, Version, "Carry"}
    local changed = false
    --- 将完成时间换算成连续漏斗中的步骤耗时，并从上次成功上报的位置继续。
    --- @param steps table 按顺序排列的里程碑和步骤名。
    --- @param reportedKey string 对应漏斗的已上报进度字段。
    --- @param funnelName string? 命名漏斗；首日漏斗使用平台新手入口。
    local function Send(steps, reportedKey, funnelName)
        local latest = progress.FirstAt
        for step, milestone in ipairs(steps) do
            local reachedAt = progress.Reached[milestone[1]]
            if not reachedAt then
                break
            end
            local previous = latest
            latest = math.max(latest, reachedAt)
            if not funnelName and latest - progress.FirstAt > 86400 then
                break
            end
            if step <= progress[reportedKey] then
                continue
            end
            local sent = if funnelName
                then self:NamedFunnel(funnelName, progress.FirstSession, step, milestone[2], "Carry")
                else FS.AnalyticsManager:Onboarding(player, step, milestone[2], fields)
            if not sent then
                self._nextFunnelReport = now + 30
                break
            end
            progress[reportedKey], changed = step, true
            if step > 1 and reportedKey ~= "FollowUpReported" then
                local window = if funnelName then "FirstSession" else "First24Hours"
                FS.AnalyticsManager:Custom(player, "Y2_OnboardingStepSeconds", latest - previous,
                    {Tutorial.Version .. "/" .. Version, tostring(step), window})
            end
        end
    end
    Send(Tutorial.Funnel, "Reported")
    if self._session == progress.FirstSession then
        Send(Tutorial.Funnel, "SessionReported", "Y2_FirstSession_V2")
    end
    Send(Tutorial.FollowUpFunnel, "FollowUpReported", "Y2_TutorialFollowUp_V2")
    if changed then
        self:SetTableFields(Fields.TutorialProgress, {
            Reported = progress.Reported, SessionReported = progress.SessionReported, FollowUpReported = progress.FollowUpReported,
        })
    end
end

--- 一个命名漏斗在同一会话或尝试内顺序上报。
--- @param name string 漏斗名称。
--- @param id string 漏斗会话标识。
--- @param step number 顺序节点。
--- @param label string 节点名称。
--- @param variant string 入口维度。
--- @return boolean 平台调用是否成功返回。
function Comp:NamedFunnel(name, id, step, label, variant)
    local player = self:GetPlayerNode()
    return FS.AnalyticsManager:Call(player, function()
        AnalyticsService:LogFunnelStepEvent(player, name, id, step, label, {
            [Enum.AnalyticsCustomFieldKeys.CustomField01.Name] = Tutorial.Version,
            [Enum.AnalyticsCustomFieldKeys.CustomField02.Name] = Version,
            [Enum.AnalyticsCustomFieldKeys.CustomField03.Name] = variant,
        })
    end)
end

--- 有可领取离线收益的回归只开一次；实际显示由客户端回执。
function Comp:OnPlayerLogin()
    if self:GetTableView(Fields.OfflineIncome).Pending > 0 then
        self:StartOffline()
    end
end

--- 停止离服后的展示和延期分析回调。
function Comp:OnPlayerLogout()
    self._session = nil
end

--- 分别为免费及钻石双倍领取保留相同的回归入口分母。
function Comp:StartOffline()
    if self._offlineStep then
        return
    end
    self._offlineStep = 1
    for index, variant in ipairs({"Free", "Boosted"}) do
        self:NamedFunnel("Y2_Offline" .. variant, self._session, 1, "回归时有离线收益", variant)
    end
end

--- 依序记录界面显示、已到账和本次回归再次开锻。
--- @param action string 节点名。
--- @param step number 节点编号。
--- @param variant string? 成功领取方式。
function Comp:AdvanceOffline(action, step, variant)
    if not self._offlineStep or self._offlineStep + 1 ~= step then
        return
    end
    self._offlineStep = step
    if step == 3 then
        self._offlineVariant = variant
    end
    if step == 2 then
        for index, branch in ipairs({"Free", "Boosted"}) do
            self:NamedFunnel("Y2_Offline" .. branch, self._session, step, action, branch)
        end
    else
        self:NamedFunnel("Y2_Offline" .. self._offlineVariant, self._session, step, action, self._offlineVariant)
    end
end

--- 后续开关只改变展示；回执只记录服务端当前允许显示的步骤。
--- @param action any 客户端动作。
--- @param step any 客户端实际显示的步骤。
function Comp:HandleHint(action, step)
    if action == "OfflineShown" then
        if self:GetTableView(Fields.OfflineIncome).Pending > 0 then
            self:StartOffline()
            self:AdvanceOffline("看到离线收益领取界面", 2)
        end
        return
    end
    local current = self._target
    if not current or current.step ~= step then
        return
    end
    if (action == "ForgeHint" or action == "IncomeHint") and current.type ~= "Hidden" then
        local progress = self:GetTable(Fields.TutorialProgress)
        if not progress.Reached[action] then
            progress.Reached[action] = os.time()
            self:SetTable(Fields.TutorialProgress, progress)
        end
        return
    end
    if action == "Shown" and self._shownStep ~= step and current.type ~= "Hidden" then
        self._shownStep = step
        self:Event("HintShown", nil, tostring(step))
    elseif (action == "Hide" or action == "Show") and step >= 9 and step <= 12 then
        local hidden = action == "Hide"
        local progress = self:GetTable(Fields.TutorialProgress)
        if hidden ~= (progress.Hidden == true) then
            progress.Hidden = hidden
            self:SetTable(Fields.TutorialProgress, progress)
            self:Event(hidden and "HintDisabled" or "HintEnabled", nil, tostring(step))
            self:OnUpdate(os.time())
        end
    end
end

--- 计算当前六个目标槽位中的不同自制武器。
--- @param progress table 已保存的引导状态。
--- @param base table 当前基地快照。
--- @return number 六槽内自制成品数。
function Comp:CountStarterWeapons(progress, base)
    local seen, count = {}, 0
    for key, sword in base.SlotData do
        if (tonumber(key) <= Tutorial.InitialSlots or tonumber(key) == progress.FirstSlot)
            and Tutorial.IsSelfMade(sword, self:GetPlayerId()) and not seen[sword.ForgeRoundId] then
            seen[sword.ForgeRoundId] = true
            count += 1
        end
    end
    return count
end

--- 首次收款后的倍率目标独立于武器升级进度，保留原有步骤编号。
--- @param progress table 已提交的进度。
--- @param base table 当前基地数据。
--- @param count number 六个目标槽内的当前自制武器数。
--- @return table 客户端展示目标。
function Comp:SelectTarget(progress, base, count)
    local hit = progress.Reached
    if not hit["2"] or self:GetNumber(Fields.BaseId) == 0 then
        return {type = "None"}
    end
    if progress.MultiplierPending then
        return {type = "BuyMultiplier", step = 14, price = MoneyMultiplier.GetNextPrice(0)}
    end
    if hit["18"] then
        return {type = progress.Hidden and "None" or "Complete", step = 13,
            forgeHintSeen = hit.ForgeHint ~= nil, incomeHintSeen = hit.IncomeHint ~= nil}
    end
    local step = not hit["4"] and 1 or not hit["6"] and 3 or not hit["7"] and 4
        or not hit["8"] and not hit["11"] and 5
        or not hit["9"] and 6 or not progress.FirstSlot and 8 or not hit["10"] and 7 or not hit.SecondPlaced and 9
        or not hit["13"] and 10 or count < Tutorial.InitialSlots and 11 or 12
    if step >= 9 and progress.Hidden then
        return {type = "Hidden", step = step}
    end
    local items = self:GetTableView(Fields.Inventory)
    local blank, ore, weapon, second
    for grid, item in items do
        local extra = item.extraData
        if item.itemId == Sword.BlankItemId and extra and extra.BlankMakerUserId == self:GetPlayerId() then
            blank = true
        elseif _G.ItemConfig.Data[item.itemId].Type == "Ore" then
            ore = true
        elseif item.itemId == Sword.ItemId and Tutorial.IsSelfMade(extra, self:GetPlayerId()) then
            weapon = true
            second = second or extra.ForgeRoundId ~= progress.FirstRound
        end
    end
    local forge = self:GetTableView(Fields.ForgeData)
    local target = {step = step, count = count, goal = Tutorial.InitialSlots + 1}
    local slot, replace, upgrade
    local firstWeaponSlot, selfMadeSlot, incomeSlot
    local highestIncome = 0
    local totalMoney = 0
    local balance = self:GetNumber(Fields.Money)
    for key, unlocked in base.UnlockedSlots do
        local id, sword = tonumber(key), base.SlotData[key]
        if unlocked and (id <= Tutorial.InitialSlots or id == progress.FirstSlot) then
            if not sword and (not slot or id < slot or (step == 9 and id == progress.FirstSlot)) then
                if step ~= 9 or slot ~= progress.FirstSlot then
                    slot = id
                end
            elseif sword and not Tutorial.IsSelfMade(sword, self:GetPlayerId()) and (not replace or id < replace) then
                replace = id
            end
        end
        if unlocked and sword and sword.StoredMoney > 0 then
            totalMoney += sword.StoredMoney
            if not incomeSlot or sword.StoredMoney > highestIncome or (sword.StoredMoney == highestIncome and id < incomeSlot) then
                highestIncome, incomeSlot = sword.StoredMoney, id
            end
        end
        if unlocked and Tutorial.IsSelfMade(sword, self:GetPlayerId()) then
            if sword.ForgeRoundId == progress.FirstRound then
                firstWeaponSlot = id
            end
            if not selfMadeSlot or id < selfMadeSlot then
                selfMadeSlot = id
            end
            local preferred = step == 6 and sword.ForgeRoundId == progress.FirstRound
            local oldSword = upgrade and base.SlotData[tostring(upgrade)]
            if Sword.GetUpgradePrice(sword.Level + 1, sword.Quality) < math.huge
                and (not upgrade or preferred
                    or (step ~= 6 or oldSword.ForgeRoundId ~= progress.FirstRound) and id < upgrade) then
                upgrade = id
            end
        end
    end
    local function SetPrice(price)
        target.price = price
        target.short = math.max(0, price - balance)
        target.pending = totalMoney
    end
    local collectSlot = firstWeaponSlot or selfMadeSlot
    local carrying = self:GetNumber(Fields.CarriedOreGrade) > 0
    if carrying then
        target.type = if step == 1 then "Mine" else "NeedOre"
        target.carrying = true
        target.bagFull = self:RequireComponent("SMiningComp"):IsOreDeliveryBlocked()
    elseif step == 5 and collectSlot then
        if base.SlotData[tostring(collectSlot)].StoredMoney > 0 then
            target.type, target.slot = "Collect", collectSlot
        else
            target.type = "None"
        end
    elseif (step == 6 or step == 10) and upgrade then
        target.type, target.slot = "Upgrade", upgrade
        local sword = base.SlotData[tostring(upgrade)]
        SetPrice(Sword.GetUpgradePrice(sword.Level, sword.Quality))
    elseif step == 7 then
        target.type = "Strength"
    elseif step == 8 then
        local ownBase = self:RequireComponent("SBaseComp"):GetBase()
        for floorIndex = 1, ownBase.FloorCount do
            for id in pairs(ownBase.Floors[floorIndex].Slots) do
                if not base.UnlockedSlots[tostring(id)] and (not target.slot or id < target.slot) then
                    target.slot = id
                end
            end
        end
        target.type = "Unlock"
        target.firstUnlock = progress.FirstSlot == nil
        if target.slot then
            SetPrice(Workshop.GetSlotUnlockPrice(target.slot))
            if target.short > 0 then
                target.type, target.slot = if incomeSlot then "Collect" else "None", incomeSlot
            end
        end
    elseif weapon and step ~= 1 and step ~= 3 and (step ~= 9 or second or progress.SecondPlaced) then
        target.slot = slot or replace
        target.type = slot and "Place" or replace and "Replace" or "NoSlot"
        target.newSlot = slot ~= nil and slot == progress.FirstSlot
    elseif forge.Active then
        target.type = forge.Finished and "Pending" or "Forge"
        target.inForge = self:GetNumber(Fields.ForgeStation) > 0
    elseif blank then
        target.type = "Forge"
    else
        local pendingSmelt = self:GetTableView(Fields.PendingSmelt).BlankId ~= nil
        if pendingSmelt or ore then
            target.type = if pendingSmelt then "SmeltPending" else "Smelt"
            if step == 1 then
                target.step = 2
            end
        else
            target.type = step > 1 and "NeedOre" or "Mine"
        end
    end
    target.forgeHintSeen = hit.ForgeHint ~= nil
    target.incomeHintSeen = hit.IncomeHint ~= nil
    target.incomeSlot = incomeSlot
    target.canCollectMultiplier = not hit.IncomeHint and not hit.IncomeUpgrade and incomeSlot ~= nil
        and balance < Workshop.GetPrice("income", 0) and balance + totalMoney >= Workshop.GetPrice("income", 0)
    if target.type == "Mine" or target.type == "NeedOre" then
        target.trapDone = hit.TrapSwitch ~= nil
    end
    return target
end

--- 每秒刷新首轮完成状态和实际摆放数，后续漏斗使用槽内自制武器数。
--- @param now number 当前服务器 Unix 秒。
function Comp:OnUpdate(now)
    if not self._session then
        return
    end
    if not self._offlineStep and self:GetTableView(Fields.OfflineIncome).Pending > 0 then
        self:StartOffline()
    end
    local progress = self:GetTable(Fields.TutorialProgress)
    local base = self:GetTableView(Fields.BaseData)
    local hit = progress.Reached
    local changed = false
    local player = self:GetPlayerNode()
    local character = player and player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if not hit["2"] and self:GetNumber(Fields.BaseId) > 0 and humanoid and humanoid.RootPart
        and humanoid.Health > 0 and not humanoid.PlatformStand then
        hit["2"], changed = now, true
        self:Event("ReadyToPlay", now)
    end
    -- 首次收款后独立续接倍率引导，兼容已收款但还未完成首轮的旧进度。
    -- false 表示购买或余额不足已结束提示，日后攒够钻石也不再打断玩家。
    if progress.MultiplierPending or (progress.MultiplierPending == nil and hit["8"] and not hit["11"]) then
        local pending = self:GetNumber(Fields.PaidMultiplierTier) == 0
            and self:GetNumber(Fields.Diamonds) >= MoneyMultiplier.GetNextPrice(0)
        if progress.MultiplierPending ~= pending then
            progress.MultiplierPending, changed = pending, true
        end
    end
    local firstComplete = progress.FirstSlot ~= nil and hit["2"] ~= nil
    if Tutorial.NeedsStrengthUpgrade(progress) and self:GetTableView(Fields.UpgradeWorkshop).strength > 0 then
        hit["10"], changed = now, true
    end
    for index = 4, 10 do
        firstComplete = firstComplete and hit[tostring(index)] ~= nil
    end
    if firstComplete and not hit["11"] then
        hit["11"], changed = now, true
        self:Event("FirstRoundComplete", now, tostring(progress.FirstSlot))
    end
    local count = self:CountStarterWeapons(progress, base)
    if hit["11"] then
        if progress.SecondPlaced and count >= 2 and not hit.SecondPlaced then
            hit.SecondPlaced, changed = now, true
        end
        for placed = 3, math.min(count, 5) do
            local key = "Placed" .. placed
            if not hit[key] then
                hit[key], changed = now, true
            end
        end
    end
    if hit["11"] and hit["13"] and not hit["18"] and count == Tutorial.InitialSlots + 1 then
        hit["18"], changed = now, true
        progress.PostStep, progress.PostVariant = 1, progress.Hidden and "Hidden" or "Visible"
        self:Event("TutorialComplete", now, progress.PostVariant)
        self:NamedFunnel("Y2_AfterTutorial", progress.FirstSession, 1, "完成新手引导", progress.PostVariant)
    end
    if changed then
        self:SetTable(Fields.TutorialProgress, progress)
    end
    self:SendTutorialFunnels(progress, now)
    local target = self:SelectTarget(progress, base, count)
    target.strengthSubsidized = Tutorial.NeedsStrengthUpgrade(progress)
    local previous = self._target
    if previous and target.type == previous.type and target.step == previous.step and target.slot == previous.slot
        and target.count == previous.count and target.price == previous.price and target.short == previous.short
        and target.pending == previous.pending and target.inForge == previous.inForge
        and target.carrying == previous.carrying and target.trapDone == previous.trapDone and target.bagFull == previous.bagFull
        and target.firstUnlock == previous.firstUnlock and target.newSlot == previous.newSlot
        and target.canCollectMultiplier == previous.canCollectMultiplier
        and target.incomeSlot == previous.incomeSlot and target.forgeHintSeen == previous.forgeHintSeen
        and target.incomeHintSeen == previous.incomeHintSeen and target.strengthSubsidized == previous.strengthSubsidized then
        return
    end
    self._target = target
    self:SetTable(Fields.Guide, {target = target, revision = self._guideRevision})
    if target.type == "NoSlot" and not self._noSlot then
        self._noSlot = true
        self:Event("NoStarterSlot")
    end
end

return Comp
