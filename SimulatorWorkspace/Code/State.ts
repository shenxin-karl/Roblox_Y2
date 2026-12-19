import { State as BaseState, numberToText } from "@game-simulator/framework";
import type { ProjectConfig } from "./Main";
import { accessibleMine, calculateBaseIncome, getPlayerUpgradeCurves, type PlayerUpgradeKind } from "./Formulas";

export type SlotState = { id: number; unlocked: boolean; swordId: number | null };
export type MiningOreState = { id: number; mutationId: number; stage?: number; refillAt?: number };
type ReplacementRequest = { slotId: number };
export type SwordState = { id: number; mutationId: number; sizePercent?: number; luck: number; playerLuck: number; quality: number; level: number };
export type ForgeResultState = {
  oreId: number;
  mutationId: number;
  sizePercent?: number;
  materialLuck: number;
  playerLuck: number;
  quality: number;
  forgeStep?: number;
  hammerCount: number;
  outcome: "targetReached" | "broken" | "destroyed";
  swordId: number | null;
  slotId: number | null;
};

export type StateValues = {
  money: number;
  slots: SlotState[];
  miningOres: MiningOreState[];
  miningRefreshElapsedSeconds: number;
  oreCollectCooldownSeconds: number;
  swords: SwordState[];
  currentSwordId: number | null;
  lastForgeResult: ForgeResultState | null;
  pendingReplacements: ReplacementRequest[];
  playerUpgradeLevels: Record<PlayerUpgradeKind, number>;
  diamonds: number;
  paidMultiplierTier: number;
  lastDiamondRewardDay: number;
  autoBuyPaidMultiplier: boolean;
  autoUnlockSlots: boolean;
};

type SavedState = Omit<StateValues, "playerUpgradeLevels" | "pendingReplacements" | "oreCollectCooldownSeconds"> & {
  clearedMine?: number;
  oreCollectCooldownSeconds?: number;
  oreCollectElapsedSeconds?: number;
  playerUpgradeLevels: Omit<StateValues["playerUpgradeLevels"], "strength"> & { strength?: number; speed?: number };
  trainingLevel?: number;
  rebirths?: number;
} & ({ pendingReplacements: ReplacementRequest[] } | { pendingReplacementSlotIds: number[] });

export class State extends BaseState<StateValues> {
  private readonly initialSlots: SlotState[];
  slots: SlotState[];
  money = 0;
  miningOres: MiningOreState[] = [];
  miningRefreshElapsedSeconds = -1;
  oreCollectCooldownSeconds = 0;
  swords: SwordState[] = [];
  currentSwordId: number | null = null;
  lastForgeResult: ForgeResultState | null = null;
  pendingReplacements: ReplacementRequest[] = [];
  playerUpgradeLevels: Record<PlayerUpgradeKind, number> = { strength: 1, forging: 1, income: 1 };
  diamonds: number;
  paidMultiplierTier: number;
  lastDiamondRewardDay = 1; // 第一天发放新手钻石，第二天起发放每日钻石。
  autoBuyPaidMultiplier = true;
  autoUnlockSlots = false;

  constructor(config: ProjectConfig) {
    super();
    this.money = config.initialCoins;
    this.diamonds = config.initialDiamonds;
    this.paidMultiplierTier = config.initialPaidMultiplierTier;
    this.playerUpgradeLevels.strength = config.initialStrengthLevel;
    for (const kind of ["forging", "income"] as const) {
      this.playerUpgradeLevels[kind] = getPlayerUpgradeCurves(config, kind).input.min!;
    }
    this.initialSlots = Array.from({ length: config.slotUnlockCurve.input.max! }, (_, index) => ({
      id: index + 1,
      unlocked: index < config.initialUnlockedSlotCount,
      swordId: null,
    }));
    this.slots = this.initialSlots.map((slot) => ({ ...slot }));
  }

  getSummary(): string {
    return `力量 L${this.playerUpgradeLevels.strength}，采矿区 ${this.highestMine()}，金钱：${numberToText(this.money)}，钻石：${this.diamonds}，付费倍率档位：${this.paidMultiplierTier}，槽位：${this.slots.length}，可用矿石：${this.availableOres().length}，武器：${this.swords.length}，取矿冷却剩余 ${this.oreCollectCooldownSeconds} 秒，刷新计时：${this.miningRefreshElapsedSeconds}秒，待置换：${this.pendingReplacements.length}，锻造等级：${this.playerUpgradeLevels.forging}，收益等级：${this.playerUpgradeLevels.income}`;
  }

