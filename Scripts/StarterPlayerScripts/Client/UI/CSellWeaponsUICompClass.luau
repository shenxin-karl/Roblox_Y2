-- 黄色摊位出售成品。以同步工具生成报价，服务端按真实库存重新结算。
local FX, FC = _G.FX, _G.FC
local FXLoader = FX.Loader
local MarketStall = FXLoader:RequireFromParent(script, "CMarketStall")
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
    self._stall = MarketStall.Bind(self, "WeaponSellPrompt", TranslationTexts.Open, function()
        self._visit = {}
        self:UpdateQuotes()
        self:Show()
    end, true)
    self:BindUIData()
end

--- 钻石倍率和语言变化时同步当前报价。
function Comp:BindUIData()
    self:WatchDataChanged(Fields.PaidMultiplierTier, function()
        self:OnInventoryChanged(self._slots)
    end)
    self:TrackConnection(FC.Localization.Changed:Connect(function()
        self:OnInventoryChanged(self._slots)
    end))
end

--- 关闭后不允许旧确认框提交，即使玩家再次打开摊位。
function Comp:OnHide()
    self._visit = nil
end

--- 隐藏时找到第一件可售物品即可更新提示，打开时再生成完整报价。
--- @param slots table 按真实格号索引的背包及快捷栏快照。
function Comp:OnInventoryChanged(slots)
    self._slots = slots
    if not self._stall then
        return
    end
    if self.Panel and self:GetRootNode().Enabled then
        self:UpdateQuotes()
        self:RefreshUI()
    else
        self:UpdateQuotes(true)
    end
end

--- 只展示未手持、未锁定且属性完整的成品，格号只用于排序。
--- @param checkOnly boolean? 仅检查是否存在可售物品。
function Comp:UpdateQuotes(checkOnly)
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
        if checkOnly then
            self._stall:SetAlert(true)
            return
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
    self._stall:SetAlert(#items > 0)
    if checkOnly then
        return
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
    if self._stall then
        self._stall:Detach()
    end
    Comp.Super.Dtor(self)
end

return Comp
