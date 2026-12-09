import { WorkbenchSet, numberToText, sampleCurveGroupColumn, type CurveValue } from "@game-simulator/framework";
import { accessibleMine, calculateCartSpeed, calculateCarryUpgradePrice, calculatePlayerUpgradePrice, calculateSlotUnlockPrice, getForgeLimits, getPlayerUpgradeCurves, getStrengthUpgradeRange, maxPlayerUpgradeLevel } from "./Formulas";
import type { ProjectConfig } from "./Main";

export class ProjectWorkbenches extends WorkbenchSet {
  static WorkbenchNames = {
    workbenchPlayerUpgrade: "玩家升级",
    workbenchDifficulty: "数值难度",
  };

  workbenchPlayerUpgrade() {
    const config = this.config as ProjectConfig;
    const upgrades = [
      { id: "income", label: "收益倍率", configKey: "upgradePriceCurves", columnKey: "incomePrice" },
      { id: "forging", label: "锻造", configKey: "upgradePriceCurves", columnKey: "forgingPrice" },
      { id: "strength", label: "力量", configKey: "upgradePriceCurves", columnKey: "strengthTotal" },
    ] as const;
    const upgradeInputs = upgrades.map(({ id }) => getPlayerUpgradeCurves(config, id).input);
    const slotInput = (config.slotUnlockCurve as CurveValue).input;

    return {
      variable: "level",
      rowLabel: "当前等级 / 携带量档 / 槽位编号",
      minRow: Math.min(slotInput.min!, ...upgradeInputs.map(({ min = 1 }) => min)),
      maxRow: Math.max(slotInput.max!, config.carryUpgradePricing.input.max!, ...upgradeInputs.map(({ min = 1, max }) => max ?? Math.max(min, 190))),
      step: 1,
      editors: [
        { id: "sharedPrice", label: "玩家升级复合价格", configKey: "upgradePriceCurves" },
        { id: "carryPrice", label: "携带量取价", configKey: "carryUpgradePricing" },
        { id: "strength", label: "力量", configKey: "strengthUpgradeCurves" },
        { id: "slotUnlock", label: "槽位解锁", configKey: "slotUnlockCurve" },
        { id: "income", label: "收益倍率效果", configKey: "incomeUpgradeCurves" },
      ],
      columns: [
        {
          id: "highestMine", label: "已开放矿区",
          sample: (level: number) => level <= maxPlayerUpgradeLevel(config, "strength") ? accessibleMine(config, level) : "",
        },
        {
          id: "qualityRange", label: "本轮锻造品质范围",
          sample: (level: number) => {
            if (level < config.forgeQualityCurves.input.min! || level > maxPlayerUpgradeLevel(config, "forging")) return "";
            const { start, cap } = getForgeLimits(config, level);
            return `${start}～${cap}`;
          },
        },
        ...upgrades.map(({ id, label, configKey, columnKey }) => ({
          id: `${id}Cost`,
          label: `${label}升级费（金币）`,
          format: "text" as const,
          configTarget: { configKey, columnKey },
          sample: (level: number) => {
            const curves = getPlayerUpgradeCurves(config, id);
            const min = curves.input.min ?? 1;
            const max = maxPlayerUpgradeLevel(this.config as ProjectConfig, id);
            if (level < min || level > max) {
              return "";
            }
            return level < max ? numberToText(calculatePlayerUpgradePrice(this.config as ProjectConfig, level, id)) : "满级";
          },
        })),
        {
          id: "carryCost",
          label: "携带量升级费（金币）",
          format: "text" as const,
          configTarget: { configKey: "carryUpgradePricing", columnKey: "baseLevel" },
          sample: (tier: number) => {
            const { min, max } = config.carryUpgradePricing.input;
            if (tier < min! || tier > max!) return "";
            const price = calculateCarryUpgradePrice(config, tier);
            const baseInput = config.upgradePriceCurves.input;
            return price === null ? `取价进度档须为 ${baseInput.min}–${baseInput.max} 的整数` : numberToText(price);
          },
        },
        {
          id: "cartSpeed",
          label: "矿车巡航速度（stud/秒）",
          configTarget: { configKey: "strengthUpgradeCurves", columnKey: "cartSpeed" },
          sample: (level: number) => level >= config.strengthUpgradeCurves.input.min! && level <= maxPlayerUpgradeLevel(config, "strength")
            ? calculateCartSpeed(config, level) : "",
        },
        {
          id: "incomeMultiplier",
          label: "玩家收益倍率",
          format: "multiplier" as const,
          configTarget: { configKey: "incomeUpgradeCurves", columnKey: "effect" },
          sample: (level: number) => {
            const curves = (this.config as ProjectConfig).incomeUpgradeCurves;
            const { min = 1, max = Infinity } = curves.input;
            return level >= min && level <= max ? sampleCurveGroupColumn(curves, "effect", level) : "";
          },
        },
        {
          id: "slotUnlockCost",
          label: "槽位解锁费（金币）",
          format: "text" as const,
          configTarget: { configKey: "slotUnlockCurve" },
          sample: (slotId: number) => {
            const config = this.config as ProjectConfig;
            const curve = config.slotUnlockCurve as CurveValue;
            const { min = 1, max = Infinity } = curve.input;
            if (slotId < min || slotId > max) {
              return "";
            }
            return slotId - 1 < config.initialUnlockedSlotCount ? "初始解锁" : numberToText(calculateSlotUnlockPrice(curve, slotId));
          },
        },
      ],
    };
  }

