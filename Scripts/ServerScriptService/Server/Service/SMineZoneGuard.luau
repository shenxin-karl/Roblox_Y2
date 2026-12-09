-- 矿区守卫：沿刷矿区巡逻，在区域内追击并击倒玩家。
local Players = game:GetService("Players")
local FXLoader = _G.FX.Loader
local Settings = FXLoader:RequireShared("Scripts.Game.Shared.MiningSettings")
local Guard = {}
local PatrolSpeed = 8
local ChaseSpeed = 15
local AttackDistance = 6
local WindupSeconds = 0.42
local AttackCooldown = 3
local KnockdownSeconds = 0.5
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

--- 沿用旧版木棍的倒地控制方式；固定短暂的物理归属确保击退由服务端施加。
--- @param humanoid Humanoid 命中的当前角色控制器。
--- @param root BasePart 命中的角色根部。
--- @param forward Vector3 守卫面向的水平单位向量。
local function KnockDown(humanoid, root, forward)
    local canSetOwner = root:CanSetNetworkOwnership()
    if canSetOwner then
        root:SetNetworkOwner(nil)
    end
    humanoid:SetAttribute("GuardKnockdowns", (humanoid:GetAttribute("GuardKnockdowns") or 0) + 1)
    humanoid.PlatformStand = true
    humanoid:ChangeState(Enum.HumanoidStateType.PlatformStanding)
    root:ApplyImpulse((forward * 12 + Vector3.new(0, 5, 0)) * root.AssemblyMass)
    root:ApplyAngularImpulse(Vector3.yAxis:Cross(forward) * root.AssemblyMass * 5)
    task.delay(KnockdownSeconds, function()
        if humanoid.RootPart ~= root or not root:IsDescendantOf(workspace) then
            return
        end
        if humanoid.Health > 0 then
            humanoid.PlatformStand = false
            humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
        end
        if canSetOwner and root:CanSetNetworkOwnership() then
            root:SetNetworkOwnershipAuto()
        end
    end)
end

--- 每层有独立的巡逻路线和攻击节奏；换批刷矿不重置守卫。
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
    local nextAttack, swingAt, stepPhase = 0, 0, 0
    local swingEndedAt = -math.huge
    local target
    local ray = RaycastParams.new()
    ray.FilterType = Enum.RaycastFilterType.Exclude
    ray.RespectCanCollide = true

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

    --- 起手和落拳都要求守卫和当前角色之间距离合适、视线畅通。
    --- @param origin Vector3 守卫在角色高度的命中起点。
    --- @param playerRoot BasePart 已确认可攻击的角色根部。
    --- @return boolean 本次攻击是否有命中空间。
    local function CanHit(origin, playerRoot)
        local offset = playerRoot.Position - origin
        if offset.Magnitude > AttackDistance then
            return false
        end
        ray.FilterDescendantsInstances = {playerRoot.Parent}
        return not workspace:Raycast(origin, offset, ray)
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
            if target then
                local character = target.Parent
                local playerRoot = character and Players:GetPlayerFromCharacter(character) and GetTargetRoot(zone, target)
                if not playerRoot then
                    target = nil
                else
                    local offset = (playerRoot.Position - world) * Vector3.new(1, 0, 1)
                    if offset.Magnitude > 0.01 then
                        forward = offset.Unit
                    end
                    if now >= swingAt then
                        if CanHit(origin, playerRoot) then
                            KnockDown(target, playerRoot, forward)
                        end
                        target = nil
                        swingEndedAt = now
                    else
                        swing = -0.9
                    end
                end
            else
                for index, player in ipairs(Players:GetPlayers()) do
                    local character = player.Character
                    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
                    local root = GetTargetRoot(zone, humanoid)
                    if root then
                        local distance = (root.Position - origin).Magnitude
                        if not nearestDistance or distance < nearestDistance then
                            nearestTarget, nearestDistance = root, distance
                        end
                    end
                end
                if nearestTarget then
                    local point = surface:PointToObjectSpace(nearestTarget.Position)
                    destination, speed = Vector3.new(point.X, 0, point.Z), ChaseSpeed
                    if now >= nextAttack and CanHit(origin, nearestTarget) then
                        target = nearestTarget.Parent:FindFirstChildOfClass("Humanoid")
                        swingAt, nextAttack = now + WindupSeconds, now + AttackCooldown
                        swing = -0.9
                    end
                elseif (destination - position).Magnitude < 0.1 then
                    waypoint = waypoint % #route + 1
                    destination = route[waypoint]
                end

                local offset = destination - position
                if offset.Magnitude > 0.01 then
                    forward = surface:VectorToWorldSpace(offset.Unit)
                    local move = math.min(speed * elapsed, math.max(0, offset.Magnitude - (nearestTarget and 3.3 or 0)))
                    if not target and move > 0 then
                        position += offset.Unit * move
                        stepPhase += move * 2.7
                        step = math.sin(stepPhase) * 0.42
                    end
                end
            end
            if not swing and now - swingEndedAt < 0.18 then
                swing = 1.6 * (1 - (now - swingEndedAt) / 0.18)
            end
            local chasing = target or (nearestTarget and nearestTarget.Parent:FindFirstChildOfClass("Humanoid"))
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
