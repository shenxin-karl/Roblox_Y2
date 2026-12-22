local FX = _G.FX
local Preview = FX.Class("CGMPanelPreview", "CGMPanelView")

--- 为面板提供独立的模拟开关。
--- @param owner table 预览宿主。
function Preview:Ctor(owner)
    Preview.Super.Ctor(self, owner)
    self.Config = {
        oreOptions = {
            {id = 1001, name = "普通"}, {id = 1106, name = "银"}, {id = 1107, name = "金"},
            {id = 1102, name = "冰霜"}, {id = 1103, name = "烈焰"}, {id = 1105, name = "星界"},
            {id = 1108, name = "钻石"}, {id = 1109, name = "彩虹"}, {id = 1104, name = "风暴"},
        },
        blankQualityMax = 34,
        cartLevelMax = 100,
    }
    self.State = {
        freeUpgrades = false,
        guaranteedForge = false,
        luckyForgeMode = "Off",
        resetPending = false,
        grantPending = false,
    }
end

--- 节点绑定后显示面板。
function Preview:OnReady()
    Preview.Super.OnReady(self)
    self._money.Text = "9e15"
    self:BindUIData()
    self:Show()
end

--- 验证动作派发与开关映射，不写真实游戏数据。
--- @param action string 稳定命令名。
--- @param payload table 命令参数。
function Preview:OnUIAction(action, payload)
    if action == "SetFreeUpgrades" then
        self.State.freeUpgrades = payload.enabled
    elseif action == "SetGuaranteedForge" then
        self.State.guaranteedForge = payload.enabled
    elseif action == "SetLuckyForge" then
        self.State.luckyForgeMode = payload.mode
    end
    if action == "GiveOre" or action == "GiveBlank" or action == "GiveDiamonds" then
        print(string.format("GM action: %s, quantity: %d", action, payload.quantity))
    elseif action == "SetCartPower" then
        print("GM cart level:", payload.level)
    elseif action == "SetMoney" then
        print("GM money balance:", payload.amount)
    else
        print("GM action: " .. action)
    end
    self:RefreshUI()
end

return Preview