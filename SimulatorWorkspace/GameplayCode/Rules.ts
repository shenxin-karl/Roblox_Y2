import type { GameplayHost } from "@game-simulator/gameplay";

export const mutations = [
  { name: "普通", color: "#A66E48", speed: 10 }, { name: "银质", color: "#CED8E4", speed: 9 },
  { name: "黄金", color: "#F9BD48", speed: 8 }, { name: "冰霜", color: "#60CAEF", speed: 7 },
  { name: "烈焰", color: "#F26249", speed: 6 }, { name: "星界", color: "#A776FF", speed: 5.4 },
  { name: "钻石", color: "#43EECC", speed: 4.8 }, { name: "彩虹", color: "#F692CF", speed: 4.2 },
];

export const refreshInterval = 300;
export const hammerSeconds = 0.8;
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
  miningSpawnCount: { value: number };
  initialUnlockedSlotCount: { value: number };
  initialPaidMultiplierTier: { value: number };
  paidMultiplierCurves: { columns: Column[] };
  mutationCurves: { columns: (Column | { key: "probability"; formula: { distribution: { r: number } } })[] };
  smeltingLuckWeightCurve: { formula: Formula };
  swordQualityIncomeCurve: { formula: Formula };
  slotUnlockCurve: { formula: Formula };
  swordUpgradeCurves: { input: { max?: number }; columns: Column[] };
  smeltingUpgradeCurves: { input: { max: number }; columns: Column[] };
  forgingUpgradeCurves: { input: { max: number }; columns: Column[] };
  incomeUpgradeCurves: { input: { max: number }; columns: Column[] };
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

export const upgrades = ["smelting", "forging", "income"] as const;
export type Upgrade = typeof upgrades[number];
const defaultRules = {
  oreCount: 20,
  startingSlots: 5,
  oreWeights: mutations.map((_, index) => 0.4 ** index),
  mutationIncome: [1, 1.5, 2, 3, 5, 8, 15, 20],
  luckWeights: [10, 20, 40, 20, 10],
  qualityIncome: (quality: number) => Math.round(-240 + 200 * 1.25 ** quality),
  slotPrice: (id: number) => Math.floor(1000 * id ** 3),
  weaponMaxLevel: Infinity,
  weaponPriceMultiplier: (level: number) => 10 * 1.2 ** level,
  weaponIncomeMultiplier: (level: number) => -0.08 + 1.08 ** level,
  playerPrice: (_kind: Upgrade, level: number) => Math.floor(1000 * level ** 2),
  playerMax: (kind: Upgrade): number => kind === "forging" ? 29 : 32,
  playerIncome: (level: number) => 0.5 + 0.5 * level,
  paidMultiplier: 1,
};

export type Rules = typeof defaultRules;

export async function readRules(host?: GameplayHost): Promise<Rules> {
  if (!host) return defaultRules;
  const config = await host.readConfig() as unknown as RawConfig;
  const probability = config.mutationCurves.columns.find(({ formula }) => "distribution" in formula)?.formula;
  if (!probability || !("distribution" in probability)) throw new Error("矿石变异缺少概率配置。");
  const mutationColumn = config.mutationCurves.columns.filter((entry): entry is Column => "multiplier" in entry.formula);
  const mutationIncome = column(mutationColumn, "incomeMultiplier");
  const playerCurves = { smelting: config.smeltingUpgradeCurves, forging: config.forgingUpgradeCurves, income: config.incomeUpgradeCurves };
  return {
    oreCount: config.miningSpawnCount.value,
    startingSlots: config.initialUnlockedSlotCount.value,
    oreWeights: mutations.map((_, index) => probability.distribution.r ** index),
    mutationIncome: mutations.map((_, index) => mutationIncome(index + 1)),
    luckWeights: defaultRules.luckWeights.map((_, index) => sample(config.smeltingLuckWeightCurve.formula, index)),
    qualityIncome: (quality) => sample(config.swordQualityIncomeCurve.formula, quality),
    slotPrice: (id) => sample(config.slotUnlockCurve.formula, id),
    weaponMaxLevel: config.swordUpgradeCurves.input.max ?? defaultRules.weaponMaxLevel,
    weaponPriceMultiplier: column(config.swordUpgradeCurves.columns, "upgradeCost"),
    weaponIncomeMultiplier: column(config.swordUpgradeCurves.columns, "levelMultiplier"),
    playerPrice: (kind, level) => column(playerCurves[kind].columns, "upgradeCost")(level),
    playerMax: (kind) => playerCurves[kind].input.max,
    playerIncome: column(config.incomeUpgradeCurves.columns, "effect"),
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

export const MAX_FORGE_STEP = 8;

export function forgeQuality(forgeUpgradeLevel: number, forgeStep: number) {
  return Math.max(1, forgeUpgradeLevel + forgeStep);
}

export function forgeProbabilities(blankLuckLevel: number, forgeUpgradeLevel: number, forgeStep: number) {
  if (forgeStep === MAX_FORGE_STEP) return null;
  const baseSuccess = [95, 85, 80, 75, 65, 55, 30, 12][forgeStep];
  const unchanged = [5, 12, 15, 18, 25, 10, 15, 20][forgeStep];
  const destroy = [0, 0, 0, 0, 0, 3, 7, 10][forgeStep];
  let success = baseSuccess;
  if (forgeStep >= 4) {
    const difference = Math.max(-10, Math.min(10, blankLuckLevel - (forgeUpgradeLevel + 1)));
    success = difference > 0
      ? Math.min(baseSuccess * (1 + 0.2 * difference), 100 - unchanged - destroy)
      : baseSuccess * (1 + 0.05 * difference);
  }
  return { success, unchanged, broken: 100 - unchanged - destroy - success, destroy };
}
