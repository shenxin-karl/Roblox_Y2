import { WorkbenchSet, numberToText, sampleCurve } from "@game-simulator/framework";
import { calculateSlotUnlockPrice } from "./Formulas";
import type { ProjectConfig } from "./Main";

export class ProjectWorkbenches extends WorkbenchSet {
  static WorkbenchNames = {
    workbenchDifficulty: "基本难度曲线",
    workbenchSlotUnlock: "槽位解锁",
  };

  workbenchDifficulty() {
    const { baseUpgradePriceCurve } = this.config as ProjectConfig;
    const configKey = "baseUpgradePriceCurve";
    return {
      variable: baseUpgradePriceCurve.input.key,
      rowLabel: "等级",
      minRow: baseUpgradePriceCurve.input.min!,
      maxRow: baseUpgradePriceCurve.input.max!,
      step: 1,
      editors: [{ id: "upgradePrices", label: "基本难度曲线", configKey }],
      columns: [{
        id: "basePrice",
        label: "升级基准价（金币）",
        configTarget: { configKey },
        sample: (level: number) => sampleCurve(baseUpgradePriceCurve, level),
      }],
    };
  }

  workbenchSlotUnlock() {
    const { slotUnlockCurve, initialUnlockedSlotCount } = this.config as ProjectConfig;
    const configKey = "slotUnlockCurve";
    return {
      variable: slotUnlockCurve.input.key,
      rowLabel: "槽位编号",
      minRow: slotUnlockCurve.input.min!,
      maxRow: slotUnlockCurve.input.max!,
      step: 1,
      editors: [{ id: "slotPrice", label: "槽位解锁价格", configKey }],
      columns: [{
        id: "slotCost",
        label: "解锁费用（金币）",
        configTarget: { configKey },
        format: "text" as const,
        sample: (slotId: number) => slotId <= initialUnlockedSlotCount
          ? "初始解锁" : numberToText(calculateSlotUnlockPrice(slotUnlockCurve, slotId)),
      }],
    };
  }
}
