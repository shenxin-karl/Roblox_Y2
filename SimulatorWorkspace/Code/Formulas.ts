import { sampleCurve, sampleCurveGroup, sampleCurveGroupColumn } from "@game-simulator/framework";
import type { CurveGroupValue, CurveValue } from "@game-simulator/framework";
import type { ProjectConfig } from "./Main";
import type { SlotState, State, SwordState } from "./State";

export type PlayerUpgradeKind = "strength" | "forging" | "income";

/** 返回各项玩家等级的输入范围。 */
export function getPlayerUpgradeCurves(config: ProjectConfig, kind: PlayerUpgradeKind): CurveGroupValue {
  const keys = { strength: "strengthUpgradeCurves", forging: "forgeQualityCurves", income: "incomeUpgradeCurves" } as const;
  return config[keys[kind]];
}

const strengthPrices = new WeakMap<ProjectConfig, number[]>();

/** 按升级前等级查价。每份配置只拟合一次，矿区门槛不参与定价。 */
function calculateStrengthUpgradePrice(config: ProjectConfig, level: number): number {
  let prices = strengthPrices.get(config);
  const limits = config.strengthUpgradeCurves.input;
  if (!prices) {
    const curve = config.strengthUpgradePriceCurve;
    const totals: number[] = [];
    for (let tier = curve.input.min!; tier <= curve.input.max!; tier++) totals.push(sampleCurve(curve, tier));
    prices = buildStrengthPrices(totals, limits.max! - limits.min!);
    strengthPrices.set(config, prices);
  }
  return prices[level - limits.min!];
}

/** 输入各档总价与总升级次数，返回全程平滑、逐级递增的整数报价。 */
export function buildStrengthPrices(totals: number[], count: number): number[] {
  const n = count / totals.length;
  if (!Number.isInteger(n) || n < 1) throw Error("力量升级次数须能等分到各档");
  const tiers = totals.map((total, k) => {
    if (!Number.isInteger(total) || total <= 0) throw Error("力量预算须为正整数");
    // 大额预算按双精度可精确表示的最小整单位结算，避免末笔丢失尾差。
    let unit = 1;
    while (total / unit >= 2 ** 53) unit *= 2;
    const extra = total / unit - n * (n + 1) / 2;
    const mean = Math.log(total / n);
    return { start: k * n, mean, limit: mean + Math.log(n), extra, unit };
  });
  let x = new Float64Array(count), z = new Float64Array(count);
  for (const t of tiers) x.fill(t.mean, t.start, t.start + n);
  const y = x.slice(), weights = new Float64Array(count);
  // 全表最小化对数价格二阶差分，逐档投影回预算，跨档不固定涨幅。
  for (let step = 0; step < Math.min(12000, 6 * n * n + 100); step++) {
    z.set(y);
    for (let i = 1; i < count - 1; i++) {
      const d = (y[i-1] - 2*y[i] + y[i+1]) / 16;
      z[i-1] -= d;
      z[i] += 2*d;
      z[i+1] -= d;
    }
    for (let i = 1; i < count; i++) {
      const diff = (z[i-1] + Math.log(1 + Math.exp(-z[i-1])) - z[i]) / 2;
      if (diff > 0) { z[i-1] -= diff; z[i] += diff; }
    }
    for (const t of tiers) {
      let sum = 0, squares = 0;
      for (let i = t.start; i < t.start + n; i++) {
        z[i] = Math.max(0, Math.min(t.limit, z[i]));
        const w = weights[i] = Math.exp(z[i] - t.mean);
        sum += w;
        squares += w*w;
      }
      const error = Math.log(sum / n);
      for (let i = t.start; i < t.start + n; i++) z[i] -= error * weights[i] * sum / squares;
    }
    const momentum = Math.min(0.99, step / (step + 3));
    for (let i = 0; i < count; i++) y[i] = z[i] + momentum * (z[i] - x[i]);
    [x, z] = [z, x];
  }

  // 第 j 笔为 (j + q) 个单位。q 非递减，且末价必须给下一档首笔留空间。
  const prices: number[] = [];
  let last = 0;
  for (const [k, t] of tiers.entries()) {
    // 统一不同运行时 exp/log 的末位误差，预算尾差仍按原单位结清。
    const grid = 2 ** Math.max(0, Math.floor(t.mean / Math.LN2) - 28);
    let left = t.extra;
    const next = tiers[k+1];
    const cap = next ? Math.ceil((Math.floor(next.extra / n) + 1) * next.unit / t.unit) - 1 - n : left;
    let q = Math.floor(last / t.unit);
    if (q > Math.floor(left / n) || cap < Math.ceil(left / n)) throw Error("力量预算无法递增，检查第 " + (k+1) + " 档及相邻档");
    for (let j = 1; j <= n; j++) {
      const m = n - j + 1;
      const target = Math.round(Math.exp(x[t.start+j-1]) / grid) * grid / t.unit - j;
      q = Math.max(q, left - (m-1)*cap, Math.min(target, Math.floor(left / m)));
      last = (j + q) * t.unit;
      prices.push(last);
      left -= q;
    }
  }
  return prices;
}

