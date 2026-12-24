-- 手动驾驶和撞门回弹由驾驶端模拟，服务器裁定路径、车距和到站，并接管返程与纠偏。
local Debris = game:GetService("Debris")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local FX = _G.FX
local FXLoader = FX.Loader
local MiningSettings = FXLoader:RequireShared("Scripts.Game.Shared.MiningSettings")
local Fields = _G.PlayerDataConfig
local Tutorial = FXLoader:RequireShared("Scripts.Game.Shared.TutorialGuideConfig")
local WorkshopRules = FXLoader:RequireShared("Scripts.Game.Shared.UpgradeWorkshopRules")
local Numerical = FXLoader:RequireShared("Scripts.Game.Configs.NumericalConfig")
local GameConfig = _G.GameConfig
local Mine = FXLoader:RequireShared("Scripts.Game.Shared.GameEnum")
local Text = FX.Text
local TranslationTexts = Text.Define("MineRide", {
    RequiresStrength = "Upgrade minecart strength to level {level:int} to pass.",
})

local FORWARD_SPEED = WorkshopRules.BaseCartSpeed
local RETURN_ACCELERATION = Mine.MineReturnAcceleration
local RETURN_BRAKING = Mine.MineReturnBraking
local THROTTLE_TIMEOUT = 0.7
-- 撞门特效和受阻回退保留原有节奏，独立于巡航曲线。
local IMPACT_REFERENCE_SPEED = MiningSettings.MineImpactReferenceSpeed
local IMPACT_SPEED_CAP = MiningSettings.MineImpactSpeedCap
local CART_GAP = Mine.MineCartGap
local STATION_GAP = MiningSettings.MineStationGap
local CORRECTION_TOLERANCE = Mine.MineCorrectionTolerance
local SWITCH_SECONDS = Mine.MineSwitchSeconds
local MAX_RIDE_STEP = 0.1
local BOMB_SPAWN_INTERVAL = Mine.MineBombSpawnInterval
local BOMB_WARNING_SECONDS = Mine.MineBombWarningSeconds
local BOMB_EFFECT_SECONDS = Mine.MineBombEffectSeconds
local BASE_GATE_BOMB_NO_SPAWN_DISTANCE = Mine.MineBombSafeDistance
local RETURN_OWNERSHIP_SECONDS = 0.25
local PLAYER_COLLISION_GROUP = "MineRidePlayer"
local RIDER_COLLISION_GROUP = "MineRideRider"
local SPATIAL_EFFECT_TAG = "GameSpatialSoundEffect"
local GATE_COLLISION_GROUP = "MineRideGate"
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
    local boosting = driveDirection * longitudinalSpeed > 0 and speed >= 14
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

--- 复用朝向来车的墙面文字，终点封门留出两行更新说明的空间。
--- @param barrier BasePart 矿石门的碰撞面。
--- @param requiredStrength number? 通行所需的矿车力量等级，终点封门无等级。
local function CreateGateHUD(barrier, requiredStrength)
    local billboard = FXLoader:Here(barrier, "HUDAnchor.GateHUD")
    local label = FXLoader:Here(billboard, "RecommendedLevel")
    local hud = Instance.new("SurfaceGui")
    hud.Name = "GateHUD"
    hud.Face = Enum.NormalId.Back
    hud.AlwaysOnTop = false
    hud.LightInfluence = billboard.LightInfluence
    hud.MaxDistance = billboard.MaxDistance
    hud.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
    hud.PixelsPerStud = 8
    label.AnchorPoint = Vector2.new(0.5, 0.5)
    label.Position = UDim2.fromScale(0.5, 0.5)
    label.Size = UDim2.fromScale(0.9, if requiredStrength then 0.18 else 0.32)
    label.AutoLocalize = false
    label.Text = ""
    label:SetAttribute("RequiredStrength", requiredStrength)
    label:AddTag("MineGateLevel")
    label.Parent = hud
    hud.Parent = barrier
    billboard:Destroy()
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
    ride.target = target
    if not ride.manual and target ~= ride.drive.Position then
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
--- @return table? 限制返程里程的前车。
local function LimitTravel(ride, rides, targetDistance)
    local blocker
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
            local limit = math.min(ride.distance, other.distance + GetClearance(ride, other))
            if limit > targetDistance then
                targetDistance = limit
                blocker = other
            end
        end
    end
    return targetDistance, blocker
end

--- 只让本人正在乘坐的矿车向相邻且留有车距的轨道换轨。
--- @param lanes table 按序排列的轨道。
--- @param rides table 从左至右排列的停靠位置和车辆。
--- @param ride table 玩家当前乘坐的车辆。
--- @param direction number -1 为左，1 为右。
local function RequestSwitch(lanes, rides, ride, direction)
    local now = os.clock()
    if ride.switchTo or now < ride.resumeAt or ride.distance < ride.cartLength + Mine.MineSwitchStartGap then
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
    ride.switchDuration = if ride.returning then SWITCH_SECONDS else MiningSettings.MineRideSwitchSeconds
    ride.switchProgress = 0
end

--- 自动返程时车头朝向起点，手动驾驶时保持出站朝向。
--- @param ride table 正在驾驶的矿车。
local function UpdateRideFacing(ride)
    local yaw = if ride.returning then math.pi else 0
    ride.orientation.CFrame = ride.dock.Rotation * CFrame.Angles(0, yaw, 0)
end

--- 刷弹和自动返程都需要确认相邻轨道的整段绕行空间。
--- @param track table? 待检查的相邻轨道。
--- @param ride table 正在驾驶的矿车。
--- @param rides table 当前路线上的全部矿车。
--- @param startDistance number 检查区间的较小轨道距离。
--- @param endDistance number 检查区间的较大轨道距离。
--- @return boolean 相邻轨道是否可用。
local function IsBombEscapeClear(track, ride, rides, startDistance, endDistance)
    if not track or endDistance > track.length or (endDistance == track.length and not ride.returning) then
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

