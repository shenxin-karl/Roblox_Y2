-- 矿车由服务器沿场景轨道驱动，两道矿石门的血量在同一服务器内共享。
local Debris = game:GetService("Debris")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local FX = _G.FX
local FXLoader = FX.Loader
local MiningSettings = FXLoader:RequireShared("Scripts.Game.Shared.MiningSettings")
local Fields = _G.PlayerDataConfig
local GameUtility = FXLoader:RequireShared("Scripts.Game.Shared.GameUtility")
local WorkshopRules = FXLoader:RequireShared("Scripts.Game.Shared.UpgradeWorkshopRules")
local Numerical = FXLoader:RequireShared("Scripts.Game.Configs.NumericalConfig")
local GameConfig = _G.GameConfig
local TranslationTexts = FX.Text.Define("MineRide", {
    RequiresStrength = "Upgrade minecart strength to level {level:int} to pass.",
})

local FORWARD_SPEED = 44
local REVERSE_SPEED = 24
local ACCELERATION = 56
local BRAKING = 155
local THROTTLE_TIMEOUT = 0.7
local RETREAT_DISTANCE = 7.5
local RETREAT_SECONDS = 0.34
local CHARGE_SPEED = 64
local CHARGE_ACCELERATION = 300
local CART_GAP = 2
local SWITCH_SECONDS = 0.45
local EMPTY_CART_DISTANCE = 24
local BLACK_HOLE_SPAWN_INTERVAL = 4
local BLACK_HOLE_WARNING_SECONDS = 1.5
local BLACK_HOLE_FALL_SECONDS = 0.8
local BLACK_HOLE_FALL_DEPTH = 18
local PLAYER_COLLISION_GROUP = "MineRidePlayer"
local RIDER_COLLISION_GROUP = "MineRideRider"
local FALL_COLLISION_GROUP = "MineRideFalling"
local SPATIAL_EFFECT_TAG = "GameSpatialSoundEffect"
local CRACK_TIPS = {
    Vector2.new(-0.95, -0.68), Vector2.new(-0.97, 0.28), Vector2.new(-0.65, 0.93),
    Vector2.new(-0.09, 0.98), Vector2.new(0.65, 0.91), Vector2.new(0.98, 0.34), Vector2.new(0.95, -0.74),
}
local random = Random.new()

local SMineRideService = {}
local characterCollisionGroups = setmetatable({}, {__mode = "k"})

--- 只切换默认碰撞的角色部件，保留其他系统为部件设置的专用组。
--- @param part Instance 角色新增、离开或切换乘坐状态时的部件。
--- @param group string 该部件应使用的碰撞组。
local function SetPlayerPartCollisionGroup(part, group)
    if not part:IsA("BasePart") then
        return
    end
    local previous = part.CollisionGroup
    if previous == "Default" or previous == PLAYER_COLLISION_GROUP or previous == RIDER_COLLISION_GROUP
        or previous == FALL_COLLISION_GROUP then
        part.CollisionGroup = group
    end
end

--- 上下车或坠落时切换角色碰撞组，新加入的角色部件也跟随当前状态。
--- @param character Model 当前乘客的角色。
--- @param group string 角色当前使用的矿车碰撞组。
local function SetCharacterCollisionGroup(character, group)
    characterCollisionGroups[character] = if group == PLAYER_COLLISION_GROUP then nil else group
    for index, part in character:GetDescendants() do
        SetPlayerPartCollisionGroup(part, group)
    end
end

--- 重生或换装备时维护角色碰撞组，离开角色的部件恢复默认设置。
--- @param player Player 本服玩家。
local function WatchPlayerCollision(player)
    --- @param character Model 当前生成的角色。
    local function WatchCharacter(character)
        character.DescendantAdded:Connect(function(part)
            local group = characterCollisionGroups[character] or PLAYER_COLLISION_GROUP
            SetPlayerPartCollisionGroup(part, group)
        end)
        character.DescendantRemoving:Connect(function(part)
            SetPlayerPartCollisionGroup(part, "Default")
        end)
        SetCharacterCollisionGroup(character, PLAYER_COLLISION_GROUP)
    end

    player.CharacterAdded:Connect(WatchCharacter)
    if player.Character then
        WatchCharacter(player.Character)
    end
end

--- 同步矿石门的阻挡状态和门顶血量条。
--- @param gate table 门的场景节点和血量。
local function UpdateHealth(gate)
    local alive = gate.health > 0
    gate.model:SetAttribute("CurrentHealth", gate.health)
    gate.barrier.CanCollide = alive
    gate.barrier.CanQuery = alive
    gate.hud.Enabled = alive
    gate.hud.HealthBar.Fill.Size = UDim2.fromScale(gate.health / gate.maxHealth, 1)
    gate.hud.HealthBar.Count.Text = GameUtility.NumberToText(gate.health) .. " / " .. GameUtility.NumberToText(gate.maxHealth)
end

