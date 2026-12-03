-- 福利中心只展示同步档案；每日、签到和在线奖励由服务端领取。
local Debris = game:GetService("Debris")
local FX, FC = _G.FX, _G.FC
local Loader = FX.Loader
local Fields = _G.PlayerDataConfig
local Welfare = Loader:RequireShared("Scripts.Game.Shared.WelfareRules")
local Utility = Loader:RequireShared("Scripts.Game.Shared.GameUtility")
local Forge = Loader:RequireShared("Scripts.Game.Shared.ForgeSettings")
local NotificationBadge = Loader:RequireFromParent(script, "CNotificationBadge")
Loader:RequireFromParent(script, "Generated.CWelfareView")
local Component = FX.Class("CWelfareUICompClass", "CWelfareView")
local Text = FX.Text
local TranslationTexts = Text.Define("Y2Welfare", {
    ClaimFailed = "A reward could not be claimed. Please try again.",
    SignIn = "Sign In",
    HighLuckMold = "High-Luck Mold",
    FirstPlacement = "Your second sign-in gives you a high-luck mold. Can you forge a better weapon?",
    SecondSignInReady = "Your high-luck mold is ready to claim!",
    MoldReceived = "You received a high-luck mold. Take it to your workbench to forge a weapon.",
    GoToWorkbench = "Go to Workbench",
    FindWorkbench = "Find the workbench in your personal workshop.",
    Later = "Later",
})

--- 绑定生成按钮与档案订阅，初次加入时保持隐藏。
function Component:OnReady()
    Component.Super.OnReady(self)
    self:Hide()
    self._rewardBadge = NotificationBadge.Create(Loader:PlayerGui("Main.HUD.SideNav.Shop"))
    for index, field in ipairs({Fields.WelfareData, Fields.WelfareTasks, Fields.SevenDaySignIn}) do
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
    end))
end

--- 由同步档案生成 View 需要的分组、资格和剩余领取次数。
function Component:UpdateWelfare()
    local data = self:GetTable(Fields.WelfareData)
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
    local hasClaimable = diamondStatus == "Claimable"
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
        onlineMinutes = onlineMinutes, signInDay = signInItem and signInItem.day or signIn.ClaimedCount, entries = entries}
    self._rewardBadge.Visible = hasClaimable
    self:RefreshUI()
    self:UpdateSignInPrompt()
end

--- 等待基地节点流入，并在 UTC 午夜刷新签到资格。
--- @param serverTime number 框架更新时间；签到使用同步服务器时钟。
function Component:OnUpdate(serverTime)
    if Welfare.GetDay(workspace:GetServerTimeNow()) ~= self._signInUtcDay then
        self:UpdateWelfare()
    else
        self:UpdateSignInPrompt()
    end
end

--- 在本人基地的收取台旁放置独立签到入口，基地变更或领满后移除。
function Component:UpdateSignInPrompt()
    local baseId = self:GetNumber(Fields.BaseId)
    local anchor
    if baseId > 0 and self:GetTable(Fields.SevenDaySignIn).ClaimedCount < #Welfare.SignInItems then
        anchor = Loader:FindFromWorkspace("BlockMeshs.bases.base" .. baseId .. ".BaseLower.CollectAllPlate")
    end
    if self._signInAttachment and self._signInAttachment.Parent ~= anchor then
        self._signInAttachment:Destroy()
        self._signInAttachment, self._signInPrompt = nil, nil
    end
    if not anchor then
        return
    end
    if not self._signInAttachment then
        local attachment = Instance.new("Attachment")
        attachment.Name = "SevenDaySignIn"
        attachment.Position = Vector3.new(0, 2.5, 0)
        local prompt = Instance.new("ProximityPrompt")
        prompt.AutoLocalize = false
        prompt.MaxActivationDistance = 8
        prompt.RequiresLineOfSight = false
        prompt.Triggered:Connect(function()
            self:ShowSignIn()
        end)
        prompt.Parent = attachment
        attachment.Parent = anchor
        self._signInAttachment, self._signInPrompt = attachment, prompt
    end
    self._signInPrompt.ActionText = Text.Tr(TranslationTexts.SignIn)
end

--- 使用福利中心的现有页签状态打开签到页。
function Component:ShowSignIn()
    if self:GetTable(Fields.SevenDaySignIn).ClaimedCount >= #Welfare.SignInItems then
        return
    end
    self:Show()
    self.ActiveTab = "signin"
    self:RefreshUI()
end

--- 离线收益成功到账后，只提醒本次可领的第二格。
function Component:PromptSecondSignIn()
    local day = Welfare.GetDay(workspace:GetServerTimeNow())
    local item = Welfare.GetClaimableSignIn(self:GetTable(Fields.SevenDaySignIn), day)
    if not item or item.day ~= 2 then
        return
    end
    self:RequireComponent("CCommonUICompClass"):ShowConfirm({
        DescKey = TranslationTexts.SecondSignInReady,
        ConfirmKey = TranslationTexts.SignIn,
        CancelKey = TranslationTexts.Later,
        ConfirmCB = function()
            self:ShowSignIn()
        end,
    })
end

--- 幸运剑胚实际到账后提供工作台引导。
function Component:PromptWorkbench()
    local ui = self:RequireComponent("CCommonUICompClass")
    ui:ShowConfirm({
        DescKey = TranslationTexts.MoldReceived,
        ConfirmKey = TranslationTexts.GoToWorkbench,
        CancelKey = TranslationTexts.Later,
        ConfirmCB = function()
            self:Hide()
            local workshop = Forge.FindPersonalWorkshop(self:GetNumber(Fields.BaseId))
            local workbench = workshop and workshop:FindFirstChild("ForgeTable")
            if workbench then
                if self._workbenchHighlight then
                    self._workbenchHighlight:Destroy()
                end
                local highlight = Instance.new("Highlight")
                highlight.Adornee = workbench
                highlight.FillTransparency = 0.75
                highlight.OutlineColor = Color3.fromRGB(255, 214, 100)
                highlight.Parent = workbench
                self._workbenchHighlight = highlight
                Debris:AddItem(highlight, 10)
            end
            ui:ShowLocalizedTips(TranslationTexts.FindWorkbench)
        end,
    })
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
        if owner and ok and claimed and kind == "signin" and id == Welfare.SignInItems[2].id then
            self:PromptWorkbench()
        end
        if owner and (not ok or (not claimed and reason ~= "AlreadyClaimed")) then
            local current = kind == "diamonds" and self.State.diamonds or self.State.entries[kind][id]
            if current.status == "Claimable" then
                owner:RequireComponent("CCommonUICompClass"):ShowLocalizedTips(TranslationTexts.ClaimFailed)
            end
        end
    end)
end

--- 清理主界面徽标、本人基地签到入口和工作台引导。
function Component:Dtor()
    if self._rewardBadge then
        self._rewardBadge:Destroy()
    end
    if self._signInAttachment then
        self._signInAttachment:Destroy()
    end
    if self._workbenchHighlight then
        self._workbenchHighlight:Destroy()
    end
    Component.Super.Dtor(self)
end

return Component
