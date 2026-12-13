import { BaseAction, sampleCurveGroupColumn } from "@game-simulator/framework";
import type { BaseActionOptions, CurveValue, MacroActionBlocker } from "@game-simulator/framework";
import { MAX_FORGE_STEP, calculateBaseIncome, calculateForgeProbabilities, calculateMineTripSeconds, calculateMiningSeconds, calculatePlayerUpgradePrice, calculateSlotUnlockPrice, calculateSwordBaseIncome, calculateSwordIncomeBeforeLevel, calculateSwordLevelMultiplier, calculateSwordQualityIncome, calculateSwordUpgradePlan, calculateSwordUpgradePrice, getForgeLimits, getNextPaidMultiplier, getPlayerUpgradeCurves, maxPlayerUpgradeLevel, type PlayerUpgradeKind } from "./Formulas";
import type { ProjectConfig } from "./Main";
import type { ForgeResultState, MiningOreState, SlotState, State, SwordState } from "./State";

type UnlockSlotPayload = { slotId: number };

export class InitializeMiningOresAction extends BaseAction<Record<string, never>, State, ProjectConfig> {
  constructor(options: Omit<BaseActionOptions<Record<string, never>>, "type" | "payload"> = {}) {
    super({ ...options, type: "initializeMiningOres" });
  }

  Apply(): boolean {
    if (this.state.miningRefreshElapsedSeconds >= 0) {
      return false;
    }
    this.state.refreshMiningOres();
    this.state.oreCollectElapsedSeconds = this.config.oreCollectInterval;
    return true;
  }
}

BaseAction.register("initializeMiningOres", (value) => new InitializeMiningOresAction(value));

type RefreshMiningOresPayload = { resetCollectCooldown?: boolean };

export class RefreshMiningOresAction extends BaseAction<RefreshMiningOresPayload, State, ProjectConfig> {
  constructor(
    { resetCollectCooldown, ...options }: Omit<BaseActionOptions<RefreshMiningOresPayload>, "type" | "payload"> & RefreshMiningOresPayload = {},
  ) {
    super({ ...options, type: "refreshMiningOres", payload: resetCollectCooldown ? { resetCollectCooldown } : undefined });
  }

  Apply(): boolean {
    this.state.refreshMiningOres();
    if (this.payload?.resetCollectCooldown) {
      this.state.oreCollectElapsedSeconds = this.config.oreCollectInterval;
    }
    return true;
  }
}

BaseAction.register("refreshMiningOres", (value) =>
  new RefreshMiningOresAction({ ...value, resetCollectCooldown: value.payload?.resetCollectCooldown === true }));

export class UnlockSlotAction extends BaseAction<UnlockSlotPayload, State, ProjectConfig> {
  constructor(slotId: number, options: Omit<BaseActionOptions<UnlockSlotPayload>, "type" | "payload"> = {}) {
    super({ ...options, type: "unlockSlot", payload: { slotId } });
  }

  GetBlocker(): MacroActionBlocker | null {
    const slot = this.state.slots.find((item) => item.id === this.payload?.slotId);
    if (!slot) {
      return { kind: "slotNotFound", reason: "槽位不存在" };
    }
    if (slot.unlocked) {
      return { kind: "slotUnlocked", reason: "已解锁" };
    }
    const price = calculateSlotUnlockPrice(this.config.slotUnlockCurve as CurveValue, slot.id);
    if (this.state.money < price) {
      return { kind: "moneyNotEnough", reason: "金钱不足" };
    }
    return null;
  }

  Apply(): boolean {
    if (this.GetBlocker()) {
      return false;
    }
    const slot = this.state.slots.find((item) => item.id === this.payload?.slotId)!;
    this.state.money -= calculateSlotUnlockPrice(this.config.slotUnlockCurve as CurveValue, slot.id);
    slot.unlocked = true;
    return true;
  }
}

BaseAction.register("unlockSlot", (value) => new UnlockSlotAction(value.payload?.slotId as number, value));

type ForgeSwordPayload = { slotId?: number; finishOnLogout?: boolean };
type ForgeSwordOptions = Omit<BaseActionOptions<ForgeSwordPayload>, "type" | "payload"> & Pick<ForgeSwordPayload, "finishOnLogout">;

