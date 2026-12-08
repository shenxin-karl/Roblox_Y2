-- 矿洞光照：复用日光，只在本地角色进入矿洞时关闭遮蔽阴影。
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local FX = _G.FX
local FXLoader = FX.Loader
local Comp = FX.Class("CMineLightingCompClass", "FCPlayerCompClass")

local CHECK_INTERVAL = 0.15

--- 随角色位置检查进出矿洞，兼顾乘车、步行和传送。
--- @param owner CPlayerObjectClass 当前客户端玩家对象。
function Comp:Ctor(owner)
    Comp.Super.Ctor(self, owner)
    local elapsed = CHECK_INTERVAL
    self:TrackConnection(RunService.Heartbeat:Connect(function(deltaTime)
        elapsed += deltaTime
        if elapsed >= CHECK_INTERVAL then
            elapsed = 0
            self:RefreshLighting()
        end
    end))
end

--- 组件卸载时恢复进入矿洞前的投影设置。
function Comp:Dtor()
    self:SetInCave(false)
    Comp.Super.Dtor(self)
end

--- 提供矿洞光照组件的协作名称。
--- @return string 组件协作名称。
function Comp:GetCompName()
    return "CMineLightingComp"
end

--- 仅在进出矿洞时写入 Lighting，离开时恢复原来的设置。
--- @param inCave boolean 本地角色是否在矿洞内。
function Comp:SetInCave(inCave)
    if inCave and self._previousGlobalShadows == nil then
        self._previousGlobalShadows = Lighting.GlobalShadows
        Lighting.GlobalShadows = false
    elseif not inCave and self._previousGlobalShadows ~= nil then
        Lighting.GlobalShadows = self._previousGlobalShadows
        self._previousGlobalShadows = nil
    end
end

--- 用各层顶盖和地板的实际范围判断进洞，避免洞顶和海面触发效果。
function Comp:RefreshLighting()
    local character = self:GetPlayerCharacter()
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local mine = FXLoader:FindFromWorkspace("BlockMeshs.mine")
    if not root or not root:IsA("BasePart") or not mine then
        self:SetInCave(false)
        return
    end

    local position = root.Position
    for levelIndex, level in ipairs(mine:GetChildren()) do
        local ceiling = level:FindFirstChild("CaveCeiling", true)
        if not ceiling or not ceiling:IsA("Model") then
            continue
        end
        local roofFrame, roofSize = ceiling:GetBoundingBox()
        local localPosition = roofFrame:PointToObjectSpace(position)
        if math.abs(localPosition.X) >= roofSize.X * 0.5
            or math.abs(localPosition.Z) >= roofSize.Z * 0.5
            or localPosition.Y >= -roofSize.Y * 0.5 then
            continue
        end

        local floor = level:FindFirstChild("CaveFloor", true)
        if floor and floor:IsA("Model") then
            local floorFrame, floorSize = floor:GetBoundingBox()
            if floorSize.Y > 0 and position.Y >= floorFrame.Position.Y + floorSize.Y * 0.5 then
                self:SetInCave(true)
                return
            end
        end
    end
    self:SetInCave(false)
end

return Comp
