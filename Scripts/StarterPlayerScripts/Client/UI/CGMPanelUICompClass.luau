-- GM 面板接入：展示沿用导出 View，所有玩法结果由服务端裁定。
local FX = _G.FX
local FXLoader = FX.Loader
local Text = FX.Text
local WorkshopRules = FXLoader:RequireShared("Scripts.Game.Shared.UpgradeWorkshopRules")
local TranslationTexts = Text.Define("GMPanel", {
    ResetTitle = "Reset Save Data",
    ConfirmReset = "Reset your own save data?",
    ResetNotice = "Your currency, inventory, and gameplay progress will be reset. This cannot be undone.",
})
-- GM 面板统一显示中文指令反馈。
local InvalidMoneyAmountMessage = "请输入非负整数（上限约 9e15）。"
local CommandMessages = {
    ["GM.Forbidden"] = "只有开发者可以使用这些功能。",
    ["GM.Unknown"] = "操作失败，请重试。",
    ["GM.Busy"] = "上一条指令还在处理，请稍后重试。",
    ["GM.SaveFailed"] = "存档尚未确认保存，请稍后重试。",
    ["GM.Success"] = "操作成功。",
    ["GM.InvalidGrant"] = "请检查所选类型、品质和数量。",
    ["GM.InvalidCartLevel"] = "请输入有效的矿车动力等级。",
    ["GM.InvalidMoneyAmount"] = InvalidMoneyAmountMessage,
    ["GM.MoneySet"] = "金币余额已更新。",
    ["GM.GrantFailed"] = "发放失败，请检查背包空间。",
    ["GM.NoNearbySword"] = "请靠近自己摆放的剑，再补足升级材料。",
    ["GM.NoActiveForge"] = "请先开始锻造，再测试锻造损毁。",
}
FXLoader:RequireFromParent(script, "Generated.CGMPanelView")
local Component = FX.Class("CGMPanelUICompClass", "CGMPanelView")

--- 提供主界面按钮使用的组件名。
--- @return string GM 面板组件协作名。
function Component:GetCompName()
    return "CGMPanelUIComp"
end

--- 父类只初始化节点和窗口适配；提供首次渲染的完整状态。
--- @param owner table 当前开发者玩家对象。
function Component:Ctor(owner)
    Component.Super.Ctor(self, owner)
    local oreOptions = {}
    for id, item in pairs(_G.ItemConfig.Data) do
        if item.Type == "Ore" then
            table.insert(oreOptions, {id = id, name = Text.TrSource(_G.ItemConfig.Display[id].Name)})
        end
    end
    table.sort(oreOptions, function(left, right)
        return left.id < right.id
    end)
    self.Config = {
        oreOptions = oreOptions,
        blankQualityMax = WorkshopRules.GetMaxBlankLuckLevel(),
        cartLevelMax = WorkshopRules.GetLevel(WorkshopRules.GetMaxLevel("strength")),
    }
    self.State = {
        freeUpgrades = false,
        guaranteedForge = false,
        luckyForgeMode = "Off",
        resetPending = false,
        grantPending = false,
    }
end

--- 开关跟随服务端同步的玩家属性，首次保持关闭。
function Component:OnReady()
    if self._bound then
        return
    end
    Component.Super.OnReady(self)
    local player = self:GetPlayerNode()
    --- 服务端清除分镜属性即恢复普通幸运概率。
    local function syncSwitches()
        self.State.freeUpgrades = player:GetAttribute("GMFreeUpgrades") == true
        self.State.guaranteedForge = player:GetAttribute("GMGuaranteedForge") == true
        self.State.luckyForgeMode = player:GetAttribute("GMLuckyForgeMode") or "Off"
        self:RefreshUI()
    end
    self:TrackConnection(player:GetAttributeChangedSignal("GMFreeUpgrades"):Connect(syncSwitches))
    self:TrackConnection(player:GetAttributeChangedSignal("GMGuaranteedForge"):Connect(syncSwitches))
    self:TrackConnection(player:GetAttributeChangedSignal("GMLuckyForgeMode"):Connect(syncSwitches))
    syncSwitches()
    self:Hide()
    self._bound = true
end

--- View 拒绝不合法输入时，用通用提示说明格式。
--- @param action string 未提交的表单动作。
function Component:OnInvalidInput(action)
    local message = if action == "SetMoney" then InvalidMoneyAmountMessage
        elseif action == "GiveBlank"
        then string.format("品质须为 1–%d 的整数，数量须为 1–100 的整数。", self.Config.blankQualityMax)
        elseif action == "GiveDiamonds" then "钻石数量须为 1–2,147,483,647 的整数。"
        elseif action == "SetCartPower" then string.format("矿车动力等级须为 1–%d 的整数。", self.Config.cartLevelMax)
        else "请选择矿石，数量可留空或填写 1–100 的整数。"
    self:GetPlayerObject():RequireComponent("FCCommonUIComp"):ShowTips(message)
end

--- 发放等待服务端回执以避免重复提交；重置存档仍需二次确认。
--- @param action string View 发出的稳定命令名。
--- @param payload table View 读取的表单或开关参数。
function Component:OnUIAction(action, payload)
    if action == "GiveBlank" or action == "GiveOre" or action == "GiveDiamonds" or action == "SetCartPower" then
        if self.State.grantPending then
            return
        end
        self.State.grantPending = true
        self:RefreshUI()
        self:SendCommand(action, payload)
        if self:GetOwner() then
            self.State.grantPending = false
            self:RefreshUI()
        end
        return
    end
    if action ~= "ResetData" then
        self:SendCommand(action, payload)
        return
    end
    if self.State.resetPending then
        return
    end
    self:GetOwner():RequireComponent("ConfirmDialogUIComp"):Open({
        title = TranslationTexts.ResetTitle,
        message = TranslationTexts.ConfirmReset,
        notice = TranslationTexts.ResetNotice,
    }, function()
        if not self:GetOwner() or self.State.resetPending then
            return
        end
        self.State.resetPending = true
        self:RefreshUI()
        self:SendCommand(action, payload)
        if self:GetOwner() then
            self.State.resetPending = false
            self:RefreshUI()
        end
    end)
end

--- 发送已提交的命令，并以服务端回执展示操作结果。
--- @param action string 已确认的面板命令名。
--- @param payload table View 提供的命令参数。
function Component:SendCommand(action, payload)
    local ok, result = pcall(FX.Network.InvokeServer, FX.Network, "C2S_GMCommand", action, payload)
    local owner = self:GetOwner()
    if not owner then
        return
    end
    local message = if action == "SetMoney" then "金币余额设置失败，请重试。" else "指令未完成，请重试。"
    if ok and type(result) == "table" then
        if action == "ResetData" and result.success == true then
            message = "数据已重置并保存。"
        elseif type(result.key) == "table" then
            message = CommandMessages[result.key.Key] or message
        end
    end
    owner:RequireComponent("FCCommonUIComp"):ShowTips(message)
end

return Component