--- 第一次撞击时从接触点生成曲折的主裂纹和分叉，后续撞击沿同一条裂纹扩展。
--- @param gate table 矿石门及其外观模型。
--- @param position Vector3 第一次撞墙时的车头位置。
local function CreateCracks(gate, position)
    local barrier = gate.barrier
    local localHit = barrier.CFrame:PointToObjectSpace(position)
    local edge = Vector2.new(barrier.Size.X / 2 - 0.4, barrier.Size.Y / 2 - 0.4)
    local origin = Vector2.new(math.clamp(localHit.X, -edge.X * 0.85, edge.X * 0.85),
        math.clamp(localHit.Y, -edge.Y * 0.9, edge.Y * 0.9))
    local folder = Instance.new("Folder")
    folder.Name = "Cracks"
    folder.Parent = gate.wall
    gate.cracks = {}

    --- 线段随墙体一起抖动和销毁，只有扩展到该段时才显示。
    --- @param from Vector2 起点在门面上的局部位置。
    --- @param to Vector2 终点在门面上的局部位置。
    --- @param start number 开始显露时的扩展进度。
    --- @param widthScale number 主裂纹和分叉的相对粗细。
    local function AddSegment(from, to, start, widthScale)
        local part = Instance.new("Part")
        part.Name = "Fissure"
        part.Anchored = true
        part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
        part.CastShadow = false
        part.Color = Color3.fromRGB(15, 18, 22)
        part.Material = Enum.Material.SmoothPlastic
        part.Transparency = 1
        part.Size = Vector3.new(0.05, 0.05, 0.05)
        part.CFrame = barrier.CFrame
        part.Parent = folder
        table.insert(gate.cracks, {part = part, from = from, to = to, start = start, widthScale = widthScale})
    end

    for pathIndex, normalizedTip in CRACK_TIPS do
        local tip = normalizedTip * edge
        local reach = tip - origin
        local side = Vector2.new(-reach.Y, reach.X)
        local previous = origin
        for step = 1, 5 do
            local progress = step / 5
            local point = origin:Lerp(tip, progress)
            if step < 5 then
                local turn = if (pathIndex + step) % 2 == 0 then 1 else -1
                point += side * (turn * random:NextNumber(0.025, 0.075))
            end
            point = Vector2.new(math.clamp(point.X, -edge.X, edge.X), math.clamp(point.Y, -edge.Y, edge.Y))
            AddSegment(previous, point, progress - 0.2, 1)
            if step == 2 or step == 3 then
                local forkSide = if (pathIndex + step) % 2 == 0 then 1 else -1
                local fork = point + reach * 0.14 + side * (forkSide * 0.12)
                fork = Vector2.new(math.clamp(fork.X, -edge.X, edge.X), math.clamp(fork.Y, -edge.Y, edge.Y))
                AddSegment(point, fork, progress, 0.55)
            end
            previous = point
        end
    end
end

--- 根据累计损伤延长并加粗已有裂纹，在墙恢复到静止位置后更新线段。
--- @param gate table 受损矿石门及其剩余血量。
--- @param position Vector3 本次撞击时的车头位置。
local function UpdateCracks(gate, position)
    if not gate.cracks then
        CreateCracks(gate, position)
    end
    local progress = (1 - gate.health / gate.maxHealth) ^ 0.65
    local face = gate.barrier.CFrame * CFrame.new(0, 0, gate.barrier.Size.Z / 2 + 0.04)
    for segmentIndex, segment in gate.cracks do
        local fraction = math.clamp((progress - segment.start) * 5, 0, 1)
        if fraction > 0 then
            local tip = segment.from:Lerp(segment.to, fraction)
            local middle = (segment.from + tip) / 2
            local offset = tip - segment.from
            local width = (0.16 + progress * 0.38) * (1 - segment.start * 0.65) * segment.widthScale
            segment.part.Size = Vector3.new(offset.Magnitude + width * 0.45, width, 0.04)
            segment.part.CFrame = face * CFrame.new(middle.X, middle.Y, 0)
                * CFrame.Angles(0, 0, math.atan2(offset.Y, offset.X))
            segment.part.Transparency = 0
        end
    end
end

--- 克隆原石块的表面和颜色，给碎块施加朝撞击方向的速度。
--- @param gate table 门的场景节点和血量。
--- @param stone BasePart 碎块外观来源。
--- @param position Vector3 碎块初始位置。
--- @param direction Vector3 矿车前进方向。
--- @param broken boolean 是否为整墙破碎。
--- @param strength number 随撞击速度变化的飞散强度。
local function ThrowStone(gate, stone, position, direction, broken, strength)
    local fragment = stone:Clone()
    fragment.Name = "StoneFragment"
    fragment.Size *= if broken then random:NextNumber(0.45, 0.93) else random:NextNumber(0.12, 0.28)
    fragment.CFrame = stone.CFrame.Rotation + position
    fragment.CanCollide = false
    fragment.CanTouch = false
    fragment.CanQuery = false
    fragment.Anchored = false
    fragment.Parent = gate.effects
    fragment:SetNetworkOwner(nil)
    local side = direction:Cross(Vector3.yAxis)
    local throwSpeed = if broken then random:NextNumber(26, 44) else -random:NextNumber(8, 22)
    fragment.AssemblyLinearVelocity = direction * (throwSpeed * strength)
        + side * random:NextNumber(-17, 17) + Vector3.yAxis * random:NextNumber(7, 24)
    fragment.AssemblyAngularVelocity = Vector3.new(random:NextNumber(-9, 9), random:NextNumber(-8, 8), random:NextNumber(-9, 9))
    Debris:AddItem(fragment, if broken then 2.4 else 1.1)
