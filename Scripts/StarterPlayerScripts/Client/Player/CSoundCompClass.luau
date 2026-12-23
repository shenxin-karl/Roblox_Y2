-- 项目声音：背景音乐、界面点击、到账提示及锻造音效。
local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local SoundService = game:GetService("SoundService")
local FX = _G.FX
local FXLoader = FX.Loader
local Fields = _G.PlayerDataConfig
local SPATIAL_EFFECT_TAG = "GameSpatialSoundEffect"
local MONEY_RECEIVED_SOUND_ID = "rbxassetid://99533862853751"
local SLOT_MONEY_SOUND_ID = "rbxassetid://129693150046974"
local SLOT_STREAK_TIMEOUT = 1.5
local ForgeHits = {
    "rbxassetid://87978634320654", -- ForgeStrike_0
    "rbxassetid://98535355239875", -- ForgeStrike_1
    "rbxassetid://116302063903792", -- ForgeStrike_2
    "rbxassetid://88502074039433", -- ForgeStrike_3
    "rbxassetid://126730497785496", -- ForgeStrike_4
    "rbxassetid://84592739121548", -- ForgeStrike_5
}
local ForgeReward = "rbxassetid://92471176398673"
local ForgeBreak = "rbxassetid://121796441231976"
local ForgeContactIds = {
    Set = "rbxassetid://77579522005024",
    Lift = "rbxassetid://73848786835328",
    Lift2 = "rbxassetid://80907945527365",
}

---@class CSoundCompClass: FCSoundCompClass
local CSoundCompClass = FX.Class("CSoundCompClass", "FCSoundCompClass")

--- 营地歌单由框架轮播，追击期间保留当前曲目和进度。
--- @return table 背景音乐资源及音量列表。
function CSoundCompClass:GetBGMSoundIdList()
    return {
        {bgmId = "rbxassetid://1846088038", volume = 0.2}, -- Helmuth Brandenburg - Morning Mood (f."peer Gynt Suite No.1")
        {bgmId = "rbxassetid://1836009208", volume = 0.2}, -- Sylvain Michel Ott - Classic Easter
        {bgmId = "rbxassetid://94351440437040", volume = 0.2}, -- Chillout Horizon - Going Up Slowly
    }
end

--- 复用声道换曲时清除上次手动定位，避免进度超过下一首时长而连续跳曲。
--- @param bgmIndex number 营地歌单中的目标曲目序号。
function CSoundCompClass:PlayBGMByIndex(bgmIndex)
    self._soundBGM.TimePosition = 0
    CSoundCompClass.Super.PlayBGMByIndex(self, bgmIndex)
end

--- 演出期间保留当前音乐进度，结束后再按追击状态恢复音乐。
--- @param paused boolean 是否由锻造演出接管音乐。
function CSoundCompClass:SetForgeMusicPaused(paused)
    if paused then
        if self._forgePausedMusic then
            return
        end
        self._forgePausedMusic = {}
        for _, sound in ipairs({self._soundBGM, self._oreMusic}) do
            if sound.Playing then
                table.insert(self._forgePausedMusic, sound)
                sound:Pause()
            end
        end
    elseif self._forgePausedMusic then
        for _, sound in ipairs(self._forgePausedMusic) do
            sound:Resume()
        end
        self._forgePausedMusic = nil
        self:RefreshOreMusic()
    end
end

--- 敲矿或拾矿进入守卫追击名单就预警；锻造演出结束后才更新音乐。
function CSoundCompClass:RefreshOreMusic()
    if self._forgePausedMusic then
        return
    end
    local oreMusic = self._oreMusic
    local character = self:GetPlayerNode().Character
    if character and character:GetAttribute("MineGuardTarget") then
        if oreMusic.IsLoaded and not oreMusic.Playing then
            self._soundBGM:Pause()
            oreMusic:Play()
        end
    elseif oreMusic.Playing then
        oreMusic:Stop()
        self._soundBGM:Resume()
    end
end

