-- 模板玩家字段；玩法字段由新项目显式添加，默认值集中维护。
_G.PlayerKVEnum = {
    ePlayerData = "PlayerData",
    eDynamicData = "DynamicData",
    eStaticData = "StaticData",
    eActivityData = "ActivityData",
}
local PlayerKVEnum = _G.PlayerKVEnum
local Numerical = require(script.Parent.Parent:WaitForChild("Configs"):WaitForChild("NumericalConfig"))
local initialUnlockedSlots = {}
for slotId = 1, _G.GameConfig.CommonConfig.BaseInitialSlots do
    initialUnlockedSlots[tostring(slotId)] = true
end

return {
    Money = {
        Type = "number", Key = "Money", DefVal = 0,
        KVTable = PlayerKVEnum.ePlayerData, Sync = true,
    },
    Diamonds = {
        Type = "number", Key = "Diamonds", DefVal = 0,
        KVTable = PlayerKVEnum.ePlayerData, Sync = true,
    },
    -- 仅在本服区分单槽领取和其他金币到账，不写入存档。
    SlotCollection = {
        Type = "table", Key = "SlotCollection", DefVal = {Sequence = 0}, Sync = true,
    },
    CollectAllIncomeUnlocked = {
        Type = "boolean", Key = "CollectAllIncomeUnlocked", DefVal = false,
        KVTable = PlayerKVEnum.ePlayerData, Sync = true,
    },
    UpgradeWorkshop = {
        Type = "table", Key = "UpgradeWorkshop", DefVal = {forge = 0, income = 0, strength = 0, carry = 0},
        KVTable = PlayerKVEnum.ePlayerData, Sync = true,
    },
    -- 锻造进度与剑胚一起持久化；离开台位只暂停，不重抽或退回剑胚。
    ForgeData = {
        Type = "table", Key = "ForgeData", DefVal = {Active = false},
        KVTable = PlayerKVEnum.ePlayerData, Sync = true,
    },
    -- 收益快照在线更新。PendingActualSeconds / PendingEarnedSeconds 仅在待领额的时长可完整追溯时存在。
    OfflineIncome = {
        Type = "table", Key = "OfflineIncome", DefVal = {Timestamp = 0, Rate = 0, Pending = 0},
        KVTable = PlayerKVEnum.ePlayerData, Sync = true,
    },
    PaidMultiplierTier = {
        Type = "number", Key = "PaidMultiplierTier", DefVal = Numerical.initialPaidMultiplierTier,
        KVTable = PlayerKVEnum.ePlayerData, Sync = true,
    },
    WelfareData = {
        Type = "table", Key = "WelfareData",
        DefVal = {Day = -1, DailyClaimDay = -1, OnlineSeconds = 0, OnlineClaims = {}, Passes = {}},
        KVTable = PlayerKVEnum.ePlayerData, Sync = true,
    },
    -- 旧签到发放的是另一组奖励，新试玩的七格从实际领取起算。
    SevenDaySignIn = {
        Type = "table", Key = "SevenDaySignIn", DefVal = {ClaimedCount = 0, LastClaimDay = -1},
        KVTable = PlayerKVEnum.ePlayerData, Sync = true,
    },
    WelfareTasks = {
        Type = "table", Key = "WelfareTasks",
        DefVal = {Day = -1, Progress = {}, Claims = {}},
        KVTable = PlayerKVEnum.ePlayerData, Sync = true,
    },
    -- 赠送扣费与发件记录一起持久化；收件游标与发放一起持久化。
    SwordGiftTransfer = {
        Type = "table", Key = "SwordGiftTransfer", DefVal = {Sequence = 0, InboxCursor = 0},
        KVTable = PlayerKVEnum.ePlayerData, Sync = false,
    },
    -- 买家的待定购买与原主的暂存武器各自随档案保存，不向客户端同步。
    WeaponSteal = {
        Type = "table", Key = "WeaponSteal", DefVal = {},
        KVTable = PlayerKVEnum.ePlayerData, Sync = false,
    },
    -- 进度随玩家保存；SlotData 以字符串槽位编号保存各槽的业务数据，不保存场景实例。
    BaseData = {
        Type = "table", Key = "BaseData",
        DefVal = {
            UnlockedSlotCount = _G.GameConfig.CommonConfig.BaseInitialSlots,
            UnlockedSlots = initialUnlockedSlots, SlotData = {},
        },
        KVTable = PlayerKVEnum.ePlayerData, Sync = true,
    },
    -- 场景基地每次登录重新分配，不随档案保存；0 表示正在等待空基地。
    BaseId = {
        Type = "number", Key = "BaseId", DefVal = 0, Sync = true,
    },
    -- 本服会话内的锻造台编号；0 表示未占用，不持久化到玩家档案。
    ForgeStation = {
        Type = "number", Key = "ForgeStation", DefVal = 0, Sync = true,
    },
    Settings = {
        Type = "table", Key = "Settings",
        DefVal = {musicVolume = 100, soundEffectsVolume = 100, mineRideTouchMode = "Buttons", mineRideHintCompleted = false},
        KVTable = PlayerKVEnum.eStaticData, Sync = true,
    },
    DataVersion = {
        Type = "number", Key = "DataVersion", DefVal = 0,
        KVTable = PlayerKVEnum.ePlayerData, Sync = false,
    },
    Inventory = {
        Type = "table", Key = "Inventory", DefVal = {},
        KVTable = PlayerKVEnum.ePlayerData, Sync = false,
    },
    -- 手持矿石只属于当前会话，交付后的物品才进入持久背包。
    CarriedOreGrade = {
        Type = "number", Key = "CarriedOreGrade", DefVal = 0,
        Sync = false,
    },
    CarriedOreRockId = {
        Type = "number", Key = "CarriedOreRockId", DefVal = 0,
        Sync = false,
    },
    -- 已扣料但尚未入包的剑胚；不把奖励数据同步给客户端。
    PendingSmelt = {
        Type = "table", Key = "PendingSmelt", DefVal = {},
        KVTable = PlayerKVEnum.ePlayerData, Sync = false,
    },
    -- 本次会话最近入包的剑胚；用于在 Tool 复制到达后定位，不代表装备。
    SmeltDelivery = {
        Type = "table", Key = "SmeltDelivery", DefVal = {}, Sync = true,
    },
    -- 字符串品质 ID：false 表示已收集待领取，true 表示已领取。
    WeaponCollection = {
        Type = "table", Key = "WeaponCollection", DefVal = {},
        KVTable = PlayerKVEnum.ePlayerData, Sync = true,
    },
    -- 按字符串品质 ID 独立保存最强变异和最大体型，不改变旧档的领取标记。
    WeaponRecords = {
        Type = "table", Key = "WeaponRecords", DefVal = {},
        KVTable = PlayerKVEnum.ePlayerData, Sync = true,
    },
    TutorialProgress = {
        Type = "table", Key = "TutorialProgress",
        DefVal = {Reached = {}, Crafted = 0, Reported = 0, SessionReported = 0, FollowUpReported = 0},
        KVTable = PlayerKVEnum.ePlayerData, Sync = false,
    },
    Guide = {
        Type = "table", Key = "Guide",
        DefVal = {activeGuideId = "", guideMap = {}, target = {type = "None"}},
        Sync = true,
    },
    GoodsBuyInfo = {
        Type = "table", Key = "GoodsBuyInfo", DefVal = {},
        KVTable = PlayerKVEnum.eStaticData, Sync = false,
    },
    HandItemGridIndex = {
        Type = "number", Key = "HandItemGridIndex", DefVal = -1, Sync = true,
    },
    FirstLogin = {
        Type = "boolean", Key = "FirstLogin", DefVal = true,
        KVTable = PlayerKVEnum.eStaticData, Sync = true,
    },
}
