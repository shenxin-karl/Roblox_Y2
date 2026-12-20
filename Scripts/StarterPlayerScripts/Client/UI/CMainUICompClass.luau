-- 项目主界面：绑定 Studio 原生 HUD，并保留通用道具说明。
local GuiService = game:GetService("GuiService")
local SocialService = game:GetService("SocialService")
local TextService = game:GetService("TextService")
local UserInputService = game:GetService("UserInputService")
local FX, FC = _G.FX, _G.FC
local FXLoader = FX.Loader
local Text = FX.Text
local FCItemDescription = FXLoader:RequireShared("Scripts.Framework.Client.FCItemDescription")
local ActionButton = FXLoader:RequireFromParent(script, "CActionButton")
local DiamondPurchase = FXLoader:RequireFromParent(script, "CDiamondPurchase")
local InventoryDisplay = FXLoader:RequireFromParent(script, "CInventoryDisplay")
local MineRideControls = FXLoader:Require(script.Parent.Parent, "Player.CMineRideControls")
local WorkshopRules = FXLoader:RequireShared("Scripts.Game.Shared.UpgradeWorkshopRules")
local ItemConfig = FXLoader:RequireShared("Scripts.Game.Configs.ItemConfig")
local GameUtility = FXLoader:RequireShared("Scripts.Game.Shared.GameUtility")
local SwordRules = FXLoader:RequireShared("Scripts.Game.Shared.SwordRules")
local MoneyMultiplier = FXLoader:RequireShared("Scripts.Game.Shared.MoneyMultiplierRules")
local PlayerDataConfig = _G.PlayerDataConfig
local TranslationTexts = Text.Define("MainItemDescription", {
    Traits = "{description}\nMutation: {mutation}\nBlank luck level: {blankLuckLevel:int}",
    GM = "GM",
    Multiplier = "×{rate} Cash",
    MultiplierMaxed = "Max level",
    AutoReturn = "Auto Return",
    MaxSpeed = "Max Speed: {speed:int}",
    CurrentMaxSpeed = "Current Max Speed: {speed:int}",
})
local Component = FX.Class("CMainUICompClass", "FCUICompClass")

local NAVIGATION_ICON_INSET = 38

--- 返回项目主界面组件协作名。
--- @return string 主界面组件名。
function Component:GetCompName()
    return "CMainUIComp"
end

