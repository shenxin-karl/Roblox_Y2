-- 矿区守卫：沿刷矿区巡逻，追击在本层敲矿或拾矿且尚未离区的玩家。
local FX = _G.FX
local FXLoader = FX.Loader
local Settings = FXLoader:RequireShared("Scripts.Game.Shared.MiningSettings")
local Guard = {}
local Mine = FXLoader:RequireShared("Scripts.Game.Shared.GameEnum")
local PatrolSpeed = Mine.GuardPatrolSpeed
local ChaseSpeed = Mine.GuardChaseSpeed
local AttackDistance = Mine.GuardAttackDistance
local AttackOffset = Vector3.yAxis * Mine.GuardAttackHeight
local WindupSeconds = Mine.GuardWindupSeconds
local RecoverySeconds = Mine.GuardRecoverySeconds
local ProtectionSeconds = Mine.GuardProtectionSeconds
local FlightDistance = Mine.GuardFlightDistance
local FlightHeight = Mine.GuardFlightHeight
local miners = setmetatable({}, {__mode = "k"})
local protectedUntil = setmetatable({}, {__mode = "k"})

--- 每次有效落镐或成功拾矿都登记追击，离区后可再次触发。
--- @param zone BasePart 玩家操作时所在的刷矿地面。
--- @param humanoid Humanoid 服务端确认敲矿或拾矿的角色。
function Guard.RegisterTarget(zone, humanoid)
    miners[humanoid] = zone
    -- 同层多人敲矿时，所有登记目标都播放追击曲，守卫仍只追最近的人。
    humanoid.Parent:SetAttribute("MineGuardTarget", true)
end

--- 飞出边界也要等本次冲量结束再卸镐，避免中途改变角色物理控制权。
--- @param humanoid Humanoid 被检查的角色控制器。
--- @return boolean 是否仍处于击飞飞行阶段。
function Guard.IsFlying(humanoid)
    return os.clock() < (protectedUntil[humanoid] or 0) - ProtectionSeconds
end

--- 击飞时允许暂时超过地面高度上限，越过水平边界仍立即清除目标。
--- @param zone BasePart 当前矿层刷矿地面。
--- @param humanoid Humanoid 待检查的玩家角色控制器。
--- @return BasePart? 可追击的角色根部。
local function GetTargetRoot(zone, humanoid)
    local root = humanoid.RootPart
    if not root or not root:IsDescendantOf(workspace) or humanoid.Health <= 0 or humanoid.SeatPart then
        return nil
    end
    if Settings.IsInMineZone(zone, root.Position) then
        return root
    end
    -- 击飞抛物线可能短暂超过矿区上沿；飞行期间仍严格检查水平边界和最大升高量。
    if os.clock() < (protectedUntil[humanoid] or 0) then
        local point = zone.CFrame:PointToObjectSpace(root.Position)
        local half = zone.Size / 2
        local ceiling = half.Y + Settings.ZoneHeight
        if math.abs(point.X) <= half.X and math.abs(point.Z) <= half.Z
            and point.Y > ceiling and point.Y <= ceiling + FlightHeight then
            return root
        end
    end
    return nil
end