end

--- 矿车每次撞击扩展裂纹，血量耗尽时立即失去碰撞并碎裂。
--- @param gate table 门的场景节点和血量。
--- @param damage number 轨道配置的单次撞击伤害。
--- @param position Vector3 车头接触点。
--- @param direction Vector3 矿车前进方向。
--- @param strength number 随撞击速度变化的表现强度。
--- @return boolean 门是否已被撞碎。
local function HitGate(gate, damage, position, direction, strength)
    local remaining = math.max(0, gate.health - damage)
    gate.health = remaining
    UpdateHealth(gate)

    local broken = remaining == 0
    gate.impact.Position = gate.barrier.CFrame:PointToObjectSpace(position)
    local sound = if broken then gate.breakSound else gate.hitSound
    sound:Play()
    gate.impact.Dust:Emit(math.round((if broken then 42 else 13) * strength))
    gate.wall:PivotTo(gate.wallPivot)

    if broken then
        for stoneIndex, stone in gate.stones do
            ThrowStone(gate, stone, stone.Position, direction, true, strength)
        end
        gate.wall:Destroy()
        gate.cracks = nil
        return true
    end

    UpdateCracks(gate, position)
    local nearest = gate.stones[1]
    for stoneIndex, stone in gate.stones do
        if (stone.Position - position).Magnitude < (nearest.Position - position).Magnitude then
            nearest = stone
        end
    end
    for fragmentIndex = 1, 5 do
        local offset = Vector3.new(random:NextNumber(-0.7, 0.7), random:NextNumber(-0.5, 0.5), 0)
        ThrowStone(gate, nearest, position + offset, direction, false, strength)
    end
    gate.wall:PivotTo(gate.wallPivot * CFrame.Angles(0, 0, math.rad(0.35)) + direction * (0.32 * strength))
    task.delay(0.06, function()
        if gate.health == remaining then
            gate.wall:PivotTo(gate.wallPivot * CFrame.Angles(0, 0, math.rad(-0.2)) - direction * 0.14)
        end
    end)
    task.delay(0.13, function()
        if gate.health == remaining then
            gate.wall:PivotTo(gate.wallPivot)
        end
    end)
    return false
end

--- 更新物理约束的目标，由引擎驱动车身和乘客并插值显示位置。
--- @param ride table 单条轨道的运行状态。
--- @param distance number 车座距起点的距离。
local function MoveCart(ride, distance)
    ride.distance = distance
    local railOffset = ride.lane.dock.Position - ride.dock.Position
    if ride.switchTo then
        railOffset = railOffset:Lerp(ride.switchTo.dock.Position - ride.dock.Position, ride.switchProgress)
    end
    local target = ride.dock.Position + ride.direction * distance + railOffset
    if target ~= ride.drive.Position then
        ride.drive.Position = target
    end
end

--- 计算两辆矿车在同一轨道时的安全车距。
--- @param ride table 本车状态。
--- @param other table 另一辆车的状态。
--- @return number 两车车座之间的最小距离。
local function GetClearance(ride, other)
    return (ride.cartLength + other.cartLength) / 2 + CART_GAP
end

--- 换轨中的矿车同时占用出发和目标轨道，前进、倒车或回弹均需留出车距。
--- @param ride table 本车状态。
--- @param rides table 场景中的全部矿车。
--- @param targetDistance number 本帧期望到达的位置。
--- @return number 保留安全车距后可到达的位置。
local function LimitTravel(ride, rides, targetDistance)
    for rideIndex, other in rides do
        if other == ride or other.fallStartedAt then
            continue
        end
        local sharesLane = ride.lane == other.lane or ride.switchTo == other.lane
            or (other.switchTo and (ride.lane == other.switchTo or ride.switchTo == other.switchTo))
        if not sharesLane then
            continue
        end
        if targetDistance > ride.distance and other.distance >= ride.distance then
            targetDistance = math.min(targetDistance, math.max(ride.distance, other.distance - GetClearance(ride, other)))
        elseif targetDistance < ride.distance and other.distance <= ride.distance then
            targetDistance = math.max(targetDistance, math.min(ride.distance, other.distance + GetClearance(ride, other)))
        end
    end
    return targetDistance
end

