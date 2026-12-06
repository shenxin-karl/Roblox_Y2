import { sampleCurveGroupColumn, type CurveGroupValue, type GameplayHost } from "@game-simulator/gameplay";

import { formatDisplayNumber } from "./DisplayNumber";
import { mineLevel, STAGE_COUNT } from "./Stages";

export const mutations = [
  { name: "普通", color: "#A66E48", speed: 10 }, { name: "银质", color: "#CED8E4", speed: 9 },
  { name: "黄金", color: "#F9BD48", speed: 8 }, { name: "冰霜", color: "#60CAEF", speed: 7 },
  { name: "烈焰", color: "#F26249", speed: 6 }, { name: "星界", color: "#A776FF", speed: 5.4 },
  { name: "钻石", color: "#43EECC", speed: 4.8 }, { name: "彩虹", color: "#F692CF", speed: 4.2 },
];

export function mutationLabel(mutation: number, multiplier: number) {
  return `${mutations[mutation].name} ×${formatDisplayNumber(multiplier)}`;
}

export const hammerSeconds = 0.8;
export const MAX_FORGE_STEP = 8;
export const sizeBands = [
  { end: 0.55, min: 100, max: 149, color: "#709AA4" },
  { end: 0.83, min: 150, max: 199, color: "#52C0A1" },
  { end: 0.95, min: 200, max: 249, color: "#7699F6" },
  { end: 1, min: 250, max: 300, color: "#FAC45B" },
];

type Scalar = { kind: "constant"; value: number } | {
  kind: "linear"; ranges: { fromInput: number; toInput: number; fromValue: number; toValue: number }[];
};
type Formula = { kind: "Power" | "BaseExp"; base: number; multiplier: Scalar; power: Scalar; rounding: string };
type Column = { key: string; formula: Formula };
type RawConfig = {
  miningRefreshInterval: { value: number };
  miningSpawnCount: { value: number };
  mineRefillSeconds: { value: number };
  mineHitSeconds: { value: number };
  strengthUpgradeCurves: CurveGroupValue;
  speedUpgradeCurves: CurveGroupValue;
  forgingUpgradeCurves: CurveGroupValue;
  mineGateCurves: CurveGroupValue;
  initialUnlockedSlotCount: { value: number };
  initialPaidMultiplierTier: { value: number };
  paidMultiplierCurves: { columns: Column[] };
  mutationCurves: { columns: (Column | { key: "probability"; formula: { distribution: { r: number } } })[] };
  swordQualityIncomeCurve: { input: { max?: number }; formula: Formula };
  slotUnlockCurve: { formula: Formula };
  swordUpgradeCurves: { input: { max?: number }; columns: Column[] };
  incomeUpgradeCurves: CurveGroupValue;
};

function scalar(source: Scalar, input: number) {
  if (source.kind === "constant") return source.value;
  const range = source.ranges.find(({ fromInput, toInput }) => input >= fromInput && input <= toInput);
  if (!range) throw new Error(`配置曲线缺少 ${input} 档。`);
  if (range.fromInput === range.toInput) return range.fromValue;
  return range.fromValue + (range.toValue - range.fromValue) * (input - range.fromInput) / (range.toInput - range.fromInput);
}

function sample(formula: Formula, input: number) {
  const power = scalar(formula.power, input);
  const value = formula.base + scalar(formula.multiplier, input) * (formula.kind === "BaseExp" ? power ** input : input ** power);
  if (formula.rounding === "floor") return Math.floor(value);
  if (formula.rounding === "round") return Math.round(value);
  if (formula.rounding === "ceil") return Math.ceil(value);
  return value;
}

function column(columns: Column[], key: string) {
  const match = columns.find((item) => item.key === key);
  if (!match) throw new Error(`配置曲线缺少 ${key}。`);
  return (input: number) => sample(match.formula, input);
}

export type PlayerUpgradeKind = "income" | "forging" | "strength" | "speed";
type Upgrade = { max: number; price: (level: number) => number };

