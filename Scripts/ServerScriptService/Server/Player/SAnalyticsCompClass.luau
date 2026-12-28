-- 服务端根据已提交的玩法结果计算教程和有序漏斗。
local HttpService = game:GetService("HttpService")
local AnalyticsService = game:GetService("AnalyticsService")
local FX, FS = _G.FX, _G.FS
local Fields = _G.PlayerDataConfig
local GameEnum = FX.Loader:RequireShared("Scripts.Game.Shared.GameEnum")
local Tutorial = FX.Loader:RequireShared("Scripts.Game.Shared.TutorialGuideConfig")
local Sword = FX.Loader:RequireShared("Scripts.Game.Shared.SwordRules")
local Workshop = FX.Loader:RequireShared("Scripts.Game.Shared.UpgradeWorkshopRules")
local MoneyMultiplier = FX.Loader:RequireShared("Scripts.Game.Shared.MoneyMultiplierRules")
local Smelt = FX.Loader:RequireShared("Scripts.Game.Shared.SmeltRules")
local Comp = FX.Class("SAnalyticsCompClass", "FSPlayerCompClass")
local Version = tostring(game.PlaceVersion)

--- 返回业务组件协作名。
--- @return string 组件名。
function Comp:GetCompName()
    return "SAnalyticsComp"
end

--- 开始本次统计会话，首次到访创建贯穿两轮的漏斗标识。
function Comp:StartSession()
    self._session = HttpService:GenerateGUID(false)
    self:ReportSavedReceipts()
    local progress = self:GetTable(Fields.TutorialProgress)
    if not progress.FirstAt then
        progress.FirstAt = os.time()
        progress.FirstSession = self._session
        progress.FunnelVersion = Tutorial.Version
        -- 仅首登初始化，旧档和 GM 重置不补报新手V2。
        progress.OnboardingV2Reported = 0
        progress.Reached["1"] = progress.FirstAt
        self:SetTable(Fields.TutorialProgress, progress)
        self:Event("FirstJoin")
    end
    self._tutorialSession = progress.FirstSession
    self:SendTutorialFunnels(progress, os.time())
    --- 只从已提交的进度差异读取槽位事件和首次达成的里程碑。
    --- @param current table 新进度。
    --- @param previous table 原进度。
    self:WatchDataChanged(Fields.TutorialProgress, function(current, previous)
        if previous and current.FirstSession == previous.FirstSession then
            local target = self._target
            task.defer(function()
                if self._session and current.FirstSession == self._tutorialSession then
                    local active = self._target
                    local playerId = self:GetPlayerId()
                    if active and active.type ~= "Hidden" and not current.Hidden
                        and target and target.type ~= "Hidden" and not previous.Reached["11"] then
                        if not previous.OwnedSelfMade and not previous.PlacedSelfMade
                            and current.Reached["6"] and not previous.Reached["6"] then
                            FX.Network:SendMsgToClient(playerId, "S2C_TutorialMilestone", "6")
                        elseif target.step == 6 and not Tutorial.HasUpgraded(previous) and Tutorial.HasUpgraded(current) then
                            FX.Network:SendMsgToClient(playerId, "S2C_TutorialMilestone", "9", current.IncomeBefore, current.IncomeAfter)
                        elseif target.step == 8 and current.Reached.Unlock and not previous.Reached.Unlock then
                            FX.Network:SendMsgToClient(playerId, "S2C_TutorialMilestone", "Unlock")
                        end
                        -- 锻造与动力共用第 7 步，仅动力引导收尾时提示矿车升级或破门。
                        if current.Reached["11"] then
                            local milestone = "FirstRoundComplete"
                            if previous.Reached["10"] and target.step == 7 and target.type == "Strength" then
                                local gate = self:GetPlayerNode():GetAttribute("TutorialGateLevel")
                                local strength = Workshop.GetLevel(self:GetTableView(Fields.UpgradeWorkshop).strength)
                                milestone = gate and strength >= gate and "GateReady" or "11"
                            end
                            FX.Network:SendMsgToClient(playerId, "S2C_TutorialMilestone", milestone)
                        end
                    end
                    self:ObserveSlotResults(current, previous)
                    if current.Placements ~= previous.Placements or current.Unlocks ~= previous.Unlocks
                        or current.Collected ~= previous.Collected or current.WeaponUpgrades ~= previous.WeaponUpgrades
                        or current.Crafted ~= previous.Crafted or current.Reached["10"] ~= previous.Reached["10"]
                        or current.WelcomeDiamonds ~= previous.WelcomeDiamonds then
                        self:OnUpdate(os.time())
                    end
                end
            end)
        end
    end)
    -- 同一交易会写入多个字段，等提交完毕再读取一次，避免指向已消耗的材料。
    local session = self._session
    local queued = false
    local function RefreshAfterCommit()
        if queued or (self._target and self._target.type == "Complete") then
            return
        end
        queued = true
        task.defer(function()
            queued = false
            if self._session == session and self:GetPlayerNode() then
                self:OnUpdate(os.time())
            end
        end)
    end
    for index, field in {Fields.Inventory, Fields.CarriedOreGrade, Fields.PendingSmelt, Fields.ForgeData,
        Fields.Money, Fields.Diamonds, Fields.PaidMultiplierTier, Fields.UpgradeWorkshop, Fields.ForgeStation} do
        self:WatchDataChanged(field, RefreshAfterCommit)
    end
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

