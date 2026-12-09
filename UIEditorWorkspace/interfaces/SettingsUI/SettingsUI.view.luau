--[[
设置界面接入契约
Config 为 {}。State 需要完整快照：
    {musicVolume = 100, soundEffectsVolume = 100, mineRideTouchMode = "Buttons"}
    音量为 0..100 整数百分比，触屏驾驶方式为 "Buttons" 或 "Joystick"。
业务类继承 CSettingsView，先调用父 OnReady 绑定节点，再准备 State 并调用 BindUIData。
需要打开时调用 Show，OnShow 会用完整 State 刷新。后续更新 State 后调用 RefreshUI。
OnUIAction 接收 ChangeSetting {setting, value}、SliderDragEnded {} 和 Close {}。
音量拖动时 ChangeSetting 连续触发，业务可在释放或关闭窗口时保存。
触屏驾驶方式点击后发送 ChangeSetting，业务应用后刷新选中样式。
Close 由业务调用 Hide。View 不保存偏好、不改变游戏中的驾驶和音量。
]]
local FX = _G.FX
local FXLoader = FX.Loader
local Text = FXLoader:RequireShared("Scripts.Framework.Shared.Core.FXText")
local CSettingsView = FX.Class("CSettingsView", "CUIView")
CSettingsView.ScreenGuiName = "SettingsUI"

local TranslationTexts = Text.Define("SettingsUI", {
    Volume = "{value:int}%",
})

-- 把鼠标位置换算成百分比，并把音量变化交给接入层。
-- @param self CSettingsView 实例
-- @param setting string 稳定的音量设置字段
-- @param inputButton TextButton 透明拖动命中区
local function bindSlider(self, setting, inputButton)
    self:TrackConnection(inputButton.InputBegan:Connect(function(input)
        if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
            return
        end
        self._activeSlider = {setting = setting, input = input}
        self:UpdateSlider(input)
    end))
end

-- 拖动状态仅供业务层判断是否可应用远端偏好。
-- @return boolean 当前是否正在拖动音量。
function CSettingsView:IsSliderDragging()
    return self._activeSlider ~= nil
end

-- 读取缩放后的轨道，保证布局变化时仍按实际坐标换算。
-- @param input InputObject 当前鼠标或触摸输入。
function CSettingsView:UpdateSlider(input)
    local drag = self._activeSlider
    if not drag then
        return
    end
    local track = self.Sliders[drag.setting].track
    -- App 不提供 AbsolutePosition/AbsoluteSize，模拟使用固定设计轨道；Roblox 始终读取原生实时布局。
    local size = track.AbsoluteSize or Vector2.new(190, 0)
    local position = track.AbsolutePosition or Vector2.new(711, 0)
    if size.X <= 0 then
        return
    end
    local value = math.floor(math.clamp((input.Position.X - position.X) / size.X, 0, 1) * 100 + 0.5)
    self:EmitUIAction("ChangeSetting", {setting = drag.setting, value = value})
end

-- 结束拖动后通知业务保存；重复释放不重复发送。
function CSettingsView:EndSliderDrag()
    if self._activeSlider then
        self._activeSlider = nil
        self:EmitUIAction("SliderDragEnded", {})
    end
end

-- 隐藏窗口立即停止输入，不在隐藏后继续修改音量。
function CSettingsView:OnHide()
    self._activeSlider = nil
end