--- 返程遇到炸弹或前车时只借用整段畅通的相邻轨道，换轨完成前仍受原轨道车距限制。
--- @param tracks table 从左到右排列的轨道。
--- @param rides table 当前路线上的全部矿车。
--- @param ride table 正在自动返程的矿车。
--- @param escapeStart number 绕过障碍后需要保持畅通的最小里程。
local function TryReturnSwitch(tracks, rides, ride, escapeStart)
    for direction = -1, 1, 2 do
        local lane = tracks[ride.lane.laneIndex + direction]
        if IsBombEscapeClear(lane, ride, rides, escapeStart, ride.distance) then
            RequestSwitch(tracks, rides, ride, direction)
            if ride.switchTo then
                return
            end
        end
    end
end

--- 下车时先结算安全区交矿，再按背包格号选矿，避免漏掉刚入包的第一块矿石。
--- @param ride table 尚未清空原乘客记录的矿车。
local function EquipOreOnExit(ride)
    local rider = ride.rider
    local owner = ride.owner
    if not rider or owner.Parent ~= Players or owner.Character ~= ride.riderCharacter
        or rider.Parent ~= ride.riderCharacter or rider.Health <= 0 or not rider.RootPart
        or (rider.SeatPart and rider.SeatPart ~= ride.seat)
        or _G.SPlayerObjectManager:GetPlayerObject(owner.UserId) ~= ride.riderPlayer then
        return
    end

    ride.riderPlayer:RequireComponent("SMiningComp"):UpdateCarriedOre()
    local inventory = ride.riderPlayer:RequireComponent("FSInventoryComp")
    local items = ride.riderPlayer:GetTableView(Fields.Inventory)
    for grid = 1, inventory:GetTotalCapacity() do
        local item = items[tostring(grid)]
        local config = item and _G.ItemConfig.Data[item.itemId]
        if config and config.Type == "Ore" then
            inventory:EquipReceivedItem(item.itemId, rider)
            return
        end
    end
end

--- 手动驾驶只由已核实的乘客模拟，交接时把服务端约束放回最后一次确认的位置。
--- @param ride table 当前车辆。
--- @param manual boolean 是否交给驾驶者模拟。
local function SetManualDrive(ride, manual)
    if ride.manual == manual then
        return
    end
    local seat = ride.seat
    if not seat:CanSetNetworkOwnership() then
        return
    end
    if not manual then
        ride.drive.Position = ride.target or seat.Position
    end
    seat:SetNetworkOwner(if manual then ride.owner else nil)
    ride.manual = manual
    seat:SetAttribute("RideManual", manual)
end

--- 以实际车座位置检查本帧扫过的轨道，提前把车距、未达标矿门和终点限制交给驾驶端。
--- @param ride table 处于手动驾驶状态的矿车。
--- @param rides table 全部矿车。
--- @param strength number 当前力量等级。
--- @param maxSpeed number 本车极速。
--- @return number 服务端用于过门和到站判断的轨道距离。
local function ReadManualDistance(ride, rides, strength, maxSpeed)
    local start = ride.cartLength + STATION_GAP
    local lower = LimitTravel(ride, rides, start)
    local upper = LimitTravel(ride, rides, ride.length)
    local bounce
    for index, crossing in ride.crossings do
        if crossing.distance >= ride.distance and strength < crossing.gate.requiredStrength then
            if crossing.distance <= upper then
                upper = crossing.distance
                local target = math.clamp(crossing.retreatTarget, lower, upper)
                local duration = math.max(MiningSettings.MineGateRetreatMinSeconds,
                    (upper - target) / MiningSettings.MineGateRetreatSpeed)
                bounce = Vector3.new(upper - start, target - start, duration)
            end
            break
        end
    end
    -- 仅在实际限位是未达标矿门时预发回弹路径，跟车和终点停车不触发。
    if ride.bounce ~= bounce then
        ride.bounce = bounce
        ride.seat:SetAttribute("RideGateBounce", bounce)
    end
    local bounds = Vector3.new(lower - start, upper - start, maxSpeed)
    if bounds ~= ride.bounds then
        ride.bounds = bounds
        ride.seat:SetAttribute("RideRange", bounds)
    end
    local position = (ride.seat.Position - ride.dock.Position):Dot(ride.direction)
    local speed = ride.seat.AssemblyLinearVelocity:Dot(ride.direction)
    ride.speed = math.clamp(speed, -maxSpeed, maxSpeed)
    -- 物理约束趋近端点时存在小数误差，按行驶方向吸附到精确的门面或停车线。
    if position >= upper - (if bounce then 0.8 else 0.1) and (ride.throttle > 0 or speed > 0) then
        return upper
    elseif position <= lower + 0.1 and (ride.throttle < 0 or speed < 0) then
        return lower
    end
    return math.clamp(position, lower, upper)
end

