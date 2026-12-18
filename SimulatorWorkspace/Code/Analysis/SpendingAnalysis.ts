import type { ProjectSimulator } from "../Numerical";

export default function spending(game: ProjectSimulator) {
  const spent: Record<string, number> = {};
  let after: number | undefined;
  do {
    const page = game.timeline({ after, limit: 500 });
    for (const event of page.events) {
      const money = event.changes.money;
      if (typeof money?.before !== "number" || typeof money.after !== "number" || money.before <= money.after) continue;
      const key = event.type === "upgradePlayer" ? String(event.payload.kind) : event.type;
      spent[key] = (spent[key] ?? 0) + (money.before - money.after);
    }
    after = page.nextAfter ?? undefined;
  } while (after !== undefined);
  return spent;
}
