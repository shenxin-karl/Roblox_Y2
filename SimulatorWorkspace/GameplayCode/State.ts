import { State as BaseState, type GameplayJson } from "@game-simulator/gameplay";
import { MAX_FORGE_STEP, forgeProbabilities, forgeQuality, pickWeighted, refreshInterval, sizeBands, type Rules, type Upgrade } from "./Rules";

export type Ore = { id: number; batch: number; mutation: number; angle: number; radius: number };
export type Blank = { id: number; mutation: number; luck: number; size: number };
export type Weapon = Blank & { quality: number; level: number; broken: boolean };
type Forging = { blank: Blank; forgeUpgradeLevel: number; forgeStep: number };
type Smelting = { ore: Ore; pointer: number; direction: 1 | -1; result: Blank | null };
type Slot = { unlocked: boolean; weapon: Weapon | null; cash: number };
type View = { position: number[]; yaw: number; camera: string };

export const spawnPosition = [0, 0, -16];

type Progress = {
  version: 2;
  view: View;
  batch: number;
  refreshAt: number;
  ores: Ore[];
  hooked: Ore | null;
  carried: Ore | null;
  smelting: Smelting | null;
  blanks: Blank[];
  forging: Forging | null;
  forged: Weapon | null;
  weapons: Weapon[];
  slots: Slot[];
  levels: Record<Upgrade, number>;
  coins: number;
};

export type GameplayValues = Progress;
type HammerResult = "success" | "unchanged" | "broken" | "destroyed" | "max";

export class State extends BaseState<GameplayValues> {
  data: Progress;
  onRestore?: (view: View) => void;
  captureView?: () => View;

  constructor(readonly rules: Rules, private readonly random = Math.random) {
    super();
    this.data = {
      version: 2, view: { position: [...spawnPosition], yaw: 0, camera: "third-person" },
      batch: 0, refreshAt: 0, ores: [], hooked: null, carried: null,
      smelting: null, blanks: [], forging: null, forged: null, weapons: [],
      slots: Array.from({ length: 30 }, (_, index) => ({ unlocked: index < rules.startingSlots, weapon: null, cash: 0 })),
      levels: { smelting: 1, forging: 1, income: 1 }, coins: 0,
    };
    this.refreshMine();
  }

  refreshMine(now = Date.now()) {
    const { data, rules } = this;
    data.batch++;
    data.refreshAt = now + refreshInterval * 1000;
    const ringCount = rules.oreCount <= 20 ? 2 : 3;
    const angles = Array.from({ length: ringCount }, () => this.random() * Math.PI * 2);
    data.ores = Array.from({ length: rules.oreCount }, (_, index) => {
      const ring = index % ringCount;
      const count = Math.ceil((rules.oreCount - ring) / ringCount);
      return {
        id: (data.batch - 1) * 1_000_000 + index + 1, batch: data.batch,
        mutation: pickWeighted(rules.oreWeights, this.random),
        angle: angles[ring] + Math.PI * 2 * Math.floor(index / ringCount) / count,
        radius: 3.1 + 2.45 * ring / (ringCount - 1) + this.random() * 0.38,
      };
    });
  }

  hook(ore: Ore) {
    this.data.ores = this.data.ores.filter((item) => item.id !== ore.id);
    this.data.hooked = ore;
  }

  keepOre() {
    if (!this.data.hooked || this.data.carried) return false;
    this.data.carried = this.data.hooked;
    this.data.hooked = null;
    return true;
  }

  discardOre() {
    const ore = this.data.hooked;
    if (ore?.batch === this.data.batch) this.data.ores.push(ore);
    this.data.hooked = null;
  }

  startSmelting() {
    const { data } = this;
    if (!data.carried || data.smelting) return false;
    data.smelting = { ore: data.carried, pointer: this.random(), direction: 1, result: null };
    data.carried = null;
    return true;
  }