  getFieldDisplayNames(): Record<string, string> {
    return {
      "miningOres[].stage": "矿区等级",
      money: "金钱",
      diamonds: "当前钻石",
      paidMultiplierTier: "已购付费倍率档位",
      lastDiamondRewardDay: "最近赠送钻石的模拟日",
      autoBuyPaidMultiplier: "自动购买付费倍率",
      autoUnlockSlots: "自动解锁槽位",
      slots: "槽位",
      "slots[].id": "槽位 ID",
      "slots[].unlocked": "已解锁",
      "slots[].swordId": "已放置武器 ID",
      miningOres: "当前矿石",
      "miningOres[].id": "矿石 ID",
      "miningOres[].mutationId": "变异 ID",
      miningRefreshElapsedSeconds: "矿石刷新已过秒数",
      oreCollectCooldownSeconds: "取矿冷却剩余（秒）",
      playerUpgradeLevels: "玩家升级等级",
      "playerUpgradeLevels.strength": "力量等级",
      "playerUpgradeLevels.forging": "武器锻造等级",
      "playerUpgradeLevels.income": "收益倍率等级",
      swords: "全部成品武器",
      "swords[].id": "武器 ID",
      "swords[].mutationId": "继承变异 ID",
      "swords[].sizePercent": "继承体型（%）",
      "swords[].luck": "剑胚材料等级",
      "swords[].playerLuck": "打造时的锻造等级",
      "swords[].quality": "武器品质",
      "swords[].level": "成品武器等级",
      currentSwordId: "当前展示武器 ID",
      lastForgeResult: "最近一次打造",
      pendingReplacements: "待置换队列",
      "pendingReplacements[].slotId": "槽位",
      "lastForgeResult.oreId": "消耗矿石 ID",
      "lastForgeResult.mutationId": "继承变异 ID",
      "lastForgeResult.sizePercent": "熔炉出炉体型（%）",
      "lastForgeResult.materialLuck": "剑胚材料等级",
      "lastForgeResult.playerLuck": "打造时的锻造等级",
      "lastForgeResult.quality": "结束品质",
      "lastForgeResult.forgeStep": "结束时的打造进度",
      "lastForgeResult.hammerCount": "敲击次数",
      "lastForgeResult.outcome": "出炉结果",
      "lastForgeResult.swordId": "成品武器 ID",
      "lastForgeResult.slotId": "放置槽位 ID",
    };
  }

  toJSON(): StateValues {
    return {
      money: this.money,
      diamonds: this.diamonds,
      paidMultiplierTier: this.paidMultiplierTier,
      lastDiamondRewardDay: this.lastDiamondRewardDay,
      autoBuyPaidMultiplier: this.autoBuyPaidMultiplier,
      autoUnlockSlots: this.autoUnlockSlots,
      slots: this.slots.map((slot) => ({ ...slot })),
      miningOres: this.miningOres.map((ore) => ({ ...ore })),
      miningRefreshElapsedSeconds: this.miningRefreshElapsedSeconds,
      oreCollectCooldownSeconds: this.oreCollectCooldownSeconds,
      swords: this.swords.map((sword) => ({ ...sword })),
      currentSwordId: this.currentSwordId,
      lastForgeResult: this.lastForgeResult ? { ...this.lastForgeResult } : null,
      pendingReplacements: this.pendingReplacements.map((request) => ({ ...request })),
      playerUpgradeLevels: { ...this.playerUpgradeLevels },
    };
  }

