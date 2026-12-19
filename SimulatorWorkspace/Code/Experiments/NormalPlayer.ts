import type { ProjectSimulator } from "../Numerical";
import decide from "../Strategies/NormalPlayer";

export default function runNormalPlayer(g: ProjectSimulator, duration: number) {
  return g.run({
    duration,
    decide,
    interval(player) {
      const { progress } = player.summary();
      if (progress < 3) return 2;
      if (progress < 6) return 5;
      if (progress < 10) return 10;
      if (progress < 15) return 15;
      return 20;
    },
  });
}
