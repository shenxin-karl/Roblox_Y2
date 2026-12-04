-- 世界槽位交互复用钻石确认页；服务端决定资格、报价、扣费和交付结果。
local FX = _G.FX
local Text = FX.Text
local DiamondPurchase = FX.Loader:Require(script.Parent.Parent, "UI.CDiamondPurchase")
local Rules = FX.Loader:RequireShared("Scripts.Game.Shared.SwordRules")
local TranslationTexts = Text.Define("WeaponCommerce", {
    Steal = "Steal Weapon",
    Lock = "Lock Weapon",
    Unlock = "Unlock Weapon",
    UnlockQuestion = "Unlock this weapon for free?",
    UnlockNotice = "Other players can steal unlocked weapons in regular slots.",
    StealDescription = "Move this weapon into your backpack. Its accumulated earnings stay with the original owner.",
    LockDescription = "Prevent other players from stealing this weapon until you unlock it.",
    Weapon = "Weapon",
    Unavailable = "This weapon is no longer available for that action.",
    Processing = "Your weapon purchase is processing. Stay online until it completes.",
    BackpackFull = "Make room in your backpack before stealing a weapon.",
    Unlocked = "Weapon unlocked.",
})
local Commerce = {}

--- 显示操作结果；余额不足直接沿用钻石商店入口。
--- @param component table 本地槽位组件。
--- @param result string 服务端业务结果。
local function ShowResult(component, result)
    if result == "InsufficientDiamonds" then
        DiamondPurchase.Open()
    else
        component:RequireComponent("CCommonUICompClass"):ShowLocalizedTips(
            TranslationTexts[result] or TranslationTexts.Unavailable)
    end
end

--- 复用购买界面；跨档只替换报价，绝不自动提交第二次。
--- @param component table 本地槽位组件。
--- @param display Model 选中的武器展示。
--- @param priceQuote table 服务端报价。
--- @param own boolean 是否本人的武器上锁报价。
--- @param slotId number 点击时的槽位编号。
--- @param placementId string 点击时的入槽标识。
local function OpenQuote(component, display, priceQuote, own, slotId, placementId)
    local weapon = _G.GameConfig.WeaponData[display:GetAttribute("Quality")]
    local nextQuote
    local submitting = false
    DiamondPurchase.Confirm({
        itemId = priceQuote.Token,
        name = weapon and weapon.Name or TranslationTexts.Weapon.Source,
        category = (own and TranslationTexts.Lock or TranslationTexts.Steal).Source,
        description = (own and TranslationTexts.LockDescription or TranslationTexts.StealDescription).Source,
        price = priceQuote.Price,
        icon = weapon and weapon.IconId or "",
    }, function()
        if submitting then
            return "Busy"
        end
        submitting = true
        local ok, result, updated
        if own then
            ok, result = pcall(FX.Network.InvokeServer, FX.Network, "C2S_WeaponLock",
                "Lock", slotId, placementId, priceQuote.Token)
        else
            ok, result, updated = pcall(FX.Network.InvokeServer, FX.Network, "C2S_WeaponStealConfirm", priceQuote.Token)
        end
        submitting = false
        if not ok then
            return "Unavailable"
        elseif result == "Quoted" then
            nextQuote = updated
            return "Stale"
        elseif result == "Locked" then
            return "Purchased"
        elseif result == "InsufficientDiamonds" then
            return result
        end
        if component:GetOwner() then
            ShowResult(component, result)
        end
        return "Submitted"
    end, function()
        if nextQuote and display.Parent and display:GetAttribute("PlacementId") == placementId then
            OpenQuote(component, display, nextQuote, own, slotId, placementId)
        end
    end)
end