--- 根据重力和目标高度计算初速度，用一次冲量让角色在水平行程中点达到最高点。
--- @param humanoid Humanoid 命中的当前角色控制器。
--- @param root BasePart 命中的角色根部。
--- @param direction Vector3 从命中点指向玩家的水平单位向量。
local function Launch(humanoid, root, direction)
    local gravity = workspace.Gravity
    local verticalSpeed = math.sqrt(2 * gravity * FlightHeight)
    local flightSeconds = 2 * verticalSpeed / gravity
    protectedUntil[humanoid] = os.clock() + flightSeconds + ProtectionSeconds
    humanoid:SetAttribute("GuardLaunches", (humanoid:GetAttribute("GuardLaunches") or 0) + 1)
    local canSetOwner = root:CanSetNetworkOwnership()
    if canSetOwner then
        root:SetNetworkOwner(nil)
    end
    humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
    local launchVelocity = direction * (FlightDistance / flightSeconds) + Vector3.yAxis * verticalSpeed
    root:ApplyImpulse((launchVelocity - root.AssemblyLinearVelocity) * root.AssemblyMass)
    -- 抵消角色控制器在空中的水平制动，竖直方向仍完全由重力控制。
    local attachment = Instance.new("Attachment")
    attachment.Parent = root
    local glide = Instance.new("LinearVelocity")
    glide.Attachment0 = attachment
    glide.RelativeTo = Enum.ActuatorRelativeTo.World
    glide.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
    glide.PrimaryTangentAxis = Vector3.xAxis
    glide.SecondaryTangentAxis = Vector3.zAxis
    glide.PlaneVelocity = Vector2.new(launchVelocity.X, launchVelocity.Z)
    glide.MaxForce = root.AssemblyMass * gravity
    glide.Parent = root
    task.delay(flightSeconds, function()
        glide:Destroy()
        attachment:Destroy()
        if canSetOwner and humanoid.RootPart == root and root:IsDescendantOf(workspace)
            and not humanoid.SeatPart and root:CanSetNetworkOwnership() then
            root:SetNetworkOwnershipAuto()
        end
    end)
end

