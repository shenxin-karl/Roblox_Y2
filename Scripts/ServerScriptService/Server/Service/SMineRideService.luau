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
local ACCELERATION = 56
local BRAKING = 155
local THROTTLE_TIMEOUT = 0.7
local RETREAT_DISTANCE = 7.5
local BLOCKED_RETREAT_DISTANCE = 2.5
local RETREAT_SECONDS = 0.34
local CHARGE_SPEED = 64
local CHARGE_ACCELERATION = 300
local CART_GAP = 2
local SWITCH_SECONDS = 0.45
local BOMB_SPAWN_INTERVAL = 4
local BOMB_WARNING_SECONDS = 1.5
local BOMB_EFFECT_SECONDS = 0.35
local BASE_GATE_BOMB_CLEAR_DISTANCE = 96
local RETURN_OWNERSHIP_SECONDS = 0.25
local PLAYER_COLLISION_GROUP = "MineRidePlayer"
local RIDER_COLLISION_GROUP = "MineRideRider"
local SPATIAL_EFFECT_TAG = "GameSpatialSoundEffect"
local CRACK_TIPS = {
    Vector2.new(-0.95, -0.68), Vector2.new(-0.97, 0.28), Vector2.new(-0.65, 0.93),
    Vector2.new(-0.09, 0.98), Vector2.new(0.65, 0.91), Vector2.new(0.98, 0.34), Vector2.new(0.95, -0.74),
}
local random = Random.new()
local bombs = {}

local SMineRideService = {}
local characterCollisionGroups = setmetatable({}, {__mode = "k"})

--- 按工坊显示等级选择已解锁的最高门槛，表中门槛允许不等距。
--- @param strengthLevel number 存档中从零起算的车速升级次数。
--- @return string 对应的矿车模板名。
local function GetCartTemplateName(strengthLevel)
    local level = WorkshopRules.GetLevel(strengthLevel)
    local best = 0
    for threshold in GameConfig.MinecartSkinData do
        if threshold <= level and threshold > best then
            best = threshold
        end
    end
    return GameConfig.MinecartSkinData[best]
end

--- 行驶中跨档时保留乘客、座位和驱动约束，把新车身焊到原座位。
--- @param ride table 已生成的个人矿车。
--- @param template Model 新档位的矿车模板。
local function ReplaceCartBody(ride, template)
    local seat = ride.seat
    local cart = seat.Parent
    local replacement = template:Clone()
    replacement:PivotTo(seat.CFrame)
    local templateSeat = replacement.Seat
    for index, part in cart:GetChildren() do
        if part ~= seat then
            part:Destroy()
        end
    end
    for index, joint in replacement:GetDescendants() do
        if joint:IsA("WeldConstraint") and joint.Part0 == templateSeat then
            joint.Part0 = seat
        end
    end
    for index, part in replacement:GetChildren() do
        if part ~= templateSeat then
            part.Parent = cart
        end
    end
    seat.Transparency = templateSeat.Transparency
    cart:SetAttribute("VisualLevel", replacement:GetAttribute("VisualLevel"))
    replacement:Destroy()
    ride.templateName = template.Name
    ride.trailing, ride.reverseTrailing, ride.boosting = nil, nil, nil
end

--- 按实际轨道速度切换拖尾，倒车时用轨道展示车的连续尾迹补充皮肤粒子。
--- @param ride table 当前个人矿车。
local function UpdateCartWake(ride)
    local seat = ride.seat
    local longitudinalSpeed = if seat.Occupant and not ride.bombReturnAt
        then seat.AssemblyLinearVelocity:Dot(ride.direction) else 0
    local speed = math.abs(longitudinalSpeed)
    local trailing = speed >= (if ride.trailing then 12 else 16)
    local reverseTrailing = trailing and longitudinalSpeed < 0
    local driveDirection = if ride.returning then -1 else ride.throttle
    local boosting = driveDirection * longitudinalSpeed > 0 and (ride.chargeGate ~= nil or speed >= 14)
    if trailing == ride.trailing and reverseTrailing == ride.reverseTrailing and boosting == ride.boosting then
        return
    end
    ride.trailing, ride.reverseTrailing, ride.boosting = trailing, reverseTrailing, boosting
    local chassis = seat.Parent.Chassis
    for index, socket in {chassis.MineRideBoostLeft, chassis.MineRideBoostRight} do
        socket.SpeedRibbon.Enabled = trailing
        socket.Wake.Enabled = boosting
        socket.Flecks.Enabled = boosting
        local reverseTrail = socket:FindFirstChild("ReverseTrail")
        if reverseTrailing and not reverseTrail then
            reverseTrail = ride.wakeTemplate[socket.Name].SpeedRibbon:Clone()
            reverseTrail.Name = "ReverseTrail"
            reverseTrail.Attachment0 = socket
            reverseTrail.Attachment1 = chassis[socket.Name .. "Edge"]
            reverseTrail.Parent = socket
        end
        if reverseTrail then
            reverseTrail.Enabled = reverseTrailing
        end
    end
