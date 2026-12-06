import { Color3, Color4, HemisphericLight, Mesh, MeshBuilder, StandardMaterial, Vector3, type Scene } from "@babylonjs/core";
import { AdvancedDynamicTexture } from "@babylonjs/gui/2D/advancedDynamicTexture.js";
import { Button } from "@babylonjs/gui/2D/controls/button.js";
import { Control } from "@babylonjs/gui/2D/controls/control.js";
import { StackPanel } from "@babylonjs/gui/2D/controls/stackPanel.js";
import { TextBlock } from "@babylonjs/gui/2D/controls/textBlock.js";
import { formatDisplayNumber } from "./DisplayNumber";
import { centerLane, railLanes, railLaneWidth, type RailGap } from "./Rail";
import { mutationLabel, mutations, type Rules } from "./Rules";
import { gateZ, mineSize, mineStartOffsetZ, mineStartX, oreAreaSize, safeWidth, stageLength } from "./Stages";
import type { DroppedOre, MineSpot, Ore, Weapon } from "./State";

export const furnace = new Vector3(-5.5, 0, -23.5);
export const workbench = new Vector3(5.5, 0, -23.5);
export const slots = Array.from({ length: 30 }, (_, index) => new Vector3((index % 10 - 4.5) * 3.05, 0, -31 - 6 * Math.floor(index / 10)));

export const upgradeStand = new Vector3(-7, 0, -14);
const trackStart = 14;
const sandboxEnd = 19;
const trackLeft = railLanes[0] - railLaneWidth / 2;
const railRoadRight = railLanes[railLanes.length - 1] + railLaneWidth / 2;
const trackRight = mineStartX + mineSize + 1;
const trackEntranceWallDepth = 0.55;
const guardPatrolSpeed = 1.4;
const guardChaseSpeed = 1.8;
const guardEdgeMargin = 0.72;
const railX = railLanes[centerLane];
export const baseStation = new Vector3(0, 0, trackStart);

export function cartDismountPosition(cartX: number, cartZ: number, gaps: readonly RailGap[]) {
  const clearance = 0.35;
  const x = cartX + 1.4;
  let z = cartZ;
  const entranceClearance = trackEntranceWallDepth / 2 + clearance;
  if (Math.abs(z - sandboxEnd) < entranceClearance) {
    z = sandboxEnd + (z < sandboxEnd ? -entranceClearance : entranceClearance);
  }
  const gap = gaps.find(({ lane, start, end }) =>
    Math.abs(x - railLanes[lane]) < railLaneWidth / 2 + clearance && z > start - clearance && z < end + clearance);
  if (gap) z = z - gap.start < gap.end - z ? gap.start - clearance : gap.end + clearance;
  return new Vector3(x, 0, z);
}

export const createTrack = (mineCapacity: number, mineCount: number) => {
  const rows = Math.ceil(mineCapacity / 5);
  return {
    end: 19 + mineCount * stageLength + 5,
    stages: Array.from({ length: mineCount }, (_, offset) => {
      const z = gateZ(offset + 1);
      const mine = new Vector3(mineStartX, 0, z + mineStartOffsetZ);
      return {
        number: offset + 1, gate: new Vector3(railX, 0, z), mine,
        station: new Vector3(mine.x + safeWidth / 2, 0, mine.z + mineSize / 2),
        orePositions: Array.from({ length: mineCapacity }, (_, spot) => new Vector3(
          mine.x + safeWidth + (spot % 5 + 0.5) * oreAreaSize / 5, 0.52,
          mine.z + safeWidth + (Math.floor(spot / 5) + 0.5) * oreAreaSize / rows,
        )),
      };
    }),
  };
};

export function isInMine(origin: Vector3, position: Vector3) {
  return position.x >= origin.x && position.x <= origin.x + mineSize &&
    position.z >= origin.z && position.z <= origin.z + mineSize;
}

export function isInOreArea(origin: Vector3, position: Vector3) {
  return position.x >= origin.x + safeWidth && position.x <= origin.x + safeWidth + oreAreaSize &&
    position.z >= origin.z + safeWidth && position.z <= origin.z + safeWidth + oreAreaSize;
}