--- 绑定 Studio 主界面、余额、返程、传送、工坊、交易与设置入口，装备说明沿用现有展示。
function Component:OnReady()
    self._rootNode = FXLoader:PlayerGui("Main.HUD")
    self._topNav = FXLoader:Here(self._rootNode, "TopNav")
    self._topNavDefaultPosition = self._topNav.Position
    self._sideNav = FXLoader:Here(self._rootNode, "SideNav")
    self._sideNavDefaultPosition = self._sideNav.Position
    self._moneyLabel = FXLoader:Here(self._rootNode, "Wallet.CashStat.Money")
    self:WatchDataChanged(PlayerDataConfig.Money, function()
        self:RefreshMoney()
    end)
    local diamondLabel = FXLoader:Here(self._rootNode, "Wallet.DiamondStat.Value")
    --- 首次同步和钻石余额变动时更新钱包。
    --- @param diamonds number 当前钻石余额。
    self:WatchDataChanged(PlayerDataConfig.Diamonds, function(diamonds)
        diamondLabel.Text = GameUtility.NumberToText(diamonds)
    end)
    local refreshHome = self:BindHomeNavigation()
    local refreshSpeedPanel = self:BindRideSpeed()
    --- 同一组件对同名事件只保留一个回调，统一刷新两个乘车入口。
    local function RefreshRide()
        refreshHome()
        refreshSpeedPanel()
    end
    self:SubscribeEvent("MineRideSeatChanged", RefreshRide)
    RefreshRide()
    self:BindCommerceNavigation()
    self:BindMoneyMultiplierButton()
    self:BindEarningsHUD()
    self._settingsButton = FXLoader:Here(self._rootNode, "SettingsButton")
    self._settingsDefaultPosition = self._settingsButton.Position
    self:TrackConnection(self._settingsButton.Activated:Connect(function()
        self:GetOwner():RequireComponent("SettingsUIComp"):Show()
    end))
    -- 侧栏只打开工坊组件，关闭及重复打开的刷新由生成 View 负责。
    self:TrackConnection(FXLoader:Here(self._rootNode, "SideNav.Upgrade").Activated:Connect(function()
        self:GetOwner():RequireComponent("CUpgradeWorkshopUICompClass"):Show()
    end))
    self:TrackConnection(FXLoader:Here(self._sideNav, "Trade").Activated:Connect(function()
        self:GetOwner():RequireComponent("CTradeUICompClass"):SetListVisible(true)
    end))
    self:BindTradeInvitePopup()
    self._itemDescription = FCItemDescription.New()
    self._itemDescription.Root.Parent = ActionButton.GetWorldLayer()
    self._itemDescription.Root.AnchorPoint = Vector2.new(1, 0)
    for index, property in ipairs({"AbsolutePosition", "AbsoluteSize"}) do
        self:TrackConnection(self._topNav:GetPropertyChangedSignal(property):Connect(function()
            self:PositionItemDescription()
        end))
    end
    self:PositionItemDescription()
    self._itemDescriptionScale = Instance.new("UIScale")
    self._itemDescriptionScale.Name = "ResponsiveScale"
    self._itemDescriptionScale.Parent = self._itemDescription.Root
    self:TrackConnection(self._rootNode:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        self:RefreshLayout()
    end))
    self:TrackConnection(self._topNav:GetPropertyChangedSignal("Size"):Connect(function()
        self:RefreshLayout()
    end))
    self:TrackConnection(GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(function()
        self:RefreshLayout()
    end))
    self:RefreshLayout()
    self:ConfigureHudTextSizing()
    self._selectedToolConnections = {}
    self:TrackConnection(self._rootNode:GetPropertyChangedSignal("Visible"):Connect(function()
        self:RefreshSelectedTool()
    end))
    self:TrackConnection(FC.Localization.Changed:Connect(function()
        self:RefreshSelectedTool()
    end))
    --- 角色重生后替换装备监听。
    --- @param character Model 当前玩家角色。
    self:TrackConnection(self:GetPlayerNode().CharacterAdded:Connect(function(character)
        self:BindCharacterTools(character)
    end))
    self:TrackConnection(self:GetPlayerNode().CharacterRemoving:Connect(function()
        self:SetSelectedTool(nil)
    end))
    local character = self:GetPlayerNode().Character
    if character then
        self:BindCharacterTools(character)
    end
    self:BindPopupVisibility()
    self:Show()
end

--- 弹窗只控制 Main 屏幕，保留锻造和排行榜对 HUD.Visible 的独立控制。
function Component:BindPopupVisibility()
    local main = self._rootNode.Parent
    local popups = {}

    --- 关闭叠加窗口时，等最后一个弹窗退出才恢复主界面。
    local function RefreshVisibility()
        for index, popup in ipairs(popups) do
            if popup.Enabled then
                main.Enabled = false
                return
            end
        end
        main.Enabled = true
    end

    for index, name in ipairs({
        "WelfareUI", "CollectionUI", "CurrencyShopUI", "ShopPurchaseUI", "UpgradeWorkshopUI", "BaseInfoUI",
        "OreFusionUI", "FusionTimingUI",
    }) do
        local popup = FXLoader:PlayerGui(name)
        table.insert(popups, popup)
        self:TrackConnection(popup:GetPropertyChangedSignal("Enabled"):Connect(RefreshVisibility))
    end
    RefreshVisibility()
end

