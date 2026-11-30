local FX = _G.FX
local CForgeResultPreview = FX.Class("CForgeResultPreview", "CForgeResultView")

-- 构造截图示例使用的锻造结果和下一等级预览。
-- @param owner table 编辑器组件宿主
function CForgeResultPreview:Ctor(owner)
    CForgeResultPreview.Super.Ctor(self, owner)
    self.Config = {
        resultId = "wooden-sword-preview",
        weaponName = "Wooden Practice Sword",
        qualityName = "Common",
        baseIncomePerSecond = 1.2,
    }
    self.State = {
        level = 4,
        furnaceMaxLevel = 5,
        incomePerSecond = 4.05,
        resume = {
            nextLevel = 5,
            nextIncomePerSecond = 6.08,
            gemCost = 20,
            available = true,
            canFinish = true,
        },
    }
end

-- 绑定后显示模拟结果。
function CForgeResultPreview:OnReady()
    CForgeResultPreview.Super.OnReady(self)
    self:BindUIData()
    self:Show()
end

-- 模拟恢复后成功升至上限，或将当前品质的武器直接出炉。
-- @param action string 动作名
-- @param payload table 包含 resultId 的动作参数
function CForgeResultPreview:OnUIAction(action, payload)
    assert(payload.resultId == self.Config.resultId, "Unexpected forge result ID")
    assert(action == "ResumeForge" or action == "FinishForge" or action == "CollectWeapon" or action == "CloseResult",
        "Unexpected forge action")
    if action == "ResumeForge" then
        local resume = self.State.resume
        self.State.level = resume.nextLevel
        self.State.incomePerSecond = resume.nextIncomePerSecond
        self.State.resume = nil
        self:RefreshUI()
        return
    elseif action == "FinishForge" then
        self.State.resume = nil
        self:RefreshUI()
        return
    end
    self:Hide()
end

return CForgeResultPreview