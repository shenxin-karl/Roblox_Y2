import type { Scene } from "@babylonjs/core";
import { AdvancedDynamicTexture } from "@babylonjs/gui/2D/advancedDynamicTexture.js";
import { Button } from "@babylonjs/gui/2D/controls/button.js";
import { Control } from "@babylonjs/gui/2D/controls/control.js";
import { Grid } from "@babylonjs/gui/2D/controls/grid.js";
import { Rectangle } from "@babylonjs/gui/2D/controls/rectangle.js";
import { Slider } from "@babylonjs/gui/2D/controls/sliders/slider.js";
import { StackPanel } from "@babylonjs/gui/2D/controls/stackPanel.js";
import { TextBlock } from "@babylonjs/gui/2D/controls/textBlock.js";
import type { VolumeChannel } from "./Audio";
import { sizeBands } from "./Rules";

type Choice = { label: string; run: () => void; disabled?: boolean };
type Menu = {
  title: string; text: string; choices: Choice[];
  meter?: number; locked?: boolean;
};

export function mountVolumeSettings(scene: Scene, setVolume: (channel: VolumeChannel, volume: number) => void) {
  const hud = scene.getTextureByName("gameplay-hud");
  if (!(hud instanceof AdvancedDynamicTexture)) return;
  const dialog = hud.getControlByName("gameplay-settings-dialog");
  const content = hud.getControlByName("gameplay-settings-content");
  const close = hud.getControlByName("gameplay-settings-close");
  if (!(dialog instanceof Rectangle) || !(content instanceof StackPanel) || !close) return;

  dialog.height = "302px";
  content.removeControl(close);
  for (const [channel, name] of [["effects", "音效"], ["music", "音乐"]] as const) {
    const label = new TextBlock(`${name}音量标签`, `${name} 100%`);
    label.height = "18px";
    label.fontFamily = "system-ui, sans-serif";
    label.fontSize = 14;
    label.color = "#edf6fb";
    label.textHorizontalAlignment = Control.HORIZONTAL_ALIGNMENT_LEFT;
    label.isHitTestVisible = false;
    content.addControl(label);

    const slider = new Slider(`${name}音量`);
    slider.height = "20px";
    slider.minimum = 0;
    slider.maximum = 100;
    slider.step = 1;
    slider.value = 100;
    slider.thumbWidth = "14px";
    slider.isThumbCircle = true;
    slider.color = "#86DCD1";
    slider.background = "#354862";
    slider.hoverCursor = "pointer";
    slider.onValueChangedObservable.add((value) => {
      label.text = `${name} ${value}%`;
      setVolume(channel, value / 100);
    });
    content.addControl(slider);
  }
  content.addControl(close);
}