--- 只让本人正在乘坐的矿车向相邻且留有车距的轨道换轨。
--- @param rides table 从左至右排列的停靠位置和车辆。
--- @param ride table 玩家当前乘坐的车辆。
--- @param direction number -1 为左，1 为右。
local function RequestSwitch(lanes, rides, ride, direction)
    local now = os.clock()
    if ride.switchTo or now < ride.resumeAt or ride.distance < ride.cartLength + CART_GAP then
        return
    end
    local lane = lanes[ride.lane.laneIndex + direction]
    if not lane then
        return
    end
    for rideIndex, other in rides do
        if other ~= ride and not other.fallStartedAt and (other.lane == lane or other.switchTo == lane)
            and math.abs(other.distance - ride.distance) < GetClearance(ride, other) then
            return
        end
    end
    ride.switchTo = lane
    ride.switchStartedAt = now
    ride.switchProgress = 0
end

--- 驱动矿车并在终点或自动返程到站时卸客，撞到未碎的门后倒退蓄力。
--- @param ride table 单条轨道的运行状态。
--- @param rides table 场景中的全部矿车。
--- @param damage number 单次撞击伤害。
--- @param deltaTime number 从上次更新到现在的秒数。
--- @param now number 服务器单调时钟。
local function StepRide(ride, rides, damage, deltaTime, now)
    if ride.returned then
        return
    end
    local occupant = ride.seat.Occupant
    if occupant ~= ride.rider then
        if ride.rider then
            SetCharacterCollisionGroup(ride.riderCharacter, PLAYER_COLLISION_GROUP)
            ride.blackHolePose = nil
            ride.seat:SetAttribute("MineBlackHole", nil)
            ride.rider = nil
            ride.riderCharacter = nil
            ride.riderPlayer = nil
            ride.upgrades = nil
            ride.returning = nil
            ride.seat:SetAttribute("AutoReturning", nil)
            ride.waitingForBrakeRelease = nil
            ride.throttle = 0
            ride.speed = 0
            ride.prompt.Enabled = true
        elseif occupant then
            local character = occupant.Parent
            local riderNode = character and Players:GetPlayerFromCharacter(character)
            local riderPlayer = riderNode and _G.SPlayerObjectManager:GetPlayerObject(riderNode.UserId)
            if not riderPlayer or riderNode ~= ride.owner then
                occupant.Sit = false
                return
            end
            ride.rider = occupant
            ride.riderCharacter = character
            SetCharacterCollisionGroup(character, RIDER_COLLISION_GROUP)
            ride.riderPlayer = riderPlayer
            riderPlayer:RequireComponent("SAnalyticsComp"):MiningAction("Seat")
            ride.upgrades = riderPlayer:GetTableView(Fields.UpgradeWorkshop)
            ride.prompt.Enabled = false
            ride.speed = 0
            ride.retreatStart = nil
            ride.chargeGate = nil
            ride.blockedGate = nil
            ride.resumeAt = now
            ride.nextBlackHoleAt = now + BLACK_HOLE_SPAWN_INTERVAL
            ride.previousTrapPosition = ride.seat.Position
            if ride.seat:CanSetNetworkOwnership() then
                ride.seat:SetNetworkOwner(nil)
            end
        end
    end

    if not ride.rider then
        return
    end

    if ride.switchTo then
        local alpha = math.min(1, (now - ride.switchStartedAt) / SWITCH_SECONDS)
        ride.switchProgress = alpha * alpha * (3 - 2 * alpha)
        if alpha == 1 then
            ride.lane = ride.switchTo
            if ride.blackHolePose then
                ride.riderPlayer:RequireComponent("SAnalyticsComp"):Record("TrapSwitch", "TrapSwitch")
            end
            ride.switchTo = nil
        end
    end

    -- 保留其他矿车的起点站位，换过轨的车可倒车至站位前方。
    local firstDistance = ride.cartLength + CART_GAP
    if ride.retreatStart then
        local alpha = math.clamp(1 - (ride.resumeAt - now) / RETREAT_SECONDS, 0, 1)
        local eased = alpha * alpha * (3 - 2 * alpha)
        local target = math.max(firstDistance, ride.retreatStart - RETREAT_DISTANCE * eased)
        MoveCart(ride, LimitTravel(ride, rides, math.min(ride.distance, target)))
        if alpha < 1 then
            return
        end
        ride.retreatStart = nil
    end

    if now >= ride.throttleExpiresAt then
        ride.throttle = 0
    end
    if ride.chargeGate and (ride.throttle ~= 1 or ride.chargeGate.health == 0) then
        ride.chargeGate = nil
    end
    local strengthLevel = ride.upgrades.strength
    if strengthLevel == nil then
        ride.rider.Sit = false
        return
    end
    if ride.strengthLevel ~= strengthLevel then
        ride.strengthLevel = strengthLevel
        ride.speedMultiplier = WorkshopRules.GetCartSpeedMultiplier(strengthLevel)
    end
    local forwardSpeed = if ride.chargeGate then CHARGE_SPEED else FORWARD_SPEED
    local acceleration = if ride.chargeGate then CHARGE_ACCELERATION else ACCELERATION
    local targetSpeed = if ride.returning then -FORWARD_SPEED * Numerical.cartReturnSpeedMultiplier
        elseif ride.throttle < 0 then -REVERSE_SPEED
        else ride.throttle * forwardSpeed
    targetSpeed *= ride.speedMultiplier
    local speedStep = (if targetSpeed == 0 or ride.speed * targetSpeed < 0 then BRAKING else acceleration) * deltaTime
    ride.speed += math.clamp(targetSpeed - ride.speed, -speedStep, speedStep)
    local wantedDistance = ride.distance + ride.speed * deltaTime
    local nextDistance = LimitTravel(ride, rides, math.clamp(wantedDistance, firstDistance, ride.length))
    local strength = WorkshopRules.GetLevel(strengthLevel)
    for gateIndex, crossing in ride.crossings do
        local gate = crossing.gate
        if ride.speed > 0 and ride.distance <= crossing.distance and nextDistance >= crossing.distance then
            -- 门的破损状态全服共享，通行仍使用当前乘客自己的已购等级。
            if strength < gate.requiredStrength then
                ride.speed = 0
                MoveCart(ride, crossing.distance)
                if ride.blockedGate ~= gate then
                    ride.blockedGate = gate
                    ride.owner:SetAttribute("TutorialGateName", gate.model.Name)
                    ride.owner:SetAttribute("TutorialGateLevel", gate.requiredStrength)
                    ride.riderPlayer:ShowLocalizedTips(TranslationTexts.RequiresStrength, {level = gate.requiredStrength})
                end
                return
            end
            if gate.health > 0 then
                local position = ride.bumper.WorldPosition
                if (crossing.front - position):Dot(ride.direction) > 0.8 then
                    MoveCart(ride, crossing.distance)
                    return
                end
                local impactStrength = math.clamp(ride.speed / FORWARD_SPEED, 0.65, CHARGE_SPEED / FORWARD_SPEED)
                local broken = HitGate(gate, damage, position, ride.direction, impactStrength)
                ride.impactCount += 1
                -- 序号始终递增，正负区分破门与反弹，强度随速度变化。
                ride.seat:SetAttribute("MineGateImpact", Vector2.new(if broken then ride.impactCount else -ride.impactCount, impactStrength))
                ride.chargeGate = if broken then nil else gate
                if not broken then
                    MoveCart(ride, crossing.distance)
                    ride.speed = 0
                    ride.retreatStart = ride.distance
                    ride.resumeAt = now + RETREAT_SECONDS
                    return
                end
                ride.riderPlayer:RequireComponent("SAnalyticsComp"):Record("GateBroken", "GateBroken")
            end
            if ride.owner:GetAttribute("TutorialGateName") == gate.model.Name then
                ride.owner:SetAttribute("TutorialGateName", nil)
                ride.owner:SetAttribute("TutorialGateLevel", nil)
            end
            local zone = gate.model:GetAttribute("Zone")
            if zone > (ride.owner:GetAttribute("TutorialMineZone") or 1) then
                ride.owner:SetAttribute("TutorialMineZone", zone)
            end
        end
    end

    if nextDistance ~= wantedDistance then
        ride.speed = 0
    end
    MoveCart(ride, nextDistance)
    local reachedStation = if ride.returning then nextDistance == firstDistance else nextDistance == ride.length
    if reachedStation and (ride.drive.Position - ride.seat.Position).Magnitude < 0.75 then
        ride.returned = ride.returning
        ride.rider.Sit = false
    end
