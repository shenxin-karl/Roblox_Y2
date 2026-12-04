local FX = _G.FX
local CForgeLoadingPreview = FX.Class("CForgeLoadingPreview", "CForgeLoadingView")

-- 提供预览用进度，检查未填满时的轨道和文字。
-- @param owner table 编辑器传入的组件宿主
function CForgeLoadingPreview:Ctor(owner)
    CForgeLoadingPreview.Super.Ctor(self, owner)
    self.State = { Progress = 0.68 }
end

-- App 没有帧时钟，移入铁砧依次查看四次命中、成品、重置与下一轮。
function CForgeLoadingPreview:OnReady()
    CForgeLoadingPreview.Super.OnReady(self)
    local poses = { 1, 2.7, 4.4, 6.1, 6.7, 7.64, 8 }
    local index = 0
    local anvil = FX.Loader:PlayerGui("ForgeLoadingUI.ForgeSceneBox.AnvilImg")
    self:TrackConnection(anvil.MouseEnter:Connect(function()
        index = index % #poses + 1
        self:SetForgeTime(poses[index])
    end))
end

-- 模拟玩家收起加载页。
-- @param action string 界面发出的动作。
-- @param payload table 跳过动作无附加参数。
function CForgeLoadingPreview:OnUIAction(action, payload)
    if action == "Skip" then
        self:Hide()
    end
end

return CForgeLoadingPreview