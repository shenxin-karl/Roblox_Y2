import { Color3, Color4, HemisphericLight, Mesh, MeshBuilder, StandardMaterial, TransformNode, Vector3, type Scene } from "@babylonjs/core";
import { AdvancedDynamicTexture } from "@babylonjs/gui/2D/advancedDynamicTexture.js";
import { TextBlock } from "@babylonjs/gui/2D/controls/textBlock.js";
import { mutations } from "./Rules";
import type { Ore, Weapon } from "./State";

export const seats = [
  new Vector3(0, 0, -8.5), new Vector3(8.5, 0, 0),
  new Vector3(0, 0, 8.5), new Vector3(-8.5, 0, 0),
];
export const furnace = new Vector3(-5.5, 0, -23.5);
export const workbench = new Vector3(5.5, 0, -23.5);
export const slots = Array.from({ length: 30 }, (_, index) => new Vector3((index % 10 - 4.5) * 3.05, 0, -31 - 6 * Math.floor(index / 10)));
export const hookRange = 14.7;
export const oreRadius = 0.49;
const hookHeight = 0.96;

export function oreCenter(ore: Ore, rotation: number) {
  const angle = ore.angle + rotation;
  return new Vector3(Math.sin(angle) * ore.radius, hookHeight, Math.cos(angle) * ore.radius);
}

export function aimDirection(seat: Vector3, offset: number) {
  const angle = Math.atan2(-seat.x, -seat.z) + offset;
  return new Vector3(Math.sin(angle), 0, Math.cos(angle));
}

export function hitOre(ores: Ore[], rotation: number, start: Vector3, direction: Vector3, from: number, to: number) {
  let closest: Ore | undefined;
  let distance = to;
  for (const ore of ores) {
    const center = oreCenter(ore, rotation).subtractInPlace(start);
    const along = Vector3.Dot(center, direction);
    const across = center.x * direction.z - center.z * direction.x;
    const overlap = oreRadius ** 2 - across ** 2;
    if (overlap < 0 || along + Math.sqrt(overlap) < from) continue;
    const entry = Math.max(from, along - Math.sqrt(overlap));
    if (entry > distance) continue;
    closest = ore;
    distance = entry;
  }
  return { ore: closest, distance };
}

