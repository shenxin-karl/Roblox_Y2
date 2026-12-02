local FX, FC = _G.FX, _G.FC
local UserInputService = game:GetService("UserInputService")
local FXLoader = FX.Loader
local Numerical = FXLoader:RequireShared("Scripts.Game.Configs.NumericalConfig")
local GameUtility = FXLoader:RequireShared("Scripts.Game.Shared.GameUtility")
local SwordRules = FXLoader:RequireShared("Scripts.Game.Shared.SwordRules")
FXLoader:RequireFromParent(script, "Generated.CMiningResultView")

local Comp = FX.Class("CMiningResultCompClass", "CMiningResultView")

local lottery
for _, column in ipairs(Numerical.mutationCurves.columns) do
    if column.key == "probability" then
        lottery = column.formula
        break
    end
end

--- 绑定抓取详情页的语言刷新和键盘操作。
function Comp:OnReady()
    Comp.Super.OnReady(self)
    self:Hide()
    self:TrackConnection(FC.Localization.Changed:Connect(function()
        if self.State then
            self:RefreshUI()
        end
    end))
    self:TrackConnection(UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
        if self.State then
            self.State.keyboardShortcuts = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
            self:RefreshUI()
        end
    end))
    self:TrackConnection(UserInputService.InputBegan:Connect(function(input, processed)
        local state = self.State
        if not state or processed or UserInputService:GetFocusedTextBox() then
            return
        end
        if input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.KeypadEnter then
            self:ActivateResultAction("Keep")
        elseif input.KeyCode == Enum.KeyCode.X then
            self:ActivateResultAction("Discard")
        end
    end))
end

function Comp:CloseCatch()
    if self.State then
        self.State, self._claw, self._requestUntil = nil, nil, nil
        self:Hide()
    end
end

--- 从当前座椅的权威抓取状态刷新结果；图片沿用对应背包道具的图标。
--- @param claw Model 当前座椅的钩爪。
--- @param canDiscard boolean 当前是否允许丢弃。
function Comp:UpdateCatch(claw, canDiscard)
    local catchId = claw:GetAttribute("PendingCatch")
    local carried = catchId and claw:FindFirstChild("CarriedRock")
    local model = carried and carried.Value
    local grade = model and model:GetAttribute("RockGrade")
    local rock = grade and _G.GameConfig.MiningRockData[grade]
    if not rock then
        self:CloseCatch()
        return
    end

    local state = self.State
    if not state or state.catchId ~= catchId then
        local hasMutation = rock.MutationId ~= "Normal"
        local chance = hasMutation and lottery and lottery.weights[grade]
            and FX.CurveSampler:SampleLotteryProbability(lottery, grade)
        self._requestUntil = nil
        self._claw = claw
        local item = _G.ItemConfig.Display[rock.OreItemId]
        local multiplier = SwordRules.GetMutation(rock.MutationId).mutationMultiplier
        self.State = {
            catchId = catchId, name = item.Name, mutation = if hasMutation then rock.MutationName else nil,
            grade = grade, image = item.IconId, canDiscard = canDiscard,
            keyboardShortcuts = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse,
            multiplierText = "×" .. GameUtility.NumberToText(multiplier),
            chanceDenominator = if chance and chance > 0 then math.round(1 / chance) else nil,
            pending = false,
        }
        self:BindUIData()
        self:Show()
        return
    end

    if self._requestUntil and os.clock() >= self._requestUntil then
        self._requestUntil = nil
    end
    local pending = self._requestUntil ~= nil
    if state.pending ~= pending or state.canDiscard ~= canDiscard then
        state.pending, state.canDiscard = pending, canDiscard
        self:RefreshUI()
    end
end

--- 只提交当前抓取的选择；等待服务端清除抓取状态或超时后再允许操作。
--- @param action string 保留或丢弃。
--- @param payload table 包含当前抓取编号。
function Comp:OnUIAction(action, payload)
    local state = self.State
    if not state or state.catchId ~= payload.catchId or state.pending
        or self._claw:GetAttribute("PendingCatch") ~= state.catchId then
        return
    end
    self._requestUntil = os.clock() + 2
    state.pending = true
    self:RefreshUI()
    self:RequireComponent("CSoundComp"):PlayMiningClawSound(action)
    FX.Network:SendMsgToServer("C2S_ChooseMiningOre", state.catchId, action)
end

return Comp