  loadJSON(values: SavedState): void {
    this.invalidateIncome();
    const config = this.config as ProjectConfig;
    const mineCount = config.mineGateCurves.input.max!;
    this.money = values.money;
    this.diamonds = values.diamonds;
    this.paidMultiplierTier = values.paidMultiplierTier;
    this.lastDiamondRewardDay = values.lastDiamondRewardDay;
    this.autoBuyPaidMultiplier = values.autoBuyPaidMultiplier;
    this.autoUnlockSlots = values.autoUnlockSlots;
    const savedSlots = new Map(values.slots.map((slot) => [slot.id, slot]));
    this.slots = this.initialSlots.map((slot) => ({ ...(savedSlots.get(slot.id) ?? slot) }));
    this.miningOres = values.miningOres.filter((ore) => ore.id > 0 && (ore.stage ?? 1) <= mineCount).map((ore) => ({ ...ore }));
    this.miningRefreshElapsedSeconds = values.miningRefreshElapsedSeconds;
    this.nextRefill = Math.min(...this.miningOres.map(ore => ore.refillAt ?? Infinity));
    this.oreCollectCooldownSeconds = values.oreCollectCooldownSeconds
      ?? Math.max(0, config.oreCollectInterval - (values.oreCollectElapsedSeconds ?? config.oreCollectInterval));
    this.swords = values.swords.map((sword) => ({ ...sword }));
    this.currentSwordId = values.currentSwordId;
    this.lastForgeResult = values.lastForgeResult ? { ...values.lastForgeResult } : null;
    const pendingReplacements = "pendingReplacements" in values
      ? values.pendingReplacements
      : values.pendingReplacementSlotIds.map((slotId) => ({ slotId }));
    this.pendingReplacements = pendingReplacements.filter((request) => request.slotId <= this.initialSlots.length)
      .map((request) => ({ ...request }));
    const { strength, forging, income } = values.playerUpgradeLevels;
    // Preserve the highest mine reached or eligible under the old gates.
    const oldEligibleMine = Math.min(20, 1 + Math.floor((values.trainingLevel ?? 0) / 10), 2 * ((values.rebirths ?? 0) + 1));
    const savedStrength = strength ?? 15 * (Math.max(Math.min(values.clearedMine ?? 0, mineCount), oldEligibleMine) - 1);
    const { min, max } = config.strengthUpgradeCurves.input;
    this.playerUpgradeLevels = {
      strength: Math.min(max!, Math.max(min!, savedStrength)),
      forging: strength === undefined && values.rebirths !== undefined ? values.rebirths + 1 : forging,
      income,
    };
  }

  // 仅复用当前装备组合的总收益，不写入快照。装备变化后由 Action 失效。
  private incomeCache?: { config: ProjectConfig; level: number; tier: number; value: number };

  invalidateIncome(): void {
    this.incomeCache = undefined;
  }

  incomePerSecond(): number {
    const config = this.config as ProjectConfig;
    const level = this.playerUpgradeLevels.income;
    const tier = this.paidMultiplierTier;
    const cached = this.incomeCache;
    if (cached && cached.config === config && cached.level === level && cached.tier === tier) return cached.value;
    const value = calculateBaseIncome(config, this.slots, this.swords, level, tier);
    this.incomeCache = { config, level, tier, value };
    return value;
  }

  private nextRefill = Infinity;

  scheduleRefill(ore: MiningOreState, seconds: number): void {
    ore.refillAt = this.miningRefreshElapsedSeconds + seconds;
    this.nextRefill = Math.min(this.nextRefill, ore.refillAt);
  }

  advanceOneSecond(): void {
    const config = this.config as ProjectConfig;
    this.money += this.incomePerSecond();
    this.oreCollectCooldownSeconds = Math.max(0, this.oreCollectCooldownSeconds - 1);
    this.miningRefreshElapsedSeconds += 1;
    if (this.miningRefreshElapsedSeconds >= this.nextRefill) {
      this.nextRefill = Infinity;
      for (const ore of this.miningOres) {
        if (ore.refillAt === undefined) continue;
        if (ore.refillAt <= this.miningRefreshElapsedSeconds) {
          delete ore.refillAt;
          ore.mutationId = 1;
        } else {
          this.nextRefill = Math.min(this.nextRefill, ore.refillAt);
        }
      }
    }
    if (this.miningRefreshElapsedSeconds < config.miningRefreshInterval) {
      return;
    }
    this.refreshMiningOres();
  }

  highestMine(): number {
    return accessibleMine(this.config as ProjectConfig, this.playerUpgradeLevels.strength);
  }

  progressTier(): number {
    const { income, forging } = this.playerUpgradeLevels;
    return Math.min(this.highestMine(), income, forging) - 1;
  }

  availableOres(): MiningOreState[] {
    const stage = this.highestMine();
    return this.miningOres.filter(ore => ore.refillAt === undefined && (ore.stage ?? 1) === stage);
  }

  private rollMutation(): number {
    const config = this.config as ProjectConfig;
    const formula = config.mutationCurves.columns.find(column => column.key === "probability")?.formula;
    if (formula?.kind !== "LotteryProbability") throw new Error("变异概率列需要使用抽奖概率公式");
    return this.rng.sampleLotteryCurvePrize(formula.distribution);
  }

  refreshMiningOres(): void {
    this.nextRefill = Infinity;
    const config = this.config as ProjectConfig;
    this.miningOres = Array.from({ length: config.mineGateCurves.input.max! * config.miningSpawnCount }, (_, index) => ({
      id: index + 1, stage: 1 + Math.floor(index / config.miningSpawnCount), mutationId: this.rollMutation(),
    }));
    this.miningRefreshElapsedSeconds = 0;
  }
}