--- 仅在驾驶矿车时显示限速面板，每次上车默认跟随力量等级的速度上限。
--- @return function 上下车时重置面板的回调。
function Component:BindRideSpeed()
    local panel = FXLoader:Here(self._rootNode, "RideSpeed")
    local input = FXLoader:Here(panel, "Input")
    local maximum = FXLoader:Here(panel, "Maximum")
    local current = FXLoader:Here(panel, "Current")
    local limit, maxSpeed

    --- 同步等级上限和当前生效的手动限速，保留正在编辑的输入。
    local function RefreshMaximum()
        local strength = self:GetTable(PlayerDataConfig.UpgradeWorkshop).strength
        maxSpeed = math.round(WorkshopRules.BaseCartSpeed * WorkshopRules.GetCartSpeedMultiplier(strength))
        maximum.Text = Text.Tr(TranslationTexts.MaxSpeed, { speed = maxSpeed })
        local effectiveSpeed = math.min(limit or maxSpeed, maxSpeed)
        current.Text = Text.Tr(TranslationTexts.CurrentMaxSpeed, { speed = effectiveSpeed })
        if not input:IsFocused() then
            input.Text = tostring(effectiveSpeed)
        end
    end

    --- 提交正整数限速，Max 解除固定限速。
    --- @param value number? 玩家指定速度，留空表示 Max。
    local function Apply(value)
        limit = value
        MineRideControls.SetSpeedLimit(limit)
        RefreshMaximum()
    end

    --- 无效输入恢复原值，超出上限时取当前上限。
    local function Confirm()
        local value = tonumber(input.Text:match("^%s*(%d+)%s*$") or "")
        if value and value >= 1 then
            Apply(math.min(value, maxSpeed))
        else
            RefreshMaximum()
        end
    end

    --- 下车时退出编辑，避免键盘继续拦截角色输入。
    local function RefreshSeat()
        panel.Visible = MineRideControls.IsRiding()
        if input:IsFocused() then
            input:ReleaseFocus()
        end
        limit = nil
        if panel.Visible then
            RefreshMaximum()
        end
    end

    self:TrackConnection(FXLoader:Here(panel, "Confirm").Activated:Connect(Confirm))
    self:TrackConnection(FXLoader:Here(panel, "Max").Activated:Connect(function()
        Apply(nil)
    end))
    --- 允许键盘回车确认，普通失焦时留给按钮处理。
    --- @param enterPressed boolean 是否通过回车结束输入。
    self:TrackConnection(input.FocusLost:Connect(function(enterPressed)
        if enterPressed and panel.Visible then
            Confirm()
        end
    end))
    self:WatchDataChanged(PlayerDataConfig.UpgradeWorkshop, RefreshMaximum)
    self:TrackConnection(FC.Localization.Changed:Connect(RefreshMaximum))
    return RefreshSeat
end

--- 步行进入矿区时隐藏基地入口，乘坐矿车时仍可使用自动返程。
--- @return function 上下车时刷新入口的回调。
function Component:BindHomeNavigation()
    local button = FXLoader:Here(self._topNav, "Home")
    local markers = self:RequireComponent("CBaseOwnerMarkerComp")
    local homeVisible = button.Visible
    -- 底板和三层柔影与按钮同级，隐藏按钮时需要一起收起。
    local shadows = {}
    for index, name in ipairs({"HomeShadow", "HomeSoftShadow1", "HomeSoftShadow2", "HomeSoftShadow3"}) do
        local shadow = FXLoader:Here(self._topNav, name)
        shadows[shadow] = shadow.Visible
    end
    local homeText = button.Text
    local homeAutoLocalize = button.AutoLocalize

    --- 进出矿区、上下车或切换语言时同步显隐与当前动作。
    local function Refresh()
        local riding = MineRideControls.IsRiding()
        button.Visible = homeVisible and (riding or not markers:IsInMine())
        for shadow, visible in pairs(shadows) do
            shadow.Visible = button.Visible and visible
        end
        button.AutoLocalize = not riding and homeAutoLocalize
        button.Text = if riding then Text.Tr(TranslationTexts.AutoReturn) else homeText
    end

    self:SubscribeEvent("MineZoneChanged", Refresh)
    self:TrackConnection(FC.Localization.Changed:Connect(Refresh))
    self:TrackConnection(button.Activated:Connect(function()
        if MineRideControls.IsRiding() then
            MineRideControls.StartReturn()
        elseif not markers:IsInMine() then
            FX.Network:SendMsgToServer("C2S_ReturnHome")
        end
    end))
    return Refresh
end

--- 收到服务端邀请时显示发起者，匹配的关闭回执到达后才隐藏。
function Component:BindTradeInvitePopup()
    local popup = FXLoader:Here(self._rootNode, "TradeInvitePopup")
    self._tradeInviteScale = FXLoader:Here(popup, "ResponsiveScale")
    local requester = FXLoader:Here(popup, "RequesterName")
    local accept = FXLoader:Here(popup, "AcceptButton")
    local decline = FXLoader:Here(popup, "DeclineButton")
    local inviteToken
    local pending = false

    FX.Network:RegServerMsgCallback("S2C_TradeInviteReceived", function(token, requesterName)
        inviteToken = token
        pending = false
        accept.Interactable, decline.Interactable = true, true
        requester.Text = requesterName
        popup.Visible = true
    end)
    FX.Network:RegServerMsgCallback("S2C_TradeInviteClosed", function(token)
        if inviteToken == token then
            inviteToken = nil
            popup.Visible = false
        end
    end)

    for index, button in ipairs({accept, decline}) do
        self:TrackConnection(button.Activated:Connect(function()
            if not inviteToken or pending then
                return
            end
            pending = true
            accept.Interactable, decline.Interactable = false, false
            FX.Network:SendMsgToServer("C2S_ReplyTradeInvite", inviteToken, button == accept)
        end))
    end
