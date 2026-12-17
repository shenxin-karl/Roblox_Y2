-- 槽位解锁、赠剑、领钱与升级由框架统一预检提交；处理器不直接修改场景或档案。
local HttpService = game:GetService("HttpService")
local Fields = _G.PlayerDataConfig
local GameConfig = _G.GameConfig
local FX = _G.FX
local GameEnum = FX.Loader:RequireShared("Scripts.Game.Shared.GameEnum")
local SwordRules = FX.Loader:RequireShared("Scripts.Game.Shared.SwordRules")
local WorkshopRules = FX.Loader:RequireShared("Scripts.Game.Shared.UpgradeWorkshopRules")
local Tutorial = FX.Loader:RequireShared("Scripts.Game.Shared.TutorialGuideConfig")

--- 在奖励计划内累计引导结果，预检失败不会留下进度。
--- @param rewardComponent table 框架奖励组件。
--- @param tables table 本次奖励计划的待提交字段。
--- @return table 本次交易使用的引导进度。
local function TutorialProgress(rewardComponent, tables)
    local progress = tables.TutorialProgress or rewardComponent:GetTable(Fields.TutorialProgress)
    tables.TutorialProgress = progress
    return progress
end

--- 仅在首次获得该品质时加入奖励计划，保留已有领取状态。
--- @param rewardComponent table 框架奖励组件。
--- @param quality number 本次发放的成品品质。
--- @param tables table 本次奖励计划的待提交字段。
local function RecordWeaponCollection(rewardComponent, quality, tables)
    local weaponId = tostring(quality)
    local collection = tables.WeaponCollection or rewardComponent:GetTable(Fields.WeaponCollection)
    if collection[weaponId] == nil then
        collection[weaponId] = false
        tables.WeaponCollection = collection
    end
end