--- 仅在玩家确认后解锁仍在原槽的武器，取消时不发送请求。
--- @param component table 本地槽位组件。
--- @param display Model 选中的武器展示。
--- @param prompt ProximityPrompt 当前武器的交互提示。
--- @param slotId number 点击时的槽位编号。
--- @param placementId string 点击时的入槽标识。
local function ConfirmUnlock(component, display, prompt, slotId, placementId)
    component:RequireComponent("ConfirmDialogUIComp"):Open({
        title = TranslationTexts.Unlock,
        message = TranslationTexts.UnlockQuestion,
        notice = TranslationTexts.UnlockNotice,
    }, function()
        if not component:GetOwner() or not prompt.Parent or prompt:GetAttribute("InteractionBusy")
            or display:GetAttribute("PlacementId") ~= placementId or display:GetAttribute("SlotId") ~= slotId
            or display:GetAttribute("OwnerUserId") ~= component:GetPlayerId()
            or display:GetAttribute("Locked") ~= true then
            return
        end
        prompt:SetAttribute("InteractionBusy", true)
        Commerce.Render(component, display, prompt)
        local ok, result = pcall(FX.Network.InvokeServer, FX.Network, "C2S_WeaponLock",
            "Unlock", slotId, placementId)
        if not component:GetOwner() or not prompt.Parent then
            return
        end
        prompt:SetAttribute("InteractionBusy", false)
        Commerce.Render(component, display, prompt)
        if display:GetAttribute("PlacementId") == placementId then
            ShowResult(component, if ok then result else "Unavailable")
        end
    end)
end

--- 将锁定、解锁和偷取归入对应槽位的屏幕操作列表。
--- @param component table 本地槽位组件。
--- @param display Model 服务端复制的武器展示。
--- @param anchor BasePart 现有升级牌交互面。
--- @param targetId string 对应槽位的交互目标标识。
--- @return ProximityPrompt 本组件销毁的本地提示。
function Commerce.Attach(component, display, anchor, targetId)
    local interactions = component:RequireComponent("CInteractionUI")
    local prompt = Instance.new("ProximityPrompt")
    prompt.Name = "WeaponCommercePrompt"
    prompt.MaxActivationDistance, prompt.RequiresLineOfSight = 6, false
    prompt.Enabled = false
    interactions:Register(prompt, targetId, "Commerce", 20, Enum.KeyCode.H, function()
        if prompt:GetAttribute("InteractionBusy") or not prompt.Enabled then
            return
        end
        local ownerId = display:GetAttribute("OwnerUserId")
        local slotId = display:GetAttribute("SlotId")
        local placementId = display:GetAttribute("PlacementId")
        local own = ownerId == component:GetPlayerId()
        if own and display:GetAttribute("Locked") == true then
            ConfirmUnlock(component, display, prompt, slotId, placementId)
            return
        end
        prompt:SetAttribute("InteractionBusy", true)
        Commerce.Render(component, display, prompt)
        local ok, result, quote
        if own then
            ok, result, quote = pcall(FX.Network.InvokeServer, FX.Network, "C2S_WeaponLock",
                "Quote", slotId, placementId)
        else
            ok, result, quote = pcall(FX.Network.InvokeServer, FX.Network,
                "C2S_WeaponStealQuote", ownerId, slotId, placementId)
        end
        if not component:GetOwner() or prompt.Parent ~= anchor then
            return
        end
        prompt:SetAttribute("InteractionBusy", false)
        Commerce.Render(component, display, prompt)
        if display:GetAttribute("PlacementId") ~= placementId then
            return
        end
        if ok and result == "Quoted" then
            OpenQuote(component, display, quote, own, slotId, placementId)
        else
            ShowResult(component, if ok then result else "Unavailable")
        end
    end, Enum.KeyCode.ButtonB)
    prompt.Parent = anchor
    return prompt
end

--- 他人的武器位于安全槽位或已上锁时隐藏偷取提示。
--- @param component table 本地槽位组件。
--- @param display Model 当前武器展示。
--- @param prompt ProximityPrompt 本组件创建的提示。
function Commerce.Render(component, display, prompt)
    local ownerId = display:GetAttribute("OwnerUserId")
    local own = ownerId == component:GetPlayerId()
    local locked = display:GetAttribute("Locked") == true
    local action = if not own then TranslationTexts.Steal elseif locked then TranslationTexts.Unlock else TranslationTexts.Lock
    local placementId = display:GetAttribute("PlacementId")
    local safeSlot = Rules.IsSafeSlot(display:GetAttribute("SlotId"))
    local visible = ownerId ~= nil and display:GetAttribute("HasSword") == true
        and placementId ~= nil and (own or (not locked and not safeSlot))
    local interactable = visible and not prompt:GetAttribute("InteractionBusy")
    component:RequireComponent("CInteractionUI"):SetState(prompt, Text.Tr(action), visible, interactable, placementId)
end

return Commerce