function getBestForgeOre(ores: readonly MiningOreState[]): MiningOreState | undefined {
  return ores.reduce<MiningOreState | undefined>((best, ore) =>
    !best || ore.mutationId > best.mutationId || (ore.mutationId === best.mutationId && ore.id < best.id)
      ? ore : best, undefined);
}

/** 按目标进度预估置换收益；当前无矿时按普通矿石预估。 */
export function isSwordReplacementRecommended(config: ProjectConfig, state: State, slot: SlotState, targetStep = state.forgeTargetOffset): boolean {
  if (!slot.unlocked || slot.swordId === null) {
    return slot.unlocked;
  }
  const equipped = state.swords.find((sword) => sword.id === slot.swordId);
  if (!equipped) {
    return false;
  }
  const ore = getBestForgeOre(state.availableOres());
  const limits = getForgeLimits(config, state.playerUpgradeLevels.forging);
  const targetQuality = Math.min(limits.cap, limits.start + targetStep);
  const mutationId = ore?.mutationId ?? 1;
  return calculateSwordBaseIncome(config, { quality: targetQuality, mutationId, sizePercent: config.smeltingSizePercent })
    > calculateSwordBaseIncome(config, equipped);
}

export class ForgeSwordAction extends BaseAction<ForgeSwordPayload, State, ProjectConfig> {
  constructor(
    { finishOnLogout, ...options }: ForgeSwordOptions = {},
    slotId?: number,
    type = slotId === undefined ? "forgeSword" : "replaceSword",
  ) {
    const payload = finishOnLogout ? { slotId, finishOnLogout } : { slotId };
    super({
      ...options,
      type,
      payload: slotId === undefined ? undefined : payload,
    });
  }

  private getTargetStep(): number {
    const slotId = this.payload?.slotId;
    if (slotId === undefined) {
      return 2;
    }
    return this.state.pendingReplacements.find((request) => request.slotId === slotId)?.targetOffset
      ?? this.state.forgeTargetOffset;
  }

  GetBlocker(): MacroActionBlocker | null {
    if (this.payload?.slotId !== undefined) {
      const slot = this.state.slots.find((item) => item.id === this.payload!.slotId);
      if (!slot) {
        return { kind: "slotNotFound", reason: "槽位不存在" };
      }
      if (!slot.unlocked) {
        return { kind: "slotLocked", reason: "槽位尚未解锁" };
      }
      const targetStep = this.getTargetStep();
      if (!Number.isInteger(targetStep) || targetStep < 0 || targetStep > MAX_FORGE_STEP) {
        return { kind: "invalidForgeTarget", reason: `置换目标须为 +0～+${MAX_FORGE_STEP}` };
      }
    }
    const cooldown = this.payload?.finishOnLogout ? 0 : this.config.oreCollectInterval;
    if (this.state.oreCollectElapsedSeconds < cooldown) {
      return { kind: "collectCooldown", reason: "尚未到取矿时间" };
    }
    const ore = getBestForgeOre(this.state.availableOres());
    if (!ore) {
      return { kind: "oreNotFound", reason: "没有可获取的矿石" };
    }
    const stage = ore.stage ?? 1;
    const strength = this.state.playerUpgradeLevels.strength;
    const tripSeconds = calculateMineTripSeconds(this.config, stage, strength);
    const miningSeconds = calculateMiningSeconds(this.config, stage, strength);
    if (this.state.oreCollectElapsedSeconds < cooldown + tripSeconds + miningSeconds) {
      return { kind: "mining", reason: "尚未完成采矿往返" };
    }
    return null;
  }

  protected getPlacementSlot(sword: SwordState): SlotState | undefined {
    const slot = this.state.slots.find((item) => item.id === this.payload?.slotId);
    if (!slot) {
      return undefined;
    }
    const equipped = this.state.swords.find((item) => item.id === slot.swordId);
    if (!equipped || calculateSwordBaseIncome(this.config, sword) > calculateSwordBaseIncome(this.config, equipped)) {
      return slot;
    }
    return undefined;
  }

