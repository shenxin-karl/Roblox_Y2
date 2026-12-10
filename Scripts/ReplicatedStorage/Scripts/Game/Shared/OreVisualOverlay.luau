-- 矿石与武器共用的变异粒子挂载入口。
local Overlay = {}

--- 按展示部件的尺寸挂载独立特效。再次调用可替换特效，传 nil 恢复无变异。
--- @param bounds BasePart 覆盖矿体或武器的展示部件。
--- @param template BasePart? OreMutationEffects 下的模板，其尺寸定义特效参考空间。
--- @param name string 调用方用于定位和替换特效的节点名称。
--- @return Attachment? 挂载后的特效节点，无变异时返回 nil。
function Overlay.Apply(bounds, template, name)
    local previous = bounds:FindFirstChild(name)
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
    root.Name = name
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
    return root
end

return Overlay
