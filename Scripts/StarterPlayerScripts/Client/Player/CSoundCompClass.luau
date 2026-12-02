-- 项目声音：背景音乐、界面点击、到账提示及锻造音效。
local ContentProvider = game:GetService("ContentProvider")
local FX = _G.FX
local FXLoader = FX.Loader
local Fields = _G.PlayerDataConfig
local MONEY_RECEIVED_SOUND_ID = "rbxassetid://99533862853751"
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
local MiningClawSounds = {
    CastClick = {Id = "rbxassetid://78842333035198", Volume = 0.4},
    Cast = {Id = "rbxassetid://78365050160673", Volume = 0.65},
    CatchStone = {Id = "rbxassetid://137485529581452", Volume = 0.6},
    Catch = {Id = "rbxassetid://106460386709000", Volume = 0.6},
    CatchRare = {Id = "rbxassetid://84466225714300", Volume = 0.65},
    Reel = {Id = "rbxassetid://75271414645021", Volume = 0.4},
    Keep = {Id = "rbxassetid://78842333035198", Volume = 0.45},
    Discard = {Id = "rbxassetid://137485529581452", Volume = 0.35},
}

---@class CSoundCompClass: FCSoundCompClass
local CSoundCompClass = FX.Class("CSoundCompClass", "FCSoundCompClass")

--- 提供默认背景音乐歌单，由框架按顺序循环播放。
--- @return table 背景音乐资源及音量列表。
function CSoundCompClass:GetBGMSoundIdList()
    return {
        {bgmId = "rbxassetid://131819988986268", volume = 0.2}, -- Moikey - Marble Zone
        {bgmId = "rbxassetid://9045766074", volume = 0.2}, -- Juice Music - The Four Seasons - Spring (a)
    }
end

--- 预先绑定锤声、钩爪声和升级点击音，播放时不切换资源。
--- @param owner CPlayerObjectClass 当前客户端玩家对象。
function CSoundCompClass:Ctor(owner)
    CSoundCompClass.Super.Ctor(self, owner, 4)
    self._upgradeClickSound = self:EnsureSoundNode(self._soundGroup2D, "UpgradeClick")
    self._upgradeClickSound.SoundId = "rbxassetid://113397864512278"
    self._upgradeClickSound.Volume = 0.4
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
    self._miningClawSounds = {}
    for name, config in pairs(MiningClawSounds) do
        local sound = self:EnsureSoundNode(self._soundGroup2D, "MiningClaw" .. name)
        sound.SoundId = config.Id
        sound.Volume = config.Volume
        self._miningClawSounds[name] = sound
    end
end

--- 提供项目声音组件的稳定协作名称。
--- @return string 组件协作名称。
function CSoundCompClass:GetCompName()
    return "CSoundComp"
end

--- 就绪后监听界面按钮和服务端同步的余额，覆盖通用点击及各个发奖入口。
function CSoundCompClass:OnReady()
    task.defer(function()
        local sounds = table.clone(self._forgeHitSounds)
        table.insert(sounds, self._upgradeClickSound)
        table.insert(sounds, self._forgeDamageSound)
        for _, sound in pairs(self._forgeContacts) do
            table.insert(sounds, sound)
        end
        for _, soundId in ipairs({ForgeReward, ForgeBreak}) do
            local sound = Instance.new("Sound")
            sound.SoundId = soundId
            table.insert(sounds, sound)
        end
        for name, sound in pairs(self._miningClawSounds) do
            table.insert(sounds, sound)
        end
        ContentProvider:PreloadAsync(sounds)
    end)
    self:WatchDataChanged(Fields.Money, self.OnCurrencyChanged, self)
    self:WatchDataChanged(Fields.Diamonds, self.OnCurrencyChanged, self)
    self:BindUIClickSounds()
end

--- 监听当前和动态加入的界面按钮，不改动各自的业务点击处理。
function CSoundCompClass:BindUIClickSounds()
    local playerGui = FXLoader:Player("PlayerGui")
    local connections = {}
    self._uiClickConnections = connections

    --- 每个按钮只绑定一次；锻造界面和自行处理音效的升级按钮不额外发声。
    --- @param node Instance PlayerGui 下新增或已存在的节点。
    local function BindButton(node)
        if not node:IsA("GuiButton") or connections[node] then
            return
        end
        connections[node] = node.Activated:Connect(function()
            local screen = node:FindFirstAncestorWhichIsA("ScreenGui")
            if (screen and (screen.Name == "Forge" or screen.Name == "ForgeResultUI"))
                or node.Name == "ForgeInteraction" or node:GetAttribute("UsesOwnClickSound") then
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

--- 清理仍在界面树里的按钮监听；已移除的按钮由监听器及时清理。
function CSoundCompClass:Dtor()
    if self._uiClickConnections then
        for _, connection in pairs(self._uiClickConnections) do
            connection:Disconnect()
        end
    end
    CSoundCompClass.Super.Dtor(self)
end

--- 本地播放已预加载的点击音；快速连点也从头播放。
function CSoundCompClass:PlayUpgradeClick()
    self._upgradeClickSound.TimePosition = 0
    self._upgradeClickSound:Play()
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

--- 播放一个本地钩爪音，不抢占锻造和到账音的共享声池。
--- @param cue string 钩爪音效名。
function CSoundCompClass:PlayMiningClawSound(cue)
    local sound = self._miningClawSounds[cue]
    sound:Stop()
    sound:Play()
end

--- 原版 18 FPS 的收绳循环在第 2、9 帧发声，第 20 帧跳回第 1 帧。
--- @param now number 当前服务端时间。
--- @param returnAt number 这次回收开始的服务端时间。
function CSoundCompClass:UpdateMiningClawReel(now, returnAt)
    if not self._miningClawReelAt then
        self._miningClawReelAt = returnAt + 1 / 18
        self._miningClawReelShortGap = true
    end
    if now >= self._miningClawReelAt then
        self:PlayMiningClawSound("Reel")
        local gap = (if self._miningClawReelShortGap then 7 else 12) / 18
        local nextAt = self._miningClawReelAt + gap
        self._miningClawReelAt = if nextAt > now then nextAt else now + gap
        self._miningClawReelShortGap = not self._miningClawReelShortGap
    end
end

--- 到站、取消或离座时停止收绳并清除这次循环的节拍。
function CSoundCompClass:StopMiningClawReel()
    if self._miningClawReelAt then
        self._miningClawReelAt = nil
        local sound = self._miningClawSounds.Reel
        if sound.Parent then
            sound:Stop()
        end
    end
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

--- 只在余额实际增加时播放，首次同步和消费不播放。
--- @param balance number 当前余额。
--- @param previousBalance number? 同步前的余额，首次同步时为空。
function CSoundCompClass:OnCurrencyChanged(balance, previousBalance)
    if previousBalance ~= nil and balance > previousBalance then
        self:PlayEffectSoundWithBGMDuck(MONEY_RECEIVED_SOUND_ID, 2, 0.2)
    end
end

return CSoundCompClass