  Apply(): boolean {
    if (this.GetBlocker()) {
      return false;
    }
    const ore = getBestForgeOre(this.state.availableOres())!;
    const sizePercent = this.config.smeltingSizePercent ?? 100;
    const materialLuck = ore.stage ?? 1;
    const forgingLevel = this.state.playerUpgradeLevels.forging;
    const { base, start, cap } = getForgeLimits(this.config, forgingLevel);
    const targetQuality = Math.min(cap, start + this.getTargetStep());
    let quality = start;
    let hammerCount = 0;
    let outcome: ForgeResultState["outcome"] = "targetReached";
    while (quality < targetQuality) {
      const { success, unchanged, destroy } = calculateForgeProbabilities(this.config, materialLuck, forgingLevel, quality, base);
      const roll = this.rng.randomFloat01() * 100;
      hammerCount += 1;
      if (roll < success) {
        quality += 1;
      } else if (roll < success + unchanged) {
        continue;
      } else {
        outcome = roll < success + unchanged + destroy ? "destroyed" : "broken";
        break;
      }
    }

    ore.refillAt = this.state.miningRefreshElapsedSeconds + this.config.mineRefillSeconds;
    this.state.oreCollectElapsedSeconds = 0;
    let swordId: number | null = null;
    let slotId: number | null = null;
    if (outcome !== "destroyed") {
      const sword: SwordState = {
        id: this.state.swords.reduce((max, item) => Math.max(max, item.id), 0) + 1,
        mutationId: ore.mutationId,
        sizePercent,
        luck: materialLuck,
        playerLuck: forgingLevel,
        quality,
        level: 1,
      };
      const target = this.getPlacementSlot(sword);
      if (target) {
        const replacedSwordId = target.swordId;
        target.swordId = sword.id;
        slotId = target.id;
        if (replacedSwordId !== null) {
          this.state.swords = this.state.swords.filter((item) => item.id !== replacedSwordId);
        }
      }
      this.state.swords.push(sword);
      swordId = sword.id;
    }
    this.state.currentSwordId = swordId;
    this.state.lastForgeResult = {
      oreId: ore.id, mutationId: ore.mutationId, sizePercent, materialLuck, playerLuck: forgingLevel, quality,
      forgeStep: quality - base, hammerCount, outcome, swordId, slotId,
    };
    return true;
  }

}

BaseAction.register("forgeSword", (value) => new ForgeSwordAction(value));

export class ReplaceSwordAction extends ForgeSwordAction {
  constructor(slotId: number, options: ForgeSwordOptions = {}, type = "replaceSword") {
    super(options, slotId, type);
  }

  Apply(): boolean {
    if (!super.Apply()) {
      return false;
    }
    const placedSlotId = this.state.lastForgeResult?.slotId;
    if (placedSlotId != null) {
      this.state.pendingReplacements = this.state.pendingReplacements.filter((request) => request.slotId !== placedSlotId);
    }
    return true;
  }
}

BaseAction.register("replaceSword", (value) => new ReplaceSwordAction(value.payload?.slotId as number, value));

export class ReplaceQueuedSwordAction extends ReplaceSwordAction {
  constructor(forgeSlotId: number, options: ForgeSwordOptions = {}) {
    super(forgeSlotId, options, "replaceQueuedSword");
  }

  protected getPlacementSlot(sword: SwordState): SlotState | undefined {
    let weakestSlot: SlotState | undefined;
    let weakestIncome = Infinity;
    for (const request of this.state.pendingReplacements) {
      const slot = this.state.slots.find((item) => item.id === request.slotId);
      if (!slot?.unlocked) {
        continue;
      }
      const equipped = this.state.swords.find((item) => item.id === slot.swordId);
      if (!equipped) {
        return slot;
      }
      const income = calculateSwordBaseIncome(this.config, equipped);
      if (income < weakestIncome) {
        weakestSlot = slot;
        weakestIncome = income;
      }
    }
    return weakestSlot && calculateSwordBaseIncome(this.config, sword) > weakestIncome
      ? weakestSlot : undefined;
  }
}

BaseAction.register("replaceQueuedSword", (value) => new ReplaceQueuedSwordAction(value.payload?.slotId as number, {
  ...value, finishOnLogout: value.payload?.finishOnLogout === true,
}));

type SetForgeTargetPayload = { offset: number };

