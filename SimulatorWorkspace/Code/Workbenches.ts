import { WorkbenchSet, numberToText, sampleCurveGroupColumn, type CurveValue } from "@game-simulator/framework";
import { accessibleMine, calculatePlayerUpgradePrice, calculateSlotUnlockPrice, maxPlayerUpgradeLevel } from "./Formulas";
import type { ProjectConfig } from "./Main";

export class ProjectWorkbenches extends WorkbenchSet {
  static WorkbenchNames = {
    workbenchPlayerUpgrade: "玩家升级",
  };

  workbenchPlayerUpgrade() {
    const config = this.config as ProjectConfig;
    const upgrades = [
      { id: "income", label: "收益倍率", configKey: "incomeUpgradeCurves" },
      { id: "forging", label: "锻造", configKey: "forgingUpgradeCurves" },
      { id: "strength", label: "力量", configKey: "strengthUpgradeCurves" },
      { id: "speed", label: "矿车速度", configKey: "speedUpgradeCurves" },
    ] as const;
    const upgradeInputs = upgrades.map(({ configKey }) => config[configKey].input);
    const slotInput = (config.slotUnlockCurve as CurveValue).input;

    return {
      variable: "level",
      rowLabel: "当前等级 / 槽位编号",
      minRow: 0,
      maxRow: Math.max(slotInput.max!, ...upgradeInputs.map(({ min = 1, max }) => max ?? Math.max(min, 190))),
      step: 1,
      editors: [...upgrades, { id: "slotUnlock", label: "槽位解锁", configKey: "slotUnlockCurve" }],
      columns: [
        {
          id: "highestMine", label: "已开放矿区",
          sample: (level: number) => level <= maxPlayerUpgradeLevel(config, "strength") ? accessibleMine(config, level) : "",
        },
        {
          id: "qualityRange", label: "匹配剑胚的期望品质",
          sample: (level: number) => level >= 1 && level <= maxPlayerUpgradeLevel(config, "forging")
            ? `${sampleCurveGroupColumn(config.forgeQualityCurves, "expectedMin", level)}～${sampleCurveGroupColumn(config.forgeQualityCurves, "expectedMax", level)}` : "",
        },
        ...upgrades.map(({ id, label, configKey }) => ({
          id: `${id}Cost`,
          label: `${label}升级费（金币）`,
          format: "text" as const,
          configTarget: id === "speed"
            ? { configKey: "forgingUpgradeCurves", columnKey: "upgradeCost" }
            : { configKey, columnKey: "upgradeCost" },
          sample: (level: number) => {
            const curves = (this.config as ProjectConfig)[configKey];
            const min = curves.input.min ?? 1;
            const max = maxPlayerUpgradeLevel(this.config as ProjectConfig, id);
            if (level < min || level > max) {
              return "";
            }
            return level < max ? numberToText(calculatePlayerUpgradePrice(this.config as ProjectConfig, level, id)) : "满级";
          },
        })),
        {
          id: "cartSpeed",
          label: "矿车速度",
          configTarget: { configKey: "speedUpgradeCurves", columnKey: "effect" },
          sample: (level: number) => level >= (config.speedUpgradeCurves.input.min ?? 0) && level <= maxPlayerUpgradeLevel(config, "speed")
            ? sampleCurveGroupColumn(config.speedUpgradeCurves, "effect", level) : "",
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
}
