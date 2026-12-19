import { BaseAction, sampleCurveGroupColumn } from "@game-simulator/framework";
import type { BaseActionOptions, CurveValue, MacroActionBlocker } from "@game-simulator/framework";
import { calculateBaseIncome, expectedForge, calculatePlayerUpgradePrice, calculateSlotUnlockPrice, calculateSwordBaseIncome, calculateSwordIncomeBeforeLevel, calculateSwordLevelMultiplier, calculateSwordQualityIncome, calculateSwordUpgradePlan, calculateSwordUpgradePrice, getNextPaidMultiplier, getPlayerUpgradeCurves, maxPlayerUpgradeLevel, type PlayerUpgradeKind } from "./Formulas";
import type { ProjectConfig } from "./Main";
import type { MiningOreState, SlotState, State, SwordState } from "./State";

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
    this.state.oreCollectCooldownSeconds = 0;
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
      this.state.oreCollectCooldownSeconds = 0;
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
    this.state.invalidateIncome();
    return true;
  }
}

BaseAction.register("unlockSlot", (value) => new UnlockSlotAction(value.payload?.slotId as number, value));

type ForgeSwordPayload = { slotId?: number };
type ForgeSwordOptions = Omit<BaseActionOptions<ForgeSwordPayload>, "type" | "payload">;

function getBestForgeOre(ores: readonly MiningOreState[]): MiningOreState | undefined {
  return ores.reduce<MiningOreState | undefined>((best, ore) =>
    !best || ore.mutationId > best.mutationId || (ore.mutationId === best.mutationId && ore.id < best.id)
      ? ore : best, undefined);
}

/** 按矿区期望预估置换收益；当前无矿时按普通矿石预估。 */
export function isSwordReplacementRecommended(config: ProjectConfig, state: State, slot: SlotState): boolean {
  if (!slot.unlocked || slot.swordId === null) {
    return slot.unlocked;
  }
  const equipped = state.swords.find((sword) => sword.id === slot.swordId);
  if (!equipped) {
    return false;
  }
  return replacementBaseIncome(config, state) > calculateSwordBaseIncome(config, equipped);
}

/** 同一时刻所有槽位共用同一把预期置换武器。 */
export function replacementBaseIncome(config: ProjectConfig, state: State): number {
  const ore = getBestForgeOre(state.availableOres());
  const { quality: targetQuality } = expectedForge(config, ore?.stage ?? state.highestMine(), state.playerUpgradeLevels.forging);
  const mutationId = ore?.mutationId ?? 1;
  return calculateSwordBaseIncome(config, { quality: targetQuality, mutationId, sizePercent: config.smeltingSizePercent });
}