--- 仅使用可分组的维度，普通行为每次计一。
--- @param name string 稳定的事件名。
--- @param value number? 金额、等级或耗时等业务量。
--- @param detail string? 稳定的结果、商品或入口。
--- @return boolean 本地上报调用是否成功。
function Comp:Event(name, value, detail)
    local player = self:GetPlayerNode()
    if self._session and player and player.Parent then
        return FS.AnalyticsManager:Custom(player, "Y2_" .. name, value or 1,
            {Tutorial.Version, Version, detail or "Success"})
    end
    return false
end

--- 只统计已提交的钻石变动，付费发放使用到账时的余额快照。
--- @param delta number 带方向的实际变动量。
--- @param balance number 该笔交易后的钻石余额。
--- @param transaction string 平台交易类型。
--- @param sku string 稳定商品或玩法标识。
--- @return boolean 本地上报调用是否成功。
function Comp:DiamondsChanged(delta, balance, transaction, sku)
    local player = self:GetPlayerNode()
    if player and delta ~= 0 then
        local flow = Enum.AnalyticsEconomyFlowType
        return FS.AnalyticsManager:Economy(player, delta > 0 and flow.Source or flow.Sink,
            "Diamonds", math.abs(delta), balance, transaction, sku)
    end
    return false
end

--- 登录时补报上次已存档的记录；在线回调只处理刚保存的那一笔，绝不重放发奖。
--- @param purchaseId string? 在线保存成功的收据号，登录时省略。
function Comp:ReportSavedReceipts(purchaseId)
    local field = Fields.PendingReceiptAnalytics
    local pending = self:GetTable(field)
    local changed = false
    for id, record in pairs(pending) do
        if purchaseId and id ~= purchaseId then
            continue
        end
        local product = tostring(record.Product)
        if not record.Fulfilled and self:NamedFunnel("Y2_RobuxFulfillment", id, 2, "发货保存成功", product) then
            record.Fulfilled, changed = true, true
        end
        if record.Diamonds and self:DiamondsChanged(record.Diamonds, record.Balance, "IAP", product) then
            record.Diamonds, changed = nil, true
        end
        if not record.Delivered and self:Event("RobuxDeliverySaved", nil, product .. "/Unattributed") then
            record.Delivered, changed = true, true
        end
        if record.Fulfilled and not record.Diamonds and record.Delivered then
            pending[id] = nil
        end
    end
    if not changed or not self:SetTable(field, pending) then
        return
    end
    -- 尽快保存各项回执，避免等待周期存档；不阻塞平台购买确认。
    local storage = FS.PlayerKVDataManager
    local userId = self:GetPlayerId()
    local session = storage:GetSessionToken(userId)
    task.defer(function()
        if storage:IsSessionActive(userId, session) then
            storage:Save(userId, session)
        end
    end)
end