return {
    --- 在成品武器成功发放时提交图鉴进度。
    --- @param rewardComponent table 框架奖励组件。
    --- @param entry table 服务端发放的武器品质。
    --- @param tables table 本次奖励计划的待提交字段。
    --- @return boolean 是否可以提交图鉴进度。
    UnlockWeaponCollection = function(rewardComponent, entry, tables)
        if not GameConfig.WeaponData[entry.Quality] then
            return false
        end
        RecordWeaponCollection(rewardComponent, entry.Quality, tables)
        return true
    end,
    --- 将工坊等级与金币消耗放入同一次兑换，预检失败不修改档案。
    --- @param rewardComponent table 框架奖励组件。
    --- @param entry table 服务端校验过的升级 ID 和旧等级。
    --- @param tables table 本次交易待提交的表字段快照。
    --- @return boolean 是否允许整批提交。
    UpgradeWorkshop = function(rewardComponent, entry, tables)
        local levels = tables.UpgradeWorkshop or rewardComponent:GetTable(Fields.UpgradeWorkshop)
        local level = levels[entry.UpgradeId]
        local count = entry.Count
        if not WorkshopRules.BasePrices[entry.UpgradeId] or level ~= entry.ExpectedLevel
            or level < 0 or level % 1 ~= 0 or type(count) ~= "number" or count < 1 or count % 1 ~= 0
            or level + count > WorkshopRules.GetRoundLimit(entry.UpgradeId, levels) then
            return false
        end
        levels[entry.UpgradeId] = level + count
        if entry.TutorialStrength then
            local progress = TutorialProgress(rewardComponent, tables)
            if entry.UpgradeId ~= "strength" or level ~= 0 or not Tutorial.NeedsStrengthUpgrade(progress) then
                return false
            end
            progress.Reached["10"] = os.time()
        end
        tables.UpgradeWorkshop = levels
        return true
    end,
    --- 真实槽位收益均推进教学，仍仅为单领自制武器记录原统计事件。
    --- @param rewardComponent table 框架奖励组件。
    --- @param entry table 服务端读取的 Amount 快照。
    --- @param tables table 本次交易待提交的字段快照。
    --- @return boolean 是否允许发钱并清除本次累计额。
    SlotSwordCollect = function(rewardComponent, entry, tables)
        local data = tables.BaseData or rewardComponent:GetTable(Fields.BaseData)
        local sword = data.SlotData[tostring(entry.SlotId)]
        if not sword or sword.ItemId ~= SwordRules.ItemId or sword.StoredMoney <= 0
            or sword.StoredMoney ~= entry.Amount then
            return false
        end
        local progress = tables.TutorialProgress or rewardComponent:GetTableView(Fields.TutorialProgress)
        if not Tutorial.HasCollected(progress) then
            progress = TutorialProgress(rewardComponent, tables)
            progress.Collected = true
            progress.CollectedAt = os.time()
            progress.CollectedFirstWeapon = entry.Individual == true and progress.FirstRound ~= nil
                and progress.FirstRound == sword.ForgeRoundId and Tutorial.IsSelfMade(sword, rewardComponent:GetPlayerId())
        end
        local target = rewardComponent:GetTableView(Fields.Guide).target
        if target and target.type == "Collect" then
            local goal = if target.step == 5 then (Tutorial.HasUpgraded(progress) and 8 or 6) else target.step
            if goal ~= progress.PartialStep then
                progress = TutorialProgress(rewardComponent, tables)
                progress.PartialStep = goal
            end
        end
        if entry.Individual and Tutorial.IsSelfMade(sword, rewardComponent:GetPlayerId()) and not progress.Reached["8"] then
            progress = TutorialProgress(rewardComponent, tables)
            progress.WelcomeDiamonds = entry.WelcomeDiamonds
            progress.Reached["8"] = os.time()
            progress.FirstCollection = {Round = sword.ForgeRoundId, Slot = entry.SlotId, Amount = entry.Amount}
        end
        sword.StoredMoney = 0
        tables.BaseData = data
        if entry.Individual then
            local receipt = rewardComponent:GetTable(Fields.SlotCollection)
            receipt.Sequence += 1
            tables.SlotCollection = receipt
        end
        return true
    end,
    --- 扣费和等级共同提交；再次升级必须是摆出两把自制武器后的一笔独立操作。
    --- @param rewardComponent table 框架奖励组件。
    --- @param entry table 服务端固定的升级前等级和可选目标等级。
    --- @param tables table 本次交易待提交的字段快照。
    --- @return boolean 是否允许升级当前这把剑。
    SlotSwordUpgrade = function(rewardComponent, entry, tables)
        local data = tables.BaseData or rewardComponent:GetTable(Fields.BaseData)
        local sword = data.SlotData[tostring(entry.SlotId)]
        if not sword or sword.ItemId ~= SwordRules.ItemId or sword.Level ~= entry.ExpectedLevel
            or not SwordRules.IsValid(sword) then
            return false
        end
        local targetLevel = entry.TargetLevel or sword.Level + 1
        if targetLevel <= sword.Level or SwordRules.GetUpgradePrice(targetLevel, sword.Quality) >= math.huge then
            return false
        end
        local levelsGained = targetLevel - sword.Level
        sword.Level = targetLevel
        if rewardComponent:GetPlayerNode():GetAttribute("GMFreeUpgrades") ~= true then
            local progress = TutorialProgress(rewardComponent, tables)
            if not Tutorial.HasUpgraded(progress) then
                progress.UpgradedAt = os.time()
                progress.IncomeBefore, progress.IncomeAfter = entry.IncomeBefore, entry.IncomeAfter
            end
            progress.WeaponUpgrades = (progress.WeaponUpgrades or 0) + levelsGained
            progress.LastUpgrade = {Round = sword.ForgeRoundId, From = entry.ExpectedLevel,
                To = sword.Level, Slot = entry.SlotId, At = os.time(),
                SelfMade = Tutorial.IsSelfMade(sword, rewardComponent:GetPlayerId())}
            if progress.LastUpgrade.SelfMade then
                if not progress.Reached["9"] then
                    progress.Reached["9"] = progress.LastUpgrade.At
                elseif GameEnum.FollowUpTutorialEnabled and progress.Reached.SecondPlaced then
                    progress.Reached["13"] = progress.Reached["13"] or progress.LastUpgrade.At
                end
            end
        end
        tables.BaseData = data
        return true
    end,
    --- 手持成品入槽；替换时同一计划已腾出槽位，原武器直接回填手持格。
    --- @param rewardComponent table 框架奖励组件。
    --- @param entry table 目标槽位、手持格号及替换时的手持标识和返还属性。
    --- @param tables table 本次交易快照，背包与基地由框架共同提交。
    --- @return boolean 是否允许整批放置。
    SlotSwordPlace = function(rewardComponent, entry, tables)
        local inventory = rewardComponent:RequireComponent("FSInventoryComp")
        if inventory:GetEquippedGrid() ~= entry.Grid then
            return false
        end
        local base = rewardComponent:RequireComponent("SBaseComp"):GetBase()
        local data = tables.BaseData or rewardComponent:GetTable(Fields.BaseData)
        local key = tostring(entry.SlotId)
        local escrow = rewardComponent:GetTableView(Fields.WeaponSteal).Escrow
        if not base or not data.UnlockedSlots[key] or data.SlotData[key] or (escrow and escrow.SlotKey == key) then
            return false
        end
        local items = tables.Inventory or rewardComponent:GetTable(Fields.Inventory)
        local item = items[tostring(entry.Grid)]
        if not item or item.itemId ~= SwordRules.ItemId or item.stackCount ~= 1
            or not SwordRules.IsValid(item.extraData)
            or (entry.ReturnSword and item.extraData.WeaponId ~= entry.HeldId) then
            return false
        end
        local traits = SwordRules.GetTraits(item.extraData)
        if not traits then
            return false
        end
        data.SlotData[key] = {
            ItemId = item.itemId, WeaponId = traits.WeaponId,
            Level = item.extraData.Level, StoredMoney = item.extraData.StoredMoney,
            MutationId = traits.MutationId, blankLuckLevel = traits.blankLuckLevel,
            Quality = traits.Quality, MakerUserId = traits.MakerUserId, ForgeRoundId = traits.ForgeRoundId,
            AfterTutorial = traits.AfterTutorial, SizePercent = traits.SizePercent,
            PlacementId = HttpService:GenerateGUID(false), Locked = item.extraData.Locked == true or nil,
        }
        local selfMade = Tutorial.IsSelfMade(data.SlotData[key], rewardComponent:GetPlayerId())
        if selfMade or traits.AfterTutorial then
            local progress = TutorialProgress(rewardComponent, tables)
            if selfMade then
                progress.Reached["7"] = progress.Reached["7"] or os.time()
            end
            progress.LastPlacement = {Round = traits.ForgeRoundId, Slot = entry.SlotId,
                AfterTutorial = traits.AfterTutorial, At = os.time(), Count = (progress.Placements or 0) + 1}
            progress.Placements = progress.LastPlacement.Count
            if GameEnum.FollowUpTutorialEnabled and selfMade and progress.Crafted >= 2
                and traits.ForgeRoundId ~= progress.FirstRound then
                progress.SecondPlaced = true
            end
        end
        if entry.ReturnSword then
            item.extraData = entry.ReturnSword
        else
            items[tostring(entry.Grid)] = nil
        end
        tables.Inventory, tables.BaseData = items, data
        return true
    end,
    --- 卸下预检与背包容量检查共同执行；失败保留原槽位武器。
    --- @param rewardComponent table 框架奖励组件。
    --- @param entry table 服务端读取的武器快照与槽位编号。
    --- @param tables table 本次交易待提交字段。
    --- @return boolean 是否允许清空该槽位。
    SlotSwordRemove = function(rewardComponent, entry, tables)
        local data = tables.BaseData or rewardComponent:GetTable(Fields.BaseData)
        local key = tostring(entry.SlotId)
        local sword = data.SlotData[key]
        if not sword or sword.ItemId ~= SwordRules.ItemId or sword.Level ~= entry.Level
            or sword.StoredMoney ~= entry.StoredMoney then
            return false
        end
        data.SlotData[key] = nil
        tables.BaseData = data
        return true
    end,
    --- 只允许购买当前基地已生成且未解锁的展示台，防止重复购买和越层授予。
    --- @param rewardComponent table 框架奖励组件。
    --- @param entry table 含 SlotId 的服务端奖励条目。
    --- @param tables table 本次交易待提交的表字段快照。
    --- @return boolean 是否允许将该槽位解锁加入交易。
    BaseSlotUnlock = function(rewardComponent, entry, tables)
        local baseComponent = rewardComponent:GetComponent("SBaseComp")
        if not baseComponent or not baseComponent:GetBase() or not GameConfig.BaseSlotData[entry.SlotId] then
            return false
        end
        local data = tables.BaseData or rewardComponent:GetTable(Fields.BaseData)
        local floor = baseComponent:GetBase().Floors[math.ceil(entry.SlotId / GameConfig.CommonConfig.BaseSlotsPerFloor)]
        if not floor or not floor.Slots[entry.SlotId] or data.UnlockedSlots[tostring(entry.SlotId)] then
            return false
        end
        data.UnlockedSlots[tostring(entry.SlotId)] = true
        data.UnlockedSlotCount += 1
        tables.BaseData = data
        local progress = TutorialProgress(rewardComponent, tables)
        progress.LastUnlock = {Slot = entry.SlotId, At = os.time(), Count = (progress.Unlocks or 0) + 1}
        progress.Unlocks = progress.LastUnlock.Count
        if not progress.FirstSlot and entry.SlotId > GameConfig.CommonConfig.BaseInitialSlots then
            progress.FirstSlot, progress.FirstUnlockAt = entry.SlotId, os.time()
            progress.Reached.Unlock = progress.FirstUnlockAt
        end
        return true
    end,
}