export class ForgeSwordAction extends BaseAction<ForgeSwordPayload, State, ProjectConfig> {
  constructor(
    options: ForgeSwordOptions = {},
    slotId?: number,
    type = slotId === undefined ? "forgeSword" : "replaceSword",
  ) {
    super({
      ...options,
      type,
      payload: slotId === undefined ? undefined : { slotId },
    });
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
    }
    if (this.state.oreCollectCooldownSeconds > 0) {
      return { kind: "collectCooldown", reason: "尚未到取矿时间" };
    }
    if (this.state.availableOres().length === 0) {
      return { kind: "oreNotFound", reason: "没有可获取的矿石" };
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
    const { quality, forgeStep } = expectedForge(this.config, materialLuck, forgingLevel);
    this.state.scheduleRefill(ore, this.config.mineRefillSeconds);
    this.state.oreCollectCooldownSeconds = this.config.oreCollectInterval;
    let slotId: number | null = null;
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
    this.state.invalidateIncome();
    const swordId = sword.id;
    this.state.currentSwordId = swordId;
    this.state.lastForgeResult = {
      oreId: ore.id, mutationId: ore.mutationId, sizePercent, materialLuck, playerLuck: forgingLevel, quality,
      forgeStep, hammerCount: 0, outcome: "targetReached", swordId, slotId,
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

BaseAction.register("replaceQueuedSword", (value) => new ReplaceQueuedSwordAction(value.payload?.slotId as number, value));

type QueueSwordReplacementPayload = { slotId: number };

export class QueueSwordReplacementAction extends BaseAction<QueueSwordReplacementPayload, State, ProjectConfig> {
  constructor(slotId: number, options: Omit<BaseActionOptions<QueueSwordReplacementPayload>, "type" | "payload"> = {}) {
    super({ ...options, type: "queueSwordReplacement", payload: { slotId } });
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
    if (!isSwordReplacementRecommended(this.config, this.state, slot)) {
      return { kind: "swordBaseIncomeNotHigher", reason: "矿区期望的预估基础收益未超过当前武器" };
    }
    return null;
  }

  Apply(): boolean {
    if (this.GetBlocker()) {
      return false;
    }
    const { slotId } = this.payload!;
    this.state.pendingReplacements.push({ slotId });
    return true;
  }
}

BaseAction.register("queueSwordReplacement", (value) =>
  new QueueSwordReplacementAction(value.payload?.slotId as number, value));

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
    this.state.invalidateIncome();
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
    this.state.invalidateIncome();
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

type SwordUpgradeCandidate = {
  slotId: number;
  sword: SwordState;
  level: number;
  qualityIncome: number;
  incomeBeforeLevel: number;
  price?: number;
  payback?: number;
};

export type BalancedUpgradeLimit = 10 | 100 | "MAX";
// 旧记录仍需按每次 5 级回放。
type UpgradeAllSwordsPayload = { balanced?: boolean; limit?: 5 | BalancedUpgradeLimit };

export class UpgradeAllSwordsAction extends BaseAction<UpgradeAllSwordsPayload, State, ProjectConfig> {
  constructor(options: Omit<BaseActionOptions<UpgradeAllSwordsPayload>, "type"> = {}) {
    super({ ...options, type: "upgradeAllSwords" });
  }

  private static getCandidates(config: ProjectConfig, state: State, balanced: boolean): SwordUpgradeCandidate[] {
    return state.slots.flatMap((slot) => {
      if (!slot.unlocked || slot.swordId === null) {
        return [];
      }
      if (balanced && (
        state.pendingReplacements.some((request) => request.slotId === slot.id)
        || isSwordReplacementRecommended(config, state, slot)
      )) {
        return [];
      }
      const sword = state.swords.find((item) => item.id === slot.swordId);
      return sword ? [{
        slotId: slot.id,
        sword,
        level: sword.level,
        qualityIncome: calculateSwordQualityIncome(config, sword.quality),
        incomeBeforeLevel: calculateSwordIncomeBeforeLevel(config, sword, state),
      }] : [];
    });
  }

  private static getNextUpgrade(curves: ProjectConfig["swordUpgradeCurves"], candidates: readonly SwordUpgradeCandidate[], money: number, balanced: boolean) {
    const { min = 1, max = Infinity } = curves.input;
    let best: { candidate: SwordUpgradeCandidate; price: number; payback: number } | undefined;
    for (const candidate of candidates) {
      const { level, qualityIncome, incomeBeforeLevel, slotId } = candidate;
      if (!Number.isInteger(level) || level < min || level + 1 > max) {
        continue;
      }
      if (balanced && best && level > best.candidate.level) continue;
      // 同一轮规划只有刚升级的剑需要重新采样曲线。
      const price = candidate.price ??= calculateSwordUpgradePrice(curves, level, qualityIncome);
      if (price > money) {
        continue;
      }
      if (candidate.payback === undefined) {
        const gain = incomeBeforeLevel * (calculateSwordLevelMultiplier(curves, level + 1) - calculateSwordLevelMultiplier(curves, level));
        candidate.payback = gain > 0 ? price / gain : Infinity;
      }
      const payback = candidate.payback;
      if (!best || (balanced && level < best.candidate.level) || payback < best.payback || (payback === best.payback && slotId < best.candidate.slotId)) {
        best = { candidate, price, payback };
      }
    }
    return best;
  }

  // 预览与执行逐级使用同一份规则，仅在 Apply 中写回武器和余额。
  static plan(config: ProjectConfig, state: State, payload: UpgradeAllSwordsPayload = {}) {
    const balanced = payload.balanced === true;
    const limit = !balanced || payload.limit === "MAX" ? Infinity : payload.limit ?? 5;
    const candidates = this.getCandidates(config, state, balanced);
    let money = state.money;
    let levels = 0;
    while (levels < limit) {
      const upgrade = this.getNextUpgrade(config.swordUpgradeCurves, candidates, money, balanced);
      if (!upgrade) break;
      money -= upgrade.price;
      upgrade.candidate.level++;
      upgrade.candidate.price = undefined;
      upgrade.candidate.payback = undefined;
      levels++;
    }
    return { upgrades: candidates.filter(item => item.level > item.sword.level), levels, money };
  }

  GetBlocker(): MacroActionBlocker | null {
    const balanced = this.payload?.balanced === true;
    const candidates = UpgradeAllSwordsAction.getCandidates(this.config, this.state, balanced);
    return UpgradeAllSwordsAction.getNextUpgrade(this.config.swordUpgradeCurves, candidates, this.state.money, balanced)
      ? null : { kind: "noAffordableSwordUpgrade", reason: "没有可负担的武器升级" };
  }

  Apply(): boolean {
    const plan = UpgradeAllSwordsAction.plan(this.config, this.state, this.payload);
    if (!plan.levels) return false;
    this.state.money = plan.money;
    for (const { sword, level } of plan.upgrades) sword.level = level;
    this.state.invalidateIncome();
    return true;
  }
}

BaseAction.register("upgradeAllSwords", (value) => {
  const limit = value.payload?.limit;
  return new UpgradeAllSwordsAction({
    ...value, payload: { balanced: value.payload?.balanced === true, limit: limit === 10 || limit === 100 || limit === "MAX" ? limit : 5 },
  });
});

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
    const tier = kind === "strength" ? this.state.highestMine() : level;
    if (tier > this.state.progressTier() + 1) {
      return { kind: "playerUpgradeLocked", reason: `三项均达第${tier}大级解锁` };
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

export class ClearOreCooldownAction extends BaseAction<Record<string, never>, State, ProjectConfig> {
  constructor(options: Omit<BaseActionOptions<Record<string, never>>, "type" | "payload"> = {}) {
    super({ ...options, type: "clearOreCooldown" });
  }

  Apply(): boolean {
    if (this.state.oreCollectCooldownSeconds === 0) return false;
    this.state.oreCollectCooldownSeconds = 0;
    return true;
  }
}

BaseAction.register("clearOreCooldown", (value) => new ClearOreCooldownAction(value));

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
    ) * Math.min(this.payload!.offlineSeconds, this.config.offlineMaxSeconds) * this.config.offlineIncomeRate;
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