end

--- 右下角仅展示好友收益和悬停说明，左侧邀请按钮打开官方菜单。
function Component:BindEarningsHUD()
    local friendRow = FXLoader:Here(self._rootNode, "FriendBoost")
    local friendLabel = FXLoader:Here(friendRow, "Bonus")
    local inviteButton = FXLoader:Here(self._sideNav, "Invite")
    local tooltip = FXLoader:Here(friendRow, "Tooltip")
    self:TrackConnection(friendRow.MouseEnter:Connect(function()
        tooltip.Visible = true
    end))
    self:TrackConnection(friendRow.MouseLeave:Connect(function()
        tooltip.Visible = false
    end))
    self:TrackConnection(inviteButton.Activated:Connect(function()
        tooltip.Visible = false
        local player = self:GetPlayerNode()
        local success, message = pcall(function()
            if SocialService:CanSendGameInviteAsync(player) and inviteButton.Parent then
                SocialService:PromptGameInvite(player)
            end
        end)
        if not success then
            warn("Unable to open friend invite:", message)
        end
    end))

    local friend = self:RequireComponent("FCFriendComp")
    --- 好友人数变化后，更新图标上方的加成百分比。
    local function RefreshFriendBoost()
        local bonus = MoneyMultiplier.GetFriendBonus(friend:GetFriendCountInRoom())
        friendLabel.Text = string.format("+%d%%", math.round(bonus * 100))
    end
    self:SubscribeEvent("FriendStateChanged", RefreshFriendBoost)
    RefreshFriendBoost()
end

--- 顶栏负责传送，侧栏仍直接打开货币商店和福利界面。
function Component:BindCommerceNavigation()
    local shop = FXLoader:Here(self._rootNode, "SideNav.CurrencyShop")
    self:TrackConnection(shop.Activated:Connect(DiamondPurchase.Open))

    local mine = FXLoader:Here(self._topNav, "Mine")
    self:TrackConnection(mine.Activated:Connect(function()
        FX.Network:SendMsgToServer("C2S_TeleportToMine")
    end))
    local shopTravel = FXLoader:Here(self._topNav, "Shop")
    self:TrackConnection(shopTravel.Activated:Connect(function()
        FX.Network:SendMsgToServer("C2S_TeleportToShop")
    end))

    local welfare = FXLoader:Here(self._rootNode, "SideNav.Shop")
    local welfareCaption = FXLoader:Here(welfare, "Caption")
    local welfareEnabled = table.find(_G.NetworkProtocol.ClientMsgID, "C2S_ClaimWelfare") ~= nil
    welfareCaption.Visible = welfareEnabled
    FXLoader:Here(welfare, "Icon").Visible = welfareEnabled
    if welfareEnabled then
        self:TrackConnection(welfare.Activated:Connect(function()
            self:GetOwner():RequireComponent("CWelfareUICompClass"):Show()
        end))
    end
end

