-- 装备说明容器与世界交互共用的弹窗遮挡判断。
local RunService = game:GetService("RunService")
local FXLoader = _G.FX.Loader
local ActionButton = {}
local PopupNames = {"UpgradeWorkshopUI", "OfflineIncomeUI", "WelfareUI", "GMPanelUI", "AuraShopUI",
    "CurrencyShopUI", "ShopPurchaseUI", "SellWeaponsUI", "BaseInfoUI", "OreFusionUI", "FusionTimingUI"}
local worldLayer

--- 弹窗打开时隐藏装备说明，避免说明层透出。
--- @return Frame 装备说明容器。
function ActionButton.GetWorldLayer()
    if not worldLayer then
        worldLayer = Instance.new("Frame")
        worldLayer.Name = "WorldInteractionLayer"
        worldLayer.BackgroundTransparency = 1
        worldLayer.Size = UDim2.fromScale(1, 1)
        worldLayer.Parent = FXLoader:PlayerGui("Main")
        local layer = worldLayer
        local connection = RunService.RenderStepped:Connect(function()
            layer.Visible = not ActionButton.IsBlockedByPopup(layer.Parent.Parent)
        end)
        layer.Destroying:Connect(function()
            connection:Disconnect()
            worldLayer = nil
        end)
    end
    return worldLayer
end

--- 挡住世界交互的弹窗可被当前正在引导的界面单独豁免。
--- @param playerGui PlayerGui 本地玩家的界面容器。
--- @param allowedPopup string? 当前步骤需要操作的弹窗名称。
--- @return boolean 是否有弹窗需要屏蔽世界交互。
function ActionButton.IsBlockedByPopup(playerGui, allowedPopup)
    for index, name in ipairs(PopupNames) do
        local popup = playerGui:FindFirstChild(name)
        if name ~= allowedPopup and popup and popup:IsA("ScreenGui") and popup.Enabled then
            return true
        end
    end
    return false
end

return ActionButton
