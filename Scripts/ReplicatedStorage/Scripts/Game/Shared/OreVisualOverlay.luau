-- 矿石视觉资产的可选挂载入口。矿种、变异和玩法编号由调用方选择。
local Overlay = {}
local OverlayName = "OreMutationOverlay"

--- 在矿石底面挂载独立特效。再次调用可替换特效，传 nil 恢复无变异。
--- @param ore Model 矿石模板的展示副本，PrimaryPart 为覆盖矿体的 MiningBounds。
--- @param template BasePart? OreMutationEffects 下的模板，其尺寸定义特效参考空间。
function Overlay.Apply(ore, template)
    local bounds = ore.PrimaryPart
    local previous = bounds:FindFirstChild(OverlayName)
    if previous then
        previous:Destroy()
    end
    if not template then
        return
    end

    local scale = bounds.Size / template.Size
    -- 粒子是朝向镜头的面片，以矿体正面宽度为基准，避免薄矿体将特效压成小点。
    local particleScale = math.max(scale.X, scale.Z, scale.Y * 0.85)
    local root = template.Overlay:Clone()
    root.Name = OverlayName
    root.Position *= scale
    for index, node in ipairs(root:GetDescendants()) do
        if node:IsA("Attachment") then
            node.Position *= scale
        elseif node:IsA("ParticleEmitter") then
            local points = {}
            for pointIndex, point in ipairs(node.Size.Keypoints) do
                points[pointIndex] = NumberSequenceKeypoint.new(point.Time, point.Value * particleScale, point.Envelope * particleScale)
            end
            node.Size = NumberSequence.new(points)
            node.Speed = NumberRange.new(node.Speed.Min * scale.Y, node.Speed.Max * scale.Y)
            node.Acceleration *= scale
        end
    end
    root.Parent = bounds
end

return Overlay