end

--- 服务端沿相邻物理帧之间的路径判定命中，并将洞口位置同步给乘客显示。
--- @param ride table 当前载客的车辆。
--- @param tracks table 从左到右排列的轨道数据。
--- @param now number 服务器单调时钟。
local function StepBlackHole(ride, tracks, now)
    local seat = ride.seat
    local rider = ride.rider
    if ride.returning or not rider or rider ~= seat.Occupant or not rider.Sit or rider.Health <= 0 then
        return
    end

    local position = seat.Position
    local previous = ride.previousTrapPosition
    ride.previousTrapPosition = position
    local pose = ride.blackHolePose
    if pose then
        local center = pose.Position
        local from = Vector2.new(previous.X - center.X, previous.Z - center.Z)
        local travel = Vector2.new(position.X - previous.X, position.Z - previous.Z)
        local lengthSquared = travel:Dot(travel)
        local alpha = if lengthSquared > 0 then math.clamp(-from:Dot(travel) / lengthSquared, 0, 1) else 0
        local closest = from + travel * alpha
        if closest:Dot(closest) <= MiningSettings.MineBlackHoleRadius ^ 2 then
            ride.fallStartedAt = now
            seat:SetAttribute("TutorialCartFalling", true)
            ride.fallOrigin = position
            ride.drive.Position = position
            seat.AssemblyLinearVelocity = Vector3.zero
            SetCharacterCollisionGroup(ride.riderCharacter, FALL_COLLISION_GROUP)
            for index, part in seat.Parent:GetDescendants() do
                if part:IsA("BasePart") then
                    part.CollisionGroup = FALL_COLLISION_GROUP
                end
            end
        elseif (position - center):Dot(ride.direction) > ride.cartLength then
            ride.blackHolePose = nil
            ride.nextBlackHoleAt = now + BLACK_HOLE_SPAWN_INTERVAL
            seat:SetAttribute("MineBlackHole", nil)
        end
        return
    end

    local forwardSpeed = seat.AssemblyLinearVelocity:Dot(ride.direction)
    if now < ride.nextBlackHoleAt or forwardSpeed <= 0 then
        return
    end
    ride.nextBlackHoleAt = now + 0.25

    local nearestTrack, nearestOffset
    for index, track in tracks do
        local offset = math.abs((position - track.dock.Position):Dot(track.dock.RightVector))
        if not nearestOffset or offset < nearestOffset then
            nearestTrack, nearestOffset = track, offset
        end
    end
    local lead = ride.cartLength + forwardSpeed * BLACK_HOLE_WARNING_SECONDS
    local distance = (position - nearestTrack.dock.Position):Dot(nearestTrack.direction) + lead
    if distance + ride.cartLength >= nearestTrack.length then
        return
    end
    local point = nearestTrack.dock.Position + nearestTrack.direction * distance
    local center = Vector3.new(point.X, nearestTrack.railTop + 0.05, point.Z)
    ride.blackHolePose = CFrame.lookAlong(center, nearestTrack.direction)
    seat:SetAttribute("MineBlackHole", ride.blackHolePose)