/** 输入当前等级，计算升到下一级所需的金币。 */
export function calculatePlayerUpgradePrice(config: ProjectConfig, level: number, kind: PlayerUpgradeKind): number {
  if (kind === "strength") return calculateStrengthUpgradePrice(config, level);
  const curve = kind === "income" ? config.incomeUpgradePriceCurve : config.forgeUpgradePriceCurve;
  return sampleCurve(curve, level);
}

/** 按携带量目标档采样其引用价格曲线，返回金币报价。 */
export function calculateCarryUpgradePrice(config: ProjectConfig, tier: number): number {
  return sampleCurve(config.carryUpgradePriceCurve, tier);
}

/** 返回价格曲线和品质阶段都支持的玩家升级等级上限。 */
export function maxPlayerUpgradeLevel(config: ProjectConfig, kind: PlayerUpgradeKind): number {
  const max = getPlayerUpgradeCurves(config, kind).input.max ?? Infinity;
  if (kind === "strength") return max;
  const priceCurve = kind === "income" ? config.incomeUpgradePriceCurve : config.forgeUpgradePriceCurve;
  return Math.min(max, priceCurve.input.max! + 1);
}

/** 用当前收益等级查配置，返回玩家金币收益倍率。 */
function calculateIncomeUpgradeMultiplier(config: ProjectConfig, level: number): number {
  return sampleCurveGroupColumn(config.incomeUpgradeCurves, "effect", level);
}

/** 按已购档位采样最终付费金币倍率，不连乘历史档位。 */
export function calculatePaidMultiplier(config: ProjectConfig, tier: number): number {
  return sampleCurveGroupColumn(config.paidMultiplierCurves, "multiplier", tier);
}

/** 返回下一档的最终倍率与本档钻石价格；达到上限后不再采样下一档。 */
export function getNextPaidMultiplier(config: ProjectConfig, tier: number): { tier: number; multiplier: number; price: number } | null {
  if (tier + 1 > config.paidMultiplierCurves.input.max!) {
    return null;
  }
  return {
    tier: tier + 1,
    multiplier: calculatePaidMultiplier(config, tier + 1),
    price: sampleCurveGroupColumn(config.paidMultiplierCurves, "diamondCost", tier + 1),
  };
}

/** 按武器品质采样基础秒收益，作为武器升级计价基数。 */
export function calculateSwordQualityIncome(config: ProjectConfig, quality: number): number {
  return sampleCurve(config.swordQualityIncomeCurve, quality);
}

/** 按品质、变异和体型百分数计算基础秒收益，200% 体型对应 1.25 倍收益，缺失体型按 100% 计算。 */
export function calculateSwordBaseIncome(config: ProjectConfig, { quality, mutationId, sizePercent = 100 }: Pick<SwordState, "quality" | "mutationId" | "sizePercent">): number {
  const sizeIncomeMultiplier = 1 + (sizePercent - 100) / config.swordSizeIncomeStepPercent;
  return calculateSwordQualityIncome(config, quality)
    * sampleCurveGroupColumn(config.mutationCurves, "incomeMultiplier", mutationId)
    * sizeIncomeMultiplier;
}

/** 按武器品质、变异、体型和当前全局倍率计算乘等级倍率前的秒收益，供升级回本计算使用。 */
export function calculateSwordIncomeBeforeLevel(config: ProjectConfig, sword: SwordState, state: Pick<State, "playerUpgradeLevels" | "paidMultiplierTier">): number {
  return calculateSwordBaseIncome(config, sword)
    * calculateIncomeUpgradeMultiplier(config, state.playerUpgradeLevels.income)
    * calculatePaidMultiplier(config, state.paidMultiplierTier);
}

/** 汇总已解锁槽位内武器的在线秒收益，付费倍率只作用于金币，未入槽武器不产出。 */
export function calculateBaseIncome(config: ProjectConfig, slots: readonly SlotState[], swords: readonly SwordState[], incomeLevel: number, paidMultiplierTier: number): number {
  const playerMultiplier = calculateIncomeUpgradeMultiplier(config, incomeLevel);
  let income = 0;
  for (const slot of slots) {
    if (!slot.unlocked || slot.swordId === null) {
      continue;
    }
    const sword = swords.find((item) => item.id === slot.swordId);
    if (!sword) {
      continue;
    }
    income += calculateSwordBaseIncome(config, sword)
      * calculateSwordLevelMultiplier(config.swordUpgradeCurves, sword.level)
      * playerMultiplier;
  }
  return income * calculatePaidMultiplier(config, paidMultiplierTier);
}

