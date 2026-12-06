import { numberToText } from "@game-simulator/gameplay";

export function formatDisplayNumber(value: number): string {
  return Number.isInteger(value) ? String(value) : numberToText(value);
}

export function formatCoinAmount(value: number): string {
  return value >= 10_000 ? numberToText(value) : formatDisplayNumber(value);
}
