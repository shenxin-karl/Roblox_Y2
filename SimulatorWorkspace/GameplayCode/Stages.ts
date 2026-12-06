export const STAGE_COUNT = 22;
export const mineLevel = (stage: number) => 15 * (stage - 1);

export const firstGateZ = 28;
export const stageLength = 36;
export const mineSize = 29;
export const safeWidth = 5;
export const oreAreaSize = mineSize - 2 * safeWidth;
export const mineStartX = 1.4;
export const mineStartOffsetZ = 1.5;
export const gateZ = (stage: number) => firstGateZ + (stage - 1) * stageLength;