--- 绑定 Studio 倍率入口；价格放在按钮上方，倍率标题沿用 Y1 快捷入口的布局。
function Component:BindMoneyMultiplierButton()
    if not table.find(_G.NetworkProtocol.ClientMsgID, "C2S_BuyMoneyMultiplier") then
        local button = FXLoader:Find(self._rootNode, "MoneyMultiplier")
        if button then
            button.Visible = false
        end
        return
    end
    local button = FXLoader:Here(self._rootNode, "MoneyMultiplier")
    self._multiplierButton = button
    self._multiplierScale = FXLoader:Here(button, "ResponsiveScale")
    local background = FXLoader:Here(button, "Background")
    local titleLabel = FXLoader:Here(background, "Title")
    local priceLabel = FXLoader:Here(button, "PriceRow.Price")
    local diamondIcon = FXLoader:Here(button, "PriceRow.Diamond")

    -- 用模板尺寸求两个按钮面上边缘的高度差，刷新时乘同一个缩放倍率。
    local upperButton = FXLoader:Here(self._sideNav, "Shop")
    local upperButtonTop = upperButton.Position.Y.Offset - upperButton.Size.Y.Offset * upperButton.AnchorPoint.Y
        - self._sideNav.Size.Y.Offset * self._sideNav.AnchorPoint.Y
    local multiplierTop = background.Position.Y.Offset - background.Size.Y.Offset * background.AnchorPoint.Y
        - button.Size.Y.Offset * button.AnchorPoint.Y
    self._multiplierAlignmentOffset = upperButtonTop - multiplierTop
    self:TrackConnection(button.Activated:Connect(function()
        self:GetOwner():RequireComponent("CMoneyMultiplierUICompClass"):OpenPurchase()
    end))

    --- 等级和语言变化时，显示下一档真实费用；满级仅保留状态提示。
    local function RefreshOffer()
        local tier = self:GetNumber(PlayerDataConfig.PaidMultiplierTier)
        local price = MoneyMultiplier.GetNextPrice(tier)
        local rate = MoneyMultiplier.GetMultiplier(price and tier + 1 or tier)
        titleLabel.Text = Text.Tr(TranslationTexts.Multiplier, {rate = GameUtility.NumberToText(rate)})
        priceLabel.Text = price and GameUtility.NumberToText(price) or Text.Tr(TranslationTexts.MultiplierMaxed)
        diamondIcon.Visible = price ~= nil
    end
    self:WatchDataChanged(PlayerDataConfig.PaidMultiplierTier, RefreshOffer)
    self:TrackConnection(FC.Localization.Changed:Connect(RefreshOffer))
end

--- 道具说明靠安全区域右上角，紧贴顶部导航下方以缩小与现金入口的重叠范围。
function Component:PositionItemDescription()
    local description = self._itemDescription.Root
    local originY = description.Parent.AbsolutePosition.Y
    local bottom = self._topNav.AbsolutePosition.Y + self._topNav.AbsoluteSize.Y
    description.Position = UDim2.new(1, -16, 0, math.max(0, bottom - originY) + 4)
end

--- 提供当前显示的道具说明，供引导文字按实际范围避让。
--- @return GuiObject? 道具说明可见时返回它的根节点。
function Component:GetVisibleItemDescription()
    local description = self._itemDescription and self._itemDescription.Root
    local layer = description and description.Parent
    if layer and layer.Parent and layer.Parent.Enabled and layer.Visible and description.Visible then
        return description
    end
    return nil
end

--- 在加载页上方创建开发者入口，允许在服务端握手前打开面板。
--- @param loading table 本次启动的加载页组件。
function Component:CreateGMButton(loading)
    local layer = Instance.new("ScreenGui")
    layer.Name = "GMStartupUI"
    layer.ResetOnSpawn = false
    layer.DisplayOrder = loading:GetRootNode().DisplayOrder + 1
    layer.Parent = self:GetPlayerNode():WaitForChild("PlayerGui")
    self._gmStartupLayer = layer
    local button = Instance.new("TextButton")
    button.Name = "GMButton"
    button.AutoLocalize = false
    button.Text = Text.Tr(TranslationTexts.GM)
    button.Font = Enum.Font.GothamBold
    button.TextSize = 16
    button.TextColor3 = Color3.new(1, 1, 1)
    button.BackgroundColor3 = Color3.fromRGB(45, 49, 60)
    button.BorderSizePixel = 0
    button.AnchorPoint = Vector2.new(1, 0)
    button.Size = UDim2.fromOffset(56, 32)
    button:SetAttribute("BlocksTrainingClick", true)
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = button
    self:TrackConnection(button.Activated:Connect(function()
        if self._gmStartupLayer then
            loading:ClosePage()
        end
        self:GetOwner():RequireComponent("CGMPanelUIComp"):Show()
    end))
    button.Position = UDim2.new(1, -68, 0, 10)
    button.Parent = layer
    self._gmButton = button
end

--- 正常握手后沿用同一个按钮，恢复 HUD 中避让现金倍率的布局。
function Component:AttachGMButtonToHUD()
    local button = self._gmButton
    button.Parent = self._rootNode.Parent
    self._gmStartupLayer:Destroy()
    self._gmStartupLayer = nil
    local multiplier = self._multiplierButton
    local defaultTop = 10
    local gap = 8

    --- 读取倍率入口缩放后的整个点击区，给价格行和按钮都留出空间。
    local function PositionButton()
        local top = defaultTop
        if multiplier and multiplier.Visible and self._rootNode.Visible then
            local multiplierTop = multiplier.AbsolutePosition.Y - self._rootNode.AbsolutePosition.Y
            local multiplierBottom = multiplierTop + multiplier.AbsoluteSize.Y
            if multiplierTop < defaultTop + button.Size.Y.Offset + gap and multiplierBottom > defaultTop - gap then
                top = math.ceil(multiplierBottom) + gap
            end
        end
        button.Position = UDim2.new(1, -68, 0, top)
    end

    if multiplier then
        for index, property in ipairs({"AbsolutePosition", "AbsoluteSize", "Visible"}) do
            self:TrackConnection(multiplier:GetPropertyChangedSignal(property):Connect(PositionButton))
        end
        self:TrackConnection(self._rootNode:GetPropertyChangedSignal("Visible"):Connect(PositionButton))
    end
    PositionButton()