export function knockbackLanding(origin: Vector3, position: Vector3, away: Vector3) {
  const minX = origin.x + safeWidth;
  const minZ = origin.z + safeWidth;
  const exitX = away.x === 0 ? Infinity : (minX + (away.x > 0 ? oreAreaSize : 0) - position.x) / away.x;
  const exitZ = away.z === 0 ? Infinity : (minZ + (away.z > 0 ? oreAreaSize : 0) - position.z) / away.z;
  const travel = Math.min(exitX, exitZ) + safeWidth / 2;
  return new Vector3(position.x + away.x * travel, 0, position.z + away.z * travel);
}

export function buildWorld(
  scene: Scene,
  rules: Rules,
  track: ReturnType<typeof createTrack>,
  onWeaponUpgrade: (index: number, all: boolean) => void,
) {
  const { mutationIncome, mineLevel } = rules;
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

  function worldText(name: string, fontSize: number, color: string) {
    const label = new TextBlock(name);
    label.color = color;
    label.fontSize = fontSize;
    label.fontWeight = "bold";
    label.outlineColor = "#141B28";
    label.outlineWidth = 5;
    return label;
  }

  function worldLabel(name: string, width: number, textureWidth: number, textureHeight: number, fontSize: number, color: string) {
    const mesh = MeshBuilder.CreatePlane(name, { width, height: width * textureHeight / textureWidth }, scene);
    mesh.billboardMode = Mesh.BILLBOARDMODE_ALL;
    mesh.isPickable = false;
    const gui = AdvancedDynamicTexture.CreateForMesh(mesh, textureWidth, textureHeight, false);
    const label = worldText(name, fontSize, color);
    gui.addControl(label);
    return { mesh, gui, label };
  }

  function weaponHud() {
    const { mesh, gui, label } = worldLabel("武器信息", 2.2, 512, 188, 40, "#FFF1CB");
    label.top = "24px";

    const stats = new StackPanel("武器属性");
    stats.isVertical = false;
    stats.height = "60px";
    stats.top = "12px";
    stats.spacing = 20;
    stats.verticalAlignment = Control.VERTICAL_ALIGNMENT_TOP;
    gui.addControl(stats);

    const quality = worldText("品质", 40, "#D6A6FF");
    const level = worldText("等级", 40, "#9AEB95");
    const size = worldText("体型", 40, "#FFE074");
    for (const field of [quality, level, size]) {
      field.resizeToFit = true;
      stats.addControl(field);
    }
    return { mesh, label, quality, level, size };
  }

  function sign(name: string, x: number, y: number, z: number, width: number, color: string) {
    const { mesh, label } = worldLabel(name, width, 512, 128, 56, color);
    mesh.position.set(x, y, z);
    label.text = name;
    signs.push(mesh);
  }

  const sandboxLength = 70;
  box("沙盘", 0, -0.32, sandboxEnd - sandboxLength / 2, 46, 0.64, sandboxLength, "#29384A", true);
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


  box("玩家升级台", upgradeStand.x, 0.15, upgradeStand.z, 3.5, 0.3, 2.8, "#478B80", true);
  sign("玩家升级", upgradeStand.x, 2.35, upgradeStand.z, 3.6, "#BDF7E3");

  const accent = "#72DCCC";
  const trackWidth = trackRight - trackLeft;
  const trackCenter = (trackLeft + trackRight) / 2;
  const length = track.end - sandboxEnd;
  const middle = (track.end + sandboxEnd) / 2;
  box("矿区通道", (railRoadRight + trackRight) / 2, -0.32, middle, trackRight - railRoadRight, 0.64, length, "#35495B", true);
  for (const edge of [trackLeft, trackRight]) {
    box("矿区护墙", edge, 2.7, (19 + track.end) / 2, 0.58, 5.4, track.end - 19, "#294153", true);
  }
  box("轨道安全护栏", trackCenter, 2.7, sandboxEnd, trackWidth + 0.6, 5.4, trackEntranceWallDepth, "#294153", true).isVisible = false;
  box("终点护栏", trackCenter, 2.7, track.end, trackWidth + 0.6, 5.4, 0.55, "#294153", true);
  let railMeshes: Mesh[] = [];
  function updateRails(gaps: readonly RailGap[]) {
    railMeshes.forEach((mesh) => mesh.dispose());
    railMeshes = [];
    railLanes.forEach((laneX, lane) => {
      const sleepers: Mesh[] = [];
      function railSegment(from: number, to: number) {
        const middle = (from + to) / 2;
        const length = to - from;
        // The sandbox already supports the station tracks up to the corridor entrance.
        const bedStart = Math.max(from, sandboxEnd);
        if (to > bedStart) {
          railMeshes.push(box("轨道路基", laneX, -0.32, (bedStart + to) / 2, railLaneWidth, 0.64, to - bedStart, "#35495B", true));
        }
        for (const x of [laneX - 0.7, laneX + 0.7]) {
          railMeshes.push(box("矿车钢轨", x, 0.09, middle, 0.14, 0.16, length, "#A5B5C0"));
        }
        for (let z = from + 0.7; z < to - 0.35; z += 2.4) {
          sleepers.push(box("轨枕", laneX, 0.04, z, 2.1, 0.08, 0.25, "#6F5242"));
        }
      }

      let from = trackStart - 2;
      for (const gap of gaps) {
        if (gap.lane !== lane) continue;
        railSegment(from, gap.start);
        for (const edge of [gap.start - 0.13, gap.end + 0.13]) {
          railMeshes.push(box("断轨警示", laneX, 0.1, edge, railLaneWidth - 0.1, 0.2, 0.26, "#F6A451"));
        }
        from = gap.end;
      }
      railSegment(from, track.end);
      const merged = Mesh.MergeMeshes(sleepers);
      if (merged) railMeshes.push(merged);
    });
  }
  sign("基地 · 矿车站", baseStation.x, 2.6, baseStation.z, 5.5, accent);
  const cart = box("矿车底板", railX, 0.35, baseStation.z, 1.64, 0.3, 2.25, "#544338");
  for (const x of [-0.83, 0.83]) {
    box("矿车挡板", x, 0.28, 0, 0.16, 0.5, 2.25, "#AB7949").parent = cart;
    for (const z of [-0.72, 0.72]) box("矿车车轮", x, -0.15, z, 0.23, 0.35, 0.42, "#2C3036").parent = cart;
  }
  for (const z of [-1.05, 1.05]) box("矿车挡板", 0, 0.26, z, 1.65, 0.45, 0.16, "#AB7949").parent = cart;
  const trackDisplays = track.stages.map(({ gate, mine, number, orePositions, station }) => {
    const wall = box("矿石门 " + number, trackCenter, 2.6, gate.z, trackWidth, 5.6, 0.8, "#695147", true);
    if (number > 1) sign("矿车力量 " + formatDisplayNumber(mineLevel(number)) + " 级", railX, 5.9, gate.z, 6.4, "#FFF1CB");
    const centerX = mine.x + mineSize / 2;
    const centerZ = mine.z + mineSize / 2;
    box("安全区地面", centerX, 0.025, centerZ, mineSize, 0.05, mineSize, "#387E75");
    box("刷矿区边界", centerX, 0.035, centerZ, oreAreaSize + 0.28, 0.07, oreAreaSize + 0.28, "#D59A62");
    box("刷矿区地面", centerX, 0.045, centerZ, oreAreaSize, 0.09, oreAreaSize, "#564539");
    box("车站站台", (station.x + railRoadRight) / 2, 0.027, station.z, station.x - railRoadRight, 0.054, 4.6, "#65878A");
    sign("第 " + number + " 站 · 安全区", station.x, 2.4, station.z + 2.4, 5.2, accent);
    sign("刷矿区", centerX, 2.15, mine.z + safeWidth + 0.7, 4.6, "#FFB58A");

    const guard = box("矿区守卫 " + number, centerX, 0.65, centerZ, 1.15, 1.30, 0.86, "#734048");
    const head = box("守卫头部", 0, 0.74, 0.05, 0.89, 0.66, 0.77, "#A65655");
    head.parent = guard;
    for (const x of [-0.22, 0.22]) {
      box("守卫眼睛", x, 0.79, 0.45, 0.17, 0.12, 0.08, "#F7BF69").parent = guard;
    }
    guard.setEnabled(false);
    for (const [dx, dz, size] of [[7.8, 7, 0.8], [10, 12, 0.5], [19.5, 22, 0.75], [21.8, 13.5, 0.6]]) {
      const stone = MeshBuilder.CreatePolyhedron("岩石", { type: 1, size }, scene);
      stone.position.set(mine.x + dx, size * 0.23, mine.z + dz);
      stone.scaling.set(1.15, 0.58, 0.87);
      stone.rotation.y = dx;
      stone.material = material("#82766B");
      stone.isPickable = false;
    }
    const crystals = orePositions.map((position, spot) => {
      const crystal = MeshBuilder.CreatePolyhedron(`矿石 ${number}-${spot + 1}`, { type: 1, size: 0.68 }, scene);
      crystal.position.copyFrom(position);
      crystal.scaling.y = 1.28;
      crystal.rotation.set(0.12, spot * 0.8, 0.18);
      crystal.isPickable = false;
      crystal.setEnabled(false);
      return crystal;
    });
    return { number, mine, wall, guard, crystals, maximumHealth: rules.oreHealth(number), visibleSpots: undefined as readonly MineSpot[] | undefined };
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

  function slotUpgradePanel(index: number) {
    const point = slots[index];
    const mesh = MeshBuilder.CreatePlane(`武器槽位 ${index + 1} 升级按钮`, { width: 2.4, height: 0.45 }, scene);
    mesh.position.set(point.x, 1.05, point.z + 2.08);
    mesh.rotation.y = Math.PI;
    const gui = AdvancedDynamicTexture.CreateForMesh(mesh, 512, 96);
    const buttons = [false, true].map((all) => {
      const label = all ? "一键升级" : "升级 +1";
      const button = Button.CreateSimpleButton(label, label);
      button.width = 0.47;
      button.height = 0.86;
      button.left = all ? "128px" : "-128px";
      button.background = all ? "#206966" : "#284E71";
      button.disabledColor = "#CAD3DC";
      button.disabledColorItem = "#374558";
      button.color = "#F1F6FD";
      button.thickness = 2;
      button.cornerRadius = 12;
      button.isPointerBlocker = true;
      const text = button.textBlock!;
      text.fontFamily = "Microsoft YaHei UI, sans-serif";
      text.fontSize = 40;
      text.fontWeight = "700";
      gui.addControl(button);
      button.onPointerClickObservable.add(({ buttonIndex }) => {
        if (buttonIndex === 0 && button.isEnabled) onWeaponUpgrade(index, all);
      });
      return button;
    });
    return { mesh, buttons };
  }

  const displays = slots.map((point, index) => {
    const edge = index % 10 >= 8 ? "#56B2AA" : "#658BA7";
    const pad = box("收款踏板", point.x, 0.065, point.z + 1.34, 1.28, 0.13, 0.89, "#527364");
    box("展示槽位底座", point.x, 0.17, point.z, 2.12, 0.34, 1.55, edge);
    const top = box("展示槽位面板", point.x, 0.35, point.z, 1.92, 0.12, 1.37, "#728FA8");
    const item = box("成品方块", point.x, 1.0, point.z, 0.5, 0.66, 0.5, "#E9D19B");
    sign(`${index + 1}${index % 10 >= 8 ? " 安全" : ""}`, point.x, 0.85, point.z + 0.78, 1.05, "#E6F1FD");
    return {
      pad, top, item, hud: null as ReturnType<typeof weaponHud> | null,
      upgrades: null as ReturnType<typeof slotUpgradePanel> | null,
    };
  });
  sign("武器槽位", 0, 2.7, -29.5, 3.4, "#B1D9F5");

  const preview = box("工坊展示方块", 0, 0, 0, 0.48, 0.72, 0.48, "#F9BD48");
  let blankHud: ReturnType<typeof worldLabel> | undefined;
  const looseCrystals: Mesh[] = [];
  const oreLabels: ReturnType<typeof worldLabel>[] = [];
  const carriedCrystal = MeshBuilder.CreatePolyhedron("搬运中的矿石", { type: 1, size: 0.4 }, scene);
  carriedCrystal.isPickable = false;
  carriedCrystal.setEnabled(false);
  return {
    cart,
    updateRails,
    moveCart(x: number, z: number, y = 0) {
      cart.position.set(x, 0.35 + y, z);
      cart.rotation.x = Math.max(-0.58, y * 0.24);
    },
    updateGuards(time: number, dt: number, nearbyStage: number | undefined, target?: { stage: number; position: Vector3 }) {
      let activeGuard: Vector3 | undefined;
      for (const { number, mine, guard } of trackDisplays) {
        const nearby = nearbyStage !== undefined && Math.abs(number - nearbyStage) <= 2;
        guard.setEnabled(nearby);
        if (!nearby) continue;
        const phase = time * 0.13 + number;
        const halfSize = mineSize / 2;
        const patrolRadius = oreAreaSize / 2 - 1.25;
        const chase = target?.stage === number ? target.position : undefined;
        const minX = mine.x + safeWidth + guardEdgeMargin;
        const minZ = mine.z + safeWidth + guardEdgeMargin;
        const maxX = mine.x + mineSize - safeWidth - guardEdgeMargin;
        const maxZ = mine.z + mineSize - safeWidth - guardEdgeMargin;
        const x = chase ? Math.max(minX, Math.min(maxX, chase.x)) : mine.x + halfSize + patrolRadius * Math.sin(phase);
        const z = chase ? Math.max(minZ, Math.min(maxZ, chase.z)) : mine.z + halfSize + patrolRadius * Math.sin(phase * 0.73);
        const dx = x - guard.position.x;
        const dz = z - guard.position.z;
        const distance = Math.hypot(dx, dz);
        if (distance > 0.001) {
          const fraction = Math.min(1, (chase ? guardChaseSpeed : guardPatrolSpeed) * dt / distance);
          guard.position.x += dx * fraction;
          guard.position.z += dz * fraction;
          guard.rotation.y = Math.atan2(dx, dz);
        }
        if (chase) activeGuard = guard.position;
      }
      return activeGuard;
    },
    updateDroppedOres(drops: readonly DroppedOre[]) {
      drops.forEach(({ ore, position }, index) => {
        const mesh = looseCrystals[index] ??= MeshBuilder.CreatePolyhedron("掉落矿石", { type: 1, size: 0.46 }, scene);
        mesh.position.set(position[0], position[1] + 0.4, position[2]);
        mesh.material = material(mutations[ore.mutation].color);
        mesh.isPickable = false;
        mesh.setEnabled(true);
      });
      for (let i = drops.length; i < looseCrystals.length; i++) looseCrystals[i].setEnabled(false);
    },
    updateStages(openThrough: number, mines: readonly MineSpot[][]) {
      for (const display of trackDisplays) {
        const { number, wall, crystals } = display;
        const open = number <= openThrough;
        wall.setEnabled(!open);
        const spots = open ? mines[number - 1] : undefined;
        if (spots === display.visibleSpots) continue;
        display.visibleSpots = spots;
        crystals.forEach((crystal, index) => {
          const spot = spots?.[index];
          const present = spot && "mutation" in spot;
          crystal.setEnabled(Boolean(present));
          if (present) crystal.material = material(mutations[spot.mutation].color);
        });
      }
    },
    updateOreLabels(playerPosition: Vector3) {
      let used = 0;
      for (const { number, crystals, maximumHealth, visibleSpots } of trackDisplays) {
        visibleSpots?.forEach((spot, index) => {
          const { position } = crystals[index];
          if (!("mutation" in spot) || Vector3.DistanceSquared(playerPosition, position) > 11 ** 2) return;
          const hud = oreLabels[used] ??= worldLabel("矿石信息", 2.25, 384, 136, 38, "#FFF1CB");
          hud.mesh.setEnabled(true);
          hud.mesh.position.set(position.x, position.y + 1.05, position.z);
          hud.label.text = `矿${number} · ${mutationLabel(spot.mutation, mutationIncome[spot.mutation])}\n血量 ${formatDisplayNumber(spot.health ?? maximumHealth)}/${formatDisplayNumber(maximumHealth)}`;
          hud.label.color = spot.mutation === 0 ? "#FFF1CB" : mutations[spot.mutation].color;
          used++;
        });
      }
      for (let i = used; i < oreLabels.length; i++) oreLabels[i].mesh.setEnabled(false);
    },
    updateCarriedOre(position: Vector3, ore: Ore | null) {
      carriedCrystal.setEnabled(ore !== null);
      if (ore) {
        carriedCrystal.position.set(position.x, position.y + 2.55, position.z);
        carriedCrystal.material = material(mutations[ore.mutation].color);
      }
    },
    updateWorkshop(point: Vector3, item: { mutation: number; size: number; stage?: number; quality?: number } | null, swing: number) {
      preview.setEnabled(item !== null);
      if (item) {
        preview.position.set(point.x, 1.35 + item.size * 0.004, point.z);
        preview.scaling.setAll(item.size / 100);
        preview.material = material(mutations[item.mutation].color);
      }
      if (item?.stage !== undefined && item.quality === undefined) {
        const hud = blankHud ??= worldLabel("剑胚信息", 2.9, 448, 128, 37, "#FFF1CB");
        hud.mesh.setEnabled(true);
        hud.mesh.position.set(point.x, Math.max(3.65, preview.position.y + 0.36 * preview.scaling.y + 0.42), point.z);
        hud.label.text = `${formatDisplayNumber(item.stage)} 级剑胚\n体型 ${formatDisplayNumber(item.size)}% · ${mutationLabel(item.mutation, mutationIncome[item.mutation])}`;
      } else {
        blankHud?.mesh.setEnabled(false);
      }
      hammer.position.y = 1.88 - 0.50 * swing;
      hammer.rotation.z = -1.22 * swing;
    },
    updateSlot(index: number, unlocked: boolean, weapon: Weapon | null, cash: number, income: number, canUpgrade: boolean) {
      const display = displays[index];
      const { pad, top, item } = display;
      top.material = material(unlocked ? "#728FA8" : "#393C51");
      pad.material = material(cash >= 1 ? "#57D47A" : "#527364");
      item.setEnabled(weapon !== null);
      if (unlocked && weapon) {
        const panel = display.upgrades ??= slotUpgradePanel(index);
        panel.mesh.setEnabled(true);
        for (const button of panel.buttons) button.isEnabled = canUpgrade;
      } else {
        display.upgrades?.mesh.setEnabled(false);
      }
      if (!weapon) {
        display.hud?.mesh.setEnabled(false);
        return;
      }
      item.material = material(mutations[weapon.mutation].color);
      item.scaling.setAll(weapon.size / 100);
      item.position.y = 0.45 + 0.33 * item.scaling.y;
      const hud = display.hud ??= weaponHud();
      hud.mesh.setEnabled(true);
      hud.mesh.position.copyFrom(item.position);
      hud.mesh.position.y += 0.33 * item.scaling.y + 0.58;
      hud.quality.text = `Q.${weapon.quality}`;
      hud.level.text = `Lv.${weapon.level}`;
      hud.size.text = `${weapon.size}%`;
      hud.label.text = [
        `${mutations[weapon.mutation].name} x ${mutationIncome[weapon.mutation]}`,
        `${formatDisplayNumber(income)}/S`,
      ].join("\n");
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