export class SetForgeTargetAction extends BaseAction<SetForgeTargetPayload, State, ProjectConfig> {
  constructor(offset: number, options: Omit<BaseActionOptions<SetForgeTargetPayload>, "type" | "payload"> = {}) {
    super({ ...options, type: "setForgeTarget", payload: { offset } });
  }

  GetBlocker(): MacroActionBlocker | null {
    const offset = this.payload?.offset;
    if (offset === undefined || !Number.isInteger(offset) || offset < 0 || offset > MAX_FORGE_STEP) {
      return { kind: "invalidForgeTarget", reason: `置换目标须为 +0～+${MAX_FORGE_STEP}` };
    }
    if (this.state.forgeTargetOffset === offset) {
      return { kind: "forgeTargetSelected", reason: "已选中该目标" };
    }
    return null;
  }

  Apply(): boolean {
    if (this.GetBlocker()) {
      return false;
    }
    this.state.forgeTargetOffset = this.payload!.offset;
    return true;
  }
}

BaseAction.register("setForgeTarget", (value) => new SetForgeTargetAction(value.payload?.offset as number, value));

type QueueSwordReplacementPayload = { slotId: number; targetOffset?: number };

export class QueueSwordReplacementAction extends BaseAction<QueueSwordReplacementPayload, State, ProjectConfig> {
  constructor(slotId: number, targetOffset: number | undefined, options: Omit<BaseActionOptions<QueueSwordReplacementPayload>, "type" | "payload"> = {}) {
    super({ ...options, type: "queueSwordReplacement", payload: targetOffset === undefined ? { slotId } : { slotId, targetOffset } });
  }

  GetBlocker(): MacroActionBlocker | null {
    const slot = this.state.slots.find((item) => item.id === this.payload?.slotId);
    if (!slot) {
      return { kind: "slotNotFound", reason: "槽位不存在" };
    }
    if (!slot.unlocked) {
      return { kind: "slotLocked", reason: "槽位尚未解锁" };
    }
    if (this.state.pendingReplacements.some((request) => request.slotId === slot.id)) {
      return { kind: "replacementQueued", reason: "该槽位已加入置换队列" };
    }
    const targetOffset = this.payload?.targetOffset ?? this.state.forgeTargetOffset;
    if (!Number.isInteger(targetOffset) || targetOffset < 0 || targetOffset > MAX_FORGE_STEP) {
      return { kind: "invalidForgeTarget", reason: `置换目标须为 +0～+${MAX_FORGE_STEP}` };
    }
    if (!isSwordReplacementRecommended(this.config, this.state, slot, targetOffset)) {
      return { kind: "swordBaseIncomeNotHigher", reason: "目标进度的预估基础收益未超过当前武器" };
    }
    return null;
  }

  Apply(): boolean {
    if (this.GetBlocker()) {
      return false;
    }
    const { slotId, targetOffset = this.state.forgeTargetOffset } = this.payload!;
    this.state.pendingReplacements.push({ slotId, targetOffset });
    return true;
  }
}

BaseAction.register("queueSwordReplacement", (value) =>
  new QueueSwordReplacementAction(value.payload?.slotId as number, value.payload?.targetOffset as number | undefined, value));

type PlaceSwordPayload = { swordId: number; slotId: number };

export class PlaceSwordAction extends BaseAction<PlaceSwordPayload, State, ProjectConfig> {
  constructor(swordId: number, slotId: number, options: Omit<BaseActionOptions<PlaceSwordPayload>, "type" | "payload"> = {}) {
    super({ ...options, type: "placeSword", payload: { swordId, slotId } });
  }

  GetBlocker(): MacroActionBlocker | null {
    if (!this.state.swords.some((sword) => sword.id === this.payload?.swordId)) {
      return { kind: "swordNotFound", reason: "没有当前武器，请先打造" };
    }
    if (this.state.slots.some((slot) => slot.swordId === this.payload?.swordId)) {
      return { kind: "swordAlreadyPlaced", reason: "该武器已放入槽位" };
    }
    const slot = this.state.slots.find((item) => item.id === this.payload?.slotId);
    if (!slot) {
      return { kind: "slotNotFound", reason: "请先选择槽位" };
    }
    if (!slot.unlocked) {
      return { kind: "slotLocked", reason: "槽位尚未解锁" };
    }
    return null;
  }

