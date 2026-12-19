import type { ProjectSimulator } from "../Main";
import type { ProjectMain } from "../Main";

export default function runNormalPlayer(g: ReturnType<ProjectMain["newGame"]>, duration: number, decide: (g: ProjectSimulator) => number) {
  return g.runAsync({ duration, interval: "strategy", decide });
}
