import type { ProjectSimulator } from "../Numerical";

type Memory = { balance?: number; investment?: number };

export default function decide(g: ProjectSimulator<Memory>) {
  play(g, "normal");
}

export function play(g: ProjectSimulator<Memory>, style: "normal" | "expert" | "casual") {
  const share = style === "expert" ? 0.55 : style === "casual" ? 0.15 : 0.3;
  const clicks = style === "casual" ? 1 : 5;
  let s = g.summary();
  const empty = s.slots.find(slot => slot.unlocked && slot.swordId == null);
  const locked = s.slots.find(slot => !slot.unlocked);

  if (!s.pendingReplacements.length) {
    const next = empty
      ?? s.slots.find(slot => "recommended" in slot && slot.recommended);
    if (next) g.act("queueSwordReplacement", { slotId: next.id });
  }

  // 试算假设：攒下部分新增金币扩建或培养武器，接近大升级时攒钱。
  const target = Math.min(s.upgrades.income.price ?? Infinity, s.upgrades.forging.price ?? Infinity);
  const earned = Math.max(0, s.money - (g.memory.balance ?? 0));
  let budget = s.money >= target * 0.7 ? 0 : Math.min(s.money, (g.memory.investment ?? 0) + earned * share);
  if (!empty && locked && !s.autoUnlockSlots && s.unlockPrice != null && s.unlockPrice <= budget) {
    if (g.act("unlockSlot", { slotId: locked.id }).ok) budget -= s.unlockPrice;
  } else {
    // 跳过待换武器。高效玩家优先看单位金币增收，其他玩家看单次增收。
    for (let i = 0; i < clicks && budget > 0; i++) {
      const best = s.slots.filter(slot => "price" in slot && slot.price <= budget && !slot.recommended
        && !s.pendingReplacements.some(r => r.slotId === slot.id)).sort((a, b) =>
          style === "expert" && "price" in a && "price" in b
            ? b.gain / b.price - a.gain / a.price : b.gain - a.gain)[0];
      if (!best || !("price" in best) || !g.act("upgradeSword", { slotId: best.id }).ok) break;
      budget -= best.price;
      s = g.summary();
    }
  }

  // 有足够余额时购买倍率、锻造，平时持续提升矿车力量。
  purchases: for (const kind of ["income", "forging", "strength"] as const) {
    while (g.act("upgradePlayer", { kind }).ok) {
      if (g.summary().progress > s.progress) break purchases;
    }
  }
  g.memory.balance = g.summary().money;
  g.memory.investment = Math.min(budget, g.memory.balance);
}