end

--- 只切换默认碰撞的角色部件，保留其他系统为部件设置的专用组。
--- @param part Instance 角色新增、离开或切换乘坐状态时的部件。
--- @param group string 该部件应使用的碰撞组。
local function SetPlayerPartCollisionGroup(part, group)
    if not part:IsA("BasePart") then
        return
    end
    local previous = part.CollisionGroup
    if previous == "Default" or previous == PLAYER_COLLISION_GROUP or previous == RIDER_COLLISION_GROUP then
        part.CollisionGroup = group
    end
end

--- 上下车时切换角色碰撞组，新加入的角色部件也跟随当前状态。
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

--- 撞击时先给出声音和灰尘反馈，有伤害时才扩展裂纹或撞碎门。
--- @param gate table 门的场景节点和血量。
--- @param damage number 单次撞击伤害，等级不足时为零。
--- @param position Vector3 车头接触点。
--- @param direction Vector3 矿车前进方向。
--- @param strength number 随撞击速度变化的表现强度。
--- @return boolean 门是否已被撞碎。
local function HitGate(gate, damage, position, direction, strength)
    local remaining = math.max(0, gate.health - damage)
    if damage > 0 then
        gate.health = remaining
        UpdateHealth(gate)
    end

    local broken = remaining == 0
    gate.impact.Position = gate.barrier.CFrame:PointToObjectSpace(position)
    local sound = if broken then gate.breakSound else gate.hitSound
    sound:Play()
    gate.impact.Dust:Emit(math.round((if broken then 42 else 13) * strength))
    if damage == 0 then
        return false
    end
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
        if other == ride then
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
--- @param lanes table 按序排列的轨道。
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
        if other ~= ride and (other.lane == lane or other.switchTo == lane)
            and math.abs(other.distance - ride.distance) < GetClearance(ride, other) then
            return
        end
    end
    ride.switchTo = lane
    ride.switchStartedAt = now
    ride.switchProgress = 0
end

--- 自动返程时车头朝向起点，手动驾驶时保持出站朝向。
--- @param ride table 正在驾驶的矿车。
local function UpdateRideFacing(ride)
    local yaw = if ride.returning then math.pi else 0
    ride.orientation.CFrame = ride.dock.Rotation * CFrame.Angles(0, yaw, 0)
end

--- 共享矿门破碎时，按炸弹所在轨道的门框后沿清除前方障碍。
local function ClearBombsBehindGate(gate, clearDistance)
    for index = #bombs, 1, -1 do
        local bomb = bombs[index]
        for _, crossing in bomb.track.crossings do
            if crossing.gate == gate then
                local distance = bomb.distance - crossing.gateEnd
                if distance >= 0 and distance <= clearDistance then
                    table.remove(bombs, index)
                    bomb.marker:Destroy()
                end
                break
            end
        end
    end
end