-- 绑定音量与开关节点；事件只连接一次。
function CSettingsView:OnReady()
    local root = self:GetRootNode()

    self.Sliders = {
        musicVolume = {
            value = FXLoader:Here(root, "SettingsPanel.ContentBox.MusicRowImg.ValueTxt"),
            track = FXLoader:Here(root, "SettingsPanel.ContentBox.MusicRowImg.MusicTrackImg"),
            fill = FXLoader:Here(root, "SettingsPanel.ContentBox.MusicRowImg.MusicTrackImg.MusicFillImg"),
            knob = FXLoader:Here(root, "SettingsPanel.ContentBox.MusicRowImg.MusicTrackImg.MusicKnobImg"),
            input = FXLoader:Here(root, "SettingsPanel.ContentBox.MusicRowImg.MusicTrackImg.MusicInputBtn"),
        },
        soundEffectsVolume = {
            value = FXLoader:Here(root, "SettingsPanel.ContentBox.SoundEffectsRowImg.ValueTxt"),
            track = FXLoader:Here(root, "SettingsPanel.ContentBox.SoundEffectsRowImg.SoundEffectsTrackImg"),
            fill = FXLoader:Here(root, "SettingsPanel.ContentBox.SoundEffectsRowImg.SoundEffectsTrackImg.SoundEffectsFillImg"),
            knob = FXLoader:Here(root, "SettingsPanel.ContentBox.SoundEffectsRowImg.SoundEffectsTrackImg.SoundEffectsKnobImg"),
            input = FXLoader:Here(root, "SettingsPanel.ContentBox.SoundEffectsRowImg.SoundEffectsTrackImg.SoundEffectsInputBtn"),
        },
    }

    for setting, slider in pairs(self.Sliders) do
        bindSlider(self, setting, slider.input)
    end

    -- Roblox 使用全局输入；编辑器的有限模拟通过命中区事件验证同一计算路径。
    local inputService = game and game:GetService("UserInputService")
    if inputService then
        self:TrackConnection(inputService.InputChanged:Connect(function(input)
            local drag = self._activeSlider
            if drag and (input == drag.input or (drag.input.UserInputType == Enum.UserInputType.MouseButton1
                and input.UserInputType == Enum.UserInputType.MouseMovement)) then
                self:UpdateSlider(input)
            end
        end))
        self:TrackConnection(inputService.InputEnded:Connect(function(input)
            if self._activeSlider and input == self._activeSlider.input then
                self:EndSliderDrag()
            end
        end))
        self:TrackConnection(inputService.WindowFocusReleased:Connect(function()
            self:EndSliderDrag()
        end))
    else
        for setting, slider in pairs(self.Sliders) do
            self:TrackConnection(slider.input.InputChanged:Connect(function(input)
                if self._activeSlider and self._activeSlider.setting == setting then
                    self:UpdateSlider(input)
                end
            end))
            self:TrackConnection(slider.input.InputEnded:Connect(function(input)
                self:EndSliderDrag()
            end))
        end
    end

    self._modeButtons = {}
    for index, mode in ipairs({"Buttons", "Joystick"}) do
        local button = FXLoader:Here(root, "SettingsPanel.ContentBox.MineRideModeRowImg." .. mode .. "Btn")
        self._modeButtons[mode] = {
            button = button,
            edge = FXLoader:Here(button, "BottomEdgeImg"),
        }
        self:TrackConnection(button.Activated:Connect(function()
            self:EmitUIAction("ChangeSetting", {setting = "mineRideTouchMode", value = mode})
        end))
    end

    local closeButton = FXLoader:Here(root, "TitleBox.CloseSurfaceImg")
    -- Close 由接入层转换为窗口 Hide。
    self:TrackConnection(closeButton.Activated:Connect(function()
        self:EmitUIAction("Close", {})
    end))
end

-- 窗口重新显示时读取完整的最新状态。
function CSettingsView:OnShow()
    self:RefreshUI()
end

-- 按完整 State 更新音量和当前触屏驾驶方式。
-- @param state table 本文件头定义的完整设置快照
function CSettingsView:Render(state)
    for setting, slider in pairs(self.Sliders) do
        local value = state[setting]
        local ratio = math.clamp(value / 100, 0, 1)
        slider.value.Text = Text.Tr(TranslationTexts.Volume, {
            value = math.floor(value + 0.5),
        })
        slider.fill.Size = UDim2.new(ratio, 0, 1, 0)
        slider.knob.Position = UDim2.new(ratio, 0, 0.5, 0)
    end

    for value, option in pairs(self._modeButtons) do
        local selected = state.mineRideTouchMode == value
        option.button.BackgroundColor3 = Color3.fromHex(selected and "#67ED14" or "#638079")
        option.edge.BackgroundColor3 = Color3.fromHex(selected and "#225A07" or "#263E36")
    end

end

-- 游戏接入必须处理本界面的动作。
-- @param action string ChangeSetting、SliderDragEnded 或 Close
-- @param payload table 设置键与新值，或 Close 的空表
function CSettingsView:OnUIAction(action, payload)
    error("Settings integration must implement OnUIAction: " .. tostring(action))
end

return CSettingsView
