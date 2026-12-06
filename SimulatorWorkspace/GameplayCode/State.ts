import { State as BaseState, type GameplayJson } from "@game-simulator/gameplay";
import { MAX_FORGE_STEP, forgeProbabilities, forgeQuality, pickWeighted, sizeBands, type PlayerUpgradeKind, type Rules } from "./Rules";
import { firstGateZ, gateZ, mineStartOffsetZ, mineStartX, oreAreaSize, safeWidth } from "./Stages";

export type Ore = { id: number; stage: number; mutation: number };
export type DroppedOre = { ore: Ore; position: number[] };
export type MineSpot = { mutation: number; health?: number } | { refillAt: number };
export type Blank = Ore & { size: number };
export type Weapon = Blank & { quality: number; level: number; broken: boolean };
type Forging = { blank: Blank; forgeUpgradeLevel: number; forgeStep: number; legacyOffset?: number; legacyDifference?: number };
type Smelting = { ore: Ore; pointer: number; direction: 1 | -1; result: Blank | null };
type Slot = { unlocked: boolean; weapon: Weapon | null; cash: number };
type View = { position: number[]; yaw: number; camera: string; cartX?: number; cartZ?: number };

export const spawnPosition = [0, 0, -16];

type Progress = {
  version: 7;
  view: View;
  nextItemId: number;
  ores: Ore[];
  carriedOre: Ore | null;
  droppedOres: DroppedOre[];
  openedThrough: number;
  speedLevel: number;
  mines: MineSpot[][];
  mineRefreshAt: number;
  strengthLevel: number;
  forgingLevel: number;
  smelting: Smelting | null;
  blanks: Blank[];
  forging: Forging | null;
  forged: Weapon | null;
  weapons: Weapon[];
  slots: Slot[];
  incomeLevel: number;
  coins: number;
};

export type GameplayValues = Progress;
type HammerResult = "success" | "unchanged" | "broken" | "destroyed" | "max";
type LegacyBlank = Omit<Blank, "stage"> & { luck: number };
type LegacyWeapon = Omit<Weapon, "stage">;
type TrainingProgress = Omit<Progress, "version" | "strengthLevel" | "forgingLevel" | "forging" | "carriedOre"> & {
  cleared: number[];
  trainingLevel: number;
  rebirths: number;
  forging: (Omit<Forging, "forgeUpgradeLevel"> & { rebirths: number }) | null;
};
type LegacyProgress = {
  view: View;
  carried: Omit<Ore, "stage"> | null;
  hooked: Omit<Ore, "stage"> | null;
  blanks: LegacyBlank[];
  weapons: LegacyWeapon[];
  forged: LegacyWeapon | null;
  smelting: (Omit<Smelting, "ore" | "result"> & { ore: Omit<Ore, "stage">; result: LegacyBlank | null }) | null;
  forging: ({ blank: LegacyBlank } & ({ forgeUpgradeLevel: number; forgeStep: number } | { level: number; quality: number })) | null;
  slots: (Omit<Slot, "weapon"> & { weapon: LegacyWeapon | null })[];
  levels: { income: number };
  coins: number;
};

export class State extends BaseState<GameplayValues> {
  data: Progress;
  onRestore?: (view: View) => void;
  captureView?: () => View;

  constructor(readonly rules: Rules, private readonly random = Math.random) {
    super();
    this.data = {
      version: 7, view: { position: [...spawnPosition], yaw: 0, camera: "third-person" },
      nextItemId: 1, ores: [], carriedOre: null, droppedOres: [], openedThrough: 1, speedLevel: 0,
      mines: this.rollMineBatch(), mineRefreshAt: Date.now() + this.rules.mineRefreshMs,
      strengthLevel: 0, forgingLevel: 1,
      smelting: null, blanks: [], forging: null, forged: null, weapons: [],
      slots: Array.from({ length: 30 }, (_, index) => ({ unlocked: index < rules.startingSlots, weapon: null, cash: 0 })),
      incomeLevel: 1, coins: 0,
    };
  }