--- 手动驾驶检查同步车身，受阻时按下发的回弹曲线校验，自动返程由服务器驱动。
--- @param ride table 单条轨道的运行状态。
--- @param rides table 场景中的全部矿车。
--- @param tracks table 按序排列的轨道，用于返程避障。
--- @param deltaTime number 从上次更新到现在的秒数。
--- @param now number 服务器单调时钟。
local function StepRide(ride, rides, tracks, deltaTime, now)
    if ride.returned then
        return
    end
    local occupant = ride.seat.Occupant
    if occupant ~= ride.rider then
        if ride.rider then
            SetManualDrive(ride, false)
            SetCharacterCollisionGroup(ride.riderCharacter, PLAYER_COLLISION_GROUP)
            EquipOreOnExit(ride)
            ride.bombPose = nil
            ride.seat:SetAttribute("MineBomb", nil)
            ride.rider = nil
            ride.riderCharacter = nil
            ride.riderPlayer = nil
            ride.upgrades = nil
            ride.returning = nil
            ride.homeOnArrival = nil
            ride.tutorialReturn = nil
            ride.seat:SetAttribute("TutorialReturn", nil)
            UpdateRideFacing(ride)
            ride.seat:SetAttribute("AutoReturning", nil)
            ride.waitingForBrakeRelease = nil
            ride.throttle = 0
            ride.speedLimit = nil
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
            ride.blockedImpactGate = nil
            ride.resumeAt = now
            ride.nextBombAt = now + BOMB_SPAWN_INTERVAL
            ride.previousTrapPosition = ride.seat.Position
        end
    end

    if not ride.rider then
        return
    end

    if ride.switchTo then
        local alpha = math.min(1, (now - ride.switchStartedAt) / ride.switchDuration)
        ride.switchProgress = if ride.returning then alpha * alpha * (3 - 2 * alpha) else alpha
        if alpha == 1 then
            ride.lane = ride.switchTo
            if ride.bombPose then
                ride.riderPlayer:RequireComponent("SAnalyticsComp"):Record("TrapSwitch", "TrapSwitch")
            end
            ride.switchTo = nil
        end
    end

    -- 保留其他矿车的起点站位，换过轨的车可倒车至站位前方。
    local firstDistance = ride.cartLength + STATION_GAP
    if ride.retreatStart then
        local remaining = math.clamp((ride.resumeAt - now) / ride.retreatDuration, 0, 1)
        local target = ride.retreatTarget + (ride.retreatStart - ride.retreatTarget) * remaining ^ 2
        local distance = LimitTravel(ride, rides, math.min(ride.distance, target))
        MoveCart(ride, distance)
        if ride.manual and (distance > target or (remaining == 0
            and math.abs((ride.seat.Position - ride.target):Dot(ride.direction)) > CORRECTION_TOLERANCE)) then
            ride.correcting = true
            SetManualDrive(ride, false)
        end
        if remaining > 0 and distance <= target then
            return
        end
        ride.retreatStart = nil
        ride.resumeAt = now
    end

    if now >= ride.throttleExpiresAt then
        ride.throttle = 0
    end
    local strengthLevel = ride.upgrades.strength
    if strengthLevel == nil then
        ride.rider.Sit = false
        return
    end
    if ride.strengthLevel ~= strengthLevel then
        ride.strengthLevel = strengthLevel
        -- 驾驶端仅用此上限预播破门，实际通行仍逐门校验。
        ride.seat:SetAttribute("RideMaxZone", WorkshopRules.GetMaxReachableMineLevel(strengthLevel))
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
    local maxSpeed = FORWARD_SPEED * ride.speedMultiplier
    -- 换轨途中服务端不会接受下一次换轨，通知驾驶端同步暂停新轨道预测。
    local steer = Vector3.new((ride.switchTo or ride.lane).laneIndex, ride.steerRequest or 0, if ride.switchTo then 1 else 0)
    if steer ~= ride.steer then
        ride.steer = steer
        ride.seat:SetAttribute("RideSteer", steer)
    end
    if ride.correcting then
        -- 载人车在约束下会有稳定的高度偏差，轨道对齐后不能因此一直扣住驾驶权。
        local offset = ride.seat.Position - ride.target
        if Vector2.new(offset.X, offset.Z).Magnitude < 0.75 and math.abs(offset.Y) <= CORRECTION_TOLERANCE then
            ride.correcting = nil
        end
    end
    SetManualDrive(ride, not ride.returning and not ride.blockedImpactGate
        and not ride.waitingForBrakeRelease and not ride.correcting)
    local targetSpeed = if ride.returning then -maxSpeed * Numerical.cartReturnSpeedMultiplier
        elseif ride.blockedImpactGate or ride.correcting then 0
        else ride.throttle * math.min(ride.speedLimit or maxSpeed, maxSpeed)
    if ride.speed * targetSpeed < 0 then
        targetSpeed = 0
    end
    local wantedDistance
    if ride.manual then
        wantedDistance = ReadManualDistance(ride, rides, strength, maxSpeed)
    else
        -- 自动返程的加速度与动力满速同比增长，保持各等级从静止到双倍满速的时间一致。
        local rate = if targetSpeed == 0 then RETURN_BRAKING
            elseif ride.returning then RETURN_ACCELERATION * ride.speedMultiplier
            else RETURN_ACCELERATION
        local speedStep = rate * deltaTime
        ride.speed += math.clamp(targetSpeed - ride.speed, -speedStep, speedStep)
        wantedDistance = ride.distance + ride.speed * deltaTime
    end
    if ride.returning then
        local radius = MiningSettings.MineBombRadius
        local margin = ride.cartLength + radius
        local nearest
        for index, bomb in bombs do
            if (bomb.track == ride.lane or bomb.track == ride.switchTo)
                and bomb.distance <= ride.distance + radius and (not nearest or bomb.distance > nearest.distance) then
                nearest = bomb
            end
        end
        if nearest then
            local stopDistance = nearest.distance + margin
            -- 本帧还未横移，按返程速度为后续完整换轨留出距离。
            local switchDistance = math.max(-ride.speed, -targetSpeed) * SWITCH_SECONDS
            if not ride.switchTo and wantedDistance <= stopDistance + switchDistance + radius then
                TryReturnSwitch(tracks, rides, ride, math.max(firstDistance, nearest.distance - margin))
            end
            -- 邻轨被堵或临近炸弹才开始横移时，仍保护两条占用轨道。
            if wantedDistance <= stopDistance then
                wantedDistance = math.max(wantedDistance, math.min(ride.distance, stopDistance))
                if wantedDistance == ride.distance then
                    ride.speed = 0
                end
            end
        end
    end
    local nextDistance, blocker = LimitTravel(ride, rides, math.clamp(wantedDistance, firstDistance, ride.length))
    if ride.returning and blocker and not ride.switchTo then
        -- 同轨前车可能一直停在站台。确认能绕到前车另一侧后再换轨，邻轨被占用时继续等候。
        TryReturnSwitch(tracks, rides, ride, math.max(firstDistance, blocker.distance - GetClearance(ride, blocker)))
    end
    for gateIndex, crossing in ride.crossings do
        local gate = crossing.gate
        if (nextDistance > ride.distance or ride.speed > 0) and ride.distance <= crossing.distance
            and nextDistance >= crossing.distance then
            -- 每次过门都复核动力，首次达标时仅记录车主本趟的破门状态。
            local blocked = strength < gate.requiredStrength
            if blocked or not ride.owner:GetAttribute(gate.breakKey) then
                local position = ride.bumper.WorldPosition
                -- 达标时按本帧扫过的门面直接放行，只有受阻才等物理车头追上停车点。
                if blocked and not ride.manual and (crossing.front - position):Dot(ride.direction) > 0.8 then
                    MoveCart(ride, crossing.distance)
                    return
                end
                local impactStrength = math.clamp(ride.speed / IMPACT_REFERENCE_SPEED, 0.65, IMPACT_SPEED_CAP / IMPACT_REFERENCE_SPEED)
                if blocked then
                    impactStrength *= 0.6
                end
                local contact = gate.barrier.CFrame:PointToObjectSpace(position)
                ride.impactCount += 1
                ride.seat:SetAttribute("MineGateImpact", Vector3.new(if blocked then -ride.impactCount else ride.impactCount,
                    impactStrength, if blocked then 1 else 0))
                if blocked then
                    -- 手动驾驶端同步模拟回弹，服务端仍裁定回退路径，车距受限时接管。
                    gate.impact.Position = contact
                    gate.hitSound:Play()
                    gate.impact.Dust:Emit(math.round(13 * impactStrength))
                    MoveCart(ride, crossing.distance)
                    ride.speed = 0
                    ride.blockedImpactGate = gate
                    ride.retreatStart = ride.distance
                    ride.retreatTarget = LimitTravel(ride, rides, math.clamp(crossing.retreatTarget, firstDistance, ride.distance))
                    ride.retreatDuration = math.max(MiningSettings.MineGateRetreatMinSeconds,
                        (ride.distance - ride.retreatTarget) / MiningSettings.MineGateRetreatSpeed)
                    ride.resumeAt = now + ride.retreatDuration
                    ride.owner:SetAttribute("TutorialGateName", gate.model.Name)
                    ride.owner:SetAttribute("TutorialGateLevel", gate.requiredStrength)
                    local progress = ride.riderPlayer:GetTableView(Fields.TutorialProgress)
                    if progress.Reached["11"] or progress.Hidden then
                        ride.riderPlayer:ShowLocalizedTips(TranslationTexts.RequiresStrength, {level = gate.requiredStrength})
                    end
                    return
                end
                -- 门面内的撞击坐标和表现强度供车主播放本地碎裂效果。
                ride.owner:SetAttribute(gate.breakKey, Vector3.new(contact.X, contact.Y, impactStrength))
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
    if nextDistance < ride.length then
        ride.arrivingAtMine = false
    elseif ride.distance < ride.length then
        ride.arrivingAtMine = true
    end
    if nextDistance > firstDistance then
        ride.arrivingAtStation = false
    elseif ride.distance > firstDistance and (not ride.manual or ride.throttle < 0 or ride.speed < -0.1) then
        ride.arrivingAtStation = true
    end
    MoveCart(ride, nextDistance)
    -- 复制延迟或异常位移导致越过允许区间时，先收回控制，回到核准轨道再交还。
    if ride.manual and (ride.seat.Position - ride.target).Magnitude > (tracks[3].dock.Position - tracks[2].dock.Position).Magnitude + CORRECTION_TOLERANCE then
        ride.correcting = true
        ride.speed = 0
        SetManualDrive(ride, false)
        return
    end
    -- 接管时车身可能停在停车线前，沿用返站容差，仍需等实际车身进入站台。
    local nearHome = ride.homeOnArrival and not ride.returning and not ride.switchTo
        and nextDistance - firstDistance <= Mine.MineStopTolerance
    local returningToStation = ride.returning or ride.arrivingAtStation or nearHome
    local reachedStation = if returningToStation then nextDistance == firstDistance or nearHome else ride.arrivingAtMine
    if not reachedStation then
        return
    end
    -- 返站时车身可能受站台碰撞限制。仅在停车线附近已停稳且乘客能交矿时允许带偏差离座。
    local target = if nearHome then ride.lane.dock.Position + ride.direction * firstDistance else ride.target
    local offset = (target - ride.seat.Position).Magnitude
    local root = ride.rider.RootPart
    if offset < 0.75 or (returningToStation and offset <= Mine.MineStopTolerance and not ride.switchTo
        and ride.seat.AssemblyLinearVelocity.Magnitude < 1 and root and _G.SMiningManager:IsInSafeZone(root.Position)) then
        ride.returned = returningToStation
        ride.rider.Sit = false
    end
