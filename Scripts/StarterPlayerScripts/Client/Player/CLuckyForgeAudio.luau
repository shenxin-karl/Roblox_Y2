-- 幸运锻造的分镜音轨。每段声音归本次电影所有，随电影退场或中断一起释放。
local ContentProvider = game:GetService("ContentProvider")
local Audio = {}
Audio.__index = Audio

local Clips = {
    Wind = "rbxasset://sounds/action_falling.ogg",
    Thunder = "rbxasset://sounds/impact_explosion_03.mp3",
    Motor = "rbxassetid://75271414645021", -- 卷轴机械声的低音层。
    Heat = "rbxassetid://122412603733067",
    Charge = "rbxassetid://99275779388543", -- 取锻剑成功声在定型重拍之前的上升段。
    Crack = "rbxassetid://81873812444168",
    Hammer = "rbxassetid://84592739121548",
}

-- 进台前缓存素材，首次幸运判定不等待下载。
task.defer(function()
    local sounds = {}
    for _, id in pairs(Clips) do
        local sound = Instance.new("Sound")
        sound.SoundId = id
        table.insert(sounds, sound)
    end
    ContentProvider:PreloadAsync(sounds)
    for _, sound in ipairs(sounds) do
        sound:Destroy()
    end
end)

--- 为当前电影创建独立声道，沿用玩家音效音量。
--- @param parent Instance 演出销毁时一并释放的容器。
--- @param mixer table 项目音效组件。
--- @param storm boolean 是否播放雷神分镜。
--- @param track table 分镜配色与静音时长。
--- @return table 本次演出音轨。
function Audio.New(parent, mixer, storm, track)
    local self = setmetatable({}, Audio)
    --- 音源由电影容器持有，中断时连同循环声立即清理。
    --- @param name string 本地声道名称。
    --- @param id string 已核验的音源地址。
    --- @param speed number 起始播放速度。
    --- @param volume number 起始音量。
    --- @return Sound 可独立调节的电影声道。
    local function layer(name, id, speed, volume)
        local sound = Instance.new("Sound")
        sound.Name, sound.SoundId = name, id
        sound.PlaybackSpeed, sound.Volume = speed, volume
        mixer:BindEffectSound(sound)
        sound.Parent = parent
        return sound
    end
    self._heat = layer("RisingSteel", Clips.Heat, 0.8, 0)
    self._charge = layer("RisingTone", Clips.Charge, 0.7, 0)
    self._heavy = layer("FinalHammer", Clips.Hammer, 0.74, 1.05)
    if track.Color then
        self._silence = track.Silence or 0
        self._swell = layer("OrbitalSwell", if track.Silence then Clips.Motor else Clips.Wind, 0.42, 0)
        self._swell.Looped = true
        self._blast = layer("Starburst", Clips.Thunder, if track.Silence then 0.55 else 0.9, 0.56)
    elseif storm then
        self._hum = layer("LowHum", Clips.Motor, 0.42, 0)
        self._wind = layer("GatheringWind", Clips.Wind, 0.8, 0)
        self._hum.Looped, self._wind.Looped = true, true
        self._far = layer("DistantThunder", Clips.Thunder, 0.58, 0.16)
        local eq = Instance.new("EqualizerSoundEffect")
        eq.HighGain, eq.MidGain, eq.LowGain = -28, -12, 2
        eq.Parent = self._far
        self._crack = layer("ElectricCrack", Clips.Crack, 1.85, 0.42)
        self._bolt = layer("LightningStrike", Clips.Thunder, 1.15, 0.5)
        self._blast = layer("HammerThunder", Clips.Thunder, 0.77, 0.65)
    end
    return self
end

--- 音量、音调与镜头共用绝对时间；蓄力在第一记锤声前收住。
--- @param age number 从首次显示跳数起经过的秒数。
--- @param rollEnd number 末跳交镜的时刻。
--- @param wake number 本分镜开始悬浮充能的时刻。
--- @param firstHit number 本分镜的首个自动落锤时刻。
--- @param finish number 整段演出结束的时刻。
function Audio:Update(age, rollEnd, wake, firstHit, finish)
    if self._swell then
        firstHit -= self._silence
        if age >= wake and age < firstHit then
            if not self._charging then
                self._swell:Play()
            end
            local rise = (age - wake) / (firstHit - wake)
            self._swell.PlaybackSpeed = 0.42 + 1.12 * rise ^ 2
            self._swell.Volume = 0.45 * rise * math.min(1, (firstHit - age) / 0.06)
        elseif self._charging then
            self._swell:Stop()
        end
        self._blast.Volume = 0.56 * math.clamp((finish - age) / 0.55, 0, 1)
    end
    if self._wind and age >= rollEnd then
        if not self._windStarted and age < firstHit then
            self._windStarted = true
            self._wind:Play()
            self._hum:Play()
        end
        local gather = math.clamp((age - rollEnd) / 0.55, 0, 1)
        local tail = math.clamp((firstHit - age) / 0.58, 0, 1)
        self._wind.Volume = 0.36 * gather * tail
        self._hum.Volume = 0.32 * math.clamp((age - rollEnd - 0.18) / 0.37, 0, 1) * tail
        if not self._farPlayed and age >= rollEnd + 0.30 and age < wake then
            self._farPlayed = true
            self._far:Play()
        end
        local fade = math.clamp((finish - age) / 0.42, 0, 1)
        self._bolt.Volume, self._blast.Volume = 0.5 * fade, 0.65 * fade
    end
    if age >= wake and age < firstHit then
        if not self._charging then
            self._charging = true
            self._heat:Play()
            self._charge:Play()
        end
        local progress = (age - wake) / (firstHit - wake)
        local envelope = math.clamp((firstHit - age) / 0.065, 0, 1)
        self._heat.Volume = (0.07 + 0.28 * progress) * envelope
        self._heat.PlaybackSpeed = 0.78 + 0.68 * progress
        self._charge.Volume = (0.08 + 0.4 * progress) * envelope
        self._charge.PlaybackSpeed = 0.64 + 0.46 * progress
    elseif self._charging then
        self._charging = false
        self._heat:Stop()
        self._charge:Stop()
    end
end

--- 主雷击刃当帧，先听到短裂响，雷鸣留下低频余音。
function Audio:Discharge()
    self._crack:Play()
    self._bolt:Play()
end

--- 末锤单独使用降调金属重击，雷神版在同一拍叠加雷爆。
function Audio:FinalHit()
    self._heavy:Play()
    if self._blast then
        self._blast:Play()
    end
end

return Audio
