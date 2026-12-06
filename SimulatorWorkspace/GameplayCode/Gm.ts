import { Gm, type GameplayCommand } from "@game-simulator/gameplay";
import type { State } from "./State";

export class ProjectGm extends Gm<State> {
  getCommands(state: State): Record<string, GameplayCommand> {
    return {
      setStrengthLevel: {
        label: "设置矿车力量等级",
        params: { level: { label: "等级", defaultValue: state.rules.mineLevel(state.rules.mineCount) } },
        run: ({ level }) => {
          if (typeof level !== "number" || !Number.isSafeInteger(level) || level < 0 || level > state.rules.upgrades.strength.max) {
            throw new Error("矿车力量等级必须为 0 到当前上限之间的整数。");
          }
          state.data.strengthLevel = level;
        },
      },
    };
  }
}