end

--- 两侧入口按设备安全区定位，避免运行时原生顶栏挤低按钮，倍率按钮对齐左侧第一排的上边缘。
--- 触屏顶栏优先保留系统按钮右侧的背包位置，主导航尽量居中，整行放不下时下移。
function Component:RefreshLayout()
    local size = self._rootNode.AbsoluteSize
    if size.X <= 0 or size.Y <= 0 then
        return
    end
    local scale = math.min(size.X / 1280, size.Y / 720, 1.25)
    for index, name in ipairs({"TopNav", "SideNav", "Wallet", "RideSpeed"}) do
        FXLoader:Here(self._rootNode, name .. ".ResponsiveScale").Scale = scale
    end
    FXLoader:Here(self._rootNode, "Wallet").Position = UDim2.new(0, 16 * scale, 1, -16 * scale)
    -- 好友倍率独立贴右下角，小屏保留至少 44 像素的显示高度。
    local friendBoost = FXLoader:Here(self._rootNode, "FriendBoost")
    local friendScale = math.max(scale, 0.6)
    FXLoader:Here(friendBoost, "ResponsiveScale").Scale = friendScale
    friendBoost.Position = UDim2.new(1, -16 * friendScale, 1, -16 * friendScale)
    self._itemDescriptionScale.Scale = scale
    self._tradeInviteScale.Scale = scale

    local defaultSidePosition = self._sideNavDefaultPosition
    local deviceArea = GuiService:GetInsetArea(Enum.ScreenInsets.DeviceSafeInsets)
    local deviceScale = math.min(deviceArea.Width / 1280, deviceArea.Height / 720, 1.25)
    local anchorOffset = self._sideNav.Size.Y.Offset * self._sideNav.AnchorPoint.Y
    -- 先投影模板上边缘，再用实际缩放还原锚点位置，避免改变按钮尺寸。
    local sideNavOffsetY = deviceArea.Min.Y + (deviceArea.Height - size.Y) * defaultSidePosition.Y.Scale
        + (defaultSidePosition.Y.Offset - anchorOffset) * deviceScale + anchorOffset * scale
    local sideNavPosition = UDim2.new(defaultSidePosition.X, UDim.new(defaultSidePosition.Y.Scale, math.round(sideNavOffsetY)))
    self._sideNav.Position = sideNavPosition
    local speedPanel = FXLoader:Here(self._rootNode, "RideSpeed")
    speedPanel.Position = UDim2.new(1, -18 * scale, 0.5, 0)
    MineRideControls.SetExitPromptSpace(size.X / 2 - (speedPanel.Size.X.Offset + 18) * scale)
    if self._multiplierScale then
        self._multiplierScale.Scale = scale
        local position = self._multiplierButton.Position
        local offsetY = sideNavPosition.Y.Offset + math.round(self._multiplierAlignmentOffset * scale)
        self._multiplierButton.Position = UDim2.new(position.X.Scale, position.X.Offset, sideNavPosition.Y.Scale, offsetY)
    end

    -- Main.HUD 从 CoreUISafeInsets 原点开始；GetInsetArea 在同一坐标系内返回顶栏区域。
    local topbarArea = GuiService:GetInsetArea(Enum.ScreenInsets.TopbarSafeInsets)
    local topbarPadding = 12
    local rightEdge = math.min(size.X, topbarArea.Max.X) - topbarPadding
    local settingsPosition = self._settingsDefaultPosition
    local settingsSize = self._settingsButton.Size
    local settingsRight = size.X * settingsPosition.X.Scale + settingsPosition.X.Offset
    local settingsLeft = settingsRight - settingsSize.X.Offset
    -- HUD 原点在原生顶栏下方，设置按钮沿用模板边距，贴齐设备安全区顶部。
    local settingsY = deviceArea.Min.Y + settingsPosition.Y.Offset
    self._settingsButton.Position = UDim2.new(settingsPosition.X, UDim.new(0, settingsY))
    if settingsY < topbarArea.Max.Y and settingsY + settingsSize.Y.Offset > topbarArea.Min.Y then
        rightEdge = math.min(rightEdge, settingsLeft - topbarPadding)
    end
    if topbarArea.Height <= 0 then
        self._topNav.Position = self._topNavDefaultPosition
        return
    end

    local leftEdge = math.max(0, topbarArea.Min.X) + topbarPadding
    local centerX = size.X / 2
    local halfWidth = self._topNav.Size.X.Offset * scale / 2
    local height = self._topNav.Size.Y.Offset * scale
    if UserInputService.TouchEnabled then
        leftEdge += InventoryDisplay.TopbarWidth
        centerX = math.max(centerX, math.ceil(leftEdge + halfWidth))
    end
    if centerX - halfWidth < leftEdge or centerX + halfWidth > rightEdge or height > topbarArea.Height then
        local position = self._topNavDefaultPosition
        local designY = size.Y * position.Y.Scale + position.Y.Offset
        local topY = math.max(designY, topbarArea.Max.Y + topbarPadding)
        self._topNav.Position = UDim2.new(position.X.Scale, position.X.Offset, 0, topY)
        return
    end

    local topY = topbarArea.Min.Y + (topbarArea.Height - height) / 2
    self._topNav.Position = UDim2.fromOffset(centerX, topY)