--- 驱动矿车并在抵达矿洞或返程到站时卸客，按乘客等级结算撞门和回弹。
--- @param ride table 单条轨道的运行状态。
--- @param rides table 场景中的全部矿车。
--- @param tracks table 按序排列的轨道，用于返程避障。
--- @param damage number 单次撞击伤害。
--- @param deltaTime number 从上次更新到现在的秒数。
--- @param now number 服务器单调时钟。
local function StepRide(ride, rides, tracks, damage, deltaTime, now)
    if ride.returned then
        return
    end
    local occupant = ride.seat.Occupant
    if occupant ~= ride.rider then
        if ride.rider then
            SetCharacterCollisionGroup(ride.riderCharacter, PLAYER_COLLISION_GROUP)
            ride.bombPose = nil
            ride.seat:SetAttribute("MineBomb", nil)
            ride.rider = nil
            ride.riderCharacter = nil
            ride.riderPlayer = nil
            ride.upgrades = nil
            ride.returning = nil
            UpdateRideFacing(ride)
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
            ride.wasRidden = true
            ride.arrivingAtMine = false
            ride.arrivingAtStation = false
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
            ride.blockedImpactGate = nil
            ride.resumeAt = now
            ride.nextBombAt = now + BOMB_SPAWN_INTERVAL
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
            if ride.bombPose then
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
        local target = math.max(firstDistance, ride.retreatStart - ride.retreatDistance * eased)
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
        local templateName = GetCartTemplateName(strengthLevel)
        if templateName ~= ride.templateName then
            ReplaceCartBody(ride, ride.templates[templateName])
        end
    end
    local strength = WorkshopRules.GetLevel(strengthLevel)
    local blockedImpactGate = ride.blockedImpactGate
    if blockedImpactGate and (ride.throttle <= 0 or strength >= blockedImpactGate.requiredStrength) then
        ride.blockedImpactGate = nil
    end
    local forwardSpeed = if ride.chargeGate then CHARGE_SPEED else FORWARD_SPEED
    local acceleration = if ride.chargeGate then CHARGE_ACCELERATION else ACCELERATION
    local targetSpeed = if ride.returning then -FORWARD_SPEED * Numerical.cartReturnSpeedMultiplier
        elseif ride.blockedImpactGate then 0
        else ride.throttle * forwardSpeed
    targetSpeed *= ride.speedMultiplier
    if ride.speed * targetSpeed < 0 then
        targetSpeed = 0
    end
    local speedStep = (if targetSpeed == 0 then BRAKING else acceleration) * deltaTime
    ride.speed += math.clamp(targetSpeed - ride.speed, -speedStep, speedStep)
    local wantedDistance = ride.distance + ride.speed * deltaTime
    if ride.returning then
        local margin = ride.cartLength + MiningSettings.MineBombRadius
        for index, bomb in bombs do
            local gap = ride.distance - bomb.distance
            if (bomb.track == ride.lane or bomb.track == ride.switchTo) and gap >= -MiningSettings.MineBombRadius
                and wantedDistance <= bomb.distance + margin + MiningSettings.MineBombRadius then
                if not ride.switchTo then
                    RequestSwitch(tracks, rides, ride, -1)
                    if not ride.switchTo then
                        RequestSwitch(tracks, rides, ride, 1)
                    end
                end
                wantedDistance = math.max(wantedDistance, math.min(ride.distance, bomb.distance + margin))
                if wantedDistance == ride.distance then
                    ride.speed = 0
                end
                break
            end
        end
    end
    local nextDistance = LimitTravel(ride, rides, math.clamp(wantedDistance, firstDistance, ride.length))
    for gateIndex, crossing in ride.crossings do
        local gate = crossing.gate
        if ride.speed > 0 and ride.distance <= crossing.distance and nextDistance >= crossing.distance then
            -- 门的破损状态全服共享，通行仍使用当前乘客自己的已购等级。
            local blocked = strength < gate.requiredStrength
            local intact = gate.health > 0
            local position = ride.bumper.WorldPosition
            if intact and (crossing.front - position):Dot(ride.direction) > 0.8 then
                MoveCart(ride, crossing.distance)
                return
            end
            if blocked and ride.blockedGate ~= gate then
                ride.blockedGate = gate
                ride.owner:SetAttribute("TutorialGateName", gate.model.Name)
                ride.owner:SetAttribute("TutorialGateLevel", gate.requiredStrength)
                ride.riderPlayer:ShowLocalizedTips(TranslationTexts.RequiresStrength, {level = gate.requiredStrength})
            end
            if intact then
                local impactStrength = math.clamp(ride.speed / FORWARD_SPEED, 0.65, CHARGE_SPEED / FORWARD_SPEED)
                if blocked then
                    impactStrength *= 0.6
                    ride.blockedImpactGate = gate
                end
                local broken = HitGate(gate, if blocked then 0 else damage, position, ride.direction, impactStrength)
                ride.impactCount += 1
                -- X 的正负区分破门与回弹，Y 是强度，Z 标记等级不足以免触发蓄力特效。
                ride.seat:SetAttribute("MineGateImpact", Vector3.new(if broken then ride.impactCount else -ride.impactCount,
                    impactStrength, if blocked then 1 else 0))
                ride.chargeGate = if blocked or broken then nil else gate
                if not broken then
                    MoveCart(ride, crossing.distance)
                    ride.speed = 0
                    ride.retreatStart = ride.distance
                    ride.retreatDistance = if blocked then BLOCKED_RETREAT_DISTANCE else RETREAT_DISTANCE
                    ride.resumeAt = now + RETREAT_SECONDS
                    return
                end
                ClearBombsBehindGate(gate, BASE_GATE_BOMB_CLEAR_DISTANCE * ride.speedMultiplier)
                ride.riderPlayer:RequireComponent("SAnalyticsComp"):Record("GateBroken", "GateBroken")
            elseif blocked then
                ride.speed = 0
                MoveCart(ride, crossing.distance)
                return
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
    if nextDistance < ride.length then
        ride.arrivingAtMine = false
    elseif ride.distance < ride.length then
        ride.arrivingAtMine = true
    end
    if nextDistance > firstDistance then
        ride.arrivingAtStation = false
    elseif ride.distance > firstDistance then
        ride.arrivingAtStation = true
    end
    MoveCart(ride, nextDistance)
    local returningToStation = ride.returning or ride.arrivingAtStation
    local reachedStation = if returningToStation then nextDistance == firstDistance else ride.arrivingAtMine
    if reachedStation and (ride.drive.Position - ride.seat.Position).Magnitude < 0.75 then
        ride.returned = returningToStation
        ride.rider.Sit = false
    end
