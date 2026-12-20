--[[
锻造结果展示契约
  Config.resultId: string，必填，锻造结果的稳定标识。
  Config.weaponName: string，必填，可翻译的武器原名。
  Config.qualityName: string，必填，可翻译的品质原名。
  Config.weaponImage: string?，可选，无法显示模型时使用的武器图标。
  Config.weaponModelKey: string?，游戏中用于识别同一武器外观的键。
  Config.baseIncomePerSecond: number?，可选，武器未强化时的每秒收益。为正数时在结算卡显示最终收益倍数。
  State.level / State.incomePerSecond: number，必填，强化等级和每秒收益。
  State.furnaceMaxLevel: number，必填，当前熔炉可达到的最高强化等级，与 level 使用同一等级刻度。
  State.resume: table?，仅在武器破损或损毁且可恢复时提供。省略时显示最终收益；达到上限时额外显示上限提示。
    nextLevel / nextIncomePerSecond / gemCost: number，必填，下一次成功锤击的等级、每秒收益及恢复钻石费用。
    available: boolean，必填，是否可以操作。
    canFinish: boolean，必填，破损武器仍可主动出炉。
  State.pending: boolean?，可选，请求进行时禁用两个操作。

  游戏接入继承本 View 并挂载业务子类。在连接事件前准备 Config/State。
  子类 OnReady 先调用父方法，再 BindUIData；需要打开时调用 Show。
  后续替换 State 后调用 RefreshUI，有权威结果后再关闭。
  OnUIAction 接收 ResumeForge、FinishForge、CollectWeapon 或 CloseResult，payload.resultId 为当前结果标识。
  CloseResult 只收起可出炉的破损结果，保留锻造台上的剑。
  子类校验标识，更新 pending 并处理请求完成后的状态。
  提供武器外观键时，子类覆写 CreateWeaponModel 返回未挂载模型。
  模型缺失时显示武器图标，图标也未提供时显示练习木剑示意。
]]
local FX = _G.FX
local FXLoader = FX.Loader
local Text = FXLoader:RequireShared("Scripts.Framework.Shared.Core.FXText")
local TranslationTexts = Text.Define("ForgeResult", {
    CompleteTitle = "Forging Complete!",
    FailedTitle = "Forging Failed",
    CollectWeapon = "Collect Weapon",
    FinishForge = "Finish Sword",
    Close = "Close",
    QualityLevel = "{quality} · +{level:int}",
    QualityMaxLevel = "{quality} · +{level:int} MAX",
    BaseIncomeMultiplier = "{multiplier}× base income",
})

local CForgeResultView = FX.Class("CForgeResultView", "CUIView")
CForgeResultView.ScreenGuiName = "ForgeResultUI"
CForgeResultView.BaseViewTranslationTexts = TranslationTexts