end

--- 常驻文字随分组缩放；余额、倒计时和译文变化时只在溢出时降低设计字号。
function Component:ConfigureHudTextSizing()
    for groupIndex, groupName in ipairs({"TopNav", "SideNav", "Wallet", "FriendBoost"}) do
        local group = FXLoader:Here(self._rootNode, groupName)
        local responsiveScale = FXLoader:Here(group, "ResponsiveScale")
        for labelIndex, label in ipairs(group:GetDescendants()) do
            -- 引导开关自行适配文字，移到锻造木牌时不沿用 HUD 的字号。
            if label.Name == "TutorialToggleCaption" or not (label:IsA("TextLabel") or label:IsA("TextButton")) then
                continue
            end
            local designSize = label.TextSize
            local navigationIcon = label:FindFirstChild("NavigationIcon")
            local hasNavigationIcon = navigationIcon and navigationIcon.Visible
            label.TextScaled = false
            local constraint = label:FindFirstChildOfClass("UITextSizeConstraint")
            if constraint then
                constraint:Destroy()
            end

            --- 在设计坐标中检查文字是否放得下，避免把分组倍率重复应用到字号。
            local function FitText()
                local scale = responsiveScale.Scale
                if scale <= 0 then
                    return
                end
                local available = label.AbsoluteSize / scale
                if available.X <= 0 or available.Y <= 0 then
                    return
                end
                local content = label.ContentText
                -- 文字仍居中，两侧等量留空，避免长译文遮住左侧图标。
                local availableWidth = hasNavigationIcon and (available.X - 2 * NAVIGATION_ICON_INSET) or available.X
                if availableWidth <= 0 then
                    return
                end
                local measureWidth = label.TextWrapped and availableWidth or 100000

                --- 允许换行的文字先按当前字号换行，再检查宽度和行高。
                --- @param textSize number 待测量的设计字号。
                --- @return boolean 文字能否完整放入当前文本框。
                local function Fits(textSize)
                    local bounds = TextService:GetTextSize(content, textSize, label.Font,
                        Vector2.new(measureWidth, 100000))
                    return bounds.X <= availableWidth and bounds.Y * label.LineHeight <= available.Y
                end

                if content == "" or Fits(designSize) then
                    label.TextSize = designSize
                    return
                end
                local lower, upper = 1, math.floor(designSize)
                while lower < upper do
                    local middle = math.ceil((lower + upper) / 2)
                    if Fits(middle) then
                        lower = middle
                    else
                        upper = middle - 1
                    end
                end
                label.TextSize = lower
            end

            self:TrackConnection(label:GetPropertyChangedSignal("ContentText"):Connect(FitText))
            self:TrackConnection(label:GetPropertyChangedSignal("AbsoluteSize"):Connect(FitText))
            self:TrackConnection(responsiveScale:GetPropertyChangedSignal("Scale"):Connect(FitText))
            FitText()
        end
    end