  upgradePlayer(kind: PlayerUpgradeKind) {
    const levelKey = { income: "incomeLevel", forging: "forgingLevel", strength: "strengthLevel", speed: "speedLevel" } as const;
    const key = levelKey[kind];
    const level = this.data[key];
    const { max, price } = this.rules.upgrades[kind];
    if (level >= max || !this.pay(price(level))) return false;
    this.data[key]++;
    return true;
  }

  accessibleThrough() {
    let through = 0;
    while (through < this.rules.mineCount && this.rules.mineLevel(through + 1) <= this.data.strengthLevel) through++;
    return through;
  }

  meetsGate(stage: number) {
    return Number.isInteger(stage) && stage >= 1 && stage <= this.accessibleThrough();
  }

  openGate(stage: number) {
    if (!this.meetsGate(stage)) return false;
    if (stage === this.data.openedThrough + 1) this.data.openedThrough = stage;
    return stage <= this.data.openedThrough;
  }

  dropCarriedOre(position: number[]) {
    const { carriedOre } = this.data;
    if (!carriedOre) return false;
    this.data.droppedOres.push({ ore: carriedOre, position });
    this.data.carriedOre = null;
    return true;
  }

  pickUpDroppedOre(id: number) {
    if (this.data.carriedOre) return false;
    const index = this.data.droppedOres.findIndex(({ ore }) => ore.id === id);
    if (index < 0) return false;
    this.data.carriedOre = this.data.droppedOres.splice(index, 1)[0].ore;
    return true;
  }

  hitOre(stage: number, index: number, now = Date.now()) {
    const { data } = this;
    if (data.carriedOre || !this.meetsGate(stage)) return;
    const mine = data.mines[stage - 1];
    const spot = mine?.[index];
    if (!spot || !("mutation" in spot)) return;
    const health = Math.max(0, (spot.health ?? this.rules.oreHealth(stage)) - (this.rules.mineLevel(stage) + 1));
    const next = mine.slice();
    if (health > 0) {
      next[index] = { ...spot, health };
    } else {
      next[index] = { refillAt: now + this.rules.mineRefillMs };
      data.carriedOre = { id: data.nextItemId++, stage, mutation: spot.mutation };
    }
    data.mines[stage - 1] = next;
    return health;
  }

  deliverOre() {
    const ore = this.data.carriedOre;
    if (!ore) return;
    this.data.ores.push(ore);
    this.data.carriedOre = null;
    return ore;
  }

  private rollMineBatch(): MineSpot[][] {
    return Array.from({ length: this.rules.mineCount }, () => Array.from({ length: this.rules.mineCapacity }, () => ({
      mutation: pickWeighted(this.rules.oreWeights, this.random),
    })));
  }

  private updateMines(now: number) {
    const { data } = this;
    if (now >= data.mineRefreshAt) {
      data.mines = this.rollMineBatch();
      const cycles = Math.floor((now - data.mineRefreshAt) / this.rules.mineRefreshMs) + 1;
      data.mineRefreshAt += cycles * this.rules.mineRefreshMs;
      return;
    }
    const highestMine = this.accessibleThrough();
    for (let stage = 1; stage <= highestMine; stage++) {
      const spots = data.mines[stage - 1];
      const shouldRefill = (spot: MineSpot) => "refillAt" in spot && now >= spot.refillAt;
      if (spots.some(shouldRefill)) {
        data.mines[stage - 1] = spots.map((spot) => shouldRefill(spot) ? { mutation: 0 } : spot);
      }
    }
  }

  startSmelting(id: number) {
    const { data } = this;
    const ore = data.ores.find((item) => item.id === id);
    if (!ore || data.smelting) return false;
    data.smelting = { ore, pointer: this.random(), direction: 1, result: null };
    data.ores = data.ores.filter((item) => item.id !== id);
    return true;
  }