end

--- 生成炸弹前确认相邻轨道从换轨起点到越过炸弹都有通行空间。
--- @param track table? 待检查的相邻轨道。
--- @param ride table 正在驾驶的矿车。
--- @param rides table 当前路线上的全部矿车。
--- @param startDistance number 换轨起点的轨道距离。
--- @param endDistance number 越过炸弹后的轨道距离。
--- @return boolean 相邻轨道是否可用。
local function IsBombEscapeClear(track, ride, rides, startDistance, endDistance)
    if not track or endDistance >= track.length then
        return false
    end
    local margin = ride.cartLength + MiningSettings.MineBombRadius
    for index, bomb in bombs do
        if bomb.track == track and bomb.distance + margin >= startDistance and bomb.distance - margin <= endDistance then
            return false
        end
    end
    for index, other in rides do
        if other ~= ride and (other.lane == track or other.switchTo == track) then
            local clearance = GetClearance(ride, other)
            local projectedDistance = other.distance + other.speed * BOMB_WARNING_SECONDS
            if math.max(other.distance, projectedDistance) + clearance >= startDistance
                and math.min(other.distance, projectedDistance) - clearance <= endDistance then
                return false
            end
        end
    end
    return true
end

--- 服务端沿相邻物理帧之间的路径判定命中，并在留足换轨距离时生成炸弹。
--- @param ride table 当前载客的车辆。
--- @param tracks table 从左到右排列的轨道数据。
--- @param rides table 全部矿车，用于检查炸弹和相邻轨道的车距。
--- @param now number 服务器单调时钟。
local function StepBomb(ride, tracks, rides, now)
    local seat = ride.seat
    local rider = ride.rider
    if not rider or rider ~= seat.Occupant or not rider.Sit or rider.Health <= 0 then
        return
    end

    local position = seat.Position
    local previous = ride.previousTrapPosition
    ride.previousTrapPosition = position
    local movingBackward = ride.returning or ride.speed < 0 or (ride.speed == 0 and ride.throttle < 0)
    local radius = MiningSettings.MineBombRadius
    local margin = ride.cartLength + radius
    -- 按冲刺极速留出预警距离，避免低速或刚起步时把炸弹刷到车头。
    local warningDistance = margin + CHARGE_SPEED * ride.speedMultiplier * BOMB_WARNING_SECONDS
    local warning
    local nearestGap = math.huge
    for index, bomb in bombs do
        local center = bomb.pose.Position
        local from = Vector2.new(previous.X - center.X, previous.Z - center.Z)
        local travel = Vector2.new(position.X - previous.X, position.Z - previous.Z)
        local lengthSquared = travel:Dot(travel)
        local alpha = if lengthSquared > 0 then math.clamp(-from:Dot(travel) / lengthSquared, 0, 1) else 0
        local closest = from + travel * alpha
        if closest:Dot(closest) <= radius ^ 2 then
            table.remove(bombs, index)
            bomb.marker:Destroy()
            local explosion = Instance.new("Explosion")
            explosion.Position = center + Vector3.yAxis * (radius / 2)
            explosion.BlastPressure = 0
            explosion.DestroyJointRadiusPercent = 0
            explosion.ExplosionType = Enum.ExplosionType.NoCraters
            explosion.Parent = workspace
            Debris:AddItem(explosion, 2)

            ride.bombReturnAt = now + BOMB_EFFECT_SECONDS
            -- 等待回收期间，按停住的车座位置保留车距和换轨占位。
            ride.distance = (position - ride.lane.dock.Position):Dot(ride.direction)
            ride.speed = 0
            seat:SetAttribute("MineBombHit", true)
            ride.drive.Position = position
            seat.AssemblyLinearVelocity = Vector3.zero
            return
        end
        local gap = (center - position):Dot(ride.direction) * (if movingBackward then -1 else 1)
        if bomb.track == ride.lane and gap >= 0 and gap <= warningDistance
            and gap < nearestGap then
            nearestGap, warning = gap, bomb.pose
        end
    end
    if warning ~= ride.bombPose then
        ride.bombPose = warning
        seat:SetAttribute("MineBomb", warning)
    end
    if movingBackward or warning or ride.switchTo or now < ride.resumeAt
        or ride.distance < ride.cartLength + CART_GAP then
        return
    end

    local forwardSpeed = seat.AssemblyLinearVelocity:Dot(ride.direction)
    if now < ride.nextBombAt or forwardSpeed <= 0 then
        return
    end
    ride.nextBombAt = now + 0.25

    local track = ride.lane
    local seatDistance = (position - track.dock.Position):Dot(track.direction)
    local distance = seatDistance + warningDistance
    local escapeEnd = distance + margin
    if distance < ride.cartLength + CART_GAP + margin or escapeEnd >= track.length then
        return
    end
    for index, crossing in track.crossings do
        if distance + margin >= crossing.gateStart and distance - margin <= crossing.gateEnd then
            return
        end
    end
    -- 在所有轨道之间预留换轨空间，防止炸弹横排封路。
    local clearance = 2 * margin
    for index, bomb in bombs do
        if math.abs(distance - bomb.distance) < clearance then
            return
        end
    end
    for index, other in rides do
        if other ~= ride and math.abs(distance - other.distance) < clearance + math.abs(other.speed) * BOMB_WARNING_SECONDS then
            return
        end
    end
    local escapeStart = math.min(seatDistance, ride.distance)
    if not IsBombEscapeClear(tracks[track.laneIndex - 1], ride, rides, escapeStart, escapeEnd)
        and not IsBombEscapeClear(tracks[track.laneIndex + 1], ride, rides, escapeStart, escapeEnd) then
        return
    end

    local point = track.dock.Position + track.direction * distance
    local center = Vector3.new(point.X, track.railTop + 0.05, point.Z)
    ride.bombPose = CFrame.lookAlong(center, track.direction)
    local marker = Instance.new("CFrameValue")
    marker.Name = "MineBomb"
    marker.Value = ride.bombPose
    marker:AddTag("MineRailBomb")
    marker.Parent = game:GetService("ReplicatedStorage")
    table.insert(bombs, {track = track, distance = distance, pose = ride.bombPose, marker = marker})
    ride.nextBombAt = now + BOMB_SPAWN_INTERVAL
    seat:SetAttribute("MineBomb", ride.bombPose)
