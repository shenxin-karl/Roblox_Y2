import { Gm, type GameplayCommand } from "@game-simulator/gameplay";
import type { State } from "./State";

export class ProjectGm extends Gm<State> {
  constructor(private readonly actions: {
    refreshMine: () => void;
  }) {
    super();
  }

  getCommands(): Record<string, GameplayCommand> {
    return {
      refreshMine: {
        label: "刷新矿石",
        run: this.actions.refreshMine,
      },
    };
  }
}