  Apply(): boolean {
    if (this.GetBlocker()) {
      return false;
    }
    const { swordId, slotId } = this.payload!;
    const slot = this.state.slots.find((item) => item.id === slotId)!;
    const replacedSwordId = slot.swordId;
    slot.swordId = swordId;
    if (replacedSwordId !== null) {
      this.state.swords = this.state.swords.filter((sword) => sword.id !== replacedSwordId);
    }
    this.state.currentSwordId = swordId;
    if (this.state.lastForgeResult?.swordId === swordId) {
      this.state.lastForgeResult.slotId = slotId;
    }
    return true;
  }
}

BaseAction.register("placeSword", (value) =>
  new PlaceSwordAction(value.payload?.swordId as number, value.payload?.slotId as number, value));

type UpgradeSwordPayload = { slotId: number; targetLevel?: number };

export class UpgradeSwordAction extends BaseAction<UpgradeSwordPayload, State, ProjectConfig> {
  constructor(
    slotId: number,
    options: Omit<BaseActionOptions<UpgradeSwordPayload>, "type" | "payload"> = {},
    private readonly upgradeMax = false,
    targetLevel?: number,
  ) {
    super({ ...options, type: upgradeMax ? "upgradeSwordMax" : "upgradeSword", payload: targetLevel === undefined ? { slotId } : { slotId, targetLevel } });
  }

  GetBlocker(): MacroActionBlocker | null {
    const slot = this.state.slots.find((item) => item.id === this.payload?.slotId);
    if (!slot) {
      return { kind: "slotNotFound", reason: "请先选择槽位" };
    }
    if (!slot.unlocked) {
      return { kind: "slotLocked", reason: "槽位尚未解锁" };
    }
    const sword = this.state.swords.find((item) => item.id === slot.swordId);
    if (!sword) {
      return { kind: "swordNotPlaced", reason: "只能升级槽位内的武器" };
    }
    const input = this.config.swordUpgradeCurves.input;
    if (!Number.isInteger(sword.level) || sword.level < (input.min ?? 1)) {
      return { kind: "invalidSwordLevel", reason: "武器等级不在升级曲线范围内" };
    }
    if (sword.level + 1 > Math.min(input.max ?? Infinity, this.payload?.targetLevel ?? Infinity)) {
      return { kind: "swordMaxLevel", reason: "武器已满级" };
    }
    const qualityIncome = calculateSwordQualityIncome(this.config, sword.quality);
    const price = calculateSwordUpgradePrice(this.config.swordUpgradeCurves, sword.level, qualityIncome);
    if (this.state.money < price) {
      return { kind: "moneyNotEnough", reason: "金钱不足" };
    }
    return null;
  }

  Apply(): boolean {
    if (this.GetBlocker()) {
      return false;
    }
    const slot = this.state.slots.find((item) => item.id === this.payload?.slotId)!;
    const sword = this.state.swords.find((item) => item.id === slot.swordId)!;
    const qualityIncome = calculateSwordQualityIncome(this.config, sword.quality);
    const targetLevel = this.upgradeMax ? this.payload?.targetLevel : sword.level + 1;
    const plan = calculateSwordUpgradePlan(this.config.swordUpgradeCurves, sword.level, this.state.money, qualityIncome, targetLevel);
    this.state.money -= plan.cost;
    sword.level += plan.levels;
    return true;
  }
}

BaseAction.register("upgradeSword", (value) => new UpgradeSwordAction(value.payload?.slotId as number, value));

export class UpgradeSwordMaxAction extends UpgradeSwordAction {
  constructor(slotId: number, options: Omit<BaseActionOptions<UpgradeSwordPayload>, "type" | "payload"> = {}, targetLevel?: number) {
    super(slotId, options, true, targetLevel);
  }
}

BaseAction.register("upgradeSwordMax", (value) =>
  new UpgradeSwordMaxAction(value.payload?.slotId as number, value, value.payload?.targetLevel as number | undefined));

type SwordUpgradeCandidate = { slotId: number; sword: SwordState; qualityIncome: number; incomeBeforeLevel: number };

type UpgradeAllSwordsPayload = { balanced?: boolean; limit?: 5 | 10 };