end

--- 回收矿车前恢复乘客角色碰撞，覆盖下车和回收发生在同一帧的情况。
--- @param ride table 即将回收的车辆。
local function DestroyRide(ride)
    if ride.riderCharacter then
        SetCharacterCollisionGroup(ride.riderCharacter, PLAYER_COLLISION_GROUP)
    end
    ride.seat.Parent:Destroy()
end

--- 爆炸特效开始后将乘客送回安全区，短暂由服务端同步落点和速度。
--- @param ride table 撞上炸弹的矿车状态。
--- @param character Model? 车主当前的角色，用于确认乘客期间未重生。
--- @param now number 服务器单调时钟。
--- @return boolean 本车是否已经回收，可以从车辆表移除。
local function StepBombReturn(ride, character, now)
    local rider = ride.rider
    local root = rider.RootPart
    if character ~= ride.riderCharacter or rider.Parent ~= character or rider.Health <= 0 or not root then
        DestroyRide(ride)
        return true
    end

    if now < ride.bombReturnAt and ride.seat.Occupant == rider then
        return false
    end
    rider.Sit = false
    DestroyRide(ride)
    local arrival = _G.SMiningManager:GetSafeZoneReturn()
    if arrival then
        local canSetOwner = root:CanSetNetworkOwnership()
        if canSetOwner then
            root:SetNetworkOwner(nil)
        end
        character:PivotTo(arrival)
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
        if canSetOwner then
            local player = ride.owner
            --- 等落点同步后释放物理控制权，避开这期间的重生或换座。
            task.delay(RETURN_OWNERSHIP_SECONDS, function()
                if player.Character == character and rider.RootPart == root and not rider.SeatPart
                    and root:IsDescendantOf(workspace) and root:CanSetNetworkOwnership() then
                    root:SetNetworkOwnershipAuto()
                end
            end)
        end
    else
        ride.riderPlayer:RequireComponent("SBaseComp"):PositionCharacter(character)
    end
    return true