--- 按实际发生时刻记录事件，并保存首次满足的里程碑。
--- @param name string 稳定的事件名。
--- @param step (number|string)? 已完成的引导里程碑。
--- @param detail string? 具体结果。
--- @param value number? 事件业务量。
function Comp:Record(name, step, detail, value)
    self:Event(name, value, detail)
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
    if follow and not GameEnum.FollowUpTutorialEnabled then
        return
    end
    local key = if action == "Ore" then (if follow then "FollowUpOre" else "3")
        else (if follow then "FollowUp" else "First") .. action
    if not reached[key] then
        local source
        if key == "FirstSmelt" then
            local progress = self:GetTableView(Fields.TutorialProgress)
            source = progress.FirstOreSource or (progress.FirstGiftOreAt and "Gift" or "Mining")
        end
        self:Record("Mine" .. action, key, source)
    end
end

--- 判断当前是否已经完成六槽目标，供新开轮次记录归属。
--- @return boolean 全部目标是否完成。
function Comp:IsComplete()
    return GameEnum.FollowUpTutorialEnabled and self:GetTableView(Fields.TutorialProgress).Reached["18"] ~= nil
end

--- 只在模具实际交付后记录前两次入包。
--- @param blank table 实际入包的模具。
--- @return boolean 本次交付是否有引导反馈。
function Comp:MoldDelivered(blank)
    self:Event("BlankSmelted", blank.SizePercent)
    local progress = self:GetTable(Fields.TutorialProgress)
    if progress.Reached.SecondMold or progress.Reached["18"] then
        return false
    end
    local first = not progress.Reached["4"]
    if not first and not GameEnum.FollowUpTutorialEnabled then
        return false
    end
    progress.Reached[if first then "4" else "SecondMold"] = os.time()
    return self:SetTable(Fields.TutorialProgress, progress) and self._session ~= nil and not progress.Hidden
end

--- 自制模具被锻造台接收才推进对应轮次的教程漏斗。
--- @param data table 已提交的锻造状态。
function Comp:ForgeStarted(data)
    local step
    if data.MakerUserId == self:GetPlayerId() then
        local crafted = self:GetTableView(Fields.TutorialProgress).Crafted
        step = if crafted == 0 then 5 elseif GameEnum.FollowUpTutorialEnabled and crafted == 1 then "SecondForge" else nil
    end
    self:Record("ForgeStarted", step, data.MakerUserId == self:GetPlayerId() and "SelfMade" or "Gift")
    if GameEnum.FollowUpTutorialEnabled and data.AfterTutorial then
        self:Event("PostTutorialForgeStarted")
        self:AdvancePostTutorial(2, "开始新一轮锻造", data.RoundId)
    end
    self:AdvanceOffline("再次开始锻造", 4)
end

--- 一轮只在本人制作的成品实际进包后计数。
--- @param data table 刚刚交付的锻造状态。
--- @return boolean? 本次交付是否有引导反馈。
function Comp:ForgeDelivered(data)
    self:Event("WeaponDelivered", data.HammerCount, data.FinishMode)
    if GameEnum.FollowUpTutorialEnabled and data.AfterTutorial then
        self:Event("PostTutorialWeaponDelivered")
        self:AdvancePostTutorial(3, "获得新武器", data.RoundId)
    end
    if data.MakerUserId ~= self:GetPlayerId() then
        return
    end
    local progress = self:GetTable(Fields.TutorialProgress)
    -- 暂停后续轮次计数，重新开启时仍可从下一把自制武器继续。
    if progress.LastCraftRound == data.RoundId or (not GameEnum.FollowUpTutorialEnabled and progress.Crafted > 0) then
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
    self:Record("WorkshopUpgrade", milestone, id, level + count)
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
        local afterTutorial = GameEnum.FollowUpTutorialEnabled and result.AfterTutorial
        self:Event(afterTutorial and "PostTutorialWeaponPlaced" or "WeaponPlaced", nil, tostring(result.Slot))
        if afterTutorial then
            self:AdvancePostTutorial(4, "放置新武器", result.Round)
        end
    end
    if current.FirstCollection and not previous.FirstCollection then
        local result = current.FirstCollection
        self:Event("FirstHomemadeCollection", result.Amount, tostring(result.Slot))
    end
    if current.LastUpgrade and (current.WeaponUpgrades or 0) > (previous.WeaponUpgrades or 0) then
        local result = current.LastUpgrade
        self:Event("WeaponUpgrade", result.To, result.SelfMade and "SelfMade" or "Gift")
        if GameEnum.FollowUpTutorialEnabled and previous.Reached["18"] then
            self:FirstPostUpgrade("weapon")
        end
    end
    if current.LastUnlock and (current.Unlocks or 0) > (previous.Unlocks or 0) then
        self:Event("SlotUnlocked", nil, tostring(current.LastUnlock.Slot))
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