end

--- 服务端沿相邻物理帧之间的路径判定命中，并在留足换轨距离时生成炸弹。
--- @param ride table 当前载客的车辆。
--- @param tracks table 从左到右排列的轨道数据。
--- @param rides table 全部矿车，用于检查炸弹和相邻轨道的车距。
--- @param now number 服务器单调时钟。
--- @param wasRetreating boolean 本帧开始时是否仍处于撞门回退。
local function StepBomb(ride, tracks, rides, now, wasRetreating)
    local seat = ride.seat
    local rider = ride.rider
    if not rider or rider ~= seat.Occupant or not rider.Sit or rider.Health <= 0 then
        return
    end

    local position = seat.Position
    local previous = ride.previousTrapPosition
    ride.previousTrapPosition = position
    -- 起止帧都只更新车座位置，不补判回退途中经过的炸弹。
    if wasRetreating or ride.retreatStart then
        if ride.bombPose then
            ride.bombPose = nil
            seat:SetAttribute("MineBomb", nil)
        end
        return
    end
    local movingBackward = ride.returning or ride.speed < 0 or (ride.speed == 0 and ride.throttle < 0)
    local radius = MiningSettings.MineBombRadius
    local margin = ride.cartLength + radius
    -- 去程和返程使用相同的预警距离，不随撞击特效参数变化。
    local warningDistance = margin + Mine.MineBombWarningSpeed * ride.speedMultiplier * BOMB_WARNING_SECONDS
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

            -- 独立声源留在爆点，矿车回收后仍能播完。
            local source = Instance.new("Attachment")
            source.Parent = workspace.Terrain
            source.WorldPosition = explosion.Position
            local sound = Instance.new("Sound")
            sound.SoundId = "rbxasset://sounds/impact_explosion_03.mp3"
            sound:AddTag(SPATIAL_EFFECT_TAG)
            sound.Parent = source
            sound:Play()
            Debris:AddItem(source, 5)

            ride.bombReturnAt = now + BOMB_EFFECT_SECONDS
            SetManualDrive(ride, false)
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
        or ride.distance < ride.cartLength + STATION_GAP then
        return
    end

    local forwardSpeed = seat.AssemblyLinearVelocity:Dot(ride.direction)
    if now < ride.nextBombAt or forwardSpeed <= 0 then
        return
    end
    ride.nextBombAt = now + Mine.MineBombRetrySeconds

    local track = ride.lane
    local seatDistance = (position - track.dock.Position):Dot(track.direction)
    local distance = seatDistance + warningDistance
    -- 去程从低里程侧接近，返程从高里程侧接近。为完整换轨和一次判定步长留出空间。
    local baseReturnSpeed = FORWARD_SPEED * Numerical.cartReturnSpeedMultiplier
    local returnSpeed = baseReturnSpeed * ride.speedMultiplier
    local clearance = 2 * margin
    for index, other in rides do
        if other ~= ride and math.abs(distance - other.distance) < clearance + math.abs(other.speed) * BOMB_WARNING_SECONDS then
            return
        end
        if other.returning and other.distance >= distance then
            local speed = math.max(-other.speed, baseReturnSpeed * other.speedMultiplier)
            local lead = other.cartLength + 2 * radius + speed * (SWITCH_SECONDS + MAX_RIDE_STEP)
            if (other.lane == track or other.switchTo == track) and other.distance - distance <= lead then
                return
            end
            returnSpeed = math.max(returnSpeed, speed)
        end
    end
    local escapeEnd = distance + margin + radius + returnSpeed * (SWITCH_SECONDS + MAX_RIDE_STEP)
    if distance < ride.cartLength + STATION_GAP + margin or escapeEnd >= track.length then
        return
    end
    -- 门前允许刷新到炸弹边缘接近门框，门后按车速倍率预留通行距离。
    local noSpawnDistance = BASE_GATE_BOMB_NO_SPAWN_DISTANCE * ride.speedMultiplier
    for index, crossing in track.crossings do
        if distance + radius >= crossing.gateStart and distance <= crossing.gateEnd + noSpawnDistance then
            return
        end
    end
    -- 在所有轨道之间预留换轨空间，防止炸弹横排封路。
    for index, bomb in bombs do
        if math.abs(distance - bomb.distance) < clearance
            or (bomb.escapeLane == track and distance >= bomb.escapeStart and distance <= bomb.escapeEnd) then
            return
        end
    end
    local escapeStart = math.min(seatDistance, ride.distance, distance - margin)
    local escapeLane = tracks[track.laneIndex - 1]
    if not IsBombEscapeClear(escapeLane, ride, rides, escapeStart, escapeEnd) then
        escapeLane = tracks[track.laneIndex + 1]
        if not IsBombEscapeClear(escapeLane, ride, rides, escapeStart, escapeEnd) then
            return
        end
    end

    local point = track.dock.Position + track.direction * distance
    local center = Vector3.new(point.X, track.railTop + 0.05, point.Z)
    ride.bombPose = CFrame.lookAlong(center, track.direction)
    local marker = Instance.new("CFrameValue")
    marker.Name = "MineBomb"
    marker.Value = ride.bombPose
    marker:AddTag("MineRailBomb")
    marker.Parent = game:GetService("ReplicatedStorage")
    -- 后续刷弹不得占用已选绕行段，炸弹移除时同步释放。
    table.insert(bombs, {
        track = track, distance = distance, pose = ride.bombPose, marker = marker,
        escapeLane = escapeLane, escapeStart = escapeStart - margin, escapeEnd = escapeEnd + margin,
    })
    ride.nextBombAt = now + BOMB_SPAWN_INTERVAL
    seat:SetAttribute("MineBomb", ride.bombPose)