-- 绑定结果动作及独立的破损结果关闭按钮。
function CForgeResultView:OnReady()
    local root = FXLoader:PlayerGui(self.ScreenGuiName)
    local panel = FXLoader:Here(root, "PopupPanelImg")
    local showcase = FXLoader:Here(panel, "ShowcaseBox")
    local actions = FXLoader:Here(panel, "ActionsBox")
    local backdrop = FXLoader:Here(panel, "ModalBackdrop")
    local screenInsets = Enum.ScreenInsets
    if screenInsets then
        -- Roblox 底幕铺满视口；编辑器预览使用设计尺寸。
        root.ScreenInsets = screenInsets.None
        root.ClipToDeviceSafeArea = false
        backdrop.Active = true
        local function fillViewport()
            local viewportSize, panelSize = root.AbsoluteSize, panel.AbsoluteSize
            if panelSize.X > 0 and panelSize.Y > 0 then
                backdrop.Size = UDim2.fromScale(viewportSize.X / panelSize.X, viewportSize.Y / panelSize.Y)
            end
        end
        self:TrackConnection(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(fillViewport))
        self:TrackConnection(panel:GetPropertyChangedSignal("AbsoluteSize"):Connect(fillViewport))
        fillViewport()
    end
    local preview = FXLoader:Here(actions, "UpgradeCardImg")
    local finalIncome = FXLoader:Here(actions, "FinalIncomeCardImg")

    self.TitleTxt = FXLoader:Here(showcase, "TitleTxt")
    self.WeaponImg = FXLoader:Here(showcase, "WeaponImg")
    self.PracticeSwordBox = FXLoader:Here(showcase, "PracticeSwordBox")
    self.WeaponNameTxt = FXLoader:Here(showcase, "WeaponNameTxt")
    self.QualityTxt = FXLoader:Here(showcase, "QualityTxt")
    self.IncomeValueTxt = FXLoader:Here(showcase, "IncomeCardImg.IncomeValueTxt")

    self.FinalIncomeCardImg = finalIncome
    self.LimitCheckImg = FXLoader:Here(finalIncome, "LimitCheckImg")
    self.LimitStatusTxt = FXLoader:Here(finalIncome, "LimitStatusTxt")
    self.FinalIncomeValueTxt = FXLoader:Here(finalIncome, "FinalIncomeValueTxt")
    self.BaseIncomeBandImg = FXLoader:Here(finalIncome, "BaseIncomeBandImg")
    self.BaseIncomeMultiplierTxt = FXLoader:Here(self.BaseIncomeBandImg, "BaseIncomeMultiplierTxt")
    self.UpgradeCardImg = preview
    self.CurrentLevelTxt = FXLoader:Here(preview, "CurrentLevelTxt")
    self.CurrentRateTxt = FXLoader:Here(preview, "CurrentRateTxt")
    self.NextLevelTxt = FXLoader:Here(preview, "NextLevelTxt")
    self.NextRateTxt = FXLoader:Here(preview, "NextRateTxt")
    self.IncreaseBandImg = FXLoader:Here(preview, "IncreaseBandImg")
    self.IncreaseTxt = FXLoader:Here(self.IncreaseBandImg, "IncreaseTxt")
    self.ResumeBtn = FXLoader:Here(actions, "ResumeBtn")
    self.ResumeHintTxt = FXLoader:Here(actions, "ResumeHintTxt")
    self.CostTxt = FXLoader:Here(actions, "ResumeBtn.CostTxt")
    self.CollectBox = FXLoader:Here(actions, "CollectBox")
    self.CollectBtn = FXLoader:Here(self.CollectBox, "CollectBtn")
    self.CloseSurfaceImg = FXLoader:Here(panel, "CloseSurfaceImg")
    local closeButton = FXLoader:Here(self.CloseSurfaceImg, "CloseBtn")
    self.CollectLabelTxt = FXLoader:Here(self.CollectBtn, "ButtonTxt")
    self.CollectNormalSurfaceImg = FXLoader:Here(self.CollectBtn, "CollectSurfaceImg")
    self.CollectGoldSurfaceImg = FXLoader:Here(self.CollectBtn, "CollectGoldSurfaceImg")
    self.CollectNormalEdgeImg = FXLoader:Here(self.CollectBtn, "BottomEdgeImg")
    self.CollectGoldEdgeImg = FXLoader:Here(self.CollectBtn, "GoldBottomEdgeImg")

    -- 发送恢复锻造动作，并附上当前锻造结果标识。
    self:TrackConnection(self.ResumeBtn.Activated:Connect(function()
        local state = self:GetUIState()
        if state.level < state.furnaceMaxLevel and state.resume and state.resume.available and not state.pending then
            self:EmitUIAction("ResumeForge", {resultId = self:GetUIConfig().resultId})
        end
    end))
    -- 收起破损结果，玩家仍可操作当前锻造台。
    self:TrackConnection(closeButton.Activated:Connect(function()
        local resume = self:GetUIState().resume
        if resume and resume.canFinish then
            self:EmitUIAction("CloseResult", {resultId = self:GetUIConfig().resultId})
        end
    end))
    -- 破损时可主动出炉，其余情况下收起当前结果。
    self:TrackConnection(self.CollectBtn.Activated:Connect(function()
        local state = self:GetUIState()
        local finish = state.resume and state.resume.canFinish
        if not state.pending and (not finish or state.resume.available) then
            self:EmitUIAction(if finish then "FinishForge" else "CollectWeapon",
                {resultId = self:GetUIConfig().resultId})
        end
    end))