end

--- 保持矿车的轨道朝向、高度与服务端物理所有权，速度由轨道目标位置控制。
--- @param seat Seat 车身和乘客焊接到的车座。
--- @return AlignPosition 沿轨道更新位置目标的物理约束。
--- @return AlignOrientation 去程与返程切换车头朝向的物理约束。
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
    return drive, orientation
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
        if ride.owner == player and not ride.bombReturnAt and occupant and occupant.Parent == character
            and occupant.Health > 0 then
            return ride
        end
    end
    return nil
end

--- 将门体或门框的包围盒投影到轨道上，为炸弹生成保留完整的过门空间。
--- @param part BasePart 要投影的门体或门框。
--- @param origin Vector3 轨道距离的起点。
--- @param direction Vector3 轨道的单位前进方向。
--- @return number 部件沿轨道的起点。
--- @return number 部件沿轨道的终点。
local function GetTrackPartBounds(part, origin, direction)
    local frame, size = part.CFrame, part.Size
    local center = (frame.Position - origin):Dot(direction)
    local halfLength = (math.abs(frame.RightVector:Dot(direction)) * size.X
        + math.abs(frame.UpVector:Dot(direction)) * size.Y
        + math.abs(frame.LookVector:Dot(direction)) * size.Z) / 2
    return center - halfLength, center + halfLength
end