end

--- 回收矿车时结束本趟行程，重置车主撞碎的矿门。矿区临时下车不回收。
--- @param ride table 即将回收的车辆。
local function DestroyRide(ride)
    for index, crossing in ride.crossings do
        local key = crossing.gate.breakKey
        if ride.owner:GetAttribute(key) then
            ride.owner:SetAttribute(key, nil)
        end
    end
    if ride.riderCharacter then
        SetCharacterCollisionGroup(ride.riderCharacter, PLAYER_COLLISION_GROUP)
    end
    ride.seat.Parent:Destroy()
end

--- 离座后由服务端同步落点，交还控制权后仍检查客户端首轮物理同步。
--- @param ride table 已解除座位连接的矿车。
--- @param root BasePart 原乘客当前角色的根节点。
--- @param stationExit Vector3? 自动回家时的下车位置，炸弹送回安全区时不校正。
local function HoldReturnOwnership(ride, root, stationExit)
    local held = root:CanSetNetworkOwnership()
    if held then
        root:SetNetworkOwner(nil)
    end
    local player, character, rider = ride.owner, ride.riderCharacter, ride.rider
    task.delay(RETURN_OWNERSHIP_SECONDS, function()
        if player.Character ~= character or rider.RootPart ~= root or rider.SeatPart
            or not root:IsDescendantOf(workspace) or not root:CanSetNetworkOwnership() then
            return
        end
        if held then
            root:SetNetworkOwnershipAuto()
        end
        if not stationExit or player.Parent ~= Players then
            return
        end

        -- 自动分配可能晚于调用帧。覆盖所有权交接和往返同步，期间不锁定玩家移动。
        local deadline = os.clock() + 2 * (RETURN_OWNERSHIP_SECONDS + player:GetNetworkPing())
        local exitRadius = ride.cartLength / 2 + Mine.MineStopTolerance
        repeat
            if player.Parent ~= Players or player.Character ~= character or rider.RootPart ~= root
                or rider.Health <= 0 or rider.Sit or rider.SeatPart or root.Anchored
                or not root:IsDescendantOf(workspace) then
                return
            end
            if (root.Position - stationExit).Magnitude <= exitRadius then
                if _G.SPlayerObjectManager:GetPlayerObject(player.UserId) == ride.riderPlayer then
                    -- 只重新定位一次，不重复交矿、装备、推进教程或再次启动落点检查。
                    HoldReturnOwnership(ride, root, nil)
                    ride.riderPlayer:RequireComponent("SBaseComp"):PlaceAtBase(character)
                end
                return
            end
            RunService.Heartbeat:Wait()
        until os.clock() >= deadline
    end)