  workbenchDifficulty() {
    const config = this.config as ProjectConfig;
    const prices = config.upgradePriceCurves.input;
    const carry = config.carryUpgradePricing.input;
    const slot = config.slotUnlockCurve.input;
    const strengthTiers = Math.floor(config.mineGateCurves.input.max! / 2);
    const priceColumns = [
      { id: "basePrice", label: "进度档基准价", min: prices.min!, max: prices.max! },
      { id: "strengthTotal", label: "本档力量总费用", min: prices.min!, max: strengthTiers },
      { id: "forgingPrice", label: "锻造升到该档", min: config.forgeQualityCurves.input.min! + 1, max: maxPlayerUpgradeLevel(config, "forging") },
      { id: "incomePrice", label: "收益倍率升到该档", min: config.incomeUpgradeCurves.input.min! + 1, max: maxPlayerUpgradeLevel(config, "income") },
    ];
    const slotTarget = { configKey: "slotUnlockCurve" };

    return {
      variable: "tier",
      rowLabel: "进度档 / 携带量档 / 槽位编号",
      minRow: Math.min(prices.min!, carry.min!, slot.min!),
      maxRow: Math.max(prices.max!, carry.max!, slot.max!),
      step: 1,
      editors: [
        { id: "upgradePrices", label: "玩家升级复合价格", configKey: "upgradePriceCurves" },
        { id: "slotPrice", label: "槽位解锁价格", configKey: slotTarget.configKey },
      ],
      columns: [
        {
          id: "strengthRange",
          label: "本档力量区间",
          sample: (tier: number) => {
            if (tier < prices.min! || tier > Math.min(strengthTiers, prices.max!)) return "";
            const { start, end } = getStrengthUpgradeRange(config, tier);
            return `${start} → ${end}`;
          },
        },
        ...priceColumns.map(({ id, label, min, max }) => ({
          id,
          label: `${label}（金币）`,
          configTarget: { configKey: "upgradePriceCurves", columnKey: id },
          format: id === "basePrice" ? "number" as const : "integer" as const,
          sample: (tier: number) => tier >= Math.max(min, prices.min!) && tier <= Math.min(max, prices.max!)
            ? sampleCurveGroupColumn(config.upgradePriceCurves, id, tier) : "",
        })),
        {
          id: "carryCost",
          label: "携带量升到该档（金币）",
          description: "按携带量档配置的进度档采样基准价，再乘该档系数。",
          format: "integer" as const,
          sample: (tier: number) => {
            if (tier < carry.min! || tier > carry.max!) return "";
            return calculateCarryUpgradePrice(config, tier) ?? "取价进度档无效";
          },
        },
        {
          id: "slotCost",
          label: "解锁该槽位（金币）",
          configTarget: slotTarget,
          format: "integer" as const,
          sample: (slotId: number) => {
            if (slotId < slot.min! || slotId > slot.max!) return "";
            return slotId <= config.initialUnlockedSlotCount ? "初始解锁" : calculateSlotUnlockPrice(config.slotUnlockCurve, slotId);
          },
        },
      ],
    };
  }
}
