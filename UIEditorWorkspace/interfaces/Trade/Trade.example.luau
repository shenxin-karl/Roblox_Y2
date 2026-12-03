local FX = _G.FX
local Preview = FX.Class("CTradePreview", "CTradeView")

--- 展示可滚动的模拟玩家列表。
function Preview:OnReady()
    Preview.Super.OnReady(self)
    self.State = {
        listVisible = true,
        players = {
            {userId = 1, displayName = "Roblox"},
            {userId = 2, displayName = "John Doe", canTrade = false},
            {userId = 3, displayName = "Jane Doe"},
            {userId = 156, displayName = "Builderman"},
            {userId = 261, displayName = "Shedletsky"},
            {userId = 48103520, displayName = "ForgeRunner"},
            {userId = 1243057, displayName = "EmberSmith"},
            {userId = 698712377, displayName = "ShadowBlade"},
        },
    }
    for _, player in ipairs(self.State.players) do
        player.avatarImage = ""
    end
    self:BindUIData()
    self:Show()
end

--- 核对点击的稳定 ID，并模拟数据更新。
--- @param action string 模拟动作。
--- @param payload table 当前动作的用户 ID。
function Preview:OnUIAction(action, payload)
    local state = self.State
    assert(action == "RequestTrade", "Invalid trade action")
    local target
    for _, player in ipairs(state.players) do
        if player.userId == payload.userId then
            target = player
            break
        end
    end
    assert(target and target.canTrade ~= false, "Invalid trade target")
    local last = state.players[#state.players]
    if last.userId == 698712377 then
        table.remove(state.players)
        table.insert(state.players, 2, {userId = 102, displayName = last.displayName, avatarImage = ""})
    end
    self:RefreshUI()
    self:RefreshUI()
    print(action, payload.userId)
end

return Preview
