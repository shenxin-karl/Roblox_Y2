-- 福利中心只展示同步档案；每日、签到和在线奖励由服务端领取。
local FX, FC = _G.FX, _G.FC
local Loader = FX.Loader
local Fields = _G.PlayerDataConfig
local CollectionService = game:GetService("CollectionService")
local GroupService = game:GetService("GroupService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local TextPrompt = Loader:RequireShared("Scripts.Framework.Client.FCTextPrompt")
local Welfare = Loader:RequireShared("Scripts.Game.Shared.WelfareRules")
local Utility = Loader:RequireShared("Scripts.Game.Shared.GameUtility")
local NotificationBadge = Loader:RequireFromParent(script, "CNotificationBadge")
Loader:RequireFromParent(script, "Generated.CWelfareView")
local Component = FX.Class("CWelfareUICompClass", "CWelfareView")
local Text = FX.Text
local TranslationTexts = Text.Define("Y2Welfare", {
    ClaimFailed = "A reward could not be claimed. Please try again.",
    GroupClaimed = "Group gift claimed! +{amount} Diamonds",
    ClaimGroup = "CLAIM {amount} DIAMONDS",
    ApprovalPending = "Your group request is pending. Claim your reward after approval.",
    MembershipPending = "Group membership is still updating. Please try again shortly.",
    HighLuckMold = "High-Luck Mold",
    FirstPlacement = "Your second sign-in gives you a high-luck mold. Can you forge a better weapon?",
})

--- 绑定生成按钮与档案订阅，初次加入时保持隐藏。
function Component:OnReady()
    Component.Super.OnReady(self)
    self:Hide()
    self._rewardBadge = NotificationBadge.Create(Loader:PlayerGui("Main.HUD.SideNav.Shop"))
    for index, field in ipairs({Fields.WelfareData, Fields.WelfareTasks, Fields.SevenDaySignIn, Fields.OfflineIncome}) do
        self:WatchDataChanged(field, function()
            self:UpdateWelfare()
        end)
    end
    local firstPlacement = self:GetTable(Fields.TutorialProgress).Reached["7"]
    self:WatchDataChanged(Fields.TutorialProgress, function(progress)
        local placement = progress.Reached["7"]
        if placement and not firstPlacement and self:GetTable(Fields.SevenDaySignIn).ClaimedCount < 2 then
            self:RequireComponent("CCommonUICompClass"):ShowLocalizedTips(TranslationTexts.FirstPlacement)
        end
        firstPlacement = placement
    end)
    self:TrackConnection(FC.Localization.Changed:Connect(function()
        self:UpdateWelfare()
        self:RefreshChestAction()
    end))
    self:TrackConnection(CollectionService:GetInstanceAddedSignal("GroupRewardChest"):Connect(function(chest)
        self:BindChest(chest)
    end))
    self:TrackConnection(CollectionService:GetInstanceRemovedSignal("GroupRewardChest"):Connect(function(chest)
        if chest == self._chest then
            self:UnbindChest()
        end
    end))
    for _, chest in ipairs(CollectionService:GetTagged("GroupRewardChest")) do
        self:BindChest(chest)
    end
end

--- 地图流送移除宝箱时解除本次绑定。
function Component:UnbindChest()
    if self._chest then
        self._click:Disconnect()
        self._interactions:Unregister(self._prompt)
        self._prompt = nil
        self._freeJump:Cancel()
        self._freeLabel.Position = self._freePosition
        self._freeLabel.Rotation = 0
        self._freeLabel = nil
        self._invitationEffect:Destroy()
        self._freeEffect:Destroy()
        self._freeJump, self._invitationEffect, self._freeEffect = nil, nil, nil
        self._chest = nil
    end
end

--- 领取中保留交互提示，禁止再次提交。
function Component:RefreshChestAction()
    if self._prompt then
        local title = Text.Tr(TranslationTexts.ClaimGroup, {amount = self:FormatNumber(Welfare.GroupReward.Count)})
        self._interactions:SetState(self._prompt, title, true, not self._groupRequest)
    end
end

--- 原子流送的宝箱允许点击或按键领取，已领玩家只在本机移除模型。
--- @param chest Model 当前地图中的群组宝箱。
function Component:BindChest(chest)
    self:UnbindChest()
    if self:GetTable(Fields.WelfareData).GroupClaimed then
        chest:Destroy()
        return
    end
    self._chest = chest
    local billboard = Loader:Here(chest, "Root.RewardBillboard")
    local free = Loader:Here(billboard, "Free")
    self._freeLabel, self._freePosition = free, free.Position
    self._invitationEffect = TextPrompt.AttachGradient(Loader:Here(billboard, "Invitation"))
    self._freeEffect = TextPrompt.AttachGradient(free)
    self._freeJump = TweenService:Create(free, TweenInfo.new(0.42, Enum.EasingStyle.Sine,
        Enum.EasingDirection.InOut, -1, true), {
        Position = free.Position - UDim2.fromScale(0, 0.075),
        Rotation = 5,
    })
    self._freeJump:Play()

    local prompt = Loader:Here(chest, "Root.Interaction.GroupRewardClaim")
    prompt.Enabled = false
    self._prompt = prompt
    self._interactions = self:RequireComponent("CInteractionUI")
    self._interactions:Register(prompt, "GroupRewardChest", "ClaimGroup", 1, Enum.KeyCode.E, function()
        self:ClaimGroupReward()
    end, Enum.KeyCode.ButtonX)
    self:RefreshChestAction()
    local detector = Loader:Here(chest, "ClickDetector")
    detector.MaxActivationDistance = prompt.MaxActivationDistance
    self._click = detector.MouseClick:Connect(function(player)
        if player == self:GetPlayerNode() then
            self:ClaimGroupReward()
        end
    end)
end

--- 从屏幕中央散开，依次飞入主界面货币商店入口。
--- @param root ScreenGui 通用提示层。
local function PlayDiamondEffect(root)
    local target = Loader:PlayerGui("Main.HUD.SideNav.CurrencyShop.Icon")
    local center = root.AbsoluteSize * 0.5
    local destination = target.AbsolutePosition + target.AbsoluteSize * 0.5 - root.AbsolutePosition
    local size = math.clamp(root.AbsoluteSize.Y * 0.055, 24, 44)
    for index = 1, 8 do
        local angle = index * math.pi / 4
        local offset = Vector2.new(math.cos(angle), math.sin(angle)) * size * 1.6
        local icon = Instance.new("ImageLabel")
        icon.Name = "GroupRewardDiamond"
        icon.BackgroundTransparency = 1
        icon.AnchorPoint = Vector2.new(0.5, 0.5)
        icon.Image = "rbxassetid://123110249883616"
        icon.ScaleType = Enum.ScaleType.Fit
        icon.Size = UDim2.fromOffset(size, size)
        icon.Position = UDim2.fromOffset(center.X, center.Y)
        icon.Parent = root
        Debris:AddItem(icon, 1.2)
        local spread = TweenService:Create(icon, TweenInfo.new(0.18, Enum.EasingStyle.Quad), {
            Position = UDim2.fromOffset(center.X + offset.X, center.Y + offset.Y),
        })
        local flight = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, index * 0.04)
        spread.Completed:Once(function()
            TweenService:Create(icon, flight, {
                Position = UDim2.fromOffset(destination.X, destination.Y),
                Size = UDim2.fromOffset(0, 0),
            }):Play()
        end)
        spread:Play()
    end