--- 预先绑定锤声、挥砍声、升级和点击音，并为本地音乐和音效设置独立的音量分组。
--- @param owner CPlayerObjectClass 当前客户端玩家对象。
function CSoundCompClass:Ctor(owner)
    CSoundCompClass.Super.Ctor(self, owner, 4)
    self._upgradeClickSound = self:EnsureSoundNode(self._soundGroup2D, "UpgradeClick")
    self._upgradeClickSound.SoundId = "rbxassetid://113397864512278"
    self._upgradeClickSound.Volume = 0.4
    self._upgradeSound = self:EnsureSoundNode(self._soundGroup2D, "UpgradeSuccess")
    self._upgradeSound.SoundId = "rbxassetid://119805546888645"
    self._upgradeSound.Volume = 0.5
    self._slotSwingSound = self:EnsureSoundNode(self._soundGroup2D, "SlotSwordSwing")
    self._slotSwingSound.SoundId = "rbxassetid://5789211405"
    self._slotSwingSound.Volume = 0.08
    self._forgeHitSounds = {}
    for index, soundId in ipairs(ForgeHits) do
        local sound = self:EnsureSoundNode(self._soundGroup2D, "ForgeStrike_" .. (index - 1))
        sound.SoundId = soundId
        self._forgeHitSounds[index] = sound
    end
    self._forgeHitIndex = 1
    self._forgeDamageSound = self:EnsureSoundNode(self._soundGroup2D, "SwordDamage")
    self._forgeDamageSound.SoundId = "rbxassetid://81873812444168"
    self._forgeDamageSound.Volume = 0.48
    self._forgeContacts = {}
    for cue, id in pairs(ForgeContactIds) do
        local sound = self:EnsureSoundNode(self._soundGroup2D, "Sword" .. cue)
        sound.SoundId, sound.Volume = id, 0.48
        self._forgeContacts[cue] = sound
    end
    self._forgeStreak = 0
    self._musicVolumeGroup = Instance.new("SoundGroup")
    self._musicVolumeGroup.Name = "GameMusicVolume"
    self._musicVolumeGroup.Parent = SoundService
    self._soundBGM.SoundGroup = self._musicVolumeGroup
    self._oreMusic = self:EnsureSoundNode(self._characterNode, "OreMusic")
    self._oreMusic.SoundGroup = self._musicVolumeGroup
    self._oreMusic.SoundId = "rbxassetid://1847683499" -- Moritz Bintig - Running Faster A
    self._oreMusic.Volume = 0.2
    self._oreMusic.Looped = true

    self._effectsVolumeGroup = Instance.new("SoundGroup")
    self._effectsVolumeGroup.Name = "GameEffectsVolume"
    self._effectsVolumeGroup.Parent = SoundService
    for index, sound in ipairs(self._soundGroup2D:GetChildren()) do
        if sound:IsA("Sound") then
            self:BindEffectSound(sound)
        end
    end
    self:TrackConnection(CollectionService:GetInstanceAddedSignal(SPATIAL_EFFECT_TAG):Connect(function(sound)
        self:BindEffectSound(sound)
    end))
    for index, sound in CollectionService:GetTagged(SPATIAL_EFFECT_TAG) do
        self:BindEffectSound(sound)
    end
end

--- 保留原声源的位置和混音，让该音效随本地设置调整音量。
--- @param sound Sound 由游戏创建的音效。
function CSoundCompClass:BindEffectSound(sound)
    sound.SoundGroup = self._effectsVolumeGroup
end

--- 在保留曲目和单个音效原有混音的基础上应用玩家音量。
--- @param musicVolume number 音乐音量百分比。
--- @param effectsVolume number 音效音量百分比。
function CSoundCompClass:SetSettingsVolume(musicVolume, effectsVolume)
    self._musicVolumeGroup.Volume = musicVolume / 100
    self._effectsVolumeGroup.Volume = effectsVolume / 100
end

--- 提供项目声音组件的稳定协作名称。
--- @return string 组件协作名称。
function CSoundCompClass:GetCompName()
    return "CSoundComp"
end

--- 重生时切换追击监听，避免旧角色的状态影响当前音乐。
function CSoundCompClass:BindGuardMusic()
    if self._guardMusicConnection then
        self._guardMusicConnection:Disconnect()
        self._guardMusicConnection = nil
    end
    local character = self:GetPlayerNode().Character
    if character then
        self._guardMusicConnection = character:GetAttributeChangedSignal("MineGuardTarget"):Connect(function()
            self:RefreshOreMusic()
        end)
    end
    self:RefreshOreMusic()
end