end

--- 余额只取玩家同步字段，缩写统一使用项目数量格式化方法。
function Component:RefreshMoney()
    self._moneyLabel.Text = "$" .. GameUtility.NumberToText(self:GetNumber(PlayerDataConfig.Money))
end

--- 仅在主界面可见且装备属于道具配置时显示，翻译与装备判断留在项目层。
function Component:RefreshSelectedTool()
    local tool = self._selectedTool
    local itemId = tool and tool:GetAttribute("FrameworkItemId")
    if not self._rootNode.Visible or not itemId or not ItemConfig.Data[itemId] then
        self._itemDescription:Hide()
        return
    end
    local display = ItemConfig.Display[itemId]
    local description = Text.TrSource(display.Desc or "")
    local mutationId = tool:GetAttribute("MutationId")
    local blankLuckLevel = tool:GetAttribute("blankLuckLevel")
    if mutationId and blankLuckLevel ~= nil then
        description = Text.Tr(TranslationTexts.Traits, {
            description = description,
            mutation = Text.TrSource(SwordRules.GetMutation(mutationId).MutationName),
            blankLuckLevel = blankLuckLevel,
        })
    end
    self._itemDescription:Show({
        Title = tool.Name,
        Description = description,
        Icon = tool.TextureId,
    })
end

--- 装备变化时替换道具属性监听，避免旧道具继续覆盖当前说明。
--- @param tool Tool? 当前角色持有的道具。
function Component:SetSelectedTool(tool)
    for index, connection in ipairs(self._selectedToolConnections) do
        connection:Disconnect()
    end
    table.clear(self._selectedToolConnections)
    self._selectedTool = tool
    if tool then
        for index, property in ipairs({"Name", "ToolTip", "TextureId"}) do
            table.insert(self._selectedToolConnections, tool:GetPropertyChangedSignal(property):Connect(function()
                self:RefreshSelectedTool()
            end))
        end
        for index, attribute in ipairs({"FrameworkItemId", "MutationId", "blankLuckLevel"}) do
            table.insert(self._selectedToolConnections, tool:GetAttributeChangedSignal(attribute):Connect(function()
                self:RefreshSelectedTool()
            end))
        end
    end
    self:RefreshSelectedTool()
end

--- 角色重生时替换装备监听，道具名称翻译仍由通用 UI 负责。
--- @param character Model 当前玩家角色，旧角色监听在重新绑定时释放。
function Component:BindCharacterTools(character)
    if self._characterToolConnection then
        self._characterToolConnection:Disconnect()
    end
    if self._characterToolRemovedConnection then
        self._characterToolRemovedConnection:Disconnect()
    end
    self:SetSelectedTool(nil)
    --- 装备新道具时切换说明及属性监听。
    --- @param node Instance 角色新增的直接子节点。
    self._characterToolConnection = character.ChildAdded:Connect(function(node)
        if node:IsA("Tool") then
            self:SetSelectedTool(node)
        end
    end)
    --- 收起、消耗或销毁装备时刷新为剩余道具，无道具则隐藏。
    --- @param node Instance 从角色移出的直接子节点。
    self._characterToolRemovedConnection = character.ChildRemoved:Connect(function(node)
        if node == self._selectedTool then
            self:SetSelectedTool(character:FindFirstChildOfClass("Tool"))
        end
    end)
    for index, node in ipairs(character:GetChildren()) do
        if node:IsA("Tool") then
            self:SetSelectedTool(node)
        end
    end
end

--- 清理自建界面节点、装备监听和交易回执，仅隐藏 Studio 提供的 HUD 模板副本。
function Component:Dtor()
    FX.Network:UnRegServerMsgCallback("S2C_TradeInviteReceived")
    FX.Network:UnRegServerMsgCallback("S2C_TradeInviteClosed")
    if self._gmButton then
        self._gmButton:Destroy()
    end
    if self._gmStartupLayer then
        self._gmStartupLayer:Destroy()
    end
    if self._characterToolConnection then
        self._characterToolConnection:Disconnect()
    end
    if self._characterToolRemovedConnection then
        self._characterToolRemovedConnection:Disconnect()
    end
    for index, connection in ipairs(self._selectedToolConnections or {}) do
        connection:Disconnect()
    end
    if self._itemDescription then
        self._itemDescription:Destroy()
    end
    if self._rootNode then
        self._rootNode.Visible = false
    end
    Component.Super.Dtor(self)
end

return Component
