import configValues from "../Data/config.json";
import { Config, type CurveGroupValue, type CurveValue, type NumberConfigValue, type RuntimeConfig } from "@game-simulator/framework";
import { ProjectCharts } from "./Charts";
import { Game } from "./Game";
import { SlotInspector } from "./Inspector";
import { State } from "./State";
import { ProjectWorkbenches } from "./Workbenches";

export type ConfigValues = Omit<typeof configValues, "paidMultiplierCurves" | "mutationCurves" | "strengthUpgradeCurves" | "mineGateCurves"> & {
  strengthUpgradeCurves: CurveGroupValue;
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
  smeltingUpgradeCurves: CurveGroupValue;
  forgingUpgradeCurves: CurveGroupValue;
  incomeUpgradeCurves: CurveGroupValue;
  swordQualityIncomeCurve: CurveValue;

  initialDiamonds: NumberConfigValue;
  initialPaidMultiplierTier: NumberConfigValue;
  dailyDiamondReward: NumberConfigValue;
  paidMultiplierCurves: CurveGroupValue;
};
export type ProjectConfig = RuntimeConfig<ConfigValues>;

const config = new Config(configValues as ConfigValues) as ProjectConfig;
const state = new State(config.initialUnlockedSlotCount, config.initialDiamonds, config.initialPaidMultiplierTier);
const game = new Game();
const inspector = new SlotInspector();
const charts = new ProjectCharts();
const workbenches = new ProjectWorkbenches();

export function createProject() {
  return { config, state, game, inspector, charts, workbenches };
}
