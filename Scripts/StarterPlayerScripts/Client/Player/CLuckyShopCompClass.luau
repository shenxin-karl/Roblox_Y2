-- 橙色货币商店店员：仅向靠近、面向店员且视线无遮挡的本地玩家招手。
local RunService = game:GetService("RunService")
local FX = _G.FX
local FXLoader = FX.Loader
local Comp = FX.Class("CLuckyShopCompClass", "FCPlayerCompClass")

--- 注册迎宾更新，玩家初始化无需等待店员流入客户端。
--- @param owner CPlayerObjectClass 当前客户端玩家对象。
function Comp:Ctor(owner)
    Comp.Super.Ctor(self, owner)
    self._retryDelay = 0
    self._cooldown = 0
    self._raycastParams = RaycastParams.new()
    self._raycastParams.FilterType = Enum.RaycastFilterType.Exclude
    self:TrackConnection(RunService.RenderStepped:Connect(function(deltaTime)
        self:RefreshWave(deltaTime)
    end))
end

--- 提供独立的商店迎宾组件协作名称。
--- @return string 组件协作名称。
function Comp:GetCompName()
    return "CLuckyShopComp"
end

--- 按角色朝向而非镜头朝向判断，避免从店后或隔墙触发迎宾。
--- @return boolean 当前玩家是否在店前 28 studs 内面向店员。
function Comp:IsFacingShopkeeper()
    local character = self:GetPlayerCharacter()
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = humanoid and humanoid.RootPart
    local head = character and character:FindFirstChild("Head")
    if not root or not head or humanoid.Health <= 0 then
        return false
    end
    local offset = self._torso.Position - root.Position
    local horizontal = Vector3.new(offset.X, 0, offset.Z)
    local forward = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
    if offset.Magnitude > 28 or horizontal.Magnitude < 0.1 or forward.Magnitude < 0.1 then
        return false
    end
    if forward.Unit:Dot(horizontal.Unit) < math.cos(math.rad(35))
        or self._torso.CFrame.LookVector:Dot(-horizontal.Unit) <= 0 then
        return false
    end
    self._raycastParams.FilterDescendantsInstances = { character, self._npc }
    return workspace:Raycast(head.Position, self._head.Position - head.Position, self._raycastParams) == nil
end

--- 手臂与外套是独立的固定部件，结束招手时一起还原。
function Comp:ResetWave()
    if not self._waveTime then
        return
    end
    self._waveTime = nil
    if self._arm.Parent then
        self._arm.CFrame = self._restPose
    end
    if self._sleeve.Parent then
        self._sleeve.CFrame = self._sleeveRest
    end
end

--- 店员部件流入后绑定，流出时收手，重新流入后恢复迎宾。
--- @param deltaTime number 距离上一渲染帧的秒数。
function Comp:RefreshWave(deltaTime)
    self._cooldown = math.max(0, self._cooldown - deltaTime)
    if not self._arm or not self._arm:IsDescendantOf(workspace)
        or self._head.Parent ~= self._npc or self._torso.Parent ~= self._npc
        or not self._sleeve:IsDescendantOf(self._npc) then
        self:ResetWave()
        self._arm = nil
        self._retryDelay -= deltaTime
        if self._retryDelay > 0 then
            return
        end
        local shopkeeper = FXLoader:FindFromWorkspace("Decorations.MineEntranceStalls.OrangeStall.Shopkeeper")
        local npc = shopkeeper and shopkeeper:FindFirstChildOfClass("Model")
        local arm = npc and npc:FindFirstChild("Right Arm")
        local shoulder = arm and arm:FindFirstChild("RightShoulderAttachment")
        self._head = npc and npc:FindFirstChild("Head")
        self._torso = npc and npc:FindFirstChild("Torso")
        self._sleeve = npc and FXLoader:Find(npc, "Cloak.rarm")
        if not (self._head and self._torso and self._sleeve and shoulder) then
            self._retryDelay = 0.5
            return
        end
        self._npc = npc
        self._arm = arm
        self._restPose = arm.CFrame
        self._sleeveRest = self._sleeve.CFrame
        self._shoulder = arm.CFrame * CFrame.new(shoulder.Position)
    end
    if not self:IsFacingShopkeeper() then
        self:ResetWave()
        return
    end
    if not self._waveTime and self._cooldown == 0 then
        self._waveTime = 0
        self._cooldown = 5
    end
    if not self._waveTime then
        return
    end
    self._waveTime += deltaTime
    local elapsed = self._waveTime
    if elapsed >= 2.4 then
        self:ResetWave()
        return
    end
    local blend = math.clamp(math.min(elapsed, 2.4 - elapsed) / 0.35, 0, 1)
    blend = blend * blend * (3 - 2 * blend)
    local angle = math.rad(140 + 18 * math.sin(elapsed * math.pi * 4)) * blend
    local rotation = self._shoulder * CFrame.Angles(0, 0, angle) * CFrame.Angles(math.rad(12) * blend, 0, 0)
        * self._shoulder:Inverse()
    self._arm.CFrame = rotation * self._restPose
    self._sleeve.CFrame = rotation * self._sleeveRest
end

--- 释放监听并还原本地手臂，不销毁 Studio 中维护的商店和店员。
function Comp:Dtor()
    Comp.Super.Dtor(self)
    self:ResetWave()
end

return Comp