  lockSmelting() {
    const { data, rules } = this;
    const job = data.smelting;
    if (!job || job.result) return;
    const { min, max } = sizeBands.find((band) => job.pointer < band.end) ?? sizeBands[sizeBands.length - 1];
    job.result = {
      id: job.ore.id, mutation: job.ore.mutation,
      luck: Math.max(1, data.levels.smelting + pickWeighted(rules.luckWeights, this.random) - 2),
      size: min + Math.floor(this.random() * (max - min + 1)),
    };
  }

  claimBlank() {
    const result = this.data.smelting?.result;
    if (!result) return;
    this.data.blanks.push(result);
    this.data.smelting = null;
    return result;
  }

  startForging(id: number) {
    const { data } = this;
    const blank = data.blanks.find((item) => item.id === id);
    if (!blank || data.forging || data.forged) return;
    data.blanks = data.blanks.filter((item) => item.id !== id);
    data.forging = { blank, forgeUpgradeLevel: data.levels.forging - 1, forgeStep: 0 };
  }

  hammer(): HammerResult | undefined {
    const { data } = this;
    const work = data.forging;
    if (!work) return;
    const probabilities = forgeProbabilities(work.blank.luck, work.forgeUpgradeLevel, work.forgeStep);
    if (!probabilities) return;
    const { success, unchanged, broken } = probabilities;
    const roll = this.random() * 100;
    if (roll < success) {
      work.forgeStep++;
      if (work.forgeStep < MAX_FORGE_STEP) return "success";
      this.finishForge();
      return "max";
    }
    if (roll < success + unchanged) return "unchanged";
    if (roll < success + unchanged + broken) {
      this.finishForge(true);
      return "broken";
    }
    data.forging = null;
    return "destroyed";
  }

  finishForge(broken = false) {
    const work = this.data.forging;
    if (!work) return;
    const quality = forgeQuality(work.forgeUpgradeLevel, work.forgeStep);
    this.data.forged = { ...work.blank, quality, level: 1, broken };
    this.data.forging = null;
  }

  claimWeapon() {
    const result = this.data.forged;
    if (!result) return;
    this.data.weapons.push(result);
    this.data.forged = null;
    return result;
  }

  income(weapon: Weapon) {
    // Match the numerical simulator's base income, size and upgrade multipliers.
    return this.rules.qualityIncome(weapon.quality) * this.rules.mutationIncome[weapon.mutation]
      * (weapon.size / 100) * this.rules.weaponIncomeMultiplier(weapon.level)
      * this.rules.playerIncome(this.data.levels.income) * this.rules.paidMultiplier;
  }

  tick(dt: number, now = Date.now()) {
    const { data } = this;
    if (now >= data.refreshAt) this.refreshMine(now);
    const job = data.smelting;
    if (job && !job.result) {
      // 每个单程 2 秒，用往返相位保留越过端点后的剩余位移。
      const phase = ((job.direction === 1 ? job.pointer : 2 - job.pointer) + dt / 2) % 2;
      job.direction = phase < 1 ? 1 : -1;
      job.pointer = phase <= 1 ? phase : 2 - phase;
    }
    for (const slot of data.slots) {
      if (slot.weapon) slot.cash += this.income(slot.weapon) * dt;
    }
  }

  collect(index: number) {
    const slot = this.data.slots[index];
    const amount = Math.floor(slot.cash);
    slot.cash -= amount;
    this.data.coins += amount;
    return amount;
  }

  putWeapon(index: number, id: number) {
    const { data } = this;
    const slot = data.slots[index];
    const weapon = data.weapons.find((item) => item.id === id);
    if (!slot.unlocked || !weapon) return false;
    data.weapons = data.weapons.filter((item) => item.id !== id);
    if (slot.weapon) data.weapons.push(slot.weapon);
    slot.weapon = weapon;
    return true;
  }

  removeWeapon(index: number) {
    const slot = this.data.slots[index];
    if (!slot.weapon) return false;
    this.data.weapons.push(slot.weapon);
    slot.weapon = null;
    return true;
  }