end

--- 回收矿车前恢复乘客角色碰撞，覆盖下车和回收发生在同一帧的情况。
--- @param ride table 即将回收的车辆。
local function DestroyRide(ride)
    if ride.riderCharacter then
        SetCharacterCollisionGroup(ride.riderCharacter, PLAYER_COLLISION_GROUP)
    end
    ride.seat.Parent:Destroy()
end

--- 让本车穿过轨道下落，坠落结束时只送回仍在原座位上的乘客。
--- @param ride table 正在下落的矿车状态。
--- @param character Model? 车主当前的角色，用于确认乘客期间未重生。
--- @param now number 服务器单调时钟。
--- @return boolean 本车是否已经回收，可以从车辆表移除。
local function StepBlackHoleFall(ride, character, now)
    local rider = ride.rider
    local root = rider.RootPart
    if character ~= ride.riderCharacter or rider.Parent ~= character or rider.Health <= 0 or not root
        or not rider.Sit or rider.SeatPart ~= ride.seat or ride.seat.Occupant ~= rider then
        DestroyRide(ride)
        return true
    end

    local progress = (now - ride.fallStartedAt) / BLACK_HOLE_FALL_SECONDS
    if progress < 1 then
        ride.drive.Position = ride.fallOrigin - Vector3.yAxis * (BLACK_HOLE_FALL_DEPTH * progress ^ 2)
        return false
    end
    rider.Sit = false
    DestroyRide(ride)
    character:PivotTo(ride.boardingPose)
    root.AssemblyLinearVelocity = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
    return true
end

--- 保持矿车的轨道朝向、高度与服务端物理所有权，速度由轨道目标位置控制。
--- @param seat Seat 车身和乘客焊接到的车座。
--- @return AlignPosition 沿轨道更新位置目标的物理约束。
local function CreateCartDrive(seat)
    local attachment = Instance.new("Attachment")
    attachment.Name = "RailDriveAttachment"
    attachment.Parent = seat

    local orientation = Instance.new("AlignOrientation")
    orientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
    orientation.Attachment0 = attachment
    orientation.CFrame = seat.CFrame.Rotation
    orientation.RigidityEnabled = true
    orientation.Parent = seat

    local drive = Instance.new("AlignPosition")
    drive.Mode = Enum.PositionAlignmentMode.OneAttachment
    drive.Attachment0 = attachment
    drive.Position = seat.Position
    drive.ApplyAtCenterOfMass = true
    drive.MaxForce = 1000000
    drive.MaxVelocity = math.huge
    drive.Responsiveness = 55
    drive.Parent = seat

    seat.RootPriority = 127
    seat.CanCollide = false
    seat.Anchored = false
    seat:SetNetworkOwner(nil)
    return drive
end

--- 从真实座位占用状态找到调用者当前乘坐的矿车。
--- @param rides table 场景中的全部矿车。
--- @param userId number 网络层已认证的身份。
--- @return table? 玩家仍在乘坐的矿车。
local function GetRiddenCart(rides, userId)
    local player = Players:GetPlayerByUserId(userId)
    local character = player and player.Character
    if not character then
        return nil
    end
    for rideIndex, ride in rides do
        local occupant = ride.seat.Occupant
        if ride.owner == player and not ride.fallStartedAt and occupant and occupant.Parent == character
            and occupant.Health > 0 then
            return ride
        end
    end
    return nil
end

