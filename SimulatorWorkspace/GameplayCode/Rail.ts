import { gateZ } from "./Stages";

export const railLaneWidth = 2.8;
export const railLanes = [-6, -3.2, -0.4];
export const centerLane = 1;

export type RailGap = { lane: number; start: number; end: number };

export function createRailGaps(mineCount: number, speed: number): RailGap[] {
  const gaps: RailGap[] = [];
  const gapOrder = [centerLane, 2, 0];
  const halfGap = 2.2;
  let nextCenter = gateZ(1) + 0.6 + speed * 0.35;
  for (let stage = 1; stage <= mineCount; stage++) {
    const gate = gateZ(stage);
    // Keep gaps clear of the gate and the station's boarding zone.
    for (const [from, to] of [[4.8, 9.8], [22, 28]]) {
      const center = Math.max(gate + from, nextCenter);
      if (center > gate + to) continue;
      gaps.push({ lane: gapOrder[gaps.length % gapOrder.length], start: center - halfGap, end: center + halfGap });
      nextCenter = center + speed * 2.65;
    }
  }
  return gaps;
}

export function crossesGap(gap: RailGap, x: number, z: number, nextX: number, nextZ: number) {
  if (Math.max(z, nextZ) < gap.start || Math.min(z, nextZ) > gap.end) return false;
  const dz = nextZ - z;
  const first = dz === 0 ? 0 : Math.max(0, (dz > 0 ? gap.start - z : gap.end - z) / dz);
  const last = dz === 0 ? 1 : Math.min(1, (dz > 0 ? gap.end - z : gap.start - z) / dz);
  const firstX = x + (nextX - x) * first;
  const lastX = x + (nextX - x) * last;
  const laneX = railLanes[gap.lane];
  return Math.max(firstX, lastX) > laneX - railLaneWidth / 2 && Math.min(firstX, lastX) < laneX + railLaneWidth / 2;
}
