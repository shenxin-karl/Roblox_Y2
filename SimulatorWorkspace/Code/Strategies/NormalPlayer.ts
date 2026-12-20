import type { ProjectConfig, ProjectSimulator } from "../Main";
import type { StateValues, SwordState } from "../State";
import * as F from "../Formulas";

type Memory = { balance?: number; investment?: number };

export default function decide(g: ProjectSimulator<Memory>) {
  const progress = play(g, "normal");
  if (progress < 3) return 2;
  if (progress < 6) return 5;
  if (progress < 10) return 10;
  if (progress < 15) return 15;
  return 20;
}

export function play(g: ProjectSimulator<Memory>, style: "normal" | "expert" | "casual") {
  const share = style === "expert" ? 0.55 : style === "casual" ? 0.15 : 0.3;
  const clicks = style === "casual" ? 1 : 5;
  const read = <K extends keyof StateValues>(key: K) => g.get(key) as StateValues[K];
  const s = {
    money: read("money"), slots: read("slots"), swords: read("swords"),
    playerUpgradeLevels: read("playerUpgradeLevels"), paidMultiplierTier: read("paidMultiplierTier"),
    pendingReplacements: read("pendingReplacements"), autoUnlockSlots: read("autoUnlockSlots"),
    miningOres: read("miningOres"),
  };
  const config = g.config as ProjectConfig;
  const levels = { ...s.playerUpgradeLevels };
  let mine = F.accessibleMine(config, levels.strength);
  const progress = () => Math.min(mine, levels.income, levels.forging) - 1;
  const start = progress();
  const empty = s.slots.find(slot => slot.unlocked && slot.swordId == null);
  const locked = s.slots.find(slot => !slot.unlocked);
  const curves = config.swordUpgradeCurves;
  const pending = new Set(s.pendingReplacements.map(r => r.slotId));
  // 当前矿区优先使用变异等级最高的可用矿石，同等级的预期收益相同。
  let mutationId = 1;
  for (const ore of s.miningOres) {
    if (ore.refillAt === undefined && (ore.stage ?? 1) === mine) mutationId = Math.max(mutationId, ore.mutationId);
  }
  const { quality } = F.expectedForge(config, mine, levels.forging);
  const replacement = F.calculateSwordBaseIncome(config, { quality, mutationId, sizePercent: config.smeltingSizePercent });
  const equipped = s.slots.flatMap(slot => {
    if (!slot.unlocked || slot.swordId == null || pending.has(slot.id)) return [];
    const sword = s.swords.find(item => item.id === slot.swordId);
    if (!sword || sword.level >= (curves.input.max ?? Infinity)) return [];
    return [{ id: slot.id, sword, recommended: replacement > F.calculateSwordBaseIncome(config, sword) }];
  });
  if (!pending.size) {
    const next = empty ?? equipped.find(item => item.recommended);
    if (next) g.act("queueSwordReplacement", { slotId: next.id });
  }

  // 满槽后，若两分钟的当前秒收益能覆盖下一槽，就优先攒钱开槽。
  if (!empty && locked && !s.autoUnlockSlots) {
    const price = F.calculateSlotUnlockPrice(config.slotUnlockCurve, locked.id);
    const income = F.calculateBaseIncome(config, s.slots, s.swords, levels.income, s.paidMultiplierTier);
    if (price <= income * 120) {
      if (s.money < price) {
        g.memory.balance = s.money;
        return start;
      }
      if (g.act("unlockSlot", { slotId: locked.id }).ok) {
        g.memory.balance = read("money");
        g.memory.investment = 0;
        return start;
      }
    }
  }

  // 部分新增金币用于培养武器，接近大升级时攒钱。
  const price = (kind: "income" | "forging") => levels[kind] >= F.maxPlayerUpgradeLevel(config, kind)
    ? Infinity : F.calculatePlayerUpgradePrice(config, levels[kind], kind);
  const prices = { income: price("income"), forging: price("forging") };
  const target = Math.min(prices.income, prices.forging);
  let balance = s.money;
  const earned = Math.max(0, s.money - (g.memory.balance ?? 0));
  let budget = s.money >= target * 0.7 ? 0 : Math.min(s.money, (g.memory.investment ?? 0) + earned * share);
  function quote(sword: SwordState, level: number) {
    const price = F.calculateSwordUpgradePrice(curves, level, F.calculateSwordQualityIncome(config, sword.quality));
    if (price > budget) return { level, price, score: 0 };
    const gain = F.calculateSwordIncomeBeforeLevel(config, sword, s)
      * (F.calculateSwordLevelMultiplier(curves, level + 1) - F.calculateSwordLevelMultiplier(curves, level));
    return { level, price, score: style === "expert" ? gain / price : gain };
  }
  if (budget > 0) {
    const candidates = equipped.filter(item => !item.recommended)
      .map(({ id, sword }) => ({ id, sword, offer: quote(sword, sword.level) }));
    for (let i = 0; i < clicks && budget > 0; i++) {
      let best: typeof candidates[number] | undefined;
      for (const item of candidates) {
        if (item.offer.price <= budget && (!best || item.offer.score > best.offer.score)) best = item;
      }
      if (!best || !g.act("upgradeSword", { slotId: best.id }).ok) break;
      budget -= best.offer.price;
      balance -= best.offer.price;
      if (i + 1 >= clicks || budget <= 0) break;
      const level = best.offer.level + 1;
      if (level >= (curves.input.max ?? Infinity)) candidates.splice(candidates.indexOf(best), 1);
      else best.offer = quote(best.sword, level);
    }
  }

  // 每次成功只升一级，首次升档后停止本轮购买。
  purchases: for (const kind of ["income", "forging", "strength"] as const) {
    while ((kind === "strength" ? mine : levels[kind]) <= start + 1) {
      if (kind !== "strength" && balance < prices[kind]) break;
      if (!g.act("upgradePlayer", { kind }).ok) break;
      if (kind !== "strength") balance -= prices[kind];
      levels[kind]++;
      if (kind === "strength") mine = F.accessibleMine(config, levels.strength);
      if (progress() > start) break purchases;
    }
  }
  g.memory.balance = read("money");
  g.memory.investment = Math.min(budget, g.memory.balance);
  return progress();
}