export function buildWorld(scene: Scene, mutationIncome: readonly number[]) {
  scene.clearColor = new Color4(0.085, 0.125, 0.18, 1);
  scene.ambientColor = Color3.FromHexString("#4D576C");
  const light = new HemisphericLight("sky", new Vector3(-0.6, 1, -0.5), scene);
  light.intensity = 1.05;
  light.groundColor = Color3.FromHexString("#78839B");

  const palette = new Map<string, StandardMaterial>();
  const signs: Mesh[] = [];
  function material(color: string) {
    let value = palette.get(color);
    if (!value) {
      value = new StandardMaterial(color, scene);
      value.diffuseColor = Color3.FromHexString(color);
      value.specularColor.set(0.12, 0.12, 0.12);
      palette.set(color, value);
    }
    return value;
  }

  function box(name: string, x: number, y: number, z: number, width: number, height: number, depth: number, color: string, solid = false) {
    const mesh = MeshBuilder.CreateBox(name, { width, height, depth }, scene);
    mesh.position.set(x, y, z);
    mesh.material = material(color);
    mesh.checkCollisions = solid;
    mesh.isPickable = solid;
    return mesh;
  }

  function worldLabel(name: string, width: number, textureWidth: number, textureHeight: number, fontSize: number, color: string) {
    const mesh = MeshBuilder.CreatePlane(name, { width, height: width * textureHeight / textureWidth }, scene);
    mesh.billboardMode = Mesh.BILLBOARDMODE_ALL;
    mesh.isPickable = false;
    const gui = AdvancedDynamicTexture.CreateForMesh(mesh, textureWidth, textureHeight, false);
    const label = new TextBlock(name);
    label.color = color;
    label.fontSize = fontSize;
    label.fontWeight = "bold";
    label.outlineColor = "#141B28";
    label.outlineWidth = 5;
    gui.addControl(label);
    return { mesh, gui, label };
  }

  function sign(name: string, x: number, y: number, z: number, width: number, color: string) {
    const { mesh, label } = worldLabel(name, width, 512, 128, 56, color);
    mesh.position.set(x, y, z);
    label.text = name;
    signs.push(mesh);
  }

  function oreLabel() {
    return worldLabel("矿石信息", 1.55, 256, 64, 42, "#FFF1CB");
  }

  const oreText = mutations.map((_, tier) => `${tier + 1}级 · ×${mutationIncome[tier]}`);
  box("沙盘", 0, -0.32, -16, 46, 0.64, 70, "#29384A", true);
  box("个人基地", 0, -0.17, -33, 35, 0.4, 28, "#43586B", true);
  box("连接步道", 0, -0.12, -16, 7, 0.28, 9, "#43586B", true);
  for (let index = 0; index < 8; index++) {
    for (const x of [-3.3, 3.3]) box("步道边灯", x, 0.045, -12 - index * 1.18, 0.22, 0.09, 0.62, "#62C5C2");
  }
  for (const x of [-19.7, 19.7]) {
    for (let z = -46; z <= 14; z += 4) {
      box("矿场外墙", x, 0.5, z, 0.65, 1, 3.8, "#354659", true);
      box("立柱", x, 0.8, z - 1.85, 0.8, 1.6, 0.55, "#557589", true);
    }
  }

  const disk = MeshBuilder.CreateCylinder("转盘", { diameter: 12.8, height: 0.6, tessellation: 64 }, scene);
  disk.position.y = 0.3;
  disk.material = material("#455A66");
  disk.checkCollisions = true;
  const guard = MeshBuilder.CreateCylinder("矿场护栏碰撞", { diameter: 13.15, height: 3.6, tessellation: 48 }, scene);
  guard.position.y = 1.8;
  guard.checkCollisions = true;
  guard.isVisible = false;
  guard.isPickable = false;

  const turntable = new TransformNode("矿盘", scene);
  for (let index = 0; index < 32; index++) {
    const angle = index * Math.PI / 16;
    const tile = box("转盘边缘", Math.sin(angle) * 6.3, 0.64, Math.cos(angle) * 6.3, 0.21, 0.10, 0.46, index % 4 === 0 ? "#EAB05C" : "#66828A");
    tile.rotation.y = angle;
    tile.parent = turntable;
  }
  for (let index = 0; index < 8; index++) {
    const angle = index * Math.PI / 4;
    const spoke = box("转盘刻线", Math.sin(angle) * 3.1, 0.607, Math.cos(angle) * 3.1, 0.04, 0.015, 5.95, "#506873");
    spoke.rotation.y = angle;
    spoke.parent = turntable;
  }
  box("矿盘中心轴", 0, 0.73, 0, 1.05, 0.27, 1.05, "#697F91").parent = turntable;
  sign("中央矿场", 0, 3.5, 7.5, 3.7, "#F5D38F");

  const seatedDecks = seats.map((seat, index) => {
    const deck = box("钩爪机平台", seat.x, 0.11, seat.z, 2.85, 0.22, 2.35, "#4A7E81", true);
    const heading = aimDirection(seat, 0);
    deck.rotation.y = Math.atan2(heading.x, heading.z);
    const post = seat.add(heading.scale(0.33));
    const stand = box("钩爪机控制台", post.x, 0.53, post.z, 1.15, 0.65, 0.56, "#213943");
    const console = box("钩爪机面板", post.x, 0.9, post.z, 1.28, 0.15, 0.58, "#77CBC0");
    stand.rotation.y = console.rotation.y = deck.rotation.y;
    sign(`钩爪机 ${index + 1}`, seat.x, 2.25, seat.z, 2.6, "#9EF2DD");
    return console;
  });

  sign("个人基地", 0, 3.2, -25.5, 3.3, "#B1D9F5");
  box("熔炉底座", furnace.x, 0.23, furnace.z, 3.15, 0.46, 2.65, "#6E4F3B");
  box("熔炉", furnace.x, 0.96, furnace.z, 2.45, 1.55, 1.65, "#CB7546", true);
  box("炉口", furnace.x, 1.03, furnace.z + 0.85, 1.25, 0.78, 0.15, "#F6B34E");
  box("炉口内壁", furnace.x, 1.03, furnace.z + 0.93, 1.0, 0.57, 0.13, "#612E27");
  box("熔炉烟囱", furnace.x - 0.7, 1.91, furnace.z - 0.42, 0.65, 0.65, 0.66, "#925137");
  sign("熔炉", furnace.x, 2.75, furnace.z, 2.6, "#FFB271");

  box("锻造台基座", workbench.x, 0.22, workbench.z, 3.15, 0.44, 2.65, "#565477");
  box("锻造台立柱", workbench.x, 0.62, workbench.z, 1.17, 0.9, 1.08, "#565875", true);
  box("锻造台面", workbench.x, 1.11, workbench.z, 2.2, 0.38, 1.27, "#A594CF");
  const hammer = box("方块锤", workbench.x + 0.75, 1.88, workbench.z, 0.57, 0.42, 0.48, "#D4CEF5");
  const handle = box("锤柄", 0, -0.38, 0, 0.14, 0.65, 0.14, "#69515B");
  handle.parent = hammer;
  sign("锻造台", workbench.x, 2.75, workbench.z, 2.9, "#DED5FF");

  const displays = slots.map((point, index) => {
    const edge = index % 10 >= 8 ? "#56B2AA" : "#658BA7";
    const pad = box("收款踏板", point.x, 0.065, point.z + 1.34, 1.28, 0.13, 0.89, "#527364");
    box("展示槽位底座", point.x, 0.17, point.z, 2.12, 0.34, 1.55, edge);
    const top = box("展示槽位面板", point.x, 0.35, point.z, 1.92, 0.12, 1.37, "#728FA8");
    const item = box("成品方块", point.x, 1.0, point.z, 0.5, 0.66, 0.5, "#E9D19B");
    sign(`${index + 1}${index % 10 >= 8 ? " 安全" : ""}`, point.x, 0.85, point.z + 0.78, 1.05, "#E6F1FD");
    return { pad, top, item, hud: null as ReturnType<typeof worldLabel> | null };
  });
  sign("武器槽位", 0, 2.7, -29.5, 3.4, "#B1D9F5");

  const ores = new Map<number, { mesh: Mesh; hud: ReturnType<typeof oreLabel> }>();
  const payload = box("搬运或捕获的矿石", 0, 0, 0, 0.72, 0.72, 0.72, "#F9BD48");
  const payloadHud = oreLabel();
  const preview = box("工坊展示方块", 0, 0, 0, 0.48, 0.72, 0.48, "#F9BD48");
  const claw = box("爪头", 0, 0, 0, 0.4, 0.3, 0.52, "#ECF3FC");
  for (const x of [-0.245, 0.245]) box("爪齿", x, 0, 0.21, 0.10, 0.28, 0.42, "#65DAC9").parent = claw;
  const rope = box("缆绳", 0, 0, 0, 0.07, 0.07, 1, "#B9EFE2");
  const aim = Array.from({ length: 25 }, () => box("瞄准虚线", 0, 0, 0, 0.06, 0.05, 0.21, "#F5DF8F"));

  return {
    updateOre(batch: Ore[], rotation: number) {
      turntable.rotation.y = rotation;
      const ids = new Set(batch.map(({ id }) => id));
      for (const [id, { mesh, hud }] of ores) {
        if (!ids.has(id)) {
          mesh.dispose();
          hud.gui.dispose();
          hud.mesh.material?.dispose();
          hud.mesh.dispose();
          ores.delete(id);
        }
      }
      for (const ore of batch) {
        let display = ores.get(ore.id);
        if (!display) {
          const mesh = box("矿石方块", 0, 0, 0, 0.68, 0.68, 0.68, mutations[ore.mutation].color);
          display = { mesh, hud: oreLabel() };
          ores.set(ore.id, display);
        }
        const { mesh, hud } = display;
        mesh.material = material(mutations[ore.mutation].color);
        mesh.position.copyFrom(oreCenter(ore, rotation));
        mesh.rotation.y = ore.angle + rotation;
        hud.mesh.position.copyFrom(mesh.position);
        hud.mesh.position.y += 0.62;
        hud.label.text = oreText[ore.mutation];
      }
    },
    updateClaw(seat: number, start: Vector3, direction: Vector3, distance: number, aiming: boolean) {
      const visible = seat >= 0;
      const angle = Math.atan2(direction.x, direction.z);
      claw.setEnabled(visible);
      rope.setEnabled(visible && distance > 0.05);
      claw.position.copyFrom(start).addInPlace(direction.scale(distance));
      claw.rotation.y = rope.rotation.y = angle;
      rope.position.copyFrom(start).addInPlace(direction.scale(distance / 2));
      rope.scaling.z = distance;
      aim.forEach((dot, index) => {
        dot.setEnabled(visible && aiming);
        dot.position.copyFrom(start).addInPlace(direction.scale(0.5 + index * 0.56));
        dot.rotation.y = angle;
      });
      seatedDecks.forEach((mesh, index) => { mesh.material = material(index === seat ? "#F9BD48" : "#77CBC0"); });
    },
    updatePayload(ore: Ore | null, position: Vector3) {
      payload.setEnabled(Boolean(ore));
      payloadHud.mesh.setEnabled(Boolean(ore));
      if (!ore) return;
      payload.position.copyFrom(position);
      payload.material = material(mutations[ore.mutation].color);
      payloadHud.mesh.position.copyFrom(position);
      payloadHud.mesh.position.y += 0.65;
      payloadHud.label.text = oreText[ore.mutation];
    },
    updateWorkshop(point: Vector3, item: { mutation: number; size: number } | null, swing: number) {
      preview.setEnabled(item !== null);
      if (item) {
        preview.position.set(point.x, 1.35 + item.size * 0.004, point.z);
        preview.scaling.setAll(item.size / 100);
        preview.material = material(mutations[item.mutation].color);
      }
      hammer.position.y = 1.88 - 0.50 * swing;
      hammer.rotation.z = -1.22 * swing;
    },
    updateSlot(index: number, unlocked: boolean, weapon: Weapon | null, cash: number, income: number) {
      const display = displays[index];
      const { pad, top, item } = display;
      top.material = material(unlocked ? "#728FA8" : "#393C51");
      pad.material = material(cash >= 1 ? "#57D47A" : "#527364");
      item.setEnabled(weapon !== null);
      if (!weapon) {
        display.hud?.mesh.setEnabled(false);
        return;
      }
      item.material = material(mutations[weapon.mutation].color);
      item.scaling.setAll(weapon.size / 100);
      item.position.y = 0.45 + 0.33 * item.scaling.y;
      const hud = display.hud ??= worldLabel("武器信息", 2.5, 512, 160, 45, "#FFF1CB");
      hud.mesh.setEnabled(true);
      hud.mesh.position.copyFrom(item.position);
      hud.mesh.position.y += 0.33 * item.scaling.y + 0.46;
      hud.label.text = `品质 ${weapon.quality} · 等级 ${weapon.level}\n${income.toFixed(1)} 金币/秒`;
    },
    updateSigns() {
      const camera = scene.activeCamera?.position;
      if (camera) {
        for (const label of signs) {
          const distance = Vector3.DistanceSquared(label.position, camera);
          label.isVisible = distance > 25 && distance < 42 ** 2;
        }
      }
    },
  };
}
