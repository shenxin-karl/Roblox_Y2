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
            self:ActivateResultAction(if state.detail then "Continue" else "Keep")
        elseif input.KeyCode == Enum.KeyCode.X and not state.detail then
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

    local detail = claw:GetAttribute("KeptCatch") == catchId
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
            grade = grade, image = item.IconId, detail = detail, canDiscard = canDiscard,
            keyboardShortcuts = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse,
            multiplierText = "×" .. GameUtility.NumberToText(multiplier),
            chanceDenominator = if chance and chance > 0 then math.round(1 / chance) else nil,
            pending = false,
        }
        self:BindUIData()
        self:Show()
        return
    end

    if state.detail ~= detail or (self._requestUntil and os.clock() >= self._requestUntil) then
        self._requestUntil = nil
    end
    local pending = self._requestUntil ~= nil
    if state.detail ~= detail or state.pending ~= pending or state.canDiscard ~= canDiscard then
        state.detail, state.pending, state.canDiscard = detail, pending, canDiscard
        self:RefreshUI()
    end
end

function Comp:OnUIAction(action, payload)
    local state = self.State
    if not state or state.catchId ~= payload.catchId or state.pending
        or self._claw:GetAttribute("PendingCatch") ~= state.catchId then
        return
    end
    self._requestUntil = os.clock() + 2
    state.pending = true
    self:RefreshUI()
    if action ~= "Continue" then
        self:RequireComponent("CSoundComp"):PlayMiningClawSound(action)
    end
    FX.Network:SendMsgToServer("C2S_ChooseMiningOre", state.catchId, action)
end

return Comp
