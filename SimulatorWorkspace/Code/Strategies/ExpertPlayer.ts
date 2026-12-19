import { play } from "./NormalPlayer";

export default function decide(g: Parameters<typeof play>[0]) {
  play(g, "expert");
}
