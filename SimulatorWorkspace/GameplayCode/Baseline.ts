import { Baseline } from "@game-simulator/gameplay";
import type { GameplayValues, State } from "./State";

export class ProjectBaseline extends Baseline<State> {
  constructor(private readonly initialState: GameplayValues) {
    super({ name: "玩法初始基线" });
  }

  reset(state: State) {
    state.loadJSON(this.initialState);
  }
}