end

--- 仅在服务端确认尚未入群时弹出申请，加入成功后再次请求服务端核验。
function Component:ClaimGroupReward()
    if self._groupRequest or self:GetTable(Fields.WelfareData).GroupClaimed then
        return
    end
    self._groupRequest = true
    self:RefreshChestAction()
    local ok, claimed, reason = pcall(function()
        local success, result = FX.Network:InvokeServer("C2S_ClaimWelfare", "group", "group_gift")
        if success or result ~= "JoinGroup" or not self:GetOwner() then
            return success, result
        end
        local status = GroupService:PromptJoinAsync(Welfare.GroupId)
        if status == Enum.GroupMembershipStatus.JoinRequestPending then
            return false, "ApprovalPending"
        end
        if status ~= Enum.GroupMembershipStatus.Joined and status ~= Enum.GroupMembershipStatus.AlreadyMember then
            return false, "Cancelled"
        end
        task.wait(1)
        if self:GetOwner() then
            return FX.Network:InvokeServer("C2S_ClaimWelfare", "group", "group_gift")
        end
    end)
    self._groupRequest = nil
    if not self:GetOwner() then
        return
    end
    self:RefreshChestAction()
    if reason == "Cancelled" or reason == "AlreadyClaimed" then
        return
    end
    local common = self:RequireComponent("CCommonUICompClass")
    if ok and claimed then
        common:ShowLocalizedTips(TranslationTexts.GroupClaimed, {amount = self:FormatNumber(Welfare.GroupReward.Count)})
        PlayDiamondEffect(common.Root)
    elseif reason == "ApprovalPending" then
        common:ShowLocalizedTips(TranslationTexts.ApprovalPending)
    else
        common:ShowLocalizedTips(reason == "JoinGroup" and TranslationTexts.MembershipPending or TranslationTexts.ClaimFailed)
    end
end

