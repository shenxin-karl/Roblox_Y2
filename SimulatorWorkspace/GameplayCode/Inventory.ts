import { Container } from "@babylonjs/gui/2D/controls/container.js";
import { TextBlock } from "@babylonjs/gui/2D/controls/textBlock.js";
import type { GameplayInventoryItem } from "@game-simulator/gameplay";
import { formatDisplayNumber } from "./DisplayNumber";
import { mutationLabel } from "./Rules";
import type { Blank, Ore, Weapon } from "./State";

export function oreInventoryItem(ore: Ore, multiplier: number): GameplayInventoryItem {
  const slotText = `矿${ore.stage}`;
  const mutation = mutationLabel(ore.mutation, multiplier);
  return {
    id: String(ore.id),
    name: `${slotText} · ${mutation}`,
    slotText,
    description: "在个人基地的熔炉制成剑胚。",
    attributes: { 矿石等级: formatDisplayNumber(ore.stage), 变异: mutation },
    createSlotContent: () => inventoryCard((label, width) => {
      label.fontSize = width >= 48 ? 12 : width >= 32 ? 10 : width >= 28 ? 8 : 7;
      label.text = width >= 48 ? `${slotText}\n${mutation}` : `${slotText}\n${mutation.replace(" ", "")}`;
    }),
  };
}

export function blankInventoryItem(blank: Blank, multiplier: number): GameplayInventoryItem {
  const mutation = mutationLabel(blank.mutation, multiplier);
  const size = `${formatDisplayNumber(blank.size)}%`;
  return {
    id: String(blank.id),
    name: `${formatDisplayNumber(blank.stage)} 级剑胚`,
    slotText: "剑胚",
    attributes: { 体型: size, 变异: mutation, 等级: formatDisplayNumber(blank.stage) },
    createSlotContent: () => inventoryCard((label, width) => {
      label.fontSize = width >= 48 ? 12 : width >= 36 ? 10 : width >= 29 ? 8 : 7;
      label.text = width >= 48 ? `剑胚\n体型 ${size}\n${mutation}` : `剑胚\n${size}\n${mutation.replace(" ", "")}`;
    }),
  };
}

function inventoryCard(layout: (label: TextBlock, width: number) => void) {
  const card = new Container("inventory-slot-info");
  card.isHitTestVisible = false;
  const label = new TextBlock("inventory-slot-stats");
  label.isHitTestVisible = false;
  label.fontFamily = "Microsoft YaHei UI, sans-serif";
  label.fontWeight = "600";
  label.color = "#ECF6FC";
  label.width = "94%";
  label.height = "90%";
  label.top = "5%";
  card.addControl(label);
  card.onDirtyObservable.add(() => layout(label, card.widthInPixels));
  return card;
}

export function weaponInventoryItem(weapon: Weapon, income: number, multiplier: number): GameplayInventoryItem {
  const mutation = mutationLabel(weapon.mutation, multiplier);
  const size = `${formatDisplayNumber(weapon.size)}%`;
  const qualityValue = formatDisplayNumber(weapon.quality);
  const quality = `品质 ${qualityValue}`;
  const rate = formatDisplayNumber(income);

  return {
    id: String(weapon.id),
    name: `武器 · ${quality}`,
    slotText: `品${qualityValue}`,
    attributes: {
      品质: qualityValue,
      每秒收益: `${rate} 金币/秒`,
      变异: mutation,
      体型: size,
      等级: formatDisplayNumber(weapon.level),
      破损: weapon.broken,
    },
    createSlotContent: () => inventoryCard((label, width) => {
      label.fontSize = width >= 60 ? 12 : width >= 36 ? 10 : 9;
      label.text = width >= 46 ? `${quality}\n${rate}/秒\n${mutation}\n体型 ${size}`
        : width >= 32 ? `品${qualityValue}\n${rate}/秒` : `品${qualityValue}`;
    }),
  };
}