--- 预加载交互和锻造音效，并监听追击、界面按钮、余额及升级状态。
function CSoundCompClass:OnReady()
    self:TrackConnection(self._oreMusic.Loaded:Connect(function()
        self:RefreshOreMusic()
    end))
    self:TrackConnection(self:GetPlayerNode():GetPropertyChangedSignal("Character"):Connect(function()
        self:BindGuardMusic()
    end))
    self:BindGuardMusic()
    task.defer(function()
        local sounds = table.clone(self._forgeHitSounds)
        table.insert(sounds, self._oreMusic)
        table.insert(sounds, self._upgradeClickSound)
        table.insert(sounds, self._upgradeSound)
        table.insert(sounds, self._slotSwingSound)
        table.insert(sounds, self._forgeDamageSound)
        for _, sound in pairs(self._forgeContacts) do
            table.insert(sounds, sound)
        end
        for _, soundId in ipairs({ForgeReward, ForgeBreak, SLOT_MONEY_SOUND_ID}) do
            local sound = Instance.new("Sound")
            sound.SoundId = soundId
            table.insert(sounds, sound)
        end
        ContentProvider:PreloadAsync(sounds)
    end)
    self._slotSequence = self:GetTable(Fields.SlotCollection).Sequence
    self:WatchDataChanged(Fields.Money, self.OnCurrencyChanged, self)
    self:WatchDataChanged(Fields.Diamonds, self.OnCurrencyChanged, self)
    self:WatchDataChanged(Fields.BaseData, self.OnUpgradeChanged, self)
    self:WatchDataChanged(Fields.UpgradeWorkshop, self.OnUpgradeChanged, self)
    self:BindUIClickSounds()
end

--- 监听当前和动态加入的界面按钮，不改动各自的业务点击处理。
function CSoundCompClass:BindUIClickSounds()
    local playerGui = FXLoader:Player("PlayerGui")
    local connections = {}
    self._uiClickConnections = connections

    --- 每个按钮只绑定一次，升级按钮只在等级提升时播放成功音。
    --- @param node Instance PlayerGui 下新增或已存在的节点。
    local function BindButton(node)
        if not node:IsA("GuiButton") or connections[node] then
            return
        end
        connections[node] = node.Activated:Connect(function()
            local screen = node:FindFirstAncestorWhichIsA("ScreenGui")
            if screen and (screen.Name == "UpgradeWorkshopUI" or screen.Name == "UpgradeReminderUI")
                and (node.Name == "UpgradeBtn" or node.Name == "UpgradeMaxBtn") then
                return
            end
            if (screen and (screen.Name == "Forge" or screen.Name == "ForgeResultUI"))
                or node:GetAttribute("UsesOwnClickSound") then
                return
            end
            self:PlayUpgradeClick()
        end)
    end

    self:TrackConnection(playerGui.DescendantAdded:Connect(BindButton))
    self:TrackConnection(playerGui.DescendantRemoving:Connect(function(node)
        local connection = connections[node]
        if connection then
            connection:Disconnect()
            connections[node] = nil
        end
    end))
    for _, node in ipairs(playerGui:GetDescendants()) do
        BindButton(node)
    end
end

--- 取消待播的到账音，清理本地音量分组及按钮监听。
function CSoundCompClass:Dtor()
    if self._guardMusicConnection then
        self._guardMusicConnection:Disconnect()
    end
    if self._currencySoundTask then
        task.cancel(self._currencySoundTask)
    end
    if self._uiClickConnections then
        for _, connection in pairs(self._uiClickConnections) do
            connection:Disconnect()
        end
    end
    CSoundCompClass.Super.Dtor(self)
    self._musicVolumeGroup:Destroy()
    self._effectsVolumeGroup:Destroy()
end

--- 本地播放已预加载的点击音；快速连点也从头播放。
function CSoundCompClass:PlayUpgradeClick()
    self._upgradeClickSound.TimePosition = 0
    self._upgradeClickSound:Play()
end

--- 两次前挥复用同一个声源，第二下略提音调，避免尾音叠加盖住到账声。
--- @param swingIndex number 当前双挥中的出刀序号。
function CSoundCompClass:PlaySlotSwing(swingIndex)
    local sound = self._slotSwingSound
    sound.PlaybackSpeed = if swingIndex == 1 then 1 else 1.1
    sound.TimePosition = 0
    sound:Play()
end

--- 砧面放剑只响一次；从砧面取走成品时交替使用两种金属摩擦声。
--- @param cue string Set 或 Lift，由已确认的台上状态变化触发。
function CSoundCompClass:PlayForgeContact(cue)
    if cue == "Lift" then
        cue = self._nextForgeLift or "Lift"
        self._nextForgeLift = if cue == "Lift" then "Lift2" else "Lift"
    end
    self._forgeContacts[cue]:Play()