function speedUpgrade(forging: Upgrade, firstForgeLevel: number, speedLimit = Infinity): Upgrade {
  return {
    max: Math.min(forging.max, speedLimit),
    price: (level) => Math.round(forging.price(Math.max(firstForgeLevel, level)) / 2),
  };
}

const defaultStrengthPrices: Scalar = {
  kind: "linear",
  ranges: [
    [1, 5, 42, 600],
    [6, 10, 1_000, 270_600],
    [11, 15, 332_100, 1_230_000],
    [16, 45, 1_230_000, 13_600_000],
    [46, 75, 13_600_000, 237_000_000],
    [76, 105, 237_000_000, 2_130_000_000],
    [106, 135, 2_130_000_000, 13_200_000_000],
    [136, 165, 13_200_000_000, 72_400_000_000],
    [166, 195, 72_400_000_000, 226_000_000_000],
    [196, 225, 226_000_000_000, 1_280_000_000_000],
    [226, 255, 1_280_000_000_000, 2_390_000_000_000],
    [256, 285, 2_390_000_000_000, 11_600_000_000_000],
    [286, 315, 11_600_000_000_000, 56_300_000_000_000],
  ].map(([fromInput, toInput, fromValue, toValue]) => ({ fromInput, toInput, fromValue, toValue })),
};

const defaultForgingUpgrade: Upgrade = { max: 11, price: (level) => Math.round(640 * 2.5 ** level) };
const defaultUpgrades: Record<PlayerUpgradeKind, Upgrade> = {
  income: { max: 32, price: (level) => Math.round(500 * 1.6 ** level) },
  forging: defaultForgingUpgrade,
  strength: { max: 315, price: (level) => Math.round(scalar(defaultStrengthPrices, level + 1)) },
  speed: speedUpgrade(defaultForgingUpgrade, 1),
};

const defaultRules = {
  mineLevel,
  oreHealth: (stage: number) => 3 * (mineLevel(stage) + 1),
  mineHitSeconds: 0.8,
  mineCount: STAGE_COUNT,
  upgrades: defaultUpgrades,
  mineCapacity: 10, mineRefreshMs: 300_000, mineRefillMs: 6_000,
  startingSlots: 5,
  oreWeights: mutations.map((_, index) => 0.4 ** index),
  mutationIncome: [1, 1.5, 2, 3, 5, 8, 15, 20],
  qualityIncome: (quality: number) => Math.round(20 * 1.28 ** quality),
  slotPrice: (id: number) => Math.floor(210 * id ** 3),
  weaponMaxLevel: Infinity,
  weaponPriceMultiplier: (level: number) => 4.5 * 1.28 ** level,
  weaponIncomeMultiplier: (level: number) => -0.11 + 1.11 ** level,
  playerIncome: (level: number) => 0.75 + 0.25 * level,
  cartSpeed: (level: number) => 12 + 1.2 * level,
  paidMultiplier: 1,
};

export type Rules = typeof defaultRules;