--- 主漏斗按教学实际达标时间推进，不改写单领钻石资格、自制武器或采矿行为记录。
--- @param progress table 当前引导进度。
--- @param key string 漏斗步骤标识。
--- @return number? 已有记录能够证明达标的时间，未达标返回 nil。
local function GetFunnelTime(progress, key)
    local hit = progress.Reached
    -- 新手V2 仅认搬矿和交矿实绩，福利矿和开炉记录不能代替。
    if key == "MinedPickup" then
        return hit.FirstPickup
    elseif key == "MinedDelivery" then
        return hit["3"]
    elseif key == "MultiplierResolved" then
        return hit.MultiplierResolved or hit["11"]
    elseif key == "FirstPickup" or key == "3" then
        -- 旧档缺少福利领取时间时，首次通过熔炉背包校验可证明已经取得矿石。
        local acquired = math.min(hit[key] or math.huge, progress.FirstGiftOreAt or math.huge,
            hit.FirstSmelt or math.huge)
        return acquired < math.huge and acquired or nil
    elseif key == "FirstStrike" then
        -- 零锤出炉也结束了锻造阶段，仅推进漏斗，不伪造实际敲击事件。
        return hit.FirstStrike or hit["6"]
    elseif key == "7" and progress.PlacedSelfMade then
        return hit[key] or progress.PlacedSelfMadeAt or hit["11"]
    elseif key == "9" then
        return progress.UpgradedAt or hit[key] or (progress.LastUpgrade and progress.LastUpgrade.At)
    elseif key == "Unlock" and progress.FirstSlot then
        return hit[key] or progress.FirstUnlockAt or hit["11"]
    end
    return hit[key]
end