end

--- 奖励音与到账音共享声池，复用前恢复默认速度。
function CSoundCompClass:GetNextEffectSoundNode()
    local sound = CSoundCompClass.Super.GetNextEffectSoundNode(self)
    sound:Stop()
    sound.PlaybackSpeed = 1
    return sound
end

--- 落锤时轮播金属撞击。结果还没到时保持基础音色。
--- @param outcome string? 服务端已确认的本锤结果。
function CSoundCompClass:PlayForgeHit(outcome)
    local speed, volume = 1, 0.8
    if outcome == "Success" then
        speed, volume = 1.02, 0.9
    elseif outcome == "Unchanged" then
        speed, volume = 0.96, 0.7
    elseif outcome == "Broken" then
        speed, volume = 0.98, 0.68
    elseif outcome == "Destroyed" then
        speed, volume = 0.68, 0.3
    end
    local sound = self._forgeHitSounds[self._forgeHitIndex]
    self._forgeHitIndex = self._forgeHitIndex % #self._forgeHitSounds + 1
    sound.Volume = volume
    sound.PlaybackSpeed = speed
    sound:Play()
end

--- 结果音和锤声使用不同声道；不变和停锻均不播放碎剑声。
--- @param outcome string 本锤结果。
--- @param firstHammer boolean? 是否为新剑第一锤。
function CSoundCompClass:PlayForgeResult(outcome, firstHammer)
    if firstHammer or outcome ~= "Success" then
        self._forgeStreak = 0
    end
    if outcome == "Success" then
        self._forgeStreak += 1
        local sound = self:GetNextEffectSoundNode()
        sound.SoundId = ForgeReward
        sound.Volume = 0.32 * 0.35
        sound.PlaybackSpeed = 1 + math.min(self._forgeStreak - 1, 5) * 0.06
        sound:Play()
    elseif outcome == "Broken" then
        self._forgeDamageSound:Play()
    elseif outcome == "Destroyed" then
        self:PlayEffectSound(ForgeBreak, 0.65)
    end
end

--- 连续领取时逐次升调，前一声的尾音留在独立声道。
function CSoundCompClass:PlaySlotMoney()
    local now = os.clock()
    if not self._lastSlotTime or now - self._lastSlotTime >= SLOT_STREAK_TIMEOUT then
        self._slotStep = 0
    else
        self._slotStep = math.min(self._slotStep + 1, 16)
    end
    self._lastSlotTime = now
    local sound = self:GetNextEffectSoundNode()
    sound.SoundId = SLOT_MONEY_SOUND_ID
    sound.Volume = 0.68
    sound.PlaybackSpeed = 1 + self._slotStep * 0.07
    sound:Play()
end

--- 基地解锁、同一把剑或工坊升级每次同步只响一次，首次同步和换剑不播放。
--- @param data table 当前基地或工坊数据。
--- @param previous table? 同步前的数据。
--- @param key string 区分基地与工坊的同步字段键。
function CSoundCompClass:OnUpgradeChanged(data, previous, key)
    if not previous then
        return
    end
    if key == Fields.BaseData.Key then
        if data.UnlockedSlotCount > previous.UnlockedSlotCount then
            self._upgradeSound:Play()
            return
        end
        for slotId, sword in pairs(data.SlotData) do
            local old = previous.SlotData[slotId]
            if old and sword.PlacementId and sword.PlacementId == old.PlacementId and sword.Level > old.Level then
                self._upgradeSound:Play()
                return
            end
        end
    else
        for id, level in pairs(data) do
            if previous[id] and level > previous[id] then
                self._upgradeSound:Play()
                return
            end
        end
    end
end

--- 同批到账只响一次，优先播放单槽领取音，两种音效均不改变背景音乐音量。
--- @param balance number 当前余额。
--- @param previousBalance number? 同步前的余额，首次同步时为空。
function CSoundCompClass:OnCurrencyChanged(balance, previousBalance)
    if previousBalance == nil or balance <= previousBalance or self._currencySoundTask then
        return
    end
    self._currencySoundTask = task.defer(function()
        self._currencySoundTask = nil
        local sequence = self:GetTable(Fields.SlotCollection).Sequence
        if sequence ~= self._slotSequence then
            self._slotSequence = sequence
            self:PlaySlotMoney()
        else
            self:PlayEffectSound(MONEY_RECEIVED_SOUND_ID, 2)
        end
    end)
end

return CSoundCompClass