--- 按矿洞门框放置矿石门，并绑定矿车乘坐、撞击、返程与回收。
function SMineRideService.Init()
    local route = FXLoader:FindFromWorkspace("Decorations.MineRailRide")
    if not route then
        return
    end

    for index, group in {PLAYER_COLLISION_GROUP, RIDER_COLLISION_GROUP} do
        if not PhysicsService:IsCollisionGroupRegistered(group) then
            PhysicsService:RegisterCollisionGroup(group)
        end
    end
    PhysicsService:CollisionGroupSetCollidable(RIDER_COLLISION_GROUP, PLAYER_COLLISION_GROUP, false)
    PhysicsService:CollisionGroupSetCollidable(RIDER_COLLISION_GROUP, RIDER_COLLISION_GROUP, false)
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
            doorway = doorway,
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
    local templates = FXLoader:Shared("Assets.Decorations.MinecartSkins")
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
            local doorStart, doorEnd = GetTrackPartBounds(gate.doorway, seat.Position, direction)
            local barrierStart, barrierEnd = GetTrackPartBounds(gate.barrier, seat.Position, direction)
            table.insert(crossings, {
                gate = gate,
                front = front,
                distance = (front - bumper.WorldPosition):Dot(direction),
                gateStart = math.min(doorStart, barrierStart),
                gateEnd = math.max(doorEnd, barrierEnd),
            })
        end
        table.sort(crossings, function(left, right)
            return left.distance < right.distance
        end)
        local track = {
            dock = seat.CFrame,
            wakeTemplate = seat.Parent.Chassis,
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
            local playerObject = _G.SPlayerObjectManager:GetPlayerObject(player.UserId)
            local strengthLevel = playerObject and playerObject:GetTableView(Fields.UpgradeWorkshop).strength
            if strengthLevel == nil then
                return
            end
            if previous then
                DestroyRide(table.remove(rides, previous))
            end
            local templateName = GetCartTemplateName(strengthLevel)
            local cart = templates[templateName]:Clone()
            cart.Name = "RunningCart"
            cart:PivotTo(track.dock + direction * start)
            cart.Parent = lane
            local ride = table.clone(track)
            ride.templates, ride.templateName = templates, templateName
            ride.owner, ride.lane = player, track
            ride.seat = cart.Seat
            ride.seat:SetAttribute("OwnerUserId", player.UserId)
            ride.seat.Disabled = false
            ride.seat.CanTouch = false
            ride.seat:SetAttribute("MineRideSeat", true)
            ride.prompt, ride.bumper = ride.seat.Board, ride.seat.Bumper
            ride.distance, ride.resumeAt, ride.impactCount = start, 0, 0
            ride.speed, ride.throttle, ride.throttleExpiresAt = 0, 0, 0
            ride.drive, ride.orientation = CreateCartDrive(ride.seat)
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

    --- 手动倒车沿轨道后退。取消自动返程后先等倒车输入松开，再恢复手动驾驶。
    --- @param userId number 网络层已认证的请求者 ID。
    --- @param throttle number 前进油门，0 或 1。
    --- @param backwardHeld boolean 是否按住倒车键或向后拉摇杆。
    FX.Network:RegClientMsgCallback("C2S_SetMineRideThrottle", function(userId, throttle, backwardHeld)
        if (throttle ~= 0 and throttle ~= 1) or type(backwardHeld) ~= "boolean" then
            return
        end
        local ride = GetRiddenCart(rides, userId)
        if not ride then
            return
        end
        if ride.returning then
            if backwardHeld then
                ride.returning = nil
                UpdateRideFacing(ride)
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
        ride.throttle = if backwardHeld then -1 else throttle
        if ride.throttle <= 0 then
            ride.blockedImpactGate = nil
        end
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
        UpdateRideFacing(ride)
        ride.seat:SetAttribute("AutoReturning", true)
        if ride.riderPlayer and ride.riderPlayer:GetNumber(Fields.CarriedOreGrade) > 0 then
            ride.riderPlayer:RequireComponent("SAnalyticsComp"):MiningAction("Return")
        end
        ride.throttle = 0
        ride.speed = math.min(ride.speed, 0)
        ride.retreatStart = nil
        ride.chargeGate = nil
    end)

    RunService.PreSimulation:Connect(function(deltaTime)
        local now = os.clock()
        for index = #rides, 1, -1 do
            local ride = rides[index]
            local character = ride.owner.Character
            local root = character and character:FindFirstChild("HumanoidRootPart")
            if ride.owner.Parent == Players and ride.bombReturnAt then
                if StepBombReturn(ride, character, now) then
                    table.remove(rides, index)
                end
            elseif ride.owner.Parent ~= Players or (not ride.seat.Occupant and (ride.returned or not root
                or (ride.wasRidden and _G.SMiningManager:IsInSafeZone(root.Position)))) then
                table.remove(rides, index)
                DestroyRide(ride)
            else
                StepRide(ride, rides, tracks, damage, math.min(deltaTime, 0.1), now)
                StepBomb(ride, tracks, rides, now)
                UpdateCartWake(ride)
            end
        end
    end)
end

return SMineRideService