--- 由同步档案生成 View 需要的分组、资格和剩余领取次数。
function Component:UpdateWelfare()
    local data = self:GetTable(Fields.WelfareData)
    local offline = self:GetTable(Fields.OfflineIncome)
    if data.GroupClaimed and self._chest then
        local chest = self._chest
        self:UnbindChest()
        chest:Destroy()
    end
    local tasks = self:GetTable(Fields.WelfareTasks)
    local signIn = self:GetTable(Fields.SevenDaySignIn)
    self._signInUtcDay = Welfare.GetDay(workspace:GetServerTimeNow())
    local signInItem = Welfare.GetClaimableSignIn(signIn, self._signInUtcDay)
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
    local hasClaimable = diamondStatus == "Claimable" or offline.Pending > 0 or not data.GroupClaimed
    local onlineMinutes = data.OnlineSeconds / 60
    local entries = {}
    for index, group in ipairs(Welfare.Groups) do
        local groupEntries = {}
        entries[group.kind] = groupEntries
        local kind = group.kind
        local claims = if kind == "online" then data.OnlineClaims elseif tasks.Day == data.Day then tasks.Claims else {}
        for itemIndex, item in ipairs(group.items) do
            local current = kind == "task" and Welfare.GetTaskProgress(tasks, data.Day, item.id) or nil
            local ready = (kind == "online" and onlineMinutes >= item.minutes)
                or (kind == "signin" and signInItem == item)
                or (kind == "task" and current >= item.target)
            local claimed = if kind == "signin" then item.day <= signIn.ClaimedCount else claims[item.id]
            local status = claimed and "Claimed" or (ready and "Claimable" or "Locked")
            groupEntries[item.id] = {
                status = status,
                current = current,
            }
            hasClaimable = hasClaimable or status == "Claimable"
        end
    end
    self.State = {diamonds = {amount = amount, status = diamondStatus},
        groupClaimed = data.GroupClaimed == true, groupAmount = Welfare.GroupReward.Count,
        offlineAmount = offline.Pending, offlineSeconds = offline.PendingEarnedSeconds or 0,
        doubleCost = _G.GameConfig.CommonConfig.OfflineDoubleClaimDiamondCost,
        onlineMinutes = onlineMinutes, signInDay = signInItem and signInItem.day or signIn.ClaimedCount, entries = entries}
    self._rewardBadge.Visible = hasClaimable
    self:RefreshUI()
end

--- 在 UTC 午夜刷新签到资格。
--- @param serverTime number 框架更新时间；签到使用同步服务器时钟。
function Component:OnUpdate(serverTime)
    if Welfare.GetDay(workspace:GetServerTimeNow()) ~= self._signInUtcDay then
        self:UpdateWelfare()
    end
end

--- 使用 View 的奖励原型；模具显示名独立于发奖 ID。
--- @param reward table 福利规则中定义的奖励。
--- @return table View 所需的名称、图标类别和可选道具图。
function Component:GetRewardDisplay(reward)
    if reward.type == "Blank" then
        local item = _G.ItemConfig.Display[reward.id]
        local icon = _G.GameConfig.WeaponData[1].BlankIconId or item.IconId
        local name = if reward.luckOffset then "Lucky Mold" else item.Name
        if reward.levelSource == "forge" then
            name = TranslationTexts.HighLuckMold
        end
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
    if action == "ClaimGroup" then
        self:ClaimGroupReward()
        return
    elseif action == "ClaimOffline" then
        self:RequireComponent("COfflineIncomeUICompClass"):OnUIAction("Claim", payload)
        return
    end
    if action ~= "Claim" and action ~= "ClaimDiamonds" then
        return
    end
    local kind = action == "ClaimDiamonds" and "diamonds" or payload.kind
    local id = payload.rewardId
    local entry = kind == "diamonds" and self.State.diamonds or self.State.entries[kind][id]
    if entry.status ~= "Claimable" or (kind == "signin" and self._signInRequest) then
        return
    end
    if kind == "signin" then
        self._signInRequest = true
    end
    task.defer(function()
        if not self:GetOwner() then
            return
        end
        local ok, claimed, reason = pcall(FX.Network.InvokeServer, FX.Network, "C2S_ClaimWelfare", kind, id)
        if kind == "signin" then
            self._signInRequest = nil
        end
        local owner = self:GetOwner()
        if owner and (not ok or (not claimed and reason ~= "AlreadyClaimed")) then
            local current = kind == "diamonds" and self.State.diamonds or self.State.entries[kind][id]
            if current.status == "Claimable" then
                owner:RequireComponent("CCommonUICompClass"):ShowLocalizedTips(TranslationTexts.ClaimFailed)
            end
        end
    end)
end

--- 清理主界面徽标。
function Component:Dtor()
    self:UnbindChest()
    if self._rewardBadge then
        self._rewardBadge:Destroy()
    end
    Component.Super.Dtor(self)
end

return Component