--- 各漏斗独立按连续步骤上报，新手V2 跨登录沿用首次会话标识。
--- @param progress table 当前可编辑的引导进度。
--- @param now number 当前服务器 Unix 秒。
function Comp:SendTutorialFunnels(progress, now)
    -- 只统计本版首次进入的玩家，旧存档沿用游戏进度，不补报新版漏斗。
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
            local reachedAt = GetFunnelTime(progress, milestone[1])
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
            if step > 1 and (reportedKey == "Reported" or reportedKey == "SessionReported") then
                local window = if funnelName then "FirstSession" else "First24Hours"
                FS.AnalyticsManager:Custom(player, "Y2_OnboardingStepSeconds", latest - previous,
                    {Tutorial.Version .. "/" .. Version, tostring(step), window})
            end
        end
    end
    if progress.OnboardingV2Reported ~= nil then
        Send(Tutorial.OnboardingV2, "OnboardingV2Reported", "新手V2")
    end
    Send(Tutorial.Funnel, "Reported")
    if self._session == progress.FirstSession then
        Send(Tutorial.Funnel, "SessionReported", "Y2_FirstSession_V4")
    end
    if GameEnum.FollowUpTutorialEnabled then
        Send(Tutorial.FollowUpFunnel, "FollowUpReported", "Y2_TutorialFollowUp_V4")
    end
    if changed then
        self:SetTableFields(Fields.TutorialProgress, {
            Reported = progress.Reported, SessionReported = progress.SessionReported, FollowUpReported = progress.FollowUpReported,
            OnboardingV2Reported = progress.OnboardingV2Reported,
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
    elseif (action == "Hide" or action == "Show") and step and ((step >= 1 and step <= 8) or step == 14) then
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

--- 按锻造轮次统计已解锁槽位中的不同自制武器。
--- @param base table 当前基地快照。
--- @return number 当前摆放的自制成品数。
function Comp:CountPlacedWeapons(base)
    local seen, count = {}, 0
    for key, sword in base.SlotData do
        if base.UnlockedSlots[key]
            and Tutorial.IsSelfMade(sword, self:GetPlayerId()) and not seen[sword.ForgeRoundId] then
            seen[sword.ForgeRoundId] = true
            count += 1
        end
    end
    return count
end

--- 首轮按已提交成果续接，后续漏斗独立统计，不自动开启下一轮。
--- @param progress table 玩家进度。
--- @param base table 当前基地。
--- @return table 可执行目标。
function Comp:SelectTarget(progress, base)
    local hit = progress.Reached
    if not hit["2"] or self:GetNumber(Fields.BaseId) == 0 then
        return {type = "None"}
    end
    if hit["11"] then
        return {type = "Complete", step = 13}
    end
    local placed = hit["7"] or progress.PlacedSelfMade
    local crafted = placed or hit["6"] or progress.Crafted > 0 or progress.OwnedSelfMade
    local step = not crafted and (hit["4"] and 3 or 1) or not placed and 4
        or not Tutorial.HasUpgraded(progress) and 6
        or not progress.FirstSlot and 8 or 7
    if progress.Hidden then
        return {type = "Hidden", step = step}
    end
    local items = self:GetTableView(Fields.Inventory)
    local oreCost = _G.GameConfig.CommonConfig.FurnaceOreCost
    local oreCounts = {}
    local blank, ore, weapon, anyWeapon
    local used = 0
    for grid, item in items do
        used += 1
        local extra = item.extraData
        if item.itemId == Sword.BlankItemId and extra and extra.BlankMakerUserId == self:GetPlayerId() then
            blank = extra
        elseif _G.ItemConfig.Data[item.itemId].Type == "Ore" then
            oreCounts[item.itemId] = (oreCounts[item.itemId] or 0) + item.stackCount
            ore = ore or oreCounts[item.itemId] >= oreCost
        elseif item.itemId == Sword.ItemId then
            anyWeapon = true
            weapon = weapon or Tutorial.IsSelfMade(extra, self:GetPlayerId())
        end
    end
    local inventory = self:RequireComponent("FSInventoryComp")
    local full = used >= inventory:GetTotalCapacity()
    local equipped = inventory:GetEquippedGrid()
    local held = equipped and items[tostring(equipped)]
    local escrow = self:GetTableView(Fields.WeaponSteal).Escrow
    local forge = self:GetTableView(Fields.ForgeData)
    local target = {step = step}
    local slot, replace, upgrade, upgradePrice, producer
    local unclaimed = 0
    local balance = self:GetNumber(Fields.Money)
    local free = self:GetPlayerNode():GetAttribute("GMFreeUpgrades") == true
    for key, unlocked in base.UnlockedSlots do
        if not unlocked or (escrow and escrow.SlotKey == key) then
            continue
        end
        local id, sword = tonumber(key), base.SlotData[key]
        if not sword then
            slot = math.min(slot or id, id)
        elseif Sword.IsValid(sword) then
            unclaimed += sword.StoredMoney
            local preferred = progress.FirstRound ~= nil and sword.ForgeRoundId == progress.FirstRound
            if not sword.Locked and (not replace or id < replace) then
                replace = id
            end
            if not producer or preferred then
                producer = id
            end
            if Sword.GetUpgradePrice(sword.Level + 1, sword.Quality) < math.huge then
                local price = free and 0 or Sword.GetUpgradePrice(sword.Level, sword.Quality)
                if not upgrade or (price <= balance and (preferred or upgradePrice > balance))
                    or (upgradePrice > balance and price < upgradePrice) then
                    upgrade, upgradePrice = id, price
                end
            end
        end
    end
    local pending = self:GetTableView(Fields.PendingSmelt).BlankId
    if forge.Active then
        target.type = forge.Finished and "Pending" or "Forge"
        target.inForge = self:GetNumber(Fields.ForgeStation) > 0
        target.bagFull = full and forge.Finished
    elseif pending then
        target.type, target.step, target.bagFull = "SmeltPending", 2, full
    elseif self:GetNumber(Fields.CarriedOreGrade) > 0 then
        target.type, target.carrying = "Mine", true
        target.bagFull = self:RequireComponent("SMiningComp"):IsOreDeliveryBlocked()
        target.firstReturn = Tutorial.CanReturnHome(progress)
    elseif progress.MultiplierPending then
        target.type, target.step, target.price = "BuyMultiplier", 14, MoneyMultiplier.GetNextPrice(0)
    elseif step == 7 and self:GetTableView(Fields.UpgradeWorkshop).forge == 0 then
        target.type, target.price = "ForgeUpgrade", 0
    elseif step == 7 then
        local available, cost, price = Workshop.GetOffer("strength", 0, balance, free, Tutorial.NeedsStrengthUpgrade(progress), 1)
        if available == 1 or producer then
            target.type, target.price = "Strength", available == 1 and cost or price
        end
    elseif step == 6 and upgrade then
        target.type, target.slot, target.price = "Upgrade", upgrade, upgradePrice
    elseif step == 8 and (producer or balance > 0) then
        -- 首轮只指初始四槽后的第一个槽位，不随其他槽位价格变化。
        local slotId = Tutorial.InitialSlots + 1
        local price = Workshop.GetSlotUnlockPrice(slotId)
        if not base.UnlockedSlots[tostring(slotId)] and (producer or balance >= price) then
            target.type, target.slot, target.price = "Unlock", slotId, price
        end
    end
    if target.type == "Upgrade" or target.type == "Unlock" or target.type == "Strength" then
        local short = math.max(0, target.price - balance)
        if short > 0 then
            -- 待领取收益只影响还需赚取的差额，余额到账前不指向付费按钮。
            target.short = math.max(0, short - unclaimed)
            target.type, target.slot = "Earning", producer
        else
            target.firstUnlock = step == 8
        end
    end
    if not target.type then
        if weapon or (placed and anyWeapon) then
            target.slot = slot or replace
            target.type = slot and "Place" or replace and "Replace" or "NoSlot"
            local holdingWeapon = held and held.itemId == Sword.ItemId
                and (placed or Tutorial.IsSelfMade(held.extraData, self:GetPlayerId()))
            if slot and not holdingWeapon then
                target.equip = "EquipWeapon"
            end
            if not slot and full then
                target.type, target.slot = "MakeRoom", nil
            end
        elseif blank then
            target.type = "Forge"
            target.normal = Smelt.GetSizeZoneIndex(blank.SizePercent) == 1
            if not held or held.itemId ~= Sword.BlankItemId or not held.extraData
                or held.extraData.BlankMakerUserId ~= self:GetPlayerId() then
                target.equip = "EquipMold"
            end
        elseif ore then
            target.type, target.step = "Smelt", 2
            target.home = progress.ReturnedHome and not hit["4"]
            if used > 1 and (not held or (oreCounts[held.itemId] or 0) < oreCost) then
                target.equip = "EquipOre"
            end
        else
            target.type = "Mine"
        end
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
        self:Event("ReadyToPlay")
    end
    -- 旧档仅从实际持有的自制成品、有效槽位和收款凭据恢复，不补写旧漏斗事件。
    if not hit["11"] then
        if not progress.FirstSlot then
            for key, unlocked in base.UnlockedSlots do
                local id = tonumber(key)
                if unlocked and id and id > Tutorial.InitialSlots and _G.GameConfig.BaseSlotData[id] then
                    progress.FirstSlot, changed = math.min(progress.FirstSlot or id, id), true
                end
            end
        end
        if not hit["7"] and not progress.PlacedSelfMade then
            for key, sword in base.SlotData do
                if base.UnlockedSlots[key] and Tutorial.IsSelfMade(sword, self:GetPlayerId()) then
                    progress.PlacedSelfMade, changed = true, true
                    break
                end
            end
        end
        if not hit["6"] and not progress.OwnedSelfMade then
            for grid, item in self:GetTableView(Fields.Inventory) do
                if item.itemId == Sword.ItemId and Tutorial.IsSelfMade(item.extraData, self:GetPlayerId()) then
                    progress.OwnedSelfMade, changed = true, true
                    break
                end
            end
        end
        if not Tutorial.HasCollected(progress) and self:GetTableView(Fields.SlotCollection).Sequence > 0 then
            progress.Collected, changed = true, true
        end
        -- 旧档只有达标标记时，以首次核实时间为准，避免每次重试改变步骤时间。
        if progress.FirstSlot and not hit.Unlock and not progress.FirstUnlockAt then
            progress.FirstUnlockAt, changed = now, true
        end
        if progress.PlacedSelfMade and not hit["7"] and not progress.PlacedSelfMadeAt then
            progress.PlacedSelfMadeAt, changed = now, true
        end
        if progress.Collected and not hit["8"] and not progress.CollectedAt then
            progress.CollectedAt, changed = now, true
        end
        if Tutorial.HasUpgraded(progress) and not hit["9"] and not progress.UpgradedAt then
            progress.UpgradedAt, changed = progress.LastUpgrade and progress.LastUpgrade.At or now, true
        end
    end
    -- 首次摆放自制武器获赠钻石后引导购买首档。已购买或余额不足时结束，不因后续充值重新打断教学。
    local receivedGift = progress.WelcomeDiamonds and progress.WelcomeDiamonds > 0
    if not hit["11"] and (progress.MultiplierPending or (receivedGift and progress.MultiplierPending == nil)) then
        local price = MoneyMultiplier.GetNextPrice(0)
        local pending = price ~= nil and self:GetNumber(Fields.PaidMultiplierTier) == 0
            and self:GetNumber(Fields.Diamonds) >= price
        if progress.MultiplierPending ~= pending then
            progress.MultiplierPending, changed = pending, true
        end
    end
    -- 倍率购买是可选分支，未触发或已结束都允许继续，成交仍由购买漏斗统计。
    if progress.OnboardingV2Reported ~= nil and not hit.MultiplierResolved
        and (hit["7"] or progress.PlacedSelfMade) and not progress.MultiplierPending then
        hit.MultiplierResolved, changed = now, true
    end
    local levels = self:GetTableView(Fields.UpgradeWorkshop)
    local purchased = levels.strength > 0
    if not hit["11"] and hit["2"] and purchased and levels.forge > 0
        and (hit["10"] or Tutorial.NeedsStrengthUpgrade(progress)) then
        hit["10"] = hit["10"] or now
        hit["11"], changed = now, true
        if progress.FunnelVersion == Tutorial.Version then
            self:Event("FirstRoundComplete", nil, tostring(progress.FirstSlot))
        end
    end
    if GameEnum.FollowUpTutorialEnabled and hit["11"] then
        local count = self:CountPlacedWeapons(base)
        if progress.SecondPlaced and count >= 2 and not hit.SecondPlaced then
            hit.SecondPlaced, changed = now, true
        end
        for placed = 3, math.min(count, 5) do
            local key = "Placed" .. placed
            if not hit[key] then
                hit[key], changed = now, true
            end
        end
        if hit["13"] and not hit["18"] and count >= Tutorial.FollowUpWeaponGoal then
            hit["18"], changed = now, true
            progress.PostStep, progress.PostVariant = 1, progress.Hidden and "Hidden" or "Visible"
            self:Event("TutorialComplete", nil, progress.PostVariant)
            self:NamedFunnel("Y2_AfterTutorial", progress.FirstSession, 1, "完成新手引导", progress.PostVariant)
        end
    end
    local target = self:SelectTarget(progress, base)
    -- 仅在实际进入锻造教学时解锁，之后隐藏引导、切换任务或重登都保留首升资格。
    if target.type == "ForgeUpgrade" and not hit.ForgeUpgradeGuide then
        hit.ForgeUpgradeGuide, changed = now, true
    end
    target.forgeFree = levels.forge == 0 and hit.ForgeUpgradeGuide ~= nil
    if changed then
        self:SetTable(Fields.TutorialProgress, progress)
    end
    self:SendTutorialFunnels(progress, now)
    -- 登录和 GM 重置各检查一次，等待基地与角色就绪。后续重生、返程不再拉回车站。
    local revision = self._guideRevision or 0
    if self._checkedWalkRevision ~= revision and target.type ~= "None" and humanoid and humanoid.RootPart
        and humanoid.Health > 0 and not humanoid.PlatformStand then
        self._checkedWalkRevision = revision
        if target.type == "Mine" and target.step == 1 and not target.carrying
            and not hit.FirstSeat and not hit["3"] and not humanoid.SeatPart then
            self:RequireComponent("SBaseComp"):StartFirstWalk(humanoid, revision)
        end
    end
    target.strengthSubsidized = not purchased and Tutorial.NeedsStrengthUpgrade(progress)
    target.welcomeDiamonds = progress.WelcomeDiamonds
    local previous = self._target
    if previous then
        local same = true
        for key, value in target do
            if previous[key] ~= value then
                same = false
                break
            end
        end
        for key, value in previous do
            if target[key] ~= value then
                same = false
                break
            end
        end
        if same then
            return
        end
    end
    self._target = target
    self:SetTable(Fields.Guide, {target = target, revision = self._guideRevision})
    if target.type == "NoSlot" and not self._noSlot then
        self._noSlot = true
        self:Event("NoStarterSlot")
    end
end

return Comp
