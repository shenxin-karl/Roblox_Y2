-- 矿区守卫：沿刷矿区巡逻，追击本层采矿或搬矿的玩家，近身将其短距离击飞。
local FX = _G.FX
local FXLoader = FX.Loader
local Settings = FXLoader:RequireShared("Scripts.Game.Shared.MiningSettings")
local Guard = {}
local PatrolSpeed = 8
local ChaseSpeed = 15
local AttackDistance = 6
local WindupSeconds = 0.2
local RecoverySeconds = 0.4
local MiningWindow = Settings.RequestCooldown * 2.5
local FlightSeconds = 0.6
local FlightDistance = 18
local miners = setmetatable({}, {__mode = "k"})
local protectedUntil = setmetatable({}, {__mode = "k"})

--- 服务端确认落镐后刷新短期追击时间，保留同层的搬运状态。
--- @param zone BasePart 被敲矿石所在的刷矿地面。
--- @param humanoid Humanoid 实际敲中矿石的角色。
function Guard.OnRockHit(zone, humanoid)
    local now = os.clock()
    if now >= (protectedUntil[humanoid] or 0) then
        local target = miners[humanoid]
        if not target or target.Zone ~= zone then
            target = {Zone = zone}
            miners[humanoid] = target
        end
        target.ExpiresAt = now + MiningWindow
    end
end

--- 搬矿跟随玩家当前所在层，换层不继承上一层的落镐时间。
--- @param zone BasePart 当前刷矿地面。
--- @param humanoid Humanoid 正在搬矿的角色。
--- @param playerNode Player 持有服务端搬运标记的玩家。
function Guard.TrackCarrier(zone, humanoid, playerNode)
    if os.clock() < (protectedUntil[humanoid] or 0) then
        return
    end
    local target = miners[humanoid]
    if not target or target.Zone ~= zone then
        target = {Zone = zone, ExpiresAt = 0}
        miners[humanoid] = target
    end
    target.Carrier = playerNode
end

--- 角色必须在这层刷矿区的地表范围内；车上的玩家继续由矿车系统控制。
--- @param zone BasePart 当前矿层刷矿地面。
--- @param humanoid Humanoid? 待检查的玩家角色控制器。
--- @return BasePart? 可追击的角色根部。
local function GetTargetRoot(zone, humanoid)
    local root = humanoid and humanoid.RootPart
    if not root or root.Anchored or humanoid.Health <= 0 or Settings.IsKnockedDown(humanoid) or humanoid.SeatPart then
        return nil
    end
    if Settings.IsInMineZone(zone, root.Position) then
        return root
    end
    return nil
end

--- 用固定初速度覆盖跑动惯性，平地按短抛物线落地，保留角色直立和移动能力。
--- @param humanoid Humanoid 命中的当前角色控制器。
--- @param root BasePart 命中的角色根部。
--- @param forward Vector3 守卫面向目标的水平单位向量。
local function Launch(humanoid, root, forward)
    miners[humanoid] = nil
    protectedUntil[humanoid] = os.clock() + FlightSeconds + RecoverySeconds
    humanoid:SetAttribute("GuardLaunches", (humanoid:GetAttribute("GuardLaunches") or 0) + 1)
    local canSetOwner = root:CanSetNetworkOwnership()
    if canSetOwner then
        root:SetNetworkOwner(nil)
    end
    humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
    root.AssemblyLinearVelocity = forward * (FlightDistance / FlightSeconds)
        + Vector3.yAxis * (workspace.Gravity * FlightSeconds / 2)
    if canSetOwner then
        task.delay(FlightSeconds, function()
            if humanoid.RootPart == root and root:IsDescendantOf(workspace)
                and not humanoid.SeatPart and root:CanSetNetworkOwnership() then
                root:SetNetworkOwnershipAuto()
            end
        end)
    end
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
    local x, z = half.X * 0.72, half.Z * 0.72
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
        local run = math.clamp((speed - PatrolSpeed) / (ChaseSpeed - PatrolSpeed), 0, 1)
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
            local origin = world + Vector3.yAxis * 2.35
            local destination, speed = route[waypoint], PatrolSpeed
            local nearestTarget, nearestDistance
            local swing
            local move = 0
            for humanoid, hit in pairs(miners) do
                if hit.Zone ~= zone then
                    continue
                end
                local targetRoot = GetTargetRoot(zone, humanoid)
                local carrying = hit.Carrier and hit.Carrier:GetAttribute("CarryingOreOutsideCamp")
                if not targetRoot or (not carrying and now >= hit.ExpiresAt) then
                    miners[humanoid] = nil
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
                move = math.min(speed * elapsed, math.max(0, offset.Magnitude - (nearestTarget and 3.3 or 0)))
                if move > 0 then
                    position += offset.Unit * move
                end
            end
            local chasing = nearestTarget and nearestTarget.Parent:FindFirstChildOfClass("Humanoid")
            if chasing and not swingTarget and not recovering and nearestDistance <= AttackDistance then
                swingTarget = chasing
                swingStartedAt = now
            end
            local age = now - swingStartedAt
            if swingTarget and age >= WindupSeconds then
                local hitOrigin = surface:PointToWorldSpace(position) + Vector3.yAxis * 2.35
                if chasing == swingTarget and (nearestTarget.Position - hitOrigin).Magnitude <= AttackDistance then
                    onHit(chasing, nearestTarget.Position)
                    Launch(chasing, nearestTarget, forward)
                    chasing = nil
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
