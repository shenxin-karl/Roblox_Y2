-- 矿洞灯光与 Studio 矿石门演示。演示不依赖正式矿车和伤害规则。
local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local FX = _G.FX
local FXLoader = FX.Loader
local GameUtility = FXLoader:RequireShared("Scripts.Game.Shared.GameUtility")
local SMineGatePreview = {}

--- 初始化单道门的 Studio 伤害和重置接口。
--- @param gate Model 独立矿石门，测试血量由场景属性提供。
--- @param effects Folder 临时碎块容器。
local function BindGate(gate, effects)
    local wall = gate.StoneBlocks
    local originalPivot = wall:GetPivot()
    local stones = wall:GetChildren()
    local hud = gate.HUDAnchor.GateHUD
    local indicator = hud.HealthBar
    local barrier = gate.Barrier
    local impactAnchor = gate.ImpactAnchor
    local maxHealth = gate:GetAttribute("MaxHealth")
    local random = Random.new()
    local fragments = Instance.new("Folder")
    fragments.Name = gate.Name
    fragments.Parent = effects
    local hitVersion = 0

    --- 同时更新门的属性、碰撞和头顶血量条。
    --- @param health number 门的剩余演示血量。
    local function SetHealth(health)
        local destroyed = health == 0
        gate:SetAttribute("CurrentHealth", health)
        gate:SetAttribute("IsDestroyed", destroyed)
        barrier.CanCollide = not destroyed
        barrier.CanQuery = not destroyed
        hud.Enabled = not destroyed
        indicator.Fill.Size = UDim2.fromScale(health / maxHealth, 1)
        indicator.Count.Text = GameUtility.NumberToText(health) .. " / " .. GameUtility.NumberToText(maxHealth)
    end

    local impact = Instance.new("BindableEvent")
    impact.Name = "PreviewImpact"
    impact.Parent = gate
    impact.Event:Connect(function(damage)
        if typeof(damage) ~= "number" or damage <= 0 or damage ~= damage or damage == math.huge then
            return
        end
        if gate:GetAttribute("IsDestroyed") then
            return
        end

        hitVersion += 1
        wall:PivotTo(originalPivot)
        local remaining = math.max(0, gate:GetAttribute("CurrentHealth") - damage)
        SetHealth(remaining)
        local dust = impactAnchor.Impact.Dust
        if remaining > 0 then
            impactAnchor.CrackSound:Play()
            dust:Emit(9)
            wall:PivotTo(originalPivot * CFrame.new(0.14, 0, -0.21))
            local thisImpact = hitVersion
            task.delay(0.095, function()
                if thisImpact == hitVersion then
                    wall:PivotTo(originalPivot)
                end
            end)
            return
        end

        impactAnchor.BreakSound:Play()
        dust:Emit(32)
        for index, stone in stones do
            if index % 4 ~= 0 then
                local fragment = stone:Clone()
                fragment.Size *= random:NextNumber(0.37, 0.84)
                fragment.CanCollide = false
                fragment.CanTouch = false
                fragment.CanQuery = false
                fragment.Anchored = false
                fragment.Parent = fragments
                fragment.AssemblyLinearVelocity = originalPivot:VectorToWorldSpace(Vector3.new(
                    random:NextNumber(-16, 16), random:NextNumber(9, 23), random:NextNumber(-23, -8)
                ))
                fragment.AssemblyAngularVelocity = Vector3.new(
                    random:NextNumber(-6, 6), random:NextNumber(-7, 7), random:NextNumber(-6, 6)
                )
                Debris:AddItem(fragment, 3)
            end
            stone.Transparency = 1
        end
    end)

    local reset = Instance.new("BindableEvent")
    reset.Name = "PreviewReset"
    reset.Parent = gate
    reset.Event:Connect(function()
        hitVersion += 1
        fragments:ClearAllChildren()
        wall:PivotTo(originalPivot)
        for _, stone in stones do
            stone.Transparency = 0
        end
        SetHealth(maxHealth)
    end)
    SetHealth(maxHealth)
end

--- 启用少量近景火光闪烁，并仅在 Studio 挂载两道门的演示接口。
function SMineGatePreview.Init()
    local level = FXLoader:FindFromWorkspace("Decorations.MineLevel")
    if not level then
        return
    end

    local campfires = level.Decorations.Campfires
    local flickeringLights = {}
    for _, instance in level.Decorations:GetDescendants() do
        if instance:IsA("PointLight") then
            local torch = instance:FindFirstAncestor("ArchSconce")
            if torch or instance:IsDescendantOf(campfires) then
                table.insert(flickeringLights, instance)
            end
        end
    end
    task.spawn(function()
        local random = Random.new()
        while level.Parent do
            for _, light in flickeringLights do
                local brightness = light:GetAttribute("BaseBrightness") * random:NextNumber(0.84, 1.12)
                TweenService:Create(light, TweenInfo.new(0.26), { Brightness = brightness }):Play()
            end
            task.wait(0.28)
        end
    end)

    if RunService:IsStudio() then
        local effects = Instance.new("Folder")
        effects.Name = "PreviewFragments"
        effects.Parent = level
        for _, gate in level.Gates:GetChildren() do
            BindGate(gate, effects)
        end
    end
end

return SMineGatePreview
