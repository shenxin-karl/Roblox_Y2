-- 矿区守卫：沿刷矿区巡逻，在区域内追击并击倒玩家。
local Players = game:GetService("Players")
local FXLoader = _G.FX.Loader
local Settings = FXLoader:RequireShared("Scripts.Game.Shared.MiningSettings")
local Guard = {}
local PatrolSpeed = 8
local ChaseSpeed = 15
local AttackDistance = 6
local WindupSeconds = 0.2
local RecoverySeconds = 0.4
local KnockdownSeconds = 1.1
local GetUpGraceSeconds = 0.85
local protectedUntil = setmetatable({}, {__mode = "k"})
local ZoneHeight = 10

--- 角色必须在这层刷矿区的地表范围内；车上的玩家继续由矿车系统控制。
--- @param zone BasePart 当前矿层刷矿地面。
--- @param humanoid Humanoid? 待检查的玩家角色控制器。
--- @return BasePart? 可追击的角色根部。
local function GetTargetRoot(zone, humanoid)
    local root = humanoid and humanoid.RootPart
    if not root or root.Anchored or humanoid.Health <= 0 or Settings.IsKnockedDown(humanoid) or humanoid.SeatPart then
        return nil
    end
    local localPosition = zone.CFrame:PointToObjectSpace(root.Position)
    local half = zone.Size / 2
    if math.abs(localPosition.X) <= half.X and math.abs(localPosition.Z) <= half.Z
        and localPosition.Y >= half.Y and localPosition.Y <= half.Y + ZoneHeight then
        return root
    end
    return nil
end

--- 服务端接管倒地过程，覆盖迎面跑动的速度，起身后给当前角色留出脱离时间。
--- @param humanoid Humanoid 命中的当前角色控制器。
--- @param root BasePart 命中的角色根部。
--- @param forward Vector3 守卫面向的水平单位向量。
local function KnockDown(humanoid, root, forward)
    local walkSpeed, autoRotate = humanoid.WalkSpeed, humanoid.AutoRotate
    local canSetOwner = root:CanSetNetworkOwnership()
    if canSetOwner then
        root:SetNetworkOwner(nil)
    end
    protectedUntil[humanoid] = math.huge
    humanoid:SetAttribute("GuardKnockdowns", (humanoid:GetAttribute("GuardKnockdowns") or 0) + 1)
    humanoid.WalkSpeed = 0
    humanoid.AutoRotate = false
    humanoid.Jump = false
    humanoid.PlatformStand = true
    humanoid:ChangeState(Enum.HumanoidStateType.PlatformStanding)
    local axis = Vector3.yAxis:Cross(forward)
    root.CFrame = CFrame.new(root.Position) * CFrame.fromAxisAngle(axis, math.rad(55)) * root.CFrame.Rotation
    root.AssemblyLinearVelocity = forward * 18 + Vector3.yAxis * 9
    root.AssemblyAngularVelocity = axis * 4
    task.delay(KnockdownSeconds, function()
        protectedUntil[humanoid] = os.clock() + GetUpGraceSeconds
        if humanoid.Health > 0 and humanoid.Parent then
            if humanoid.WalkSpeed == 0 then
                humanoid.WalkSpeed = walkSpeed
            end
            humanoid.AutoRotate = autoRotate
            humanoid.PlatformStand = false
            if humanoid.RootPart == root and root:IsDescendantOf(workspace) and not humanoid.SeatPart and not root.Anchored then
                root.AssemblyAngularVelocity = Vector3.zero
                humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
            end
        end
        if canSetOwner and root:IsDescendantOf(workspace) and not humanoid.SeatPart and root:CanSetNetworkOwnership() then
            root:SetNetworkOwnershipAuto()
        end
    end)
end

--- 每层独立巡逻，出拳锁定原目标，拳头伸到最远时才判定命中。
--- @param zone BasePart 当前矿层使用的刷矿地面。
--- @param folder Folder 守卫运行时容器。
--- @param levelId number 矿层配置 ID。
function Guard.Start(zone, folder, levelId)
    local model = FXLoader:Shared("Assets.Decorations.MineGuard"):Clone()
    model.Name = "MineGuard_Level" .. levelId
    local root = model.PrimaryPart
    local bounds, size = model:GetBoundingBox()
    local rootHeight = root.Position.Y - (bounds.Position.Y - size.Y / 2)
    local leftShoulder = model.LeftUpperArm.LeftShoulder
    local rightShoulder = model.RightUpperArm.RightShoulder
    local leftHip = model.LeftUpperLeg.LeftHip
    local rightHip = model.RightUpperLeg.RightHip
    local leftShoulderRest, rightShoulderRest = leftShoulder.C0, rightShoulder.C0
    local leftHipRest, rightHipRest = leftHip.C0, rightHip.C0

    local half = zone.Size / 2
    local surface = zone.CFrame * CFrame.new(0, half.Y, 0)
    local x, z = half.X * 0.72, half.Z * 0.72
    local route = {Vector3.new(-x, 0, -z), Vector3.new(x, 0, -z), Vector3.new(x, 0, z), Vector3.new(-x, 0, z)}
    local waypoint, position = 2, route[1]
    local forward = surface.RightVector
    local stepPhase = 0
    local swingTarget
    local swingStartedAt = -math.huge

    --- 仅驱动石像关节，巡逻和挥击不使用模型内的行为脚本。
    --- @param step number 当前步态摆动角。
    --- @param swing number? 当前挥击角度；巡逻时为 nil。
    local function Pose(step, swing)
        local world = surface:PointToWorldSpace(position) + Vector3.yAxis * rootHeight
        root.CFrame = CFrame.lookAlong(world, forward)
        leftShoulder.C0 = CFrame.new(leftShoulderRest.Position) * CFrame.Angles(-step, 0, 0) * leftShoulderRest.Rotation
        rightShoulder.C0 = CFrame.new(rightShoulderRest.Position)
            * CFrame.Angles(swing or step, 0, 0) * rightShoulderRest.Rotation
        leftHip.C0 = CFrame.new(leftHipRest.Position) * CFrame.Angles(step, 0, 0) * leftHipRest.Rotation
        rightHip.C0 = CFrame.new(rightHipRest.Position) * CFrame.Angles(-step, 0, 0) * rightHipRest.Rotation
    end

    local chasedHumanoid
    Pose(0, nil)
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
            local step = 0
            for index, player in ipairs(Players:GetPlayers()) do
                local character = player.Character
                local humanoid = character and character:FindFirstChildOfClass("Humanoid")
                local targetRoot = GetTargetRoot(zone, humanoid)
                if targetRoot and (not swingTarget or swingTarget == humanoid)
                    and now >= (protectedUntil[humanoid] or 0) then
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
                local move = math.min(speed * elapsed, math.max(0, offset.Magnitude - (nearestTarget and 3.3 or 0)))
                if move > 0 then
                    position += offset.Unit * move
                    stepPhase += move * 2.7
                    step = math.sin(stepPhase) * 0.42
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
                    KnockDown(chasing, nearestTarget, forward)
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
            Pose(step, swing)
            task.wait(1 / 20)
        end
        if chasedHumanoid and chasedHumanoid:GetAttribute("GuardZone") == levelId then
            chasedHumanoid:SetAttribute("GuardZone", nil)
        end
        model:Destroy()
    end)
end

return Guard
