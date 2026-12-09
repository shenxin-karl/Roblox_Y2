-- 项目设置：读取玩家偏好，即时应用并合并音量拖动的保存。
local FX = _G.FX
local FXLoader = FX.Loader
local fields = _G.PlayerDataConfig
local MineRideControls = FXLoader:Require(script.Parent.Parent, "Player.CMineRideControls")
FXLoader:RequireFromParent(script, "Generated.CSettingsView")
local Component = FX.Class("CSettingsUICompClass", "CSettingsView")

--- 就绪时读取已同步的设置，为旧存档补上触屏驾驶方式。
function Component:OnReady()
    Component.Super.OnReady(self)
    local settings = self:GetTable(fields.Settings)
    local defaults = fields.Settings.DefVal
    self.State = {
        musicVolume = settings.musicVolume or defaults.musicVolume,
        soundEffectsVolume = settings.soundEffectsVolume or defaults.soundEffectsVolume,
        mineRideTouchMode = if settings.mineRideTouchMode == "Joystick" then "Joystick" else defaults.mineRideTouchMode,
    }
    self._sound = self:GetOwner():RequireComponent("CSoundComp")
    self._sound:SetSettingsVolume(self.State.musicVolume, self.State.soundEffectsVolume)
    MineRideControls.SetTouchMode(self.State.mineRideTouchMode)
    self:BindUIData()
end

--- 有实际变化时提交完整偏好，滑杆拖动只在结束时保存。
function Component:SaveChanges()
    if self._dirty then
        self._dirty = false
        FX.Network:SendMsgToServer("C2S_SaveSettings", self.State)
    end
end

--- 将选项和滑杆动作应用到本地控件或声音。
--- @param action string 设置动作名。
--- @param payload table 稳定设置键和新值，关闭和拖动结束时为空。
function Component:OnUIAction(action, payload)
    if action == "Close" then
        self:Hide()
        return
    end
    if action == "SliderDragEnded" then
        self:SaveChanges()
        return
    end
    if action ~= "ChangeSetting" or self.State[payload.setting] == payload.value then
        return
    end

    self.State[payload.setting] = payload.value
    self._dirty = true
    if payload.setting == "mineRideTouchMode" then
        MineRideControls.SetTouchMode(payload.value)
    else
        self._sound:SetSettingsVolume(self.State.musicVolume, self.State.soundEffectsVolume)
    end
    self:RefreshUI()
    if not self:IsSliderDragging() then
        self:SaveChanges()
    end
end

--- 窗口通过其他入口关闭时同样保留最后一次拖动结果。
function Component:OnHide()
    Component.Super.OnHide(self)
    self:SaveChanges()
end

return Component
