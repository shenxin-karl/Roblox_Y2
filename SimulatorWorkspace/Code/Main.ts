import configValues from "../Data/config.json";
import { Config, type CurveGroupValue, type CurveValue, type NumberConfigValue, type RuntimeConfig } from "@game-simulator/framework";
import { ProjectCharts } from "./Charts";
import { Game, playerUpgrades } from "./Game";
import { SlotInspector } from "./Inspector";
import { State } from "./State";
import { ProjectWorkbenches } from "./Workbenches";

type TypedConfigValues = {
  slotUnlockCurve: CurveValue;
  strengthUpgradeCurves: CurveGroupValue;
  cartReturnSpeedMultiplier: NumberConfigValue;
  mineGateCurves: CurveGroupValue;
  initialUnlockedSlotCount: NumberConfigValue;
  miningRefreshInterval: NumberConfigValue;
  miningSpawnCount: NumberConfigValue;
  mineRefillSeconds: NumberConfigValue;
  mineHitSeconds: NumberConfigValue;
  mutationCurves: CurveGroupValue;
  oreCollectInterval: NumberConfigValue;
  smeltingSizePercent: NumberConfigValue;
  smeltingLuckWeightCurve: CurveValue;
  swordUpgradeCurves: CurveGroupValue;
  baseUpgradePriceCurve: CurveValue;
  strengthUpgradePriceCurve: CurveValue;
  forgeUpgradePriceCurve: CurveValue;
  incomeUpgradePriceCurve: CurveValue;
  carryUpgradePriceCurve: CurveValue;
  forgeQualityCurves: CurveGroupValue;
  forgeHammerCurves: CurveGroupValue;
  forgeMinBroken: NumberConfigValue;
  forgeExpectedGain: NumberConfigValue;
  forgeMaxSuccess: NumberConfigValue;
  forgeBlankBonus: NumberConfigValue;
  forgeBonusCap: NumberConfigValue;
  forgeDecay: NumberConfigValue;
  forgeOverMin: NumberConfigValue;
  forgeRateCurve: CurveValue;
  forgeMultiCurves: CurveGroupValue;
  forgeMinSuccess: NumberConfigValue;
  swordSizeIncomeStepPercent: NumberConfigValue;
  initialStrengthLevel: NumberConfigValue;
  initialCoins: NumberConfigValue;
  offlineIncomeRate: NumberConfigValue;
  offlineMaxSeconds: NumberConfigValue;
  incomeUpgradeCurves: CurveGroupValue;
  swordQualityIncomeCurve: CurveValue;

  initialDiamonds: NumberConfigValue;
  initialPaidMultiplierTier: NumberConfigValue;
  dailyDiamondReward: NumberConfigValue;
  paidMultiplierCurves: CurveGroupValue;
};
export type ConfigValues = Omit<typeof configValues, keyof TypedConfigValues> & TypedConfigValues;
export type ProjectConfig = RuntimeConfig<ConfigValues>;

import type { NumericalSimulator, NumericalMain } from "@game-simulator/framework";

type ProjectDefinition = { createProject: typeof createProject; actions: typeof actions };
export type ProjectSimulator<M extends object = Record<string, unknown>> = NumericalSimulator<ProjectDefinition, M>;
export type ProjectMain<M extends object = Record<string, unknown>> = NumericalMain<ProjectDefinition, M>;
import * as A from "./Actions";
import * as F from "./Formulas";

const config = new Config(configValues as ConfigValues) as ProjectConfig;
const state = new State(config);
const game = new Game();
const inspector = new SlotInspector();
const charts = new ProjectCharts();
const workbenches = new ProjectWorkbenches();

export function createProject() {
  return { config, state, game, inspector, charts, workbenches };
}

export const track = (state: State) => ({ money: state.money, diamonds: state.diamonds });
export const hot = ["miningRefreshInterval", "oreCollectInterval", "dailyDiamondReward",
  "forgeUpgradePriceCurve", "incomeUpgradePriceCurve", "strengthUpgradePriceCurve"];

function slotAction<T extends string>(type: T, description: string, Action: new (id: number) => unknown) {
  return { type, description, params: { slotId: "integer" }, example: { slotId: 1 },
    create: ({ slotId }: { slotId: number }) => Number.isInteger(slotId) ? new Action(slotId) : null };
}

function toggle<T extends string>(type: T, description: string, Action: new (enabled: boolean) => unknown) {
  return { type, description, params: { enabled: "boolean" }, example: { enabled: true },
    create: ({ enabled }: { enabled: boolean }) => typeof enabled === "boolean" ? new Action(enabled) : null };
}

export const actions = [
  { type: "upgradePlayer", description: "升级玩家属性", params: { kind: playerUpgrades.map(p => p.kind) },
    example: { kind: "income" }, create: ({ kind }: { kind: F.PlayerUpgradeKind }) => new A.UpgradePlayerAction(kind) },
  slotAction("unlockSlot", "解锁槽位", A.UnlockSlotAction),
  slotAction("queueSwordReplacement", "加入置换队列", A.QueueSwordReplacementAction),
  slotAction("upgradeSword", "升级一次", A.UpgradeSwordAction),
  slotAction("upgradeSwordMax", "升至可买最高级", A.UpgradeSwordMaxAction),
  toggle("setAutoBuyPaidMultiplier", "自动购买倍率", A.SetAutoBuyPaidMultiplierAction),
  toggle("setAutoUnlockSlots", "自动开槽", A.SetAutoUnlockSlotsAction),
  { type: "buyPaidMultiplier", description: "钻石购买倍率", params: {}, example: {}, create: () => new A.BuyPaidMultiplierAction() },
] as const;