export class UpgradeAllSwordsAction extends BaseAction<UpgradeAllSwordsPayload, State, ProjectConfig> {
  constructor(options: Omit<BaseActionOptions<UpgradeAllSwordsPayload>, "type"> = {}) {
    super({ ...options, type: "upgradeAllSwords" });
  }

  private getCandidates(): SwordUpgradeCandidate[] {
    return this.state.slots.flatMap((slot) => {
      if (!slot.unlocked || slot.swordId === null) {
        return [];
      }
      if (this.payload?.balanced && (
        this.state.pendingReplacements.some((request) => request.slotId === slot.id)
        || isSwordReplacementRecommended(this.config, this.state, slot)
      )) {
        return [];
      }
      const sword = this.state.swords.find((item) => item.id === slot.swordId);
      return sword ? [{
        slotId: slot.id,
        sword,
        qualityIncome: calculateSwordQualityIncome(this.config, sword.quality),
        incomeBeforeLevel: calculateSwordIncomeBeforeLevel(this.config, sword, this.state),
      }] : [];
    });
  }

  private getNextUpgrade(candidates: readonly SwordUpgradeCandidate[]): { candidate: SwordUpgradeCandidate; price: number; payback: number } | undefined {
    const curves = this.config.swordUpgradeCurves;
    const { min = 1, max = Infinity } = curves.input;
    let best: { candidate: SwordUpgradeCandidate; price: number; payback: number } | undefined;
    for (const candidate of candidates) {
      const { sword, qualityIncome, incomeBeforeLevel, slotId } = candidate;
      if (!Number.isInteger(sword.level) || sword.level < min || sword.level + 1 > max) {
        continue;
      }
      const price = calculateSwordUpgradePrice(curves, sword.level, qualityIncome);
      if (price > this.state.money) {
        continue;
      }
      const gain = incomeBeforeLevel * (calculateSwordLevelMultiplier(curves, sword.level + 1) - calculateSwordLevelMultiplier(curves, sword.level));
      const payback = gain > 0 ? price / gain : Infinity;
      if (best && this.payload?.balanced && sword.level !== best.candidate.sword.level) {
        if (sword.level < best.candidate.sword.level) best = { candidate, price, payback };
        continue;
      }
      if (!best || payback < best.payback || (payback === best.payback && slotId < best.candidate.slotId)) {
        best = { candidate, price, payback };
      }
    }
    return best;
  }

  GetBlocker(): MacroActionBlocker | null {
    return this.getNextUpgrade(this.getCandidates()) ? null : { kind: "noAffordableSwordUpgrade", reason: "没有可负担的武器升级" };
  }

  Apply(): boolean {
    const candidates = this.getCandidates();
    let upgrade = this.getNextUpgrade(candidates);
    if (!upgrade) {
      return false;
    }
    const limit = this.payload?.balanced ? (this.payload.limit ?? 5) : Infinity;
    for (let levels = 1; ; levels++) {
      this.state.money -= upgrade.price;
      upgrade.candidate.sword.level += 1;
      if (levels >= limit) break;
      upgrade = this.getNextUpgrade(candidates);
      if (!upgrade) break;
    }
    return true;
  }
}

BaseAction.register("upgradeAllSwords", (value) => new UpgradeAllSwordsAction({
  ...value, payload: { balanced: value.payload?.balanced === true, limit: value.payload?.limit === 10 ? 10 : 5 },
}));

type UpgradePlayerPayload = { kind: PlayerUpgradeKind };

export class UpgradePlayerAction extends BaseAction<UpgradePlayerPayload, State, ProjectConfig> {
  constructor(kind: PlayerUpgradeKind, options: Omit<BaseActionOptions<UpgradePlayerPayload>, "type" | "payload"> = {}) {
    super({ ...options, type: "upgradePlayer", payload: { kind } });
  }

