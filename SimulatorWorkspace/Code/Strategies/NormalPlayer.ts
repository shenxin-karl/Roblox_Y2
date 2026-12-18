import type { ProjectSimulator } from "../Numerical";

type Memory = { waiting?: Record<number, number | null> };

export default function decide(g: ProjectSimulator<Memory>) {
  const s = g.summary();
  const waiting = g.memory.waiting ??= {};
  for (const slot of s.slots) {
    if (!slot.unlocked) continue;
    if (slot.swordId != null && slot.swordId !== waiting[slot.id]) delete waiting[slot.id];
    if (slot.id in waiting || s.pendingReplacements.some(r => r.slotId === slot.id)) continue;
    if ((slot.swordId == null || ("recommended" in slot && slot.recommended)) && g.act("queueSwordReplacement", { slotId: slot.id }).ok) {
      waiting[slot.id] = slot.swordId;
    }
  }
  for (const kind of ["income", "forging", "strength"] as const) {
    while (g.act("upgradePlayer", { kind }).ok) {
      if (g.summary().progress > s.progress) return;
    }
  }
  for (const slot of s.slots) {
    if (slot.gain > 0 && "price" in slot && slot.price < slot.gain * 60) g.act("upgradeSword", { slotId: slot.id });
  }
}
