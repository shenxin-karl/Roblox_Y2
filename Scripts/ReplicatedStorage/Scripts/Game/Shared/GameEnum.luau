-- 项目公共枚举与常量。
return {
    FollowUpTutorialEnabled = false, -- 首轮结束后的引导、后续漏斗及六槽达标后的统计。
    WeaponQualitiesPerSizeTier = 4,
    WeaponSizeGrowthPerTier = 0.10, -- 每个尺寸档增加的基础高度比例。

    -- 矿车驾驶、撞门与返程
    MineRideHoldSeconds = 0.3, -- 上下车长按时间
    MineRideSwitchSeconds = 0.18, -- 手动换轨时间
    MineRideAccelSeconds = 0.08, -- 手动加速时间
    MineImpactReferenceSpeed = 44, -- 撞击特效参考速度
    MineImpactSpeedCap = 64, -- 撞击特效速度上限
    MineGateRetreatSpeed = 88, -- 撞门后退速度
    MineGateRetreatMinSeconds = 0.34, -- 最短后退时间
    MineGateSpeedRetained = 0.88, -- 破门保速比例
    MineReturnAcceleration = 56, -- 返程加速度
    MineReturnBraking = 155, -- 返程制动减速度
    MineSwitchSeconds = 0.45, -- 自动返程换轨时间

    -- 车距、发车与停车（stud）
    MineCartGap = 2, -- 两车间距
    MineStationGap = 2, -- 发车位置在车长以外的余量
    MineStopTolerance = 2, -- 返站停车容差
    MineCorrectionTolerance = 2, -- 驾驶纠偏容差
    MineSwitchStartGap = 2, -- 允许换轨时超出车长的最小距离
    MineGuideStartGap = 2, -- 步行越过停车线后开启引导的距离

    -- 轨道炸弹
    MineBombRadius = 5, -- 命中半径
    MineBombSpawnInterval = 4, -- 生成间隔（秒）
    MineBombLifetime = 15, -- 未命中炸弹的存活时间（秒）
    MineBombWarningSpeed = 64, -- 去程与返程共用的原始预警基准速度
    MineBombWarningSeconds = 1.5, -- 预警时间
    MineBombEffectSeconds = 0.35, -- 爆炸后回收延迟
    MineBombSafeDistance = 96, -- 门后基础禁刷距离，随车速倍率缩放
    MineBombRetrySeconds = 0.25, -- 生成失败重试间隔

    -- 矿区守卫
    GuardPatrolSpeed = 12, -- 巡逻速度
    GuardPatrolRatio = 0.72, -- 巡逻范围比例
    GuardChaseSpeed = 18, -- 追击速度
    GuardStopDistance = 3.3, -- 追击停止距离
    GuardAttackDistance = 6, -- 攻击距离
    GuardAttackHeight = 2.35, -- 攻击判定高度
    GuardWindupSeconds = 0.2, -- 攻击前摇
    GuardRecoverySeconds = 0.4, -- 攻击后摇
    GuardFlightDistance = 30, -- 击飞距离
    GuardFlightHeight = 14, -- 击飞高度
    GuardProtectionSeconds = 0.4, -- 预计落地后的玩家保护时间
}