end

-- 每次打开时重新读取当前结果。
function CForgeResultView:OnShow()
    self:RefreshUI()
end

-- 按每秒收益格式显示金额，接入方可覆写以使用游戏格式。
-- @param incomePerSecond number 每秒收益
-- @return string 格式化后的收益
function CForgeResultView:FormatIncome(incomePerSecond)
    return string.format("$%.2f/s", incomePerSecond)
end

-- 让直立武器的剑尖在画面中朝右上约 36°，再偏转剑面以显示厚度。
-- @param weapon Model 以透明包围盒根部件为主部件、尚未挂载的武器模型。
-- @param viewport ViewportFrame 沿用武器图展示位的正方形取景框。
local function FrameWeapon(weapon, viewport)
    local pose = CFrame.Angles(0, 0, math.rad(-54)) * CFrame.Angles(0, math.rad(22), 0)
    weapon:PivotTo(pose)

    local camera = viewport.CurrentCamera
    local halfSize = weapon.PrimaryPart.Size * 0.5
    local halfFrame = math.tan(math.rad(camera.FieldOfView * 0.5)) * 0.86
    local distance = 0
    -- 将旋转后的包围盒八角投影进取景框，厚重武器也为��缘留空。
    for xSign = -1, 1, 2 do
        for ySign = -1, 1, 2 do
            for zSign = -1, 1, 2 do
                local corner = pose:PointToWorldSpace(Vector3.new(
                    halfSize.X * xSign, halfSize.Y * ySign, halfSize.Z * zSign))
                local requiredDistance = corner.Z + math.max(math.abs(corner.X), math.abs(corner.Y)) / halfFrame
                distance = math.max(distance, requiredDistance)
            end
        end
    end
    camera.CFrame = CFrame.lookAt(Vector3.new(0, 0, distance), Vector3.zero)
    weapon.Parent = viewport
end

-- 游戏子类在此提供带透明包围盒主部件的武器模型，编辑器预览沿用二维占位。
-- @return Model? 尚未挂载的武器，View 接管后负责销毁。
function CForgeResultView:CreateWeaponModel()
    return nil
end

-- 替换结果时释放旧模型，同一武器的收益和语言刷新不重建模型。
-- @param weaponModelKey string? 可见武器外观的标识，未提供时使用二维展示。
-- @return boolean 是否实际显示三维武器。
function CForgeResultView:_RenderWeaponModel(weaponModelKey)
    if weaponModelKey == self._weaponModelKey then
        return self._weaponModel ~= nil
    end
    self._weaponModelKey = weaponModelKey
    if self._weaponModel then
        self._weaponModel:Destroy()
        self._weaponModel = nil
        self._weaponViewport.Visible = false
    end
    if not weaponModelKey then
        return false
    end

    local weapon = self:CreateWeaponModel()
    if not weapon then
        return false
    end

    if not self._weaponViewport then
        local image = self.WeaponImg
        local viewport = Instance.new("ViewportFrame")
        viewport.Name = "WeaponViewport"
        viewport.AnchorPoint = image.AnchorPoint
        viewport.Position = image.Position
        viewport.Size = image.Size
        viewport.ZIndex = image.ZIndex
        viewport.BackgroundTransparency = 1
        viewport.Ambient = Color3.fromRGB(184, 180, 170)
        viewport.LightColor = Color3.fromRGB(255, 244, 225)
        viewport.LightDirection = Vector3.new(-1, -1, -1)
        local camera = Instance.new("Camera")
        camera.FieldOfView = 32
        camera.Parent = viewport
        viewport.CurrentCamera = camera
        viewport.Visible = false
        viewport.Parent = image.Parent
        self._weaponViewport = viewport
        self:TrackCleanup(function()
            viewport:Destroy()
        end)
    end

    FrameWeapon(weapon, self._weaponViewport)
    self._weaponModel = weapon
    self._weaponViewport.Visible = true
    return true
end

-- 结果页完全收起后释放模型，下一次打开时重新取景。
function CForgeResultView:OnHide()
    self:_RenderWeaponModel(nil)
end