end

--- 等本帧物理模拟完成离座和车体回收，再定位原乘客，避免座位的最后一次位置更新覆盖落点。
--- @param ride table 已到达营地并回收的自动返程矿车。
local function FinishReturnHome(ride)
    local player, character, rider = ride.owner, ride.riderCharacter, ride.rider
    local root = rider.RootPart
    if player.Parent ~= Players or player.Character ~= character or rider.Parent ~= character
        or not root or rider.Health <= 0 or rider.SeatPart
        or _G.SPlayerObjectManager:GetPlayerObject(player.UserId) ~= ride.riderPlayer then
        return
    end
    HoldReturnOwnership(ride, root, root.Position)
    local placed = ride.riderPlayer:RequireComponent("SBaseComp"):PlaceAtBase(character)
    if placed and ride.tutorialReturn and not ride.riderPlayer:GetTableView(Fields.TutorialProgress).ReturnedHome then
        ride.riderPlayer:SetTableFields(Fields.TutorialProgress, {ReturnedHome = true})
    end
    EquipOreOnExit(ride)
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
        HoldReturnOwnership(ride, root, nil)
        character:PivotTo(arrival)
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
    else
        ride.riderPlayer:RequireComponent("SBaseComp"):PositionCharacter(character)
    end
    EquipOreOnExit(ride)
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
    drive.Name = "RailDrive"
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
        -- 已到站至座位清空之间不再接受延迟的手动输入，避免撤销本次回家。
        if ride.owner == player and not ride.returned and not ride.bombReturnAt and occupant and occupant.Parent == character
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

