-- 黄色摊位出售成品。以同步工具生成报价，服务端按真实库存重新结算。
local CollectionService = game:GetService("CollectionService")
local FX, FC = _G.FX, _G.FC
local FXLoader = FX.Loader
local Fields = _G.PlayerDataConfig
local Rules = FXLoader:RequireShared("Scripts.Game.Shared.SwordRules")
local Multiplier = FXLoader:RequireShared("Scripts.Game.Shared.MoneyMultiplierRules")
local Utility = FXLoader:RequireShared("Scripts.Game.Shared.GameUtility")
FXLoader:RequireFromParent(script, "Generated.CSellWeaponsView")
local Comp = FX.Class("CSellWeaponsUICompClass", "CSellWeaponsView")
local Text = FX.Text
local TranslationTexts = Text.Define("WeaponSale", {
    Open = "Sell Weapons",
    ConfirmTitle = "Sell All Weapons?",
    ConfirmMessage = "Sell all listed weapons from your backpack and hotbar?",
    Notice = "Equipped, placed and locked weapons are kept.",
    Failed = "Sale canceled. Check your weapons and try again at the yellow stall.",
})

--- 处理摊位随地图流入、流出；提示只负责范围检测，输入由公共交互栏处理。
function Comp:OnReady()
    Comp.Super.OnReady(self)
    self:Hide()
    self._slots = self._slots or {}
    self._interactions = self:RequireComponent("CInteractionUI")
    self:BindUIData()
    self:TrackConnection(CollectionService:GetInstanceAddedSignal("WeaponSellPrompt"):Connect(function(prompt)
        self:RegisterStall(prompt)
    end))
    self:TrackConnection(CollectionService:GetInstanceRemovedSignal("WeaponSellPrompt"):Connect(function(prompt)
        self._interactions:Unregister(prompt)
        self:Hide()
    end))
    for index, prompt in ipairs(CollectionService:GetTagged("WeaponSellPrompt")) do
        self:RegisterStall(prompt)
    end
end

--- 钻石倍率和语言变化时同步当前报价。
function Comp:BindUIData()
    self:WatchDataChanged(Fields.PaidMultiplierTier, function()
        self:OnInventoryChanged(self._slots)
    end)
    self:TrackConnection(FC.Localization.Changed:Connect(function()
        for index, prompt in ipairs(CollectionService:GetTagged("WeaponSellPrompt")) do
            self._interactions:SetState(prompt, Text.Tr(TranslationTexts.Open), true, true)
        end
        self:OnInventoryChanged(self._slots)
    end))
end

--- 进入交互范围后可通过键盘、手柄或屏幕按钮打开。
--- @param prompt ProximityPrompt 黄色摊位的交互点。
function Comp:RegisterStall(prompt)
    self._interactions:Register(prompt, "YellowStall", "SellWeapons", 1, Enum.KeyCode.E, function()
        self._visit = {}
        self:UpdateQuotes()
        self:Show()
    end, Enum.KeyCode.ButtonX)
    self._interactions:SetState(prompt, Text.Tr(TranslationTexts.Open), true, true)
end

--- 关闭后不允许旧确认框提交，即使玩家再次打开摊位。
function Comp:OnHide()
    self._visit = nil
end

--- 隐藏时只记录最新库存，打开时再创建展示行。
--- @param slots table 按真实格号索引的背包及快捷栏快照。
function Comp:OnInventoryChanged(slots)
    self._slots = slots
    if self.Panel and self:GetRootNode().Enabled then
        self:UpdateQuotes()
        self:RefreshUI()
    end
end

--- 只展示未手持、未锁定且属性完整的成品，格号只用于排序。
function Comp:UpdateQuotes()
    local paid = Multiplier.GetMultiplier(self:GetNumber(Fields.PaidMultiplierTier))
    local items, quotes = {}, {}
    local total = 0
    for grid, slot in pairs(self._slots) do
        local tool = slot.tool
        if slot.equipped or slot.count ~= 1 or tool:GetAttribute("FrameworkItemId") ~= Rules.ItemId
            or tool:GetAttribute("Locked") ~= false then
            continue
        end
        local sword = {
            WeaponId = tool:GetAttribute("WeaponId"),
            Quality = tool:GetAttribute("Quality"),
            Level = tool:GetAttribute("WeaponLevel"),
            MutationId = tool:GetAttribute("MutationId"),
            SizePercent = tool:GetAttribute("SizePercent"),
            StoredMoney = tool:GetAttribute("StoredMoney"),
            blankLuckLevel = tool:GetAttribute("blankLuckLevel"),
        }
        if not Rules.IsValid(sword) then
            continue
        end
        local weapon = _G.GameConfig.WeaponData[sword.Quality]
        local mutation = Rules.GetMutation(sword.MutationId)
        local price = Rules.GetSellPrice(sword, paid)
        local id = sword.WeaponId
        total += price
        quotes[id] = {level = sword.Level, luck = sword.blankLuckLevel, price = price}
        table.insert(items, {
            id = id, grid = grid, name = weapon.Name, level = sword.Level, icon = weapon.IconId,
            rarity = "★ " .. tostring(sword.Quality), mutation = mutation.MutationName,
            color = Color3.fromHSV(0.36 + 0.4 * sword.Quality / #_G.GameConfig.WeaponData, 0.7, 0.94),
            price = "$" .. Utility.NumberToText(price),
        })
    end
    table.sort(items, function(left, right)
        return left.grid < right.grid
    end)
    self._quotes = quotes
    self.State = {items = items, total = "$" .. Utility.NumberToText(total)}
end

--- 确认框完全隐藏前忽略底层出售点击，确认回调只提交打开时的报价。
--- @param action string Sell 或 SellAll。
--- @param payload table 单把武器的永久编号或列表中的全部编号。
function Comp:OnUIAction(action, payload)
    local dialog = self:RequireComponent("CConfirmDialogUICompClass")
    if self._pending or dialog:GetRootNode().Enabled then
        return
    end
    if action == "Sell" and self._quotes[payload.id] then
        self:Submit({[payload.id] = self._quotes[payload.id]})
    elseif action == "SellAll" then
        local quotes, visit = self._quotes, self._visit
        dialog:Open({
            title = TranslationTexts.ConfirmTitle,
            message = TranslationTexts.ConfirmMessage,
            notice = TranslationTexts.Notice,
        }, function()
            if visit and visit == self._visit then
                self:Submit(quotes)
            end
        end)
    end
end

--- 请求期间禁止重复提交，成交后由背包同步驱动列表刷新。
--- @param quotes table 确认时锁定的交易明细。
function Comp:Submit(quotes)
    if self._pending or self._destroyed or not self:GetRootNode().Enabled then
        return
    end
    self._pending = true
    local ok, sold = pcall(FX.Network.InvokeServer, FX.Network, "C2S_SellSword", quotes)
    self._pending = false
    if not self._destroyed and (not ok or not sold) then
        self:RequireComponent("CCommonUICompClass"):ShowLocalizedTips(TranslationTexts.Failed)
    end
end

--- 注销场景交互，阻止过期回执操作已销毁的组件。
function Comp:Dtor()
    self._destroyed = true
    if self._interactions then
        for index, prompt in ipairs(CollectionService:GetTagged("WeaponSellPrompt")) do
            self._interactions:Unregister(prompt)
        end
    end
    Comp.Super.Dtor(self)
end

return Comp