  GetBlocker(): MacroActionBlocker | null {
    const kind = this.payload?.kind;
    if (kind !== "income" && kind !== "forging" && kind !== "strength") {
      return { kind: "upgradeNotFound", reason: "升级项不存在" };
    }
    const level = this.state.playerUpgradeLevels[kind];
    const curves = getPlayerUpgradeCurves(this.config, kind);
    if (!Number.isInteger(level) || level < (curves.input.min ?? 1) || level > (curves.input.max ?? Infinity)) {
      return { kind: "invalidUpgradeLevel", reason: "玩家升级等级不在曲线范围内" };
    }
    if (level >= maxPlayerUpgradeLevel(this.config, kind)) {
      return { kind: "playerUpgradeMaxLevel", reason: "已满级" };
    }
    if (this.state.money < calculatePlayerUpgradePrice(this.config, level, kind)) {
      return { kind: "moneyNotEnough", reason: "金钱不足" };
    }
    return null;
  }

  Apply(): boolean {
    if (this.GetBlocker()) {
      return false;
    }
    const kind = this.payload!.kind;
    const level = this.state.playerUpgradeLevels[kind];
    this.state.money -= calculatePlayerUpgradePrice(this.config, level, kind);
    this.state.playerUpgradeLevels[kind] += 1;
    return true;
  }
}

BaseAction.register("upgradePlayer", (value) => new UpgradePlayerAction(value.payload?.kind as PlayerUpgradeKind, value));

// 兼容旧宏中的手动选矿记录，采矿区现由矿车力量决定。
type SelectMinePayload = { mine: number | null };

export class SelectMineAction extends BaseAction<SelectMinePayload, State, ProjectConfig> {
  constructor(mine: number | null, options: Omit<BaseActionOptions<SelectMinePayload>, "type" | "payload"> = {}) {
    super({ ...options, type: "selectMine", payload: { mine } });
  }

  GetBlocker(): MacroActionBlocker | null {
    const mine = this.payload!.mine;
    return mine === null || (Number.isInteger(mine) && mine >= 1 && mine <= this.state.highestMine())
      ? null : { kind: "mineLocked", reason: "矿区未开放" };
  }

  Apply(): boolean {
    if (this.GetBlocker()) return false;
    return true;
  }
}

BaseAction.register("selectMine", (value) => new SelectMineAction(value.payload!.mine as number | null, value));

type OfflineIncomePayload = { offlineSeconds: number };

export class ClaimOfflineIncomeAction extends BaseAction<OfflineIncomePayload, State, ProjectConfig> {
  constructor(offlineSeconds: number, options: Omit<BaseActionOptions<OfflineIncomePayload>, "type" | "payload"> = {}) {
    super({ ...options, type: "claimOfflineIncome", payload: { offlineSeconds } });
  }

  GetBlocker(): MacroActionBlocker | null {
    const seconds = this.payload?.offlineSeconds;
    return seconds === undefined || !Number.isInteger(seconds) || seconds <= 0
      ? { kind: "invalidOfflineDuration", reason: "没有有效离线时长" } : null;
  }

  Apply(): boolean {
    if (this.GetBlocker()) {
      return false;
    }
    this.state.money += calculateBaseIncome(
      this.config, this.state.slots, this.state.swords, this.state.playerUpgradeLevels.income, this.state.paidMultiplierTier,
    ) * this.payload!.offlineSeconds;
    return true;
  }
}

BaseAction.register("claimOfflineIncome", (value) =>
  new ClaimOfflineIncomeAction(value.payload?.offlineSeconds as number, value));

type DailyDiamondsPayload = { day: number };

export class ClaimDailyDiamondsAction extends BaseAction<DailyDiamondsPayload, State, ProjectConfig> {
  constructor(day: number, options: Omit<BaseActionOptions<DailyDiamondsPayload>, "type" | "payload"> = {}) {
    super({ ...options, type: "claimDailyDiamonds", payload: { day } });
  }

  GetBlocker(): MacroActionBlocker | null {
    const day = this.payload?.day;
    if (day === undefined || !Number.isInteger(day) || day < 1) {
      return { kind: "invalidRewardDay", reason: "钻石奖励日须为正整数" };
    }
    return day <= this.state.lastDiamondRewardDay
      ? { kind: "dailyDiamondsClaimed", reason: "当日钻石已赠送" } : null;
  }

  Apply(): boolean {
    if (this.GetBlocker()) {
      return false;
    }
    this.state.diamonds += this.config.dailyDiamondReward;
    this.state.lastDiamondRewardDay = this.payload!.day;
    return true;
  }
}