-- 将当前结果和可选的下一等级预览更新到已绑定的节点。
-- @param state table 文件头定义的 State
function CForgeResultView:Render(state)
    local config = self:GetUIConfig()
    local weaponImage = config.weaponImage or ""
    local isMaxLevel = state.level >= state.furnaceMaxLevel
    local resume = state.resume
    local showFinalIncome = resume == nil
    self.TitleTxt.Text = Text.Tr(if showFinalIncome then TranslationTexts.CompleteTitle else TranslationTexts.FailedTitle)
    local canFinish = resume and resume.canFinish
    self.CloseSurfaceImg.Visible = canFinish == true
    local collectLabel = if showFinalIncome then TranslationTexts.CollectWeapon
        elseif canFinish then TranslationTexts.FinishForge
        else TranslationTexts.Close
    self.CollectLabelTxt.Text = Text.Tr(collectLabel)
    self.WeaponNameTxt.Text = Text.TrSource(config.weaponName)
    local qualityTemplate = if isMaxLevel then TranslationTexts.QualityMaxLevel else TranslationTexts.QualityLevel
    self.QualityTxt.Text = Text.Tr(qualityTemplate, {
        quality = Text.TrSource(config.qualityName),
        level = state.level,
    })
    local hasWeaponModel = self:_RenderWeaponModel(config.weaponModelKey)
    self.WeaponImg.Image = weaponImage
    self.WeaponImg.Visible = not hasWeaponModel and weaponImage ~= ""
    self.PracticeSwordBox.Visible = not hasWeaponModel and weaponImage == ""
    self.IncomeValueTxt.Text = self:FormatIncome(state.incomePerSecond)

    local baseIncome = config.baseIncomePerSecond
    local showMultiplier = showFinalIncome and type(baseIncome) == "number" and baseIncome > 0
    self.FinalIncomeCardImg.Visible = showFinalIncome
    self.FinalIncomeValueTxt.Text = if showFinalIncome then self.IncomeValueTxt.Text else ""
    self.LimitCheckImg.Visible = showFinalIncome and isMaxLevel
    self.LimitStatusTxt.Visible = showFinalIncome and isMaxLevel
    self.BaseIncomeBandImg.Visible = showMultiplier
    self.BaseIncomeMultiplierTxt.Text = if showMultiplier
        then Text.Tr(TranslationTexts.BaseIncomeMultiplier, {
            multiplier = string.format("%.2f", state.incomePerSecond / baseIncome),
        })
        else ""

    local useGold = showFinalIncome or isMaxLevel
    self.CollectNormalSurfaceImg.Visible = not useGold
    self.CollectGoldSurfaceImg.Visible = useGold
    self.CollectNormalEdgeImg.Visible = not useGold
    self.CollectGoldEdgeImg.Visible = useGold

    self.UpgradeCardImg.Visible = resume ~= nil
    self.ResumeBtn.Visible = resume ~= nil
    self.ResumeHintTxt.Visible = resume ~= nil
    self:SetButtonEnabled(self.ResumeBtn, resume ~= nil and resume.available and not state.pending)
    self:SetButtonEnabled(self.CollectBtn, not state.pending and (not canFinish or resume.available))
    if not resume then
        return
    end

    self.CurrentLevelTxt.Text = string.format("+%d", state.level)
    self.NextLevelTxt.Text = string.format("+%d", resume.nextLevel)
    self.CurrentRateTxt.Text = self.IncomeValueTxt.Text
    self.NextRateTxt.Text = self:FormatIncome(resume.nextIncomePerSecond)
    self.CostTxt.Text = tostring(resume.gemCost)
    local increase = ""
    if state.incomePerSecond > 0 and resume.nextIncomePerSecond > state.incomePerSecond then
        local percent = (resume.nextIncomePerSecond / state.incomePerSecond - 1) * 100
        increase = string.format("+%.0f%%", percent)
    end
    self.IncreaseBandImg.Visible = increase ~= ""
    self.IncreaseTxt.Text = increase
end

-- 由接入类处理玩家请求。
-- @param action string 动作名
-- @param payload table 包含 resultId 的动作参数
function CForgeResultView:OnUIAction(action, payload)
    error("Forge result integration must handle " .. action .. " for " .. payload.resultId)
end

return CForgeResultView