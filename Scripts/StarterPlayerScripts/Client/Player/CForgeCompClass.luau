-- 锻造交互与本地表现：起锤请求服务端结算，落锤揭晓结果。
local ContextActionService = game:GetService("ContextActionService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local FX, FC = _G.FX, _G.FC
local FXLoader = FX.Loader
local Text = FX.Text
local Fields = _G.PlayerDataConfig
local Settings = FXLoader:RequireShared("Scripts.Game.Shared.ForgeSettings")
local Rules = FXLoader:RequireShared("Scripts.Game.Shared.SwordRules")
local Numerical = FXLoader:RequireShared("Scripts.Game.Configs.NumericalConfig")
local WorkshopRules = FXLoader:RequireShared("Scripts.Game.Shared.UpgradeWorkshopRules")
local Effects = FXLoader:RequireFromParent(script, "CForgeEffects")
-- 加载页期间先请求剑胚和前两次普通升级，不等待玩家数据或阻塞握手。
for quality = Rules.StartingQuality, Rules.StartingQuality + 2 do
    Effects.PreloadWeapon(quality)
end
local LuckyFilm = FXLoader:RequireFromParent(script, "CLuckyForgeFilm")
local MultiFilm = FXLoader:RequireFromParent(script, "CMultiForgeFilm")
local ForgeView = FXLoader:Require(script.Parent.Parent, "UI.CForgeView")
local ForgeCelebration = FXLoader:Require(script.Parent.Parent, "UI.CForgeCelebration")
local ActionButton = FXLoader:Require(script.Parent.Parent, "UI.CActionButton")
local DiamondPurchase = FXLoader:Require(script.Parent.Parent, "UI.CDiamondPurchase")
local RecoveryOfferId = "forge_recovery"
local StrikeReplyTimeout = 5
local TranslationTexts = Text.Define("ForgeInteraction", {
    Leave = "Leave Forge",
    PersonalForge = "Forge Sword",
    PersonalSmelt = "Smelt Mold",
    RecoveryTitle = "Restore Weapon",
    RecoveryCategory = "FORGE RECOVERY",
    RecoveryDescription = "Restore this weapon and continue forging.",
})
local PersonalActions = {
    {PartPath = Settings.PersonalForgePart, Text = TranslationTexts.PersonalForge, Message = "C2S_EnterForge"},
    {PartPath = Settings.PersonalFurnacePart, Text = TranslationTexts.PersonalSmelt, Message = "C2S_SmeltSword"},
}
local Comp = FX.Class("CForgeCompClass", "FCUICompClass")

--- 返回锻造按钮的稳定组件名。
--- @return string 组件名称。
function Comp:GetCompName()
    return "CForgeComp"
end

--- 根据实际锻造状态提示首锤和出炉，演出和已入包的结果页不重复催领。
--- @return GuiButton? 当前步骤的操作按钮。
--- @return string? 当前步骤说明的文案键。
function Comp:GetTutorialFocus()
    if not self._effects or self._luckyFilm or self._pendingStrike or self._effects:IsBusy() then
        return nil
    end
    local data = self:GetTable(Fields.ForgeData)
    local result = self:RequireComponent("CForgeResultComp")
    if result:IsOpen() then
        if data.Active and result.State.resume and result.State.resume.canFinish and result.CollectBtn.Interactable then
            return result.CollectBtn, "Finish"
        end
        return nil
    end
    if not data.Active then
        return self._view.LeaveButton, data.Outcome == "Destroyed" and "LeaveEmpty" or "ForgeLeave"
    elseif data.DeliveryAttempted and self:GetTable(Fields.Guide).target.bagFull then
        return nil, "ForgePending"
    elseif data.HammerCount == 0 and not data.Finished and self._view.StrikeButton.Active then
        return self._view.StrikeButton, "Strike"
    elseif self._view.GreatStrikeButton.Active then
        return self._view.GreatStrikeButton, "Finish"
    end
    return nil
end

--- 引导开关在台位开启时贴在木牌上。
--- @return Frame? 正在显示的木牌面板。
function Comp:GetTutorialToggleParent()
    return self._view and self._view:GetTutorialToggleParent()
end

--- 只为本人发起且锤序相符的成功锤播放电影，首锤幸运优先于相同增量的多重锻造。
--- @param strike table 本地待揭晓的锤击。
--- @param data table 最新权威锻造状态。
--- @return table? 本次锤击对应的演出模块。
local function GetStrikeFilm(strike, data)
    local before = strike.before
    if data.RoundId ~= before.RoundId or data.HammerCount ~= before.HammerCount + 1
        or not data.Active or data.Finished or data.Outcome ~= "Success" then
        return nil
    end
    if data.LuckyStrike then
        return LuckyFilm
    end
    if _G.GameConfig.MultiForgeData[data.Quality - before.Quality] then
        return MultiFilm
    end
    return nil
end

--- 数据就绪后绑定锻造界面、连锤输入和服务端结算。
function Comp:OnReady()
    -- 连锤间隔短于网格的首次下载时间，在进台前请求剑胚和本级锻炉能展示的品质。
    --- 首锤幸运结果按开锻等级和配置偏移计算，可能超出普通升级范围。
    local function preloadForgeRange()
        local level = WorkshopRules.GetLevel(self:GetTable(Fields.UpgradeWorkshop).forge)
        local floor = Rules.GetForgeQualityFloor(level)
        for offset = Numerical.luckyForgeMinQualityOffset, Numerical.luckyForgeMaxQualityOffset do
            Effects.PreloadWeapon(floor + offset)
        end
        for quality = Rules.StartingQuality, Rules.GetForgeQualityCap(level) do
            Effects.PreloadWeapon(quality)
        end
    end
    preloadForgeRange()
    self:WatchDataChanged(Fields.UpgradeWorkshop, preloadForgeRange)
    self._view = ForgeView.New(FXLoader:PlayerGui("Forge"))
    self._mainHUD = FXLoader:PlayerGui("Main.HUD")
    self._renderName = "ForgeCamera_" .. self:GetPlayerId()
    self._actionName = "ForgeInput_" .. self:GetPlayerId()
    self._hiddenCharacter = {}
    self._personalPrompts = {}
    local button, title = ActionButton.New("ForgeInteraction")
    title.Text = Text.Tr(TranslationTexts.Leave)
    self._rootNode = button
    self._lastRequest = -math.huge
    self._lastRecoveryRequest = -math.huge
    self._nextStrikeAt = 0
    self:TrackConnection(button.Activated:Connect(function()
        if not button.Visible or os.clock() - self._lastRequest < Settings.RequestCooldown then
            return
        end
        self._lastRequest = os.clock()
        FX.Network:SendMsgToServer("C2S_LeaveForge")
    end))
    self:WatchDataChanged(Fields.ForgeStation, function()
        self:Refresh()
    end)
    self:TrackConnection(FC.Localization.Changed:Connect(function()
        title.Text = Text.Tr(TranslationTexts.Leave)
        for action, prompt in pairs(self._personalPrompts) do
            prompt.ActionText = Text.Tr(action.Text)
        end
        self._view:RefreshText()
        self:Refresh()
    end))
    self:TrackConnection(self._view.StrikeButton.Activated:Connect(function()
        self:Strike(false)
    end))
    self:TrackConnection(self._view.GreatStrikeButton.Activated:Connect(function()
        self:FinishSword()
    end))
    self:TrackConnection(self._view.RecoveryButton.Activated:Connect(function()
        self:RequestRecovery()
    end))
    FX.Network:RegServerMsgCallback("S2C_ForgeRecoveryInsufficientDiamonds", function(failureId)
        if self._effects and self:GetTable(Fields.ForgeData).RecoveryId == failureId then
            DiamondPurchase.Open()
        end
    end)
    self:WatchDataChanged(Fields.ForgeData, function(data, previous)
        -- 首次放胚可能比台位界面更早同步；重进、读档和恢复沿用原轮次。
        if previous and data.Active and data.RoundId and data.RoundId ~= previous.RoundId and data.HammerCount == 0 then
            self:RequireComponent("CSoundComp"):PlayForgeContact("Set")
        end
        local strike = self._pendingStrike
        if self._luckyFilm then
            if data.RoundId == self._luckyFilm.RoundId and data.HammerCount == self._filmHammerCount
                and data.Active and not data.Finished and data.Outcome == "Success" then
                return
            end
            self:EndLuckyFilm()
        end
        -- 即使状态先于回执到达，也要等演出落锤再展示新品质。
        if strike and GetStrikeFilm(strike, data) then
            self:RevealStrike()
            return
        end
        if strike and not strike.impacted then
            strike.displayData = data
            return
        end
        self:ApplyForgeData(data, previous)
        if strike then
            self:RevealStrike()
        end
    end)
    FX.Network:RegServerMsgCallback("S2C_ForgeSwordResult", function(stationId, success, outcome, roundId, hammerCount)
        if not self._effects or self._stationId ~= stationId then
            return
        end
        local strike = self._pendingStrike
        if not success then
            if outcome == "Rejected" then
                if strike then
                    strike.rejected = true
                    self:RevealStrike()
                end
            else
                self._view:ShowFailure()
            end
        elseif strike and roundId == strike.before.RoundId and hammerCount == strike.before.HammerCount + 1 then
            strike.outcome = outcome
            self:RevealStrike()
        end
    end)
    self:TrackConnection(self._view.LeaveButton.Activated:Connect(function()
        self:RequestLeave()
    end))
    self:TrackConnection(self:GetPlayerNode().CharacterRemoving:Connect(function()
        self:CloseView()
    end))
    self:TrackConnection(RunService.Heartbeat:Connect(function()
        self:Refresh()
    end))
    RunService:BindToRenderStep(self._renderName, Enum.RenderPriority.Camera.Value + 1, function(deltaTime)
        self:UpdateView(deltaTime)
    end)
end

--- 刚上台时展示剑胚并预加载下一把武器，升品质时沿用本次锻造的变异。
--- @param data table 服务端同步的最新锻造状态。
--- @param previous table? 上一次同步状态；进台时不传。
function Comp:ApplyForgeData(data, previous)
    self._view:SetForgeData(data)
    -- 破损成品领取后可能先释放台位，庆祝只依赖同轮发放成功的状态变化。
    local delivered = previous and previous.Active and previous.RoundId == data.RoundId and not data.Active
        and (data.Outcome == "Finished" or data.Outcome == "Broken")
    if delivered then
        ForgeCelebration.Play()
    end
    if not self._effects then
        return
    end
    local upgraded = false
    if previous then
        if data.Outcome == "Success" then
            upgraded = not previous.Active or data.HammerCount > previous.HammerCount
        elseif data.Outcome == "Finished" and previous.Active then
            -- 最后一锤的升级和自动领取可能合并成一条状态。
            upgraded = data.HammerCount > previous.HammerCount and data.Quality > previous.Quality
        end
    end
    local displayQuality = data.HammerCount == 0 and 1 or data.Quality
    local upgradeFrom = upgraded and (previous.HammerCount == 0 and 1 or previous.Quality) or nil
    local visible = data.Active == true and data.Outcome ~= "Destroyed"
    if visible or upgraded then
        Effects.PreloadWeapon(displayQuality)
    end
    self._effects:ApplyWeapon(displayQuality, visible, upgradeFrom, data.MutationId, data.SizePercent)
    local nextQuality = visible and not data.Finished and Rules.GetNextForgeQuality(data) or nil
    self._effects:PrepareNext(nextQuality, data.MutationId, data.SizePercent)
    local resultView = self:RequireComponent("CForgeResultComp")
    if previous and previous.RecoveryId and previous.RecoveryId ~= data.RecoveryId then
        DiamondPurchase.CloseConfirmation(RecoveryOfferId)
    end
    resultView:CloseStaleRecovery(data.RecoveryId)
    if data.RecoveryId and (not previous or previous.RecoveryId ~= data.RecoveryId) then
        local ready = not self._effects:IsBusy() and os.clock() >= self._nextStrikeAt
        resultView:Open(data, ready)
    elseif delivered then
        self:RequireComponent("CSoundComp"):PlayForgeContact("Lift")
        if data.Outcome == "Finished" then
            resultView:Open(data, false)
        end
    end
end

--- 显示当前损毁武器的恢复报价，玩家确认后才提交。
--- @param expectedRecoveryId string? 结果页打开时的损毁标识；台位快捷按钮使用当前记录。
function Comp:RequestRecovery(expectedRecoveryId)
    if not self._effects or self._effects:IsBusy()
        or os.clock() - self._lastRecoveryRequest < Settings.RequestCooldown then
        return
    end
    local data = self:GetTable(Fields.ForgeData)
    if data.RecoveryId and (not expectedRecoveryId or data.RecoveryId == expectedRecoveryId) then
        local failureId = data.RecoveryId
        DiamondPurchase.Confirm({
            itemId = RecoveryOfferId,
            name = TranslationTexts.RecoveryTitle.Source,
            category = TranslationTexts.RecoveryCategory.Source,
            description = TranslationTexts.RecoveryDescription.Source,
            price = Settings.RecoveryDiamondCost,
            icon = "rbxassetid://115692379614617",
        }, function()
            return self:SubmitRecovery(failureId)
        end)
    end
end

--- 确认时重新核对当前台位和损毁进度，不能对已经切换的武器发起恢复。
--- @param failureId string 打开确认页时的损毁标识。
--- @return string 请求已提交或当前不能恢复的原因。
function Comp:SubmitRecovery(failureId)
    local data = self:GetTable(Fields.ForgeData)
    if not self._effects or self._effects:IsBusy() or data.RecoveryId ~= failureId
        or os.clock() - self._lastRecoveryRequest < Settings.RequestCooldown then
        return "Stale"
    end
    if self:GetNumber(Fields.Diamonds) < Settings.RecoveryDiamondCost then
        return "InsufficientDiamonds"
    end
    self._lastRecoveryRequest = os.clock()
    FX.Network:SendMsgToServer("C2S_RecoverForgeSword", failureId)
    return "Submitted"
end

--- 仅为本人基地创建本地提示，节点流送回来后重新挂到对应桌面或炉台。
--- @param workshop Model? 当前客户端可见的本人小工坊。
--- @param enabled boolean 角色存活且没有进入锻造界面时允许提示。
function Comp:RefreshPersonalPrompts(workshop, enabled)
    for index, action in ipairs(PersonalActions) do
        local part = workshop and FXLoader:Find(workshop, action.PartPath)
        local prompt = self._personalPrompts[action]
        if prompt and (not part or prompt.Parent ~= part) then
            prompt:Destroy()
            self._personalPrompts[action] = nil
            prompt = nil
        end
        if not prompt and part then
            prompt = Instance.new("ProximityPrompt")
            prompt.AutoLocalize = false
            prompt.ActionText = Text.Tr(action.Text)
            prompt.MaxActivationDistance = Settings.PersonalInteractDistance
            prompt.RequiresLineOfSight = false
            prompt.Enabled = enabled
            prompt.Triggered:Connect(function()
                FX.Network:SendMsgToServer(action.Message)
            end)
            prompt.Parent = part
            self._personalPrompts[action] = prompt
        elseif prompt then
            prompt.Enabled = enabled
        end
    end
end

--- 仅显示本人基地的工位提示，台位尚未加载时仍可退出。
function Comp:Refresh()
    local character = self:GetPlayerCharacter()
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = humanoid and humanoid.RootPart
    local stationId = self:GetNumber(Fields.ForgeStation)
    local assigned = stationId > 0
    local workshop = Settings.FindPersonalWorkshop(self:GetNumber(Fields.BaseId))
    self:RefreshPersonalPrompts(workshop, root ~= nil and humanoid.Health > 0 and not assigned)
    local visible = assigned and root ~= nil and humanoid.Health > 0
    if self._stationId and (stationId ~= self._stationId or not visible) then
        self:CloseView()
    end
    if visible and not self._effects and not self._opening then
        self:TryOpenView(stationId)
    end
    self._rootNode.Visible = visible and not self._effects

end

--- 等台位复制齐全后打开近景，直接呈现进入时的权威武器状态。
--- @param stationId number 服务端同步的当前台位编号。
function Comp:TryOpenView(stationId)
    local workshop = Settings.FindPersonalWorkshop(stationId - Settings.PersonalStationOffset)
    local station = workshop and workshop:FindFirstChild("ForgeTable")
    local desktop = station and station:FindFirstChild("ThickSteelDesktop")
    local board = station and station:FindFirstChild("BlankDisplayBoard")
    local panel = board and board:FindFirstChild("BlankWoodPanel")
    local hammer = station and station:FindFirstChild("BlackHammer")
    if not desktop or not panel or not board:FindFirstChild("BottomTimberFrame")
        or not hammer or not hammer:FindFirstChild("BlackHammerHandle")
        or not hammer:FindFirstChild("BlackForgedHammerHead") or not hammer:FindFirstChild("BlackHammerCollar") then
        return
    end
    local camera = workspace.CurrentCamera
    if not camera then
        return
    end
    self._opening = true
    local effects = Effects.New(station)
    -- 资源加载可能让出执行，恢复后仍需属于同一权威台位。
    if self._destroyed or self:GetNumber(Fields.ForgeStation) ~= stationId then
        effects:Destroy()
        self._opening = false
        return
    end
    self._effects, self._stationId, self._station = effects, stationId, station
    self._strikeCount = 0
    self._camera = camera
    self._savedCamera = {
        Type = camera.CameraType, Subject = camera.CameraSubject,
        CFrame = camera.CFrame, Focus = camera.Focus, FieldOfView = camera.FieldOfView,
    }
    local base = desktop.CFrame
    local position = base:PointToWorldSpace(Vector3.new(-1.3, 5.5, -8.7))
    local target = base:PointToWorldSpace(Vector3.new(-1.3, 2.5, 1))
    self._cameraFrame = CFrame.lookAt(position, target)
    self._cameraFocus = CFrame.new(target)
    self._savedHUDVisible = self._mainHUD.Visible
    self._mainHUD.Visible = false
    camera.CameraType = Enum.CameraType.Scriptable
    self._view:Open(effects:GetBoardPanel(), stationId)
    self:ApplyForgeData(self:GetTable(Fields.ForgeData))
    ContextActionService:BindActionAtPriority(self._actionName, function(actionName, inputState, inputObject)
        return self:HandlePreviewInput(actionName, inputState, inputObject)
    end, false, 3000, Enum.KeyCode.F, Enum.KeyCode.G, Enum.KeyCode.E,
        Enum.KeyCode.ButtonR2, Enum.KeyCode.ButtonB,
        Enum.PlayerActions.CharacterForward, Enum.PlayerActions.CharacterBackward,
        Enum.PlayerActions.CharacterLeft, Enum.PlayerActions.CharacterRight, Enum.PlayerActions.CharacterJump)
    self._opening = false
end

--- 键盘和手柄只操作本人锻造台，聊天框输入不触发敲击。
--- @param actionName string ContextActionService 传入的本组件动作名。
--- @param inputState Enum.UserInputState 当前输入阶段。
--- @param inputObject InputObject 当前按键或手柄输入。
--- @return Enum.ContextActionResult 是否消费此次输入。
function Comp:HandlePreviewInput(actionName, inputState, inputObject)
    if actionName ~= self._actionName or UserInputService:GetFocusedTextBox() then
        return Enum.ContextActionResult.Pass
    end
    if inputState == Enum.UserInputState.Begin then
        local key = inputObject.KeyCode
        local resultView = self:RequireComponent("CForgeResultComp")
        if resultView:IsOpen() then
            if key == Enum.KeyCode.G or key == Enum.KeyCode.ButtonR2 then
                resultView:Dismiss()
            elseif key == Enum.KeyCode.E or key == Enum.KeyCode.ButtonB then
                self:RequestLeave()
            end
            return Enum.ContextActionResult.Sink
        end
        if key == Enum.KeyCode.F or key == Enum.KeyCode.ButtonR2 then
            self:Strike(false)
        elseif key == Enum.KeyCode.G then
            self:FinishSword()
        elseif key == Enum.KeyCode.E or key == Enum.KeyCode.ButtonB then
            self:RequestLeave()
        end
    end
    return Enum.ContextActionResult.Sink
end

--- 台上有剑即可主动出炉；提交时取消已缓冲的下一锤。
--- @param recoveryId string? 破损结果页发起时，必须与当前轮次的恢复标识相符。
function Comp:FinishSword(recoveryId)
    if not self._effects or self._luckyFilm or self._pendingStrike or self._effects:IsBusy() then
        return
    end
    local data = self:GetTable(Fields.ForgeData)
    if (recoveryId and data.RecoveryId ~= recoveryId)
        or (not recoveryId and self:RequireComponent("CForgeResultComp"):IsOpen()) then
        return
    end
    if data.Active then
        self._queuedStrikeRound = nil
        FX.Network:SendMsgToServer("C2S_FinishSword")
    end
end

--- 命中后等待回执和对应锤序同步，避免连锤使用上一锤的数据。
function Comp:RevealStrike()
    local strike = self._pendingStrike
    if not strike or not strike.impacted then
        return
    end
    local data = self:GetTable(Fields.ForgeData)
    local film = GetStrikeFilm(strike, data)
    if film then
        self._pendingStrike, self._queuedStrikeRound = nil, nil
        self._filmHammerCount = data.HammerCount
        self._luckyFilm = film.New(self._station, self._effects, self:RequireComponent("CSoundComp"),
            strike.before, data)
        self._view:SetFilmPlaying(true)
        self._strikeCount += 1
        return
    end
    if not strike.outcome and not strike.rejected then
        return
    end
    if strike.outcome then
        if data.RoundId ~= strike.before.RoundId or data.HammerCount <= strike.before.HammerCount then
            return
        end
    end
    self._pendingStrike = nil
    if strike.rejected then
        self._queuedStrikeRound = nil
    else
        self:RequireComponent("CSoundComp"):PlayForgeResult(strike.outcome, strike.before.HammerCount == 0)
        self._effects:ShowStrikeResult(strike.outcome)
        self._strikeCount += 1
        self._view:Impact(false, self._strikeCount)
    end
end

--- 台上有剑才挥锤；忙碌时只为当前未结束的剑缓冲一次输入。
--- @param powerful boolean 沿用动画接口，实际锻造固定使用普通敲击。
function Comp:Strike(powerful)
    if not self._effects or self._luckyFilm or self:RequireComponent("CForgeResultComp"):IsOpen() then
        return
    end
    local data = self:GetTable(Fields.ForgeData)
    local now = os.clock()
    if self._pendingStrike or self._effects:IsBusy() or now < self._nextStrikeAt then
        if data.Active and not data.Finished then
            self._queuedStrikeRound = data.RoundId
        end
        return
    end
    if not data.Active then
        local character = self:GetPlayerCharacter()
        local tool = character and character:FindFirstChildOfClass("Tool")
        if not tool or tool:GetAttribute("FrameworkItemId") ~= Rules.BlankItemId then
            self._view:ShowFailure()
            return
        end
        FX.Network:SendMsgToServer("C2S_EnterForge")
        return
    end
    if data.Finished then
        return
    end
    local strike = {before = data, impacted = false, started = now}
    if self._effects:Strike(powerful, function()
        strike.impacted = true
        self:RequireComponent("CSoundComp"):PlayForgeHit(strike.outcome)
        self:RevealStrike()
        if strike.displayData and not self._luckyFilm then
            self:ApplyForgeData(strike.displayData, strike.before)
        end
    end) then
        self._pendingStrike = strike
        self._queuedStrikeRound = nil
        self._nextStrikeAt = now + Settings.RequestCooldown
        self._view:SetBusy(true)
        FX.Network:SendMsgToServer("C2S_ForgeSword")
    end
end

--- 挥锤期间也允许退出，提交离开时丢弃缓冲输入。
function Comp:RequestLeave()
    if not self._effects or self._luckyFilm or os.clock() - self._lastRequest < Settings.RequestCooldown then
        return
    end
    self._lastRequest = os.clock()
    self._queuedStrikeRound = nil
    FX.Network:SendMsgToServer("C2S_LeaveForge")
end

--- 收回演出占用的锻造物件和输入，恢复时以当前服务端快照为准。
function Comp:EndLuckyFilm()
    self._luckyFilm:Destroy()
    self._luckyFilm, self._filmHammerCount = nil, nil
    self._queuedStrikeRound = nil
    self._view:SetFilmPlaying(false)
end

--- 更新锻造近景，并在本锤结算和冷却完成后消费一次同轮输入。
--- @param deltaTime number 本渲染帧经过的秒数。
function Comp:UpdateView(deltaTime)
    if not self._effects then
        return
    end
    local character = self:GetPlayerCharacter()
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if not humanoid or humanoid.Health <= 0 or not self._station:IsDescendantOf(workspace) then
        self:CloseView()
        return
    end
    local camera = workspace.CurrentCamera
    if camera ~= self._camera then
        self:CloseView()
        return
    end
    -- 只覆盖本帧移动指令，不改 WalkSpeed、JumpPower 或服务端角色锚定状态。
    humanoid:Move(Vector3.zero, false)
    humanoid.Jump = false
    for index, node in ipairs(character:GetDescendants()) do
        if node:IsA("BasePart") then
            if self._hiddenCharacter[node] == nil then
                self._hiddenCharacter[node] = node.LocalTransparencyModifier
            end
            node.LocalTransparencyModifier = 1
        end
    end
    self._effects:Update(deltaTime)
    if self._luckyFilm then
        if self._luckyFilm:Update(camera) then
            return
        end
        self:EndLuckyFilm()
        self:ApplyForgeData(self:GetTable(Fields.ForgeData))
    end
    -- 网络层限流时不会派发回包；不让已经落下的一锤永久锁住操作。
    local strike = self._pendingStrike
    local now = os.clock()
    if strike and strike.impacted and now - strike.started >= StrikeReplyTimeout then
        self._pendingStrike = nil
        self._queuedStrikeRound = nil
    end
    local busy = self._pendingStrike ~= nil or self._effects:IsBusy() or now < self._nextStrikeAt
    local queuedRound = self._queuedStrikeRound
    if queuedRound and not busy then
        self._queuedStrikeRound = nil
        local data = self:GetTable(Fields.ForgeData)
        if data.RoundId == queuedRound and data.Active and not data.Finished then
            self:Strike(false)
            busy = self._pendingStrike ~= nil
        end
    end
    self._view:SetBusy(busy)
    self:RequireComponent("CForgeResultComp"):SetRecoveryAvailable(not busy)
    local size = camera.ViewportSize
    local aspect = size.X / math.max(1, size.Y)
    local fieldOfView = math.deg(2 * math.atan(12.8 / (2 * 9 * aspect)))
    camera.FieldOfView = math.clamp(fieldOfView, 44, 95)
    local frame = self._cameraFrame
    if fieldOfView > 95 then
        -- 窄竖屏达到视角上限后沿视线后退，保留完整锤子而不是继续拉伸视角。
        local retreat = 12.8 / (2 * aspect * math.tan(math.rad(95) / 2)) - 9
        frame *= CFrame.new(0, 0, retreat)
    end
    camera.CameraType = Enum.CameraType.Scriptable
    camera.CFrame = frame * self._effects:GetShake()
    camera.Focus = self._cameraFocus
    self._view:Resize(size)
    self._mainHUD.Visible = false
end

--- 离开台位时清除缓冲输入和恢复报价，并还原镜头、角色显示及 HUD。
function Comp:CloseView()
    if not self._effects then
        return
    end
    ContextActionService:UnbindAction(self._actionName)
    if self._luckyFilm then
        self:EndLuckyFilm()
    end
    if not self._destroyed then
        self:RequireComponent("CForgeResultComp"):Hide()
    end
    self._effects:Destroy()
    self._pendingStrike = nil
    self._queuedStrikeRound = nil
    self._effects, self._stationId, self._station = nil, nil, nil
    DiamondPurchase.CloseConfirmation(RecoveryOfferId)
    self._view:Close()
    for part, transparency in pairs(self._hiddenCharacter) do
        if part.Parent then
            part.LocalTransparencyModifier = transparency
        end
    end
    table.clear(self._hiddenCharacter)
    self._mainHUD.Visible = self._savedHUDVisible
    local camera, saved = self._camera, self._savedCamera
    if camera and camera.Parent then
        camera.CFrame, camera.Focus, camera.FieldOfView = saved.CFrame, saved.Focus, saved.FieldOfView
        local character = self:GetPlayerCharacter()
        camera.CameraSubject = saved.Subject and saved.Subject.Parent and saved.Subject
            or (character and character:FindFirstChildOfClass("Humanoid"))
        camera.CameraType = saved.Type
    end
    self._camera, self._savedCamera = nil, nil
end

--- 清理本组件按钮、输入、相机和表现，不销毁框架画布或 Studio 模板。
function Comp:Dtor()
    self._destroyed = true
    FX.Network:UnRegServerMsgCallback("S2C_ForgeSwordResult")
    FX.Network:UnRegServerMsgCallback("S2C_ForgeRecoveryInsufficientDiamonds")
    self:CloseView()
    if self._personalPrompts then
        self:RefreshPersonalPrompts(nil, false)
    end
    if self._renderName then
        RunService:UnbindFromRenderStep(self._renderName)
    end
    if self._view then
        self._view:Destroy()
    end
    Comp.Super.Dtor(self)
    if self._rootNode then
        self._rootNode:Destroy()
    end
end

return Comp
