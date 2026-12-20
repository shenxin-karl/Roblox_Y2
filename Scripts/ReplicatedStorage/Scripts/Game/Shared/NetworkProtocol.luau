-- 项目协议在框架初始化前加载；Ready、同步、好友与购买预检由框架声明。
return {
    ClientMsgID = {
        -- settings: {musicVolume: integer 0..100, soundEffectsVolume: integer 0..100}。
        "C2S_SaveSettings",
        -- 无参数，仅记录本人已看到触屏驾驶提示。
        "C2S_MineRideHintSeen",
        -- 无客户端目标参数，只能回到服务端为本人分配的基地。
        "C2S_ReturnHome",
        -- 单向(slotId: integer)：本人升级牌当前显示的槽位，身份、范围和费用由服务端核定。
        "C2S_UpgradeBase",
        -- 仅请求进入或离开，不接受客户端指定的台位或传送坐标。
        "C2S_EnterForge",
        "C2S_LeaveForge",
        -- 单向(slotId: number, placementId: string)，仅升级当前展示的这次入槽武器。
        "C2S_UpgradeSlotSword",
        -- 单向(slotId: number, placementId: string)，最多升级10级，费用由服务端计算。
        "C2S_UpgradeSlotSwordTen",
        -- 在本人已占用的锻造台消耗一个剑胚，配方由服务端确定。
        "C2S_ForgeSword",
        "C2S_FinishSword",
        "C2S_SellSword",
        -- requestId: 递增整数；boosted: 是否用钻石双倍领取；价格和倍率不由客户端提交。
        "C2S_ClaimOfflineIncome",
        "C2S_OfferRawSword",
        "C2S_ReplyRawSword",
        -- 单向(targetId: integer)：向一位同服玩家发送交易邀请。
        "C2S_SendTradeInvite",
        -- 单向(token: string, accepted: boolean)：只有收到该邀请的玩家可以答复。
        "C2S_ReplyTradeInvite",
        -- 开始和取消按请求编号关联，确认仍须本轮服务端凭证和定格时间。
        "C2S_StartFusion", "C2S_FinishFusion", "C2S_CancelFusion",
        -- 无参数；开始本人炉台的体型判定。
        "C2S_SmeltSword",
        -- 单向(roundId: number, token: string, displayedAt: number)：回传轮次凭证与定格帧的同步时间。
        "C2S_FinishSmelt",
        -- (upgradeId, expectedLevel, count, quotedPrice) 服务端核对等级、购买次数与总价后扣费。
        "C2S_UpgradeWorkshop",
        -- failureId: 当前损毁进度的服务端标识；费用及恢复内容均由服务端决定。
        "C2S_RecoverForgeSword",
        -- RPC(expectedTier: number)：只购买服务端档位的下一档，返回购买结果字符串。
        "C2S_BuyMoneyMultiplier",
        -- RPC(purchase: boolean)：true 购买并领取，false 仅领取；返回结果和成功时入账金币。
        "C2S_CollectAllIncome",
        -- RPC(ownerId: number, slotId: number, placementId: string)：返回结果和可用时的服务端报价。
        "C2S_WeaponStealQuote",
        -- RPC(token: string)：单次报价确认；跨档返回新报价，未落盘时返回 Processing。
        "C2S_WeaponStealConfirm",
        -- RPC(action: Quote/Lock/Unlock, slotId: number, placementId: string, token: string?)：Lock 须出示单次确认凭证。
        "C2S_WeaponLock",
        -- RPC(kind: string, rewardId: string)：返回是否本次领取成功，重复领取另返回 AlreadyClaimed。
        "C2S_ClaimWelfare",
        -- RPC(weaponId: string)：按武器品质领取一次图鉴金币，返回是否发放成功。
        "C2S_ClaimWeaponCollection",
        -- 无客户端参数；矿区落点由服务端决定。
        "C2S_TeleportToMine",
        -- 单向，无客户端参数，服务端将本人传送到橙色货币商店前。
        "C2S_TeleportToShop",
        -- 单向(direction: -1 或 1)：仅请求本人正在乘坐的矿车向相邻轨道移动。
        "C2S_SwitchMineRail",
        -- 单向(throttle: 0 或 1, backwardHeld: boolean)：同步前进油门和倒车输入。
        "C2S_SetMineRideThrottle",
        -- 无客户端参数；让本人正在乘坐的矿车自动沿轨道返回起点。
        "C2S_ReturnMineRide",
        -- 仅操作本人背包；Tool 用于确认客户端看到的格子内容仍有效。
        "C2S_SelectInventoryGrid",
        -- 需要确认跨分类拖入时以 RPC 调用，返回是否已提交换格。
        "C2S_SwapInventoryGrid",
        -- RPC(weaponGrid, stoneGrid, weaponTool, stoneTool)：核验本人背包，返回变异前后的词条和基础秒收益，或 nil 与拒绝原因。
        "C2S_MutateWeapon",
        -- 后续指引开关或显示回执，不授予任何引导进度。
        "C2S_TutorialHint",
        -- 商店展示与取消的统计回执；支付和交付仍以服务端实际结果为准。
        "C2S_CommerceAnalytics",
        -- 单向(failureId: string)：关闭本人当前彻底损毁的结果页。
        "C2S_DismissForgeDestroyedResult",
        -- 单向(roundId: number, token: string, claim: boolean)：主动领取或关闭本轮。
        "C2S_ResolveSmelt",
        -- 单向(roundId: number, token: string)：将尚未领取的本轮体型升至上限。
        "C2S_MaxSmeltSize",
        -- 单向(slotId: 正整数, hadSword: boolean, placementId: string?)；服务端仅处理本人范围内且状态仍匹配的槽位。
        "C2S_TransferSlotSword",
        -- 单向(visual: Model)：仅放下认证玩家当前携带的同一块矿石，落点由服务端决定。
        "C2S_DropCarriedOre",
        -- 单向(action)：本人空闲重进请求或取消。
        "C2S_IdleRejoin",
        -- 单向，无参数；仅离开服务端确认的本人当前矿车。
        "C2S_ExitMineRide",
    },
    -- S2C_UpgradeWorkshopResult(upgradeId: string, success: boolean, expectedLevel: number, reason: string?)。
    -- reason 可能为 Stale 或 RateLimited，真实等级沿用玩家字段同步。
    -- S2C_OfflineIncomeResult(requestId: number, success: boolean, insufficientDiamonds: boolean)。
    -- S2C_TutorialMilestone(step: string, before: number?, after: number?)：已提交的首次成果和同一把武器的秒收益变化。
    -- S2C_SmeltStarted(roundId: number, token: string, origin: number)。
    -- S2C_SmeltResult(roundId: number, sizePercent: number?, mutationId: string?, blankLuckLevel: number?)。
    -- 成功时附带已保存的剑胚词条；无体型表示判定失败。
    -- S2C_SmeltDelivery(roundId: number, blankId: string?)；无标识表示主动领取未入包，0 表示跨会话补发。
    -- S2C_MaxSmeltSizeResult(roundId: number, sizePercent: number?, insufficientDiamonds: boolean?)。
    -- S2C_TradeInviteReceived(token: string, requesterName: string)。
    -- S2C_TradeInviteClosed(token: string)：对应邀请已答复、超时或发起者离服。
    ServerMsgID = {"S2C_ForgeSwordResult", "S2C_UpgradeWorkshopResult", "S2C_RawSwordOffer",
        "S2C_OfflineIncomeResult", "S2C_ForgeRecoveryInsufficientDiamonds", "S2C_TutorialMilestone",
        "S2C_FusionStarted", "S2C_FusionResult",
        "S2C_SmeltStarted", "S2C_SmeltResult", "S2C_SmeltDelivery", "S2C_MaxSmeltSizeResult",
        "S2C_TradeInviteReceived", "S2C_TradeInviteClosed"},
}