--- 每层独立巡逻，前扑时只命中仍在本层采矿的原目标。
--- @param zone BasePart 当前矿层使用的刷矿地面。
--- @param folder Folder 守卫运行时容器。
--- @param levelId number 矿层配置 ID。
--- @param onHit function 确认命中后，在击飞前处理目标携带的矿石。
function Guard.Start(zone, folder, levelId, onHit)
    local model = FXLoader:Shared("Assets.Decorations.MineGuards.Level" .. levelId):Clone()
    model.Name = "MineGuard_Level" .. levelId
    local root = model.PrimaryPart
    local rootHeight = root.Size.Y / 2

    local half = zone.Size / 2
    local surface = zone.CFrame * CFrame.new(0, half.Y, 0)
    local x, z = half.X * Mine.GuardPatrolRatio, half.Z * Mine.GuardPatrolRatio
    local route = {Vector3.new(-x, 0, -z), Vector3.new(x, 0, -z), Vector3.new(x, 0, z), Vector3.new(-x, 0, z)}
    local waypoint, position = 2, route[1]
    local forward = surface.RightVector
    local facing = CFrame.lookAlong(Vector3.zero, forward)
    local stepLength = math.clamp(rootHeight * 0.85, 3, 4)
    local stepPhase = 0
    local gait = 0
    local swingTarget
    local swingStartedAt = -math.huge

    --- 身体随步态轻微起伏，客户端用同一相位摆腿和低头，命中仍由服务端判定。
    --- @param elapsed number 本次更新的秒数。
    --- @param distance number 本次实际移动距离，不含攻击前扑。
    --- @param swing number? 蓄力和扑击的动作幅度，巡逻时为 nil。
    local function Pose(elapsed, distance, swing)
        local speed = elapsed > 0 and distance / elapsed or 0
        local targetGait = swing and 0 or speed / ChaseSpeed
        gait += (targetGait - gait) * (1 - math.exp(-16 * elapsed))
        facing = facing:Lerp(CFrame.lookAlong(Vector3.zero, forward), 1 - math.exp(-18 * elapsed))

        -- 跑动时拉长步幅，摆腿和屈膝错开四分之一步态周期。
        local run = if ChaseSpeed == PatrolSpeed then 0
            else math.clamp((speed - PatrolSpeed) / (ChaseSpeed - PatrolSpeed), 0, 1)
        stepPhase += math.pi * distance / (stepLength * (1 + run * 0.25))
        local side = math.sin(stepPhase) * gait
        local twist = math.cos(stepPhase) * gait
        local lift = math.sin(stepPhase) ^ 2 * gait
        local pitch = math.sin(stepPhase * 2) * 0.025 * gait
        local world = surface:PointToWorldSpace(position)
        local lunge = swing or 0
        root:SetAttribute("GuardPose", Vector3.new(side, twist, lunge))
        root.CFrame = CFrame.new(world) * facing
            * CFrame.new(side * 0.08, rootHeight + lift * 0.12 + math.abs(lunge) * 0.24, -lunge)
            * CFrame.Angles(pitch - lunge * 0.09, twist * 0.035, -side * 0.035)
    end

    local chasedHumanoid
    Pose(0, 0, nil)
    root:AddTag("MineGuardBody")
    model.Parent = folder
    task.spawn(function()
        local last = os.clock()
        while zone:IsDescendantOf(workspace) and model:IsDescendantOf(workspace) do
            local now = os.clock()
            local elapsed = math.min(now - last, 0.1)
            last = now
            local world = surface:PointToWorldSpace(position)
            local origin = world + AttackOffset
            local destination, speed = route[waypoint], PatrolSpeed
            local nearestTarget, nearestDistance
            local swing
            local move = 0
            for humanoid, targetZone in pairs(miners) do
                if targetZone ~= zone then
                    continue
                end
                local targetRoot = GetTargetRoot(zone, humanoid)
                if not targetRoot then
                    miners[humanoid] = nil
                    if humanoid.Parent then
                        humanoid.Parent:SetAttribute("MineGuardTarget", nil)
                    end
                elseif targetRoot.Anchored or Settings.IsKnockedDown(humanoid) then
                    continue
                elseif not swingTarget or swingTarget == humanoid then
                    local distance = (targetRoot.Position - origin).Magnitude
                    if not nearestDistance or distance < nearestDistance then
                        nearestTarget, nearestDistance = targetRoot, distance
                    end
                end
            end
            if nearestTarget then
                local point = surface:PointToObjectSpace(nearestTarget.Position)
                destination, speed = Vector3.new(point.X, 0, point.Z), ChaseSpeed
            elseif (destination - position).Magnitude < 0.1 then
                waypoint = waypoint % #route + 1
                destination = route[waypoint]
            end

            local offset = destination - position
            local recovering = not swingTarget and now - swingStartedAt < WindupSeconds + RecoverySeconds
            if not recovering and (nearestTarget or not swingTarget) and offset.Magnitude > 0.01 then
                forward = surface:VectorToWorldSpace(offset.Unit)
                local stopDistance = if nearestTarget then Mine.GuardStopDistance else 0
                move = math.min(speed * elapsed, math.max(0, offset.Magnitude - stopDistance))
                if move > 0 then
                    position += offset.Unit * move
                end
            end
            local chasing = nearestTarget and nearestTarget.Parent:FindFirstChildOfClass("Humanoid")
            if chasing and not swingTarget and not recovering and nearestDistance <= AttackDistance
                and now >= (protectedUntil[chasing] or 0) then
                swingTarget = chasing
                swingStartedAt = now
            end
            local age = now - swingStartedAt
            if swingTarget and age >= WindupSeconds then
                local hitOrigin = surface:PointToWorldSpace(position) + AttackOffset
                if chasing == swingTarget and (nearestTarget.Position - hitOrigin).Magnitude <= AttackDistance then
                    local delta = nearestTarget.Position - hitOrigin
                    local outward = Vector3.new(delta.X, 0, delta.Z)
                    local direction = if outward.Magnitude > 0.001 then outward.Unit else forward
                    onHit(chasing, nearestTarget.Position)
                    Launch(chasing, nearestTarget, direction)
                end
                swingTarget = nil
                swing = 1.6
            elseif swingTarget then
                local progress = age / WindupSeconds
                swing = -0.55 * math.sin(progress * math.pi) + 1.6 * progress ^ 3
            elseif recovering then
                swing = 1.6 * (1 - (age - WindupSeconds) / RecoverySeconds) ^ 2
            end
            if chasing ~= chasedHumanoid then
                if chasedHumanoid and chasedHumanoid:GetAttribute("GuardZone") == levelId then
                    chasedHumanoid:SetAttribute("GuardZone", nil)
                end
                chasedHumanoid = chasing
                if chasing then
                    chasing:SetAttribute("GuardZone", levelId)
                end
            end
            Pose(elapsed, move, swing)
            task.wait(1 / 20)
        end
        if chasedHumanoid and chasedHumanoid:GetAttribute("GuardZone") == levelId then
            chasedHumanoid:SetAttribute("GuardZone", nil)
        end
        model:Destroy()
    end)
end

return Guard