export function buildHud(scene: Scene, focus: () => void) {
  const hud = AdvancedDynamicTexture.CreateFullscreenUI("采矿与打造", true, scene);
  const panelColor = "#131E30F2";
  const foreground = "#EDF5FB";
  const accent = "#86DCD1";

  function panel(name: string, width: string, height: string) {
    const rect = new Rectangle(name);
    rect.width = width;
    rect.height = height;
    rect.background = panelColor;
    rect.color = "#496579";
    rect.cornerRadius = 13;
    rect.thickness = 1;
    hud.addControl(rect);
    return rect;
  }

  function label(name: string, size: number, height: string, color: string, bold = false) {
    const text = new TextBlock(name);
    text.width = 0.94;
    text.height = height;
    text.fontFamily = "Microsoft YaHei UI, sans-serif";
    text.fontSize = size;
    text.fontWeight = bold ? "700" : "400";
    text.color = color;
    text.isHitTestVisible = false;
    text.textWrapping = true;
    return text;
  }

  function button(name: string) {
    const item = Button.CreateSimpleButton(name, "");
    item.height = "34px";
    item.color = foreground;
    item.cornerRadius = 6;
    item.thickness = 0;
    item.isPointerBlocker = true;
    const text = item.textBlock!;
    text.fontFamily = "Microsoft YaHei UI, sans-serif";
    text.fontSize = 14;
    text.textWrapping = true;
    return item;
  }

  const status = panel("世界与基地状态", "400px", "78px");
  status.horizontalAlignment = Control.HORIZONTAL_ALIGNMENT_LEFT;
  status.verticalAlignment = Control.VERTICAL_ALIGNMENT_TOP;
  status.left = "14px";
  status.top = "14px";
  status.isHitTestVisible = false;
  const counters = label("玩家升级与金币", 14, "45px", accent);
  counters.top = "-11px";
  const hint = label("操作提示", 12, "23px", "#B4C9D9");
  hint.top = "23px";
  status.addControl(counters);
  status.addControl(hint);

  function statusButton(name: string) {
    const item = button(name);
    item.width = "132px";
    item.height = "29px";
    item.top = "100px";
    item.left = "14px";
    item.horizontalAlignment = Control.HORIZONTAL_ALIGNMENT_LEFT;
    item.verticalAlignment = Control.VERTICAL_ALIGNMENT_TOP;
    item.background = "#295463";
    item.isVisible = false;
    hud.addControl(item);
    return item;
  }
  const cartButton = statusButton("下矿车");
  cartButton.textBlock!.text = "下车 · E";
  const returnButton = statusButton("矿车返程");
  returnButton.textBlock!.text = "一键返程";

  const message = label("结果提示", 15, "27px", "#FFD382", true);
  message.verticalAlignment = Control.VERTICAL_ALIGNMENT_TOP;
  message.top = "136px";
  message.textHorizontalAlignment = Control.HORIZONTAL_ALIGNMENT_LEFT;
  message.horizontalAlignment = Control.HORIZONTAL_ALIGNMENT_LEFT;
  message.left = "16px";
  message.outlineWidth = 3;
  message.outlineColor = "#101C2A";
  hud.addControl(message);

  const modal = panel("设备面板", "402px", "232px");
  modal.isPointerBlocker = true;
  const body = new StackPanel("设备操作");
  body.width = 0.94;
  body.spacing = 5;
  modal.addControl(body);
  const title = label("设备名称", 19, "29px", foreground, true);
  const info = label("设备状态", 14, "45px", "#C5D8E5");
  body.addControl(title);
  body.addControl(info);

  const gauge = new Rectangle("体型判定条");
  gauge.width = "92%";
  gauge.height = "20px";
  gauge.thickness = 0;
  gauge.background = panelColor;
  body.addControl(gauge);
  const gradeGrid = new Grid("体型区间");
  gradeGrid.addRowDefinition(1);
  gauge.addControl(gradeGrid);
  let left = 0;
  const bands = sizeBands.map((band, index) => {
    const area = new Rectangle();
    gradeGrid.addColumnDefinition(band.end - left);
    area.background = band.color;
    area.thickness = 0;
    gradeGrid.addControl(area, 0, index);
    left = band.end;
    return area;
  });
  const marker = new Rectangle("指针");
  marker.width = "4px";
  marker.background = "white";
  marker.color = "#122238";
  marker.thickness = 1;
  marker.horizontalAlignment = Control.HORIZONTAL_ALIGNMENT_LEFT;
  gauge.addControl(marker);

  let choices: Choice[] = [];
  const rows = Array.from({ length: 4 }, (_, rowIndex) => {
    const row = new Grid();
    row.height = "34px";
    row.width = "100%";
    row.addColumnDefinition(0.5);
    row.addColumnDefinition(0.5);
    row.addRowDefinition(1);
    body.addControl(row);
    const buttons = Array.from({ length: 2 }, (_, column) => {
      const item = button(`操作 ${rowIndex * 2 + column + 1}`);
      item.width = 0.96;
      item.onPointerClickObservable.add(({ buttonIndex }) => {
        const choice = choices[rowIndex * 2 + column];
        if (buttonIndex === 0 && choice && !choice.disabled) {
          choice.run();
          focus();
        }
      });
      row.addControl(item, 0, column);
      return item;
    });
    return { row, buttons };
  });

  let onDismount = focus;
  let onReturn = focus;
  cartButton.onPointerClickObservable.add(({ buttonIndex }) => {
    if (buttonIndex === 0) onDismount();
  });
  returnButton.onPointerClickObservable.add(({ buttonIndex }) => {
    if (buttonIndex === 0) onReturn();
  });

  return {
    bindDismount(action: () => void) { onDismount = action; },
    bindReturn(action: () => void) { onReturn = action; },
    updateStatus(totals: string, keys: string, notice: string, canDismount: boolean, canReturn: boolean) {
      const width = scene.getEngine().getRenderWidth(true);
      status.width = Math.min(352, Math.max(220, width - 28)) + "px";
      counters.text = totals;
      hint.text = keys;
      message.text = notice;
      cartButton.isVisible = canDismount;
      returnButton.isVisible = canReturn;
      returnButton.left = canDismount ? "154px" : "14px";
    },
    updateMenu(menu: Menu | null) {
      modal.isVisible = menu !== null;
      choices = menu?.choices ?? [];
      if (!menu) return;
      const narrow = scene.getEngine().getRenderWidth(true) < 830;
      modal.width = narrow ? "88%" : "402px";
      modal.left = narrow ? "0px" : "-16px";
      modal.top = narrow ? "-68px" : "0px";
      modal.horizontalAlignment = narrow ? Control.HORIZONTAL_ALIGNMENT_CENTER : Control.HORIZONTAL_ALIGNMENT_RIGHT;
      modal.verticalAlignment = narrow ? Control.VERTICAL_ALIGNMENT_BOTTOM : Control.VERTICAL_ALIGNMENT_CENTER;
      modal.height = `${106 + (menu.meter === undefined ? 0 : 25) + Math.ceil(choices.length / 2) * 39}px`;
      title.text = menu.title;
      info.text = menu.text;
      gauge.isVisible = menu.meter !== undefined;
      if (menu.meter !== undefined) {
        marker.leftInPixels = Math.min(menu.meter * gauge.widthInPixels, Math.max(0, gauge.widthInPixels - 4));
        const hit = sizeBands.findIndex((band, index) => menu.meter! < band.end || index === sizeBands.length - 1);
        bands.forEach((band, index) => { band.alpha = menu.locked && hit !== index ? 0.32 : 1; });
      }
      rows.forEach(({ row, buttons }, rowIndex) => {
        row.isVisible = rowIndex * 2 < choices.length;
        buttons.forEach((item, column) => {
          const choice = choices[rowIndex * 2 + column];
          item.isVisible = Boolean(choice);
          item.isEnabled = Boolean(choice && !choice.disabled);
          item.background = column === 0 ? "#377C7C" : "#354862";
          item.textBlock!.text = choice?.label ?? "";
        });
      });
    },
  };
}