--- 布置矿门、记录第三轨引导点并绑定三轨矿车的乘坐、撞击、返程与回收。
function SMineRideService.Init()
    local route = FXLoader:FindFromWorkspace("Decorations.MineRailRide")
    if not route then
        return
    end

    for index, group in {PLAYER_COLLISION_GROUP, RIDER_COLLISION_GROUP, GATE_COLLISION_GROUP} do
        if not PhysicsService:IsCollisionGroupRegistered(group) then
            PhysicsService:RegisterCollisionGroup(group)
        end
    end
    PhysicsService:CollisionGroupSetCollidable(RIDER_COLLISION_GROUP, PLAYER_COLLISION_GROUP, false)
    PhysicsService:CollisionGroupSetCollidable(RIDER_COLLISION_GROUP, RIDER_COLLISION_GROUP, false)
    -- 步行角色仍被门挡住，矿车和乘客的通行由轨道判定控制。
    PhysicsService:CollisionGroupSetCollidable(GATE_COLLISION_GROUP, RIDER_COLLISION_GROUP, false)
    PhysicsService:CollisionGroupSetCollidable(GATE_COLLISION_GROUP, "Default", false)
    Players.PlayerAdded:Connect(WatchPlayerCollision)
    for index, player in Players:GetPlayers() do
        WatchPlayerCollision(player)
    end

    local mine = FXLoader:Workspace("BlockMeshs.mine")
    local gateFolder = FXLoader:Here(route, "Gates")
    local gateTemplates = FXLoader:Shared("Assets.Decorations.MineRailGates")
    local gates = {}
    for levelId, config in GameConfig.MineLevelData do
        if not config.GateTemplate then
            continue
        end
        local doorway = FXLoader:Here(mine, config.DoorwayPath)
        local template = FXLoader:Here(gateTemplates, config.GateTemplate)
        local model = template:Clone()
        model.Name = string.format("Zone%02d", levelId)
        model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
        model:SetAttribute("Zone", levelId)
        -- 保留门相对出口门框的安装偏移，跟随门框的位置和朝向。
        model:PivotTo(doorway.CFrame * template:GetAttribute("DoorwayOffset"))
        local barrier = FXLoader:Here(model, "Barrier")
        barrier.CollisionGroup = GATE_COLLISION_GROUP
        local wall = FXLoader:Here(model, "StoneBlocks")
        local material = Enum.Material[config.GateMaterial]
        local color = Color3.fromHex(config.GateColor)
        for stoneIndex, stone in wall:GetChildren() do
            stone.Material = material
            stone.Color = stone.Color:Lerp(color, 0.8)
        end
        -- 入口门挡住的是上一矿区的出口，回弹到该矿区的采矿区中心。
        local oreZone = FXLoader:Workspace(GameConfig.MineLevelOreData[levelId - 1].ZonePath)
        local gate = {
            model = model,
            retreatCenter = oreZone.Position,
            doorway = doorway,
            barrier = barrier,
            breakKey = "MineGateBroken" .. model.Name,
            impact = FXLoader:Here(barrier, "Impact"),
            hitSound = FXLoader:Here(barrier, "Impact.HitSound"),
            requiredStrength = WorkshopRules.GetMineRequiredStrength(levelId),
        }
        CreateGateHUD(barrier, gate.requiredStrength)
        gate.hitSound:AddTag(SPATIAL_EFFECT_TAG)
        FXLoader:Here(barrier, "Impact.BreakSound"):AddTag(SPATIAL_EFFECT_TAG)
        model:AddTag("MineRideGate")
        model.Parent = gateFolder
        table.insert(gates, gate)
    end

    -- 终点在停车线外，保留实体碰撞，不注册为可破坏门，也不参与矿区解锁。
    local lastLevel = #GameConfig.MineLevelData
    local exitBeam = FXLoader:Here(mine, string.format("Level%d.RearConnection.ConnectionBeam", lastLevel))
    local endTemplate = FXLoader:Here(gateTemplates, GameConfig.MineLevelData[lastLevel].GateTemplate)
    local endGate = endTemplate:Clone()
    endGate.Name = "MineEnd"
    endGate.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
    endGate:PivotTo(exitBeam.CFrame * endTemplate:GetAttribute("DoorwayOffset"))
    local endBarrier = FXLoader:Here(endGate, "Barrier")
    endBarrier.CanCollide = true
    endBarrier.CollisionGroup = "Default"
    CreateGateHUD(endBarrier, nil)
    endGate.Parent = gateFolder

    local rides = {}
    local templates = FXLoader:Shared("Assets.Decorations.MinecartSkins")
    local tracks = {}
    local laneFolder = FXLoader:Here(route, "Lanes")
    local lanes = laneFolder:GetChildren()
    table.sort(lanes, function(left, right)
        return left.Name < right.Name
    end)
    for laneIndex, lane in lanes do
        local seat = FXLoader:Here(lane, "Cart.Seat")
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
                retreatTarget = (gate.retreatCenter - seat.Position):Dot(direction),
                gateStart = math.min(doorStart, barrierStart),
                gateEnd = math.max(doorEnd, barrierEnd),
            })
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
        if lane.Name == "Lane3" then
            -- 远处的刷矿地面可能尚未流送到客户端，提前将各矿区中心投影到靠近矿石的第三轨。
            for levelId, config in GameConfig.MineLevelOreData do
                local zone = FXLoader:Workspace(config.ZonePath)
                local distance = (zone.Position - seat.Position):Dot(direction)
                local point = seat.Position + direction * distance
                laneFolder:SetAttribute("GuideZone" .. levelId, Vector3.new(point.X, track.railTop, point.Z))
            end
        end
        -- 两侧车仅用于记录轨道坐标，运行时不保留车身、碰撞和上车交互。
        if lane.Name ~= "Lane2" then
            seat.Parent:Destroy()
            continue
        end
        -- 步行越过停车线才算进矿，返站下车后结束本趟指引。
        local spacing = (track.dock.Position - tracks[1].dock.Position).Magnitude
        laneFolder:SetAttribute("GuideHalfWidth", spacing * 1.5)
        laneFolder:SetAttribute("GuideStart", track.dock + direction * (track.cartLength + STATION_GAP))
        track.wakeTemplate = seat.Parent.Chassis
        seat.Disabled = true
        local prompt = FXLoader:Here(seat, "Board")
        prompt.HoldDuration = MiningSettings.MineRideHoldSeconds
        prompt.Triggered:Connect(function(player)
            local character = player.Character
            local humanoid = character and character:FindFirstChildOfClass("Humanoid")
            local root = humanoid and humanoid.RootPart
            if not root or root.Anchored or humanoid.Health <= 0 or humanoid.SeatPart
                or (root.Position - seat.Position).Magnitude > prompt.MaxActivationDistance then
                return
            end
            local start = track.cartLength + STATION_GAP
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
            ride.seat:SetAttribute("RideStart", track.dock.Position + direction * start)
            ride.seat:SetAttribute("RideDirection", track.direction)
            ride.seat:SetAttribute("RideLaneStep", tracks[3].dock.Position - track.dock.Position)
            ride.seat.Disabled = false
            ride.seat.CanTouch = false
            ride.seat:SetAttribute("MineRideSeat", true)
            ride.prompt, ride.bumper = ride.seat.Board, ride.seat.Bumper
            ride.prompt.HoldDuration = MiningSettings.MineRideHoldSeconds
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

    --- 接管驾驶只停掉自动驾驶，到站回家请求保留到本次离座。
    --- @param ride table 当前正在自动返程的矿车。
    local function CancelReturn(ride)
        ride.returning = nil
        ride.seat:SetAttribute("AutoReturning", nil)
        UpdateRideFacing(ride)
        ride.speed = 0
    end

    --- 主动下车先取消接送，避免在站台离座时触发自动回家。
    --- @param userId number 网络层认证的乘客 ID。
    FX.Network:RegClientMsgCallback("C2S_ExitMineRide", function(userId)
        local ride = GetRiddenCart(rides, userId)
        if ride then
            ride.returnOnBoard = nil
            ride.homeOnArrival = nil
            ride.tutorialReturn = nil
            ride.seat:SetAttribute("TutorialReturn", nil)
            if ride.returning then
                CancelReturn(ride)
            end
            ride.seat.Occupant.Sit = false
        end
    end)

    --- 自动返程中的首次转向只用于接管车辆。
    --- @param userId number 已认证的乘客 ID。
    --- @param direction number 左右换轨方向。
    --- @param request number 驾驶端用于匹配换轨结果的请求序号。
    FX.Network:RegClientMsgCallback("C2S_SwitchMineRail", function(userId, direction, request)
        if (direction ~= -1 and direction ~= 1) or type(request) ~= "number"
            or request % 1 ~= 0 or request < 1 or request > 16777215 then
            return
        end
        local ride = GetRiddenCart(rides, userId)
        if ride and ride.returning then
            CancelReturn(ride)
        elseif ride then
            ride.steerRequest = request
            RequestSwitch(tracks, rides, ride, direction)
        end
    end)

    --- 前进和倒车都能中断返程，等方向松开后再恢复手动驾驶。
    --- @param userId number 网络层已认证的请求者 ID。
    --- @param throttle number 前进油门，0 或 1。
    --- @param backwardHeld boolean 是否按住倒车键或向后拉摇杆。
    --- @param speedLimit number? 手动驾驶的正整数限速，留空跟随力量等级上限。
    FX.Network:RegClientMsgCallback("C2S_SetMineRideThrottle", function(userId, throttle, backwardHeld, speedLimit)
        if (throttle ~= 0 and throttle ~= 1) or type(backwardHeld) ~= "boolean" then
            return
        end
        if speedLimit ~= nil and (type(speedLimit) ~= "number" or speedLimit < 1 or speedLimit % 1 ~= 0) then
            return
        end
        local ride = GetRiddenCart(rides, userId)
        if not ride then
            return
        end
        if ride.returning then
            if backwardHeld or throttle == 1 then
                CancelReturn(ride)
                ride.waitingForBrakeRelease = true
            end
            return
        end
        if ride.waitingForBrakeRelease then
            if backwardHeld or throttle == 1 then
                return
            end
            ride.waitingForBrakeRelease = nil
        end
        ride.speedLimit = speedLimit
        ride.throttle = if backwardHeld then -1 else throttle
        if ride.throttle <= 0 then
            ride.blockedImpactGate = nil
        end
        ride.throttleExpiresAt = os.clock() + THROTTLE_TIMEOUT
    end)

    --- 自动返程到站后统一回家，首次带矿另保留教程交矿顺序。
    --- @param ride table? 已确认乘客身份的矿车。
    --- @param fromBaseButton boolean 是否由步行时的基地导航发起。
    local function StartReturn(ride, fromBaseButton)
        if not ride or ride.returning or ride.waitingForBrakeRelease then
            return
        end
        ride.homeOnArrival = true
        ride.returning = true
        SetManualDrive(ride, false)
        UpdateRideFacing(ride)
        ride.seat:SetAttribute("AutoReturning", true)
        -- 点击可能早于下一帧的乘客缓存，座位归属已由请求入口确认。
        local riderPlayer = ride.riderPlayer or _G.SPlayerObjectManager:GetPlayerObject(ride.owner.UserId)
        if riderPlayer and riderPlayer:GetNumber(Fields.CarriedOreGrade) > 0 then
            local progress = riderPlayer:GetTableView(Fields.TutorialProgress)
            ride.tutorialReturn = not fromBaseButton and Tutorial.CanReturnHome(progress)
            ride.seat:SetAttribute("TutorialReturn", ride.tutorialReturn)
            riderPlayer:RequireComponent("SAnalyticsComp"):MiningAction("Return")
        end
        ride.throttle = 0
        ride.speed = math.min(ride.speed, 0)
        ride.retreatStart = nil
    end

    --- 背矿回家只允许远程登上本人停留在矿区的车，未上车不能启动返程。
    --- @param player Player 请求回家的玩家。
    --- @param humanoid Humanoid 当前存活角色。
    function SMineRideService.BoardAndReturn(player, humanoid)
        if humanoid.RootPart.Anchored then
            return
        end
        for index, ride in rides do
            if ride.owner == player and not ride.returned and not ride.bombReturnAt then
                if not humanoid.SeatPart and not ride.seat.Occupant then
                    ride.returnOnBoard = humanoid
                    ride.seat:Sit(humanoid)
                elseif ride.seat.Occupant == humanoid then
                    StartReturn(ride, true)
                end
                return
            end
        end
    end

    --- 自动返程按钮发起接送，非驾驶按键只中断自动驾驶。
    --- @param userId number 网络层已认证的请求者 ID。
    --- @param cancel boolean? 按键中断时为 true，点击自动返程时省略。
    FX.Network:RegClientMsgCallback("C2S_ReturnMineRide", function(userId, cancel)
        local ride = GetRiddenCart(rides, userId)
        if cancel == nil then
            StartReturn(ride, false)
        elseif cancel == true and ride and ride.returning then
            CancelReturn(ride)
        end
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
                -- 除停车线到站外，自动返程也可能在安全区内先收到离座事件。
                local arrived = (ride.returned or ride.homeOnArrival) and ride.owner.Parent == Players
                    and root and character == ride.riderCharacter and ride.rider.Health > 0
                if arrived and ride.rider.SeatPart == ride.seat then
                    continue
                end
                table.remove(rides, index)
                DestroyRide(ride)
                if arrived and ride.homeOnArrival then
                    RunService.PostSimulation:Once(function()
                        FinishReturnHome(ride)
                    end)
                else
                    EquipOreOnExit(ride)
                end
            else
                local wasRetreating = ride.retreatStart ~= nil
                StepRide(ride, rides, tracks, math.min(deltaTime, MAX_RIDE_STEP), now)
                if ride.returnOnBoard then
                    if ride.rider == ride.returnOnBoard and ride.seat.Occupant == ride.rider then
                        StartReturn(ride, true)
                    end
                    ride.returnOnBoard = nil
                end
                StepBomb(ride, tracks, rides, now, wasRetreating)
                UpdateCartWake(ride)
            end
        end
    end)
end

return SMineRideService