export async function readRules(host?: GameplayHost): Promise<Rules> {
  if (!host) return defaultRules;
  const config = await host.readConfig() as unknown as RawConfig;
  const mineHitSeconds = config.mineHitSeconds.value;
  if (!Number.isFinite(mineHitSeconds) || mineHitSeconds <= 0) throw new Error("采矿攻击间隔必须大于 0 秒。");
  const probability = config.mutationCurves.columns.find(({ formula }) => "distribution" in formula)?.formula;
  if (!probability || !("distribution" in probability)) throw new Error("矿石变异缺少概率配置。");
  const mutationColumn = config.mutationCurves.columns.filter((entry): entry is Column => "multiplier" in entry.formula);
  const mutationIncome = column(mutationColumn, "incomeMultiplier");
  const sampleColumn = (curve: CurveGroupValue, key: string) => (input: number) => sampleCurveGroupColumn(curve, key, input);
  const qualityCount = config.swordQualityIncomeCurve.input.max ?? Infinity;
  const upgrade = (curve: CurveGroupValue, offset = 0, qualityLimit = Infinity): Upgrade => ({
    max: Math.min(curve.input.max ?? Infinity, qualityLimit),
    price: (level) => sampleCurveGroupColumn(curve, "upgradeCost", level + offset),
  });
  const forging = upgrade(config.forgingUpgradeCurves, 0, Math.floor((qualityCount - MAX_FORGE_STEP) / 4) + 1);
  return {
    mineCapacity: config.miningSpawnCount.value,
    mineRefreshMs: config.miningRefreshInterval.value * 1000,
    mineRefillMs: config.mineRefillSeconds.value * 1000,
    mineHitSeconds,
    mineCount: config.mineGateCurves.input.max ?? STAGE_COUNT,
    mineLevel: sampleColumn(config.mineGateCurves, "requiredStrength"),
    oreHealth: sampleColumn(config.mineGateCurves, "oreHealth"),
    upgrades: {
      income: upgrade(config.incomeUpgradeCurves),
      forging,
      strength: upgrade(config.strengthUpgradeCurves, 1),
      speed: speedUpgrade(forging, config.forgingUpgradeCurves.input.min ?? 1, config.speedUpgradeCurves.input.max),
    },
    startingSlots: config.initialUnlockedSlotCount.value,
    oreWeights: mutations.map((_, index) => probability.distribution.r ** index),
    mutationIncome: mutations.map((_, index) => mutationIncome(index + 1)),
    qualityIncome: (quality) => sample(config.swordQualityIncomeCurve.formula, quality),
    slotPrice: (id) => sample(config.slotUnlockCurve.formula, id),
    weaponMaxLevel: config.swordUpgradeCurves.input.max ?? defaultRules.weaponMaxLevel,
    weaponPriceMultiplier: column(config.swordUpgradeCurves.columns, "upgradeCost"),
    weaponIncomeMultiplier: column(config.swordUpgradeCurves.columns, "levelMultiplier"),
    playerIncome: sampleColumn(config.incomeUpgradeCurves, "effect"),
    cartSpeed: sampleColumn(config.speedUpgradeCurves, "effect"),
    paidMultiplier: column(config.paidMultiplierCurves.columns, "multiplier")(config.initialPaidMultiplierTier.value),
  };
}

export function pickWeighted(weights: number[], random: () => number) {
  let roll = random() * weights.reduce((sum, weight) => sum + weight, 0);
  for (let index = 0; index < weights.length; index++) {
    roll -= weights[index];
    if (roll < 0) return index;
  }
  return weights.length - 1;
}

export function forgeQuality(forgeUpgradeLevel: number, forgeStep: number, legacyOffset?: number) {
  return Math.max(1, (legacyOffset ?? 4 * forgeUpgradeLevel) + forgeStep);
}

export function forgeProbabilities(blankLevel: number, forgeUpgradeLevel: number, forgeStep: number, legacyDifference?: number) {
  if (forgeStep === MAX_FORGE_STEP) return null;
  const baseSuccess = [95, 85, 80, 75, 65, 55, 30, 12][forgeStep];
  const unchanged = [5, 12, 15, 18, 25, 10, 15, 20][forgeStep];
  const destroy = [0, 0, 0, 0, 0, 3, 7, 10][forgeStep];
  let success = baseSuccess;
  if (forgeStep >= 4) {
    const difference = Math.max(-10, Math.min(10, legacyDifference ?? blankLevel - (2 * forgeUpgradeLevel + 1)));
    success = difference > 0
      ? Math.min(baseSuccess * (1 + 0.2 * difference), 100 - unchanged - destroy)
      : baseSuccess * (1 + 0.05 * difference);
  }
  return { success, unchanged, broken: 100 - unchanged - destroy - success, destroy };
}