  weaponPrice(weapon: Weapon, level = weapon.level) {
    if (level >= this.rules.weaponMaxLevel) return Infinity;
    return Math.max(1, Math.floor(this.rules.qualityIncome(weapon.quality) * this.rules.weaponPriceMultiplier(level)));
  }

  upgradeWeapon(index: number, all = false) {
    const { unlocked, weapon } = this.data.slots[index];
    if (!unlocked || !weapon) return 0;
    let level = weapon.level;
    let cost = 0;
    do {
      const price = this.weaponPrice(weapon, level);
      if (!Number.isFinite(price) || price > this.data.coins - cost) break;
      cost += price;
      level++;
    } while (all);
    const levels = level - weapon.level;
    if (levels && this.pay(cost)) {
      weapon.level = level;
      return levels;
    }
    return 0;
  }

  unlockSlot(index: number) {
    const slot = this.data.slots[index];
    if (slot.unlocked || !this.pay(this.rules.slotPrice(index + 1))) return false;
    slot.unlocked = true;
    return true;
  }

  upgrade(kind: Upgrade, all = false) {
    const { levels } = this.data;
    const startingLevel = levels[kind];
    const max = this.rules.playerMax(kind);
    while (levels[kind] < max && this.pay(this.rules.playerPrice(kind, levels[kind]))) {
      levels[kind]++;
      if (!all) break;
    }
    return levels[kind] > startingLevel;
  }

  private pay(amount: number) {
    if (!Number.isFinite(amount) || amount < 0 || this.data.coins < amount) return false;
    this.data.coins -= amount;
    return true;
  }

  toJSON(): GameplayValues {
    return structuredClone({ ...this.data, view: this.captureView?.() ?? this.data.view });
  }

  loadJSON(values: GameplayJson) {
    if (!values || typeof values !== "object" || Array.isArray(values)) throw new Error("无效的玩法存档。");
    // The previous pickup example uses version 1 and has no mining progress to import.
    if (values.version !== 1) {
      if (values.version !== 2 || !values.view || !Array.isArray(values.ores) ||
          !Array.isArray(values.blanks) || !Array.isArray(values.weapons) ||
          !Array.isArray(values.slots) || values.slots.length !== 30 || !values.levels) {
        throw new Error("无效的挖矿 Demo 存档。");
      }
      const saved = structuredClone(values) as unknown as Omit<GameplayValues, "forging"> & {
        forging: Forging | { blank: Blank; level: number; quality: number } | null;
        firstHammer?: boolean;
      };
      delete saved.firstHammer;
      if (saved.smelting) saved.smelting.direction ??= 1;
      const forgeMaxLevel = this.rules.playerMax("forging");
      saved.levels.forging = Math.min(saved.levels.forging, forgeMaxLevel);
      const work = saved.forging;
      let forging: Forging | null;
      if (work && "quality" in work) {
        const forgeUpgradeLevel = Math.min(work.level, forgeMaxLevel) - 1;
        const forgeStep = work.quality <= forgeQuality(forgeUpgradeLevel, 0)
          ? 0 : Math.min(MAX_FORGE_STEP, work.quality - forgeUpgradeLevel);
        forging = { blank: work.blank, forgeUpgradeLevel, forgeStep };
      } else {
        forging = work;
      }
      this.data = { ...saved, forging };
      if (forging?.forgeStep === MAX_FORGE_STEP) this.finishForge();
    }
    this.tick(0);
    this.onRestore?.(this.data.view);
  }

  getFieldDisplayNames() {
    return {
      view: "角色与相机", batch: "矿场批次", refreshAt: "整批刷新时间", ores: "盘上矿石",
      hooked: "待保留矿石", carried: "搬运中矿石", smelting: "熔炉任务", blanks: "剑胚",
      forging: "打造中", "forging.forgeUpgradeLevel": "开锻时的升级次数", "forging.forgeStep": "本轮打造进度",
      forged: "待领取武器", weapons: "背包武器",
      slots: "武器槽位", coins: "金币", levels: "工坊等级",
    };
  }
}
