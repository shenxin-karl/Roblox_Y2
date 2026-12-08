-- 矿车由服务器沿场景轨道驱动，两道矿石门的血量在同一服务器内共享。
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local FX = _G.FX
local FXLoader = FX.Loader
local Fields = _G.PlayerDataConfig
local GameUtility = FXLoader:RequireShared("Scripts.Game.Shared.GameUtility")
local WorkshopRules = FXLoader:RequireShared("Scripts.Game.Shared.UpgradeWorkshopRules")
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
local CRACK_TIPS = {
    Vector2.new(-0.95, -0.68), Vector2.new(-0.97, 0.28), Vector2.new(-0.65, 0.93),
    Vector2.new(-0.09, 0.98), Vector2.new(0.65, 0.91), Vector2.new(0.98, 0.34), Vector2.new(0.95, -0.74),
}
local random = Random.new()

local SMineRideService = {}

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
--- @param rides table 从左至右排列的停靠位置和车辆。
--- @param ride table 玩家当前乘坐的车辆。
--- @param direction number -1 为左，1 为右。
local function RequestSwitch(rides, ride, direction)
    local now = os.clock()
    if ride.switchTo or now < ride.resumeAt or ride.distance < ride.cartLength + CART_GAP then
        return
    end
    local lane = rides[ride.lane.laneIndex + direction]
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

--- 处理矿车生命周期，撞到未碎的门后倒退蓄力，继续按前进才发起冲刺。
--- @param ride table 单条轨道的运行状态。
--- @param rides table 场景中的全部矿车。
--- @param damage number 单次撞击伤害。
--- @param deltaTime number 从上次更新到现在的秒数。
--- @param now number 服务器单调时钟。
local function StepRide(ride, rides, damage, deltaTime, now)
    local occupant = ride.seat.Occupant
    if occupant ~= ride.rider then
        if ride.rider then
            ride.rider = nil
            ride.riderPlayer = nil
            ride.upgrades = nil
            ride.throttle = 0
            ride.speed = 0
            ride.seat.Disabled = true
            ride.resumeAt = now + 1.5
        elseif occupant then
            local riderNode = occupant.Parent and Players:GetPlayerFromCharacter(occupant.Parent)
            local riderPlayer = riderNode and _G.SPlayerObjectManager:GetPlayerObject(riderNode.UserId)
            if not riderPlayer then
                occupant.Sit = false
                return
            end
            ride.rider = occupant
            ride.riderPlayer = riderPlayer
            ride.upgrades = riderPlayer:GetTableView(Fields.UpgradeWorkshop)
            ride.prompt.Enabled = false
            ride.speed = 0
            ride.retreatStart = nil
            ride.chargeGate = nil
            ride.blockedGate = nil
            ride.resumeAt = now
            if ride.seat:CanSetNetworkOwnership() then
                ride.seat:SetNetworkOwner(nil)
            end
        end
    end

    if not ride.rider then
        if ride.seat.Disabled and now >= ride.resumeAt then
            -- 空车回到各自固定站位，避免沿共用轨道逆行。
            ride.lane = ride
            ride.switchTo = nil
            MoveCart(ride, 0)
            ride.seat.CFrame = ride.dock
            ride.seat.AssemblyLinearVelocity = Vector3.zero
            ride.seat.AssemblyAngularVelocity = Vector3.zero
            ride.seat.Disabled = false
            ride.prompt.Enabled = true
        end
        return
    end

    if ride.switchTo then
        local alpha = math.min(1, (now - ride.switchStartedAt) / SWITCH_SECONDS)
        ride.switchProgress = alpha * alpha * (3 - 2 * alpha)
        if alpha == 1 then
            ride.lane = ride.switchTo
            ride.switchTo = nil
        end
    end

    -- 保留其他矿车的起点站位，换过轨的车可倒车至站位前方。
    local firstDistance = if ride.lane == ride and not ride.switchTo then 0 else ride.cartLength + CART_GAP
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
    local speedLevel = ride.upgrades.speed
    local strengthLevel = ride.upgrades.strength
    if speedLevel == nil or strengthLevel == nil then
        ride.rider.Sit = false
        return
    end
    if ride.speedLevel ~= speedLevel then
        ride.speedLevel = speedLevel
        ride.speedMultiplier = WorkshopRules.GetCartSpeedMultiplier(speedLevel)
    end
    local forwardSpeed = if ride.chargeGate then CHARGE_SPEED else FORWARD_SPEED
    local acceleration = if ride.chargeGate then CHARGE_ACCELERATION else ACCELERATION
    local targetSpeed = (if ride.throttle < 0 then -REVERSE_SPEED else ride.throttle * forwardSpeed) * ride.speedMultiplier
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
                    ride.riderPlayer:ShowLocalizedTips(TranslationTexts.RequiresStrength, {level = gate.requiredStrength})
                end
                return
            end
            if gate.health == 0 then
                continue
            end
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
        end
    end

    if nextDistance ~= wantedDistance then
        ride.speed = 0
    end
    MoveCart(ride, nextDistance)
    if nextDistance == ride.length and (ride.drive.Position - ride.seat.Position).Magnitude < 0.75 then
        ride.rider.Sit = false
    end