  lockSmelting() {
    const { data } = this;
    const job = data.smelting;
    if (!job || job.result) return;
    const { min, max } = sizeBands.find((band) => job.pointer < band.end) ?? sizeBands[sizeBands.length - 1];
    job.result = {
      ...job.ore,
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
    data.forging = { blank, forgeUpgradeLevel: data.forgingLevel - 1, forgeStep: 0 };
  }

  hammer(): HammerResult | undefined {
    const { data } = this;
    const work = data.forging;
    if (!work) return;
    const probabilities = forgeProbabilities(work.blank.stage, work.forgeUpgradeLevel, work.forgeStep, work.legacyDifference);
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
    const quality = forgeQuality(work.forgeUpgradeLevel, work.forgeStep, work.legacyOffset);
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
    const sizeIncomeMultiplier = 1 + ((weapon.size ?? 100) - 100) / 400;
    return this.rules.qualityIncome(weapon.quality) * this.rules.mutationIncome[weapon.mutation]
      * sizeIncomeMultiplier * this.rules.weaponIncomeMultiplier(weapon.level)
      * this.rules.playerIncome(this.data.incomeLevel) * this.rules.paidMultiplier;
  }

  tick(dt: number, now = Date.now()) {
    const { data } = this;
    this.updateMines(now);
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
    if (values.version === 1) {
      this.data = new State(this.rules, this.random).data;
    } else {
      if ((values.version !== 2 && values.version !== 3 && values.version !== 4 && values.version !== 5 && values.version !== 6 && values.version !== 7) || !values.view || !Array.isArray(values.ores) ||
          !Array.isArray(values.blanks) || !Array.isArray(values.weapons) ||
          !Array.isArray(values.slots) || values.slots.length !== 30 ||
          (values.version === 2 && !values.levels) ||
          ((values.version === 3 || values.version === 4) && !Array.isArray(values.cleared)) ||
          (values.version >= 4 && (typeof values.mineRefreshAt !== "number" || !Number.isFinite(values.mineRefreshAt) ||
            !Array.isArray(values.mines) ||
            values.mines.some((mine) => !Array.isArray(mine))))) {
        throw new Error("无效的玩法存档。");
      }
      const saved = structuredClone(values);
      if (saved.version === 5 || saved.version === 6 || saved.version === 7) {
        const { cleared: _cleared, ...progress } = saved;
        this.data = {
          ...progress, version: 7, carriedOre: progress.carriedOre ?? null,
          droppedOres: progress.droppedOres ?? [], openedThrough: progress.openedThrough ?? 1, speedLevel: progress.speedLevel ?? 0,
        } as unknown as Progress;
      } else if (saved.version === 4 || saved.version === 3) {
        this.data = this.migrateTrainingSave(saved as unknown as TrainingProgress, saved.version === 4);
      } else {
        this.data = this.migrateMiningSave(saved as unknown as LegacyProgress);
      }
      if (saved.version !== 7 && (this.data.view.position[2] >= 19 || (this.data.view.cartZ ?? 14) > 14)) {
        this.data.view.position = [...spawnPosition];
        delete this.data.view.cartZ;
      }
      if (saved.version === 6) {
        const scale = (value: number, oldSize: number) =>
          0.5 + Math.min(1, Math.max(0, value / oldSize)) * (oreAreaSize - 1);
        for (const drop of this.data.droppedOres) {
          const [x, , z] = drop.position;
          const stage = Math.max(1, Math.min(this.rules.mineCount, 1 + Math.floor((z - firstGateZ) / 16)));
          const oldMineZ = firstGateZ + (stage - 1) * 16 + 1.5;
          drop.position = [mineStartX + safeWidth + scale(x - 4.7, 9.7), 0,
            gateZ(stage) + mineStartOffsetZ + safeWidth + scale(z - oldMineZ, 10)];
        }
      }
      this.data.openedThrough = Math.min(this.data.openedThrough, this.accessibleThrough());
      this.data.speedLevel = Math.min(this.data.speedLevel, this.rules.upgrades.speed.max);
      const { mines } = this.data;
      if (mines.length < this.rules.mineCount) {
        const freshMines = this.rollMineBatch();
        mines.push(...freshMines.slice(mines.length));
      }
      this.data.mines = mines.slice(0, this.rules.mineCount).map(mine =>
        Array.from({ length: this.rules.mineCapacity }, (_, i) => mine[i] ?? { mutation: 0 }));
      if (this.data.forging?.forgeStep === MAX_FORGE_STEP) this.finishForge();
    }
    this.updateMines(Date.now());
    this.onRestore?.(this.data.view);
  }

  private migrateTrainingSave(saved: TrainingProgress, hasMineBatch: boolean): Progress {
    const { trainingLevel, rebirths, forging, ...progress } = saved;
    const eligible = Math.min(20, 1 + Math.floor(trainingLevel / 10), 2 * (rebirths + 1));
    let forgeWork: Forging | null = null;
    if (forging) {
      const { rebirths: startedAt, ...work } = forging;
      forgeWork = { ...work, forgeUpgradeLevel: startedAt };
    }
    return {
      version: 7, view: progress.view, nextItemId: progress.nextItemId, ores: progress.ores, carriedOre: null,
      droppedOres: [], openedThrough: 1, speedLevel: 0,
      mines: hasMineBatch ? progress.mines : this.rollMineBatch(),
      mineRefreshAt: hasMineBatch ? progress.mineRefreshAt : Date.now() + this.rules.mineRefreshMs,
      strengthLevel: this.rules.mineLevel(Math.min(this.rules.mineCount, Math.max(eligible, ...progress.cleared))),
      forgingLevel: rebirths + 1, incomeLevel: progress.incomeLevel, coins: progress.coins,
      smelting: progress.smelting, blanks: progress.blanks, forging: forgeWork, forged: progress.forged,
      weapons: progress.weapons, slots: progress.slots,
    };
  }

  private migrateMiningSave(saved: LegacyProgress): Progress {
    const progress = new State(this.rules, this.random).data;
    const ore = ({ id, mutation }: Omit<Ore, "stage">): Ore => ({ id, mutation, stage: 1 });
    const blank = (item: LegacyBlank): Blank => ({ ...ore(item), size: item.size });
    const weapon = (item: LegacyWeapon): Weapon => ({ ...ore(item), size: item.size, quality: item.quality, level: item.level, broken: item.broken });
    progress.view.camera = saved.view.camera;
    progress.coins = saved.coins;
    progress.incomeLevel = saved.levels.income;
    progress.ores = [saved.carried, saved.hooked].flatMap((item) => item ? [ore(item)] : []);
    progress.blanks = saved.blanks.map(blank);
    progress.weapons = saved.weapons.map(weapon);
    progress.forged = saved.forged && weapon(saved.forged);
    progress.slots = saved.slots.map((slot) => ({ ...slot, weapon: slot.weapon && weapon(slot.weapon) }));
    const job = saved.smelting;
    if (job) progress.smelting = { ...job, direction: job.direction ?? 1, ore: ore(job.ore), result: job.result && blank(job.result) };
    const work = saved.forging;
    if (work) {
      const legacyOffset = "forgeUpgradeLevel" in work ? work.forgeUpgradeLevel : work.level - 1;
      const forgeStep = "forgeStep" in work ? work.forgeStep
        : work.quality <= forgeQuality(0, 0, legacyOffset) ? 0 : Math.min(MAX_FORGE_STEP, work.quality - legacyOffset);
      progress.forging = { blank: blank(work.blank), forgeUpgradeLevel: 0, forgeStep, legacyOffset, legacyDifference: work.blank.luck - (legacyOffset + 1) };
    }
    const items = [...progress.ores, ...progress.blanks, ...progress.weapons, progress.forged,
      progress.smelting?.ore, progress.forging?.blank, ...progress.slots.map((slot) => slot.weapon)];
    progress.nextItemId = Math.max(0, ...items.map((item) => item?.id ?? 0)) + 1;
    return progress;
  }

  getFieldDisplayNames() {
    return {
      view: "角色与相机", nextItemId: "下一道具编号", ores: "背包矿石", carriedOre: "正在搬运的矿石",
      mines: "各关矿区矿石", mineRefreshAt: "整批变异矿石刷新时间",
      strengthLevel: "矿车力量等级", forgingLevel: "锻造等级", speedLevel: "矿车速度等级",
      openedThrough: "已撞开的最远矿石门", droppedOres: "掉落矿石",
      smelting: "熔炉任务", blanks: "剑胚",
      forging: "打造中", "forging.forgeUpgradeLevel": "开锻时已购锻造次数", "forging.forgeStep": "本轮打造进度",
      forged: "待领取武器", weapons: "背包武器",
      slots: "武器槽位", coins: "金币", incomeLevel: "收益倍率等级",
    };
  }
}