BaseAction.register("claimDailyDiamonds", (value) => new ClaimDailyDiamondsAction(value.payload?.day as number, value));

export class BuyPaidMultiplierAction extends BaseAction<Record<string, never>, State, ProjectConfig> {
  constructor(options: Omit<BaseActionOptions<Record<string, never>>, "type" | "payload"> = {}) {
    super({ ...options, type: "buyPaidMultiplier" });
  }

  GetBlocker(): MacroActionBlocker | null {
    const tier = this.state.paidMultiplierTier;
    const input = this.config.paidMultiplierCurves.input;
    if (!Number.isInteger(tier) || tier < input.min! || tier > input.max!) {
      return { kind: "invalidPaidMultiplierTier", reason: "付费倍率档位超出配置范围" };
    }
    const next = getNextPaidMultiplier(this.config, tier);
    if (!next) {
      return { kind: "paidMultiplierMaxTier", reason: "付费倍率已满档" };
    }
    return this.state.diamonds < next.price
      ? { kind: "diamondsNotEnough", reason: "钻石不足" } : null;
  }

  Apply(): boolean {
    if (this.GetBlocker()) {
      return false;
    }
    const next = getNextPaidMultiplier(this.config, this.state.paidMultiplierTier)!;
    this.state.diamonds -= next.price;
    this.state.paidMultiplierTier = next.tier;
    return true;
  }
}

BaseAction.register("buyPaidMultiplier", (value) => new BuyPaidMultiplierAction(value));

type AutoBuyPaidMultiplierPayload = { enabled: boolean };

export class SetAutoBuyPaidMultiplierAction extends BaseAction<AutoBuyPaidMultiplierPayload, State, ProjectConfig> {
  constructor(enabled: boolean, options: Omit<BaseActionOptions<AutoBuyPaidMultiplierPayload>, "type" | "payload"> = {}) {
    super({ ...options, type: "setAutoBuyPaidMultiplier", payload: { enabled } });
  }

  GetBlocker(): MacroActionBlocker | null {
    return typeof this.payload?.enabled !== "boolean" || this.payload.enabled === this.state.autoBuyPaidMultiplier
      ? { kind: "autoBuyUnchanged", reason: "自动购买状态未改变" } : null;
  }

  Apply(): boolean {
    if (this.GetBlocker()) {
      return false;
    }
    this.state.autoBuyPaidMultiplier = this.payload!.enabled;
    return true;
  }
}

BaseAction.register("setAutoBuyPaidMultiplier", (value) =>
  new SetAutoBuyPaidMultiplierAction(value.payload?.enabled as boolean, value));

type AutoUnlockSlotsPayload = { enabled: boolean };

export class SetAutoUnlockSlotsAction extends BaseAction<AutoUnlockSlotsPayload, State, ProjectConfig> {
  constructor(enabled: boolean, options: Omit<BaseActionOptions<AutoUnlockSlotsPayload>, "type" | "payload"> = {}) {
    super({ ...options, type: "setAutoUnlockSlots", payload: { enabled } });
  }

  GetBlocker(): MacroActionBlocker | null {
    return typeof this.payload?.enabled !== "boolean" || this.payload.enabled === this.state.autoUnlockSlots
      ? { kind: "autoUnlockUnchanged", reason: "自动解锁状态未改变" } : null;
  }

  Apply(): boolean {
    if (this.GetBlocker()) {
      return false;
    }
    this.state.autoUnlockSlots = this.payload!.enabled;
    return true;
  }
}

BaseAction.register("setAutoUnlockSlots", (value) =>
  new SetAutoUnlockSlotsAction(value.payload?.enabled as boolean, value));

// Keep old timeline entries readable after retiring training and rebirth.
class RetiredUpgradeAction extends BaseAction<Record<string, never>, State, ProjectConfig> {
  GetBlocker(): MacroActionBlocker {
    return { kind: "upgradeRetired", reason: "该升级已停用" };
  }

  Apply(): boolean {
    return false;
  }
}

BaseAction.register("upgradeBarbell", (value) => new RetiredUpgradeAction({ ...value, payload: undefined }));
BaseAction.register("rebirth", (value) => new RetiredUpgradeAction({ ...value, payload: undefined }));