--- 按矿洞门框放置矿石门，并绑定矿车乘坐、撞击与自动返程。
function SMineRideService.Init()
    local route = FXLoader:FindFromWorkspace("Decorations.MineRailRide")
    if not route then
        return
    end

    for index, group in {PLAYER_COLLISION_GROUP, RIDER_COLLISION_GROUP, FALL_COLLISION_GROUP} do
        if not PhysicsService:IsCollisionGroupRegistered(group) then
            PhysicsService:RegisterCollisionGroup(group)
        end
    end
    PhysicsService:CollisionGroupSetCollidable(RIDER_COLLISION_GROUP, PLAYER_COLLISION_GROUP, false)
    PhysicsService:CollisionGroupSetCollidable(RIDER_COLLISION_GROUP, RIDER_COLLISION_GROUP, false)
    for index, group in PhysicsService:GetRegisteredCollisionGroups() do
        PhysicsService:CollisionGroupSetCollidable(FALL_COLLISION_GROUP, group.name, false)
    end
    Players.PlayerAdded:Connect(WatchPlayerCollision)
    for index, player in Players:GetPlayers() do
        WatchPlayerCollision(player)
    end

    local damage = route:GetAttribute("ImpactDamage")
    local effects = Instance.new("Folder")
    effects.Name = "Fragments"
    effects.Parent = route
    local mine = FXLoader:Workspace("BlockMeshs.mine")
    local gateFolder = FXLoader:Here(route, "Gates")
    local gateTemplates = FXLoader:Shared("Assets.Decorations.MineRailGates")
    local gates = {}
    for levelId, config in GameConfig.MineLevelData do
        local maxHealth = config.GateHealth
        if maxHealth == 0 then
            continue
        end
        local doorway = FXLoader:Here(mine, config.DoorwayPath)
        local template = FXLoader:Here(gateTemplates, config.GateTemplate)
        local model = template:Clone()
        model.Name = string.format("Zone%02d", levelId)
        model:SetAttribute("Zone", levelId)
        model:SetAttribute("MaxHealth", maxHealth)
        -- 保留门相对出口门框的安装偏移，跟随门框的位置和朝向。
        model:PivotTo(doorway.CFrame * template:GetAttribute("DoorwayOffset"))
        local barrier = FXLoader:Here(model, "Barrier")
        local wall = FXLoader:Here(model, "StoneBlocks")
        local gate = {
            model = model,
            barrier = barrier,
            wall = wall,
            wallPivot = wall:GetPivot(),
            stones = wall:GetChildren(),
            effects = effects,
            impact = FXLoader:Here(barrier, "Impact"),
            hitSound = FXLoader:Here(barrier, "Impact.HitSound"),
            breakSound = FXLoader:Here(barrier, "Impact.BreakSound"),
            hud = FXLoader:Here(barrier, "HUDAnchor.GateHUD"),
            requiredStrength = WorkshopRules.GetMineRequiredStrength(levelId),
            health = maxHealth,
            maxHealth = maxHealth,
        }
        -- 使用屏幕像素保持门 HUD 的显示大小，避免随镜头距离缩放。
        gate.hud.Size = UDim2.fromOffset(224, 64)
        gate.hitSound:AddTag(SPATIAL_EFFECT_TAG)
        gate.breakSound:AddTag(SPATIAL_EFFECT_TAG)
        UpdateHealth(gate)
        model.Parent = gateFolder
        table.insert(gates, gate)
    end

    local rides = {}
    local tracks = {}
    local lanes = FXLoader:Here(route, "Lanes"):GetChildren()
    table.sort(lanes, function(left, right)
        return left.Name < right.Name
    end)
    for laneIndex, lane in lanes do
        local seat = FXLoader:Here(lane, "Cart.Seat")
        local prompt = FXLoader:Here(seat, "Board")
        local bumper = FXLoader:Here(seat, "Bumper")
        local rail = FXLoader:Here(lane, "Track.Rail1")
        local displacement = lane:GetAttribute("EndPosition") - seat.Position
        local direction = displacement.Unit
        local crossings = {}
        for gateIndex, gate in gates do
            local front = gate.barrier.Position + gate.barrier.CFrame.ZVector * (gate.barrier.Size.Z / 2)
            table.insert(crossings, { gate = gate, front = front, distance = (front - bumper.WorldPosition):Dot(direction) })
        end
        table.sort(crossings, function(left, right)
            return left.distance < right.distance
        end)
        local track = {
            dock = seat.CFrame,
            laneIndex = laneIndex,
            railTop = rail.Position.Y + rail.Size.Y / 2,
            cartLength = seat.Parent:GetExtentsSize().Z,
            length = displacement.Magnitude,
            direction = direction,
            crossings = crossings,
        }
        tracks[laneIndex] = track
        seat.Disabled = true
        prompt.Triggered:Connect(function(player)
            local character = player.Character
            local humanoid = character and character:FindFirstChildOfClass("Humanoid")
            local root = humanoid and humanoid.RootPart
            if not root or root.Anchored or humanoid.Health <= 0 or humanoid.SeatPart
                or (root.Position - seat.Position).Magnitude > prompt.MaxActivationDistance then
                return
            end
            local start = track.cartLength + CART_GAP
            local previous
            for index, other in rides do
                if other.owner == player then
                    if other.seat.Occupant then
                        return
                    end
                    previous = index
                elseif (other.lane == track or other.switchTo == track) and math.abs(other.distance - start) < start then
                    return
                end
            end
            if previous then
                DestroyRide(table.remove(rides, previous))
            end
            local cart = seat.Parent:Clone()
            cart.Name = "RunningCart"
            cart:PivotTo(cart:GetPivot() + direction * start)
            cart.Parent = lane
            local ride = table.clone(track)
            ride.owner, ride.lane = player, track
            ride.boardingPose = character:GetPivot()
            ride.seat = cart.Seat
            ride.seat:SetAttribute("OwnerUserId", player.UserId)
            ride.seat.Disabled = false
            ride.seat.CanTouch = false
            ride.seat:SetAttribute("MineRideSeat", true)
            ride.prompt, ride.bumper = ride.seat.Board, ride.seat.Bumper
            ride.distance, ride.resumeAt, ride.impactCount = start, 0, 0
            ride.speed, ride.throttle, ride.throttleExpiresAt = 0, 0, 0
            ride.drive = CreateCartDrive(ride.seat)
            table.insert(rides, ride)
            ride.prompt.Triggered:Connect(function(rider)
                local avatar = rider.Character
                local human = avatar and avatar:FindFirstChildOfClass("Humanoid")
                if rider == player and human and human.RootPart and not human.RootPart.Anchored
                    and human.Health > 0 and not human.SeatPart and not ride.seat.Occupant
                    and (human.RootPart.Position - ride.seat.Position).Magnitude <= ride.prompt.MaxActivationDistance then
                    ride.seat:Sit(human)
                end
            end)
            ride.seat:Sit(humanoid)
        end)
    end

    FX.Network:RegClientMsgCallback("C2S_SwitchMineRail", function(userId, direction)
        if direction ~= -1 and direction ~= 1 then
            return
        end
        local ride = GetRiddenCart(rides, userId)
        if ride and not ride.returning then
            RequestSwitch(tracks, rides, ride, direction)
        end
    end)
    --- 返程时把后退当作刹车，等这次后退输入松开后再接收手动油门。
    --- @param userId number 网络层已认证的请求者 ID。
    --- @param throttle number 手动油门方向。
    --- @param backwardHeld boolean 是否仍按住后退键或向后拉摇杆。
    FX.Network:RegClientMsgCallback("C2S_SetMineRideThrottle", function(userId, throttle, backwardHeld)
        if (throttle ~= -1 and throttle ~= 0 and throttle ~= 1) or type(backwardHeld) ~= "boolean" then
            return
        end
        local ride = GetRiddenCart(rides, userId)
        if not ride then
            return
        end
        if ride.returning then
            if backwardHeld then
                ride.returning = nil
                ride.seat:SetAttribute("AutoReturning", nil)
                ride.waitingForBrakeRelease = true
                ride.speed = 0
            end
            return
        end
        if ride.waitingForBrakeRelease then
            if backwardHeld then
                return
            end
            ride.waitingForBrakeRelease = nil
        end
        ride.throttle = throttle
        ride.throttleExpiresAt = os.clock() + THROTTLE_TIMEOUT
    end)

    --- 锁定本车的驾驶输入，由服务器按正常车距控制全速返程。
    --- @param userId number 网络层已认证的请求者 ID。
    FX.Network:RegClientMsgCallback("C2S_ReturnMineRide", function(userId)
        local ride = GetRiddenCart(rides, userId)
        if not ride or ride.returning or ride.waitingForBrakeRelease then
            return
        end
        ride.returning = true
        ride.seat:SetAttribute("AutoReturning", true)
        if ride.riderPlayer and ride.riderPlayer:GetNumber(Fields.CarriedOreGrade) > 0 then
            ride.riderPlayer:RequireComponent("SAnalyticsComp"):MiningAction("Return")
        end
        ride.throttle = 0
        ride.speed = math.min(ride.speed, 0)
        ride.retreatStart = nil
        ride.chargeGate = nil
        ride.blackHolePose = nil
        ride.seat:SetAttribute("MineBlackHole", nil)
    end)

    RunService.PreSimulation:Connect(function(deltaTime)
        local now = os.clock()
        for index = #rides, 1, -1 do
            local ride = rides[index]
            local character = ride.owner.Character
            local root = character and character:FindFirstChild("HumanoidRootPart")
            if ride.owner.Parent == Players and ride.fallStartedAt then
                if StepBlackHoleFall(ride, character, now) then
                    table.remove(rides, index)
                end
            elseif ride.owner.Parent ~= Players or (not ride.seat.Occupant and
                (ride.returned or ride.distance == ride.length or not root
                    or (root.Position - ride.seat.Position).Magnitude > EMPTY_CART_DISTANCE)) then
                table.remove(rides, index)
                DestroyRide(ride)
            else
                StepRide(ride, rides, damage, math.min(deltaTime, 0.1), now)
                StepBlackHole(ride, tracks, now)
            end
        end
    end)
end

return SMineRideService
