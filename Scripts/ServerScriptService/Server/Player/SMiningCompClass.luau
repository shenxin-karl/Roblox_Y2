-- 玩家矿场入口：校验矿区传送与私人工坊熔炼请求。
local FX = _G.FX
local Settings = FX.Loader:RequireShared("Scripts.Game.Shared.MiningSettings")
local SmeltRules = FX.Loader:RequireShared("Scripts.Game.Shared.SmeltRules")
local Comp = FX.Class("SMiningCompClass", "FSPlayerCompClass")

--- 建立各类请求的服务端冷却。
--- @param owner table 服务端玩家对象。
function Comp:Ctor(owner)
    Comp.Super.Ctor(self, owner)
    self._lastRequest = -math.huge
    self._smeltSequence = 0
    self._smeltRandom = Random.new()
end

--- 返回协议转发使用的组件名。
--- @return string 组件协作名。
function Comp:GetCompName()
    return "SMiningComp"
end

--- 通过存活角色的服务端位置执行矿区传送。
function Comp:TeleportToMine()
    local manager = _G.SMiningManager
    if not self._active or os.clock() - self._lastRequest < Settings.RequestCooldown then
        return
    end
    local forge = self:RequireComponent("SForgeComp")
    local character, humanoid = forge:GetLivingCharacter()
    if not character or humanoid.PlatformStand or character:GetAttribute(Settings.CarryAttribute) then
        return
    end
    self._lastRequest = os.clock()
    forge:Teleport(character, humanoid, manager:GetArrival())
    forge:Release()
end

--- 只有已登录、未倒地且未在锻造的存活角色才能请求熔炼。
--- @return Humanoid? 当前可操作炉台的角色。
function Comp:GetSmeltingHumanoid()
    if not self._active or self:GetNumber(_G.PlayerDataConfig.ForgeStation) > 0 then
        return nil
    end
    local character, humanoid = self:RequireComponent("SForgeComp"):GetLivingCharacter()
    return if character and not humanoid.PlatformStand then humanoid else nil
end

--- 选择矿石并下发扫条时钟，结算前矿石仍在背包。
function Comp:RequestSmelt()
    if os.clock() - self._lastRequest < Settings.RequestCooldown then
        return
    end
    local humanoid = self:GetSmeltingHumanoid()
    if not humanoid then
        return
    end
    self._lastRequest = os.clock()
    local manager = _G.SMiningManager
    local player = self:GetPlayerObject()
    local ore, hearth = manager:PrepareSmelt(player, humanoid)
    if not ore then
        return
    end
    local now = workspace:GetServerTimeNow()
    self._smeltSequence += 1
    local origin = now - self._smeltRandom:NextNumber() * SmeltRules.SweepSeconds
    self._smeltRound = {Id = self._smeltSequence, Ore = ore, Hearth = hearth, Humanoid = humanoid}
    FX.Network:SendMsgToClient(self:GetPlayerId(), "S2C_SmeltStarted", self._smeltSequence, origin)
end

--- 仅结算本人当前炉台轮次，按客户端定格的指针位置判定体型档。
--- @param roundId any 客户端收到的轮次编号。
--- @param displayedProgress any 客户端定格时显示的指针进度。
function Comp:FinishSmelt(roundId, displayedProgress)
    local round = self._smeltRound
    if not round or round.Id ~= roundId then
        return
    end
    self._smeltRound = nil
    local manager = _G.SMiningManager
    local humanoid = self:GetSmeltingHumanoid()
    local player = self:GetPlayerObject()
    local progress, sizePercent
    if type(displayedProgress) == "number" and displayedProgress >= 0 and displayedProgress < 1
        and humanoid == round.Humanoid and manager:GetSmeltHearth(player, humanoid) == round.Hearth then
        local zone = SmeltRules.Zones[SmeltRules.GetZoneIndex(displayedProgress)]
        local size = self._smeltRandom:NextInteger(zone.MinSize, zone.MaxSize)
        if manager:Smelt(player, humanoid, round.Ore, size) then
            progress, sizePercent = displayedProgress, size
        end
    end
    FX.Network:SendMsgToClient(self:GetPlayerId(), "S2C_SmeltResult", roundId, progress, sizePercent)
end

--- 按当前角色和会话校验发射；矿场服务只接受实际坐在操作椅上的玩家。
--- @param target any 客户端点击的世界 XZ 坐标。
function Comp:RequestClaw(target)
    local now = os.clock()
    if not self._active or now - self._lastRequest < Settings.RequestCooldown then
        return
    end
    self._lastRequest = now
    local character, humanoid = self:RequireComponent("SForgeComp"):GetLivingCharacter()
    if character and not humanoid.PlatformStand and self:GetNumber(_G.PlayerDataConfig.ForgeStation) <= 0 then
        _G.SMiningManager:CastClaw(self, humanoid, target)
    end
end

--- 只允许仍在原会话里的抓取结算。
--- @return boolean 会话是否仍允许矿场操作。
function Comp:IsMiningActive()
    return self._active == true
end

--- 玩家登录后开放矿区交互。
function Comp:OnPlayerLogin()
    self._active = true
end

--- 离服后拒绝后续交互。
function Comp:OnPlayerLogout()
    self._active = false
    self._smeltRound = nil
end

return Comp