end

--- 保持矿车的轨道朝向、高度与服务端物理所有权。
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
    drive.MaxVelocity = 74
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
        if occupant and occupant.Parent == character and occupant.Health > 0 then
            return ride
        end
    end
    return nil
end

--- 按矿洞门框放置矿石门，并绑定矿车的乘坐及撞击逻辑。
function SMineRideService.Init()
    local route = FXLoader:FindFromWorkspace("Decorations.MineRailRide")
    if not route then
        return
    end

    local damage = route:GetAttribute("ImpactDamage")
    local hasCartUpgradeRows = WorkshopRules.HasCartUpgradeRows(StarterGui:FindFirstChild("UpgradeWorkshopUI"))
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
            requiredStrength = if hasCartUpgradeRows then WorkshopRules.GetMineRequiredStrength(levelId) else 0,
            health = maxHealth,
            maxHealth = maxHealth,
        }
        -- 使用屏幕像素保持门 HUD 的显示大小，避免随镜头距离缩放。
        gate.hud.Size = UDim2.fromOffset(224, 64)
        UpdateHealth(gate)
        model.Parent = gateFolder
        table.insert(gates, gate)
    end

    local rides = {}
    local lanes = FXLoader:Here(route, "Lanes"):GetChildren()
    table.sort(lanes, function(left, right)
        return left.Name < right.Name
    end)
    for laneIndex, lane in lanes do
        local seat = FXLoader:Here(lane, "Cart.Seat")
        local prompt = FXLoader:Here(seat, "Board")
        local bumper = FXLoader:Here(seat, "Bumper")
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
        local ride = {
            seat = seat,
            prompt = prompt,
            bumper = bumper,
            dock = seat.CFrame,
            laneIndex = laneIndex,
            cartLength = seat.Parent:GetExtentsSize().Z,
            length = displacement.Magnitude,
            direction = direction,
            crossings = crossings,
            distance = 0,
            resumeAt = 0,
            impactCount = 0,
            throttle = 0,
            throttleExpiresAt = 0,
            drive = CreateCartDrive(seat),
        }
        ride.lane = ride
        table.insert(rides, ride)
        seat:SetAttribute("MineRideSeat", true)
        prompt.Triggered:Connect(function(player)
            local character = player.Character
            local humanoid = character and character:FindFirstChildOfClass("Humanoid")
            local root = humanoid and humanoid.RootPart
            if root and not root.Anchored and humanoid.Health > 0 and not humanoid.SeatPart and not seat.Occupant
                and prompt.Enabled and (root.Position - seat.Position).Magnitude <= prompt.MaxActivationDistance then
                seat:Sit(humanoid)
            end
        end)
    end

    FX.Network:RegClientMsgCallback("C2S_SwitchMineRail", function(userId, direction)
        if direction ~= -1 and direction ~= 1 then
            return
        end
        local ride = GetRiddenCart(rides, userId)
        if ride then
            RequestSwitch(rides, ride, direction)
        end
    end)
    FX.Network:RegClientMsgCallback("C2S_SetMineRideThrottle", function(userId, throttle)
        if throttle ~= -1 and throttle ~= 0 and throttle ~= 1 then
            return
        end
        local ride = GetRiddenCart(rides, userId)
        if ride then
            ride.throttle = throttle
            ride.throttleExpiresAt = os.clock() + THROTTLE_TIMEOUT
        end
    end)

    RunService.PreSimulation:Connect(function(deltaTime)
        local now = os.clock()
        for rideIndex, ride in rides do
            StepRide(ride, rides, damage, math.min(deltaTime, 0.1), now)
        end
    end)
end

return SMineRideService