/** 直接以目标槽位 ID 采样完整解锁曲线，返回展示和扣款共用的解锁价格。 */
export function calculateSlotUnlockPrice(curve: CurveValue, slotId: number): number {
  return sampleCurve(curve, slotId);
}

/** 品质基础秒收益乘当前等级的消耗倍率后向下取整，每级至少 1 金币。 */
export function calculateSwordUpgradePrice(curves: CurveGroupValue, level: number, qualityIncome: number): number {
  return Math.max(1, Math.floor(qualityIncome * sampleCurveGroupColumn(curves, "upgradeCost", level)));
}

/** 按品质基础秒收益和余额逐档规划升级，遵守配置上限和本次目标等级。 */
export function calculateSwordUpgradePlan(curves: CurveGroupValue, level: number, money: number, qualityIncome: number, targetLevel = Infinity): { levels: number; cost: number } {
  const maxLevel = Math.min(curves.input.max ?? Infinity, targetLevel);
  let levels = 0;
  let cost = 0;
  while (level + levels + 1 <= maxLevel) {
    const price = calculateSwordUpgradePrice(curves, level + levels, qualityIncome);
    if (cost + price > money) {
      break;
    }
    cost += price;
    levels += 1;
  }
  return { levels, cost };
}

/** 按成品武器等级采样其等级倍率，不改变锻造品质。 */
export function calculateSwordLevelMultiplier(curves: CurveGroupValue, level: number): number {
  return sampleCurveGroupColumn(curves, "levelMultiplier", level);
}

export const MAX_FORGE_STEP = 8; // 数值模拟可选的置换目标偏移。

/** 根据开锻等级返回本轮品质基准、起点和上限。 */
export function getForgeLimits(config: ProjectConfig, forgeLevel: number) {
  const { qualityBase, qualityCap } = sampleCurveGroup(config.forgeQualityCurves, forgeLevel).values;
  return { base: qualityBase, start: Math.max(1, qualityBase), cap: qualityCap };
}

/** 按当前品质计算单锤各结果的百分比，调用方在达到本轮上限时停止锤击。 */
export function calculateForgeProbabilities(config: ProjectConfig, blankLevel: number, forgeLevel: number, quality: number, qualityBase: number) {
  const step = Math.max(1, quality - qualityBase);
  const { success: baseSuccess, unchanged, destroy } = sampleCurveGroup(config.forgeHammerCurves, step).values;
  const adjustment = sampleCurve(config.forgeBlankAdjustmentCurve, 2 * forgeLevel - blankLevel);
  const success = Math.max(config.forgeMinSuccess, Math.min(baseSuccess + adjustment, 100 - unchanged - destroy));
  return { success, unchanged, destroy, broken: 100 - success - unchanged - destroy };
}

/** 返回当前力量对应的矿车巡航速度（stud/秒）。 */
export function calculateCartSpeed(config: ProjectConfig, strength: number): number {
  return sampleCurveGroupColumn(config.strengthUpgradeCurves, "cartSpeed", strength);
}

/** 返回目标矿区的站点距基地的距离（stud）。 */
export function calculateStationDistance(config: ProjectConfig, stage: number): number {
  return sampleCurveGroupColumn(config.mineGateCurves, "stationDistance", stage);
}

/** 按矿区距离和力量估算去程与加速返程合计的秒数。 */
export function calculateMineTripSeconds(config: ProjectConfig, stage: number, strength: number): number {
  const outboundSeconds = calculateStationDistance(config, stage) / calculateCartSpeed(config, strength);
  return outboundSeconds + outboundSeconds / config.cartReturnSpeedMultiplier;
}

/** 将目标矿石的血量换算为击碎所需秒数。初始力量每击造成 1 点伤害。 */
export function calculateMiningSeconds(config: ProjectConfig, stage: number, strength: number): number {
  const health = sampleCurveGroupColumn(config.mineGateCurves, "oreHealth", stage);
  const damage = Math.max(1, strength);
  return Math.ceil(health / damage) * config.mineHitSeconds;
}

/** 根据力量等级，返回从第一矿区起连续满足门槛的最高矿区。 */
export function accessibleMine(config: ProjectConfig, strength: number): number {
  const gates = config.mineGateCurves;
  let stage = 0;
  while (stage < gates.input.max! &&
      strength >= sampleCurveGroupColumn(gates, "requiredStrength", stage + 1)) stage++;
  return stage;
}
