import { ArcRotateCamera, UniversalCamera, Vector3 } from "@babylonjs/core";
import {
  cameraModes, createBarbarianAvatar, createCameraController, createCharacterController, createGameplayRuntime,
  type CameraMode, type GameplayHost,
} from "@game-simulator/gameplay";
import { createProjectAudio } from "./Audio";
import { ProjectBaseline } from "./Baseline";
import { formatCoinAmount, formatDisplayNumber } from "./DisplayNumber";
import { ProjectGm } from "./Gm";
import { buildHud } from "./Hud";
import { blankInventoryItem, oreInventoryItem, weaponInventoryItem } from "./Inventory";
import { centerLane, createRailGaps, crossesGap, railLanes } from "./Rail";
import { MAX_FORGE_STEP, forgeProbabilities, forgeQuality, hammerSeconds, mutationLabel, mutations, readRules, type PlayerUpgradeKind } from "./Rules";
import { spawnPosition, State, type MineSpot } from "./State";
import { stageLength } from "./Stages";
import { baseStation, buildWorld, createTrack, furnace, isInMine, isInOreArea, knockbackLanding, slots, upgradeStand, workbench } from "./World";

type Mode = "walk" | "upgrades" | "smelt" | "forge" | "slot";

const hammerFeedback = {
  success: "敲击成功，打造进度 +1。", unchanged: "打造进度维持不变。", broken: "破损出炉，仍可领取成品。",
  destroyed: "这次敲击使武器损毁。", max: "达到最高品质，自动出炉！",
};
const slotInteractionDistance = 1.85;
const upgradeInteractionDistance = 3.2;
const furnaceInteractionDistance = 3;
const mineInteractionDistance = 2.1;
const walkSpeed = 7.2;
const stationStopDistance = 2.2;
const laneChangeSpeed = 15;
const cartKeys = new Set(["KeyW", "KeyS", "ArrowUp", "ArrowDown"]);
const laneKeys = new Map([["KeyA", -1], ["ArrowLeft", -1], ["KeyD", 1], ["ArrowRight", 1]]);
const upgradeOptions = [
  { kind: "income", label: "收益倍率" },
  { kind: "forging", label: "锻造" },
  { kind: "strength", label: "矿车力量" },
  { kind: "speed", label: "矿车速度" },
] as const satisfies readonly { kind: PlayerUpgradeKind; label: string }[];

export async function createProject(container: HTMLElement, host?: GameplayHost) {
  const state = new State(await readRules(host));
  const { mineLevel, upgrades } = state.rules;
  const runtime = createGameplayRuntime(container);
  const { canvas, scene, inventory, interactions, settings } = runtime;
  const playSound = createProjectAudio(scene);
  const { mineCapacity } = state.rules;
  const track = createTrack(mineCapacity, state.rules.mineCount);
  const world = buildWorld(scene, state.rules, track);
  const stations = [baseStation, ...track.stages.map(({ station }) => station)];
  type Stage = typeof track.stages[number];
  const spawn = Vector3.FromArray(spawnPosition);
  const player = createCharacterController(scene, canvas, spawn);
  const avatar = await createBarbarianAvatar(scene);
  const cameras = createCameraController(scene, canvas);
  const focus = () => canvas.focus({ preventScroll: true });
  const hud = buildHud(scene, focus);

  let mode: Mode = "walk";
  let previousCamera: CameraMode = "third-person";
  let activeSlot = 0;
  let time = 0;
  let hammerTime = 0;
  let alternateHammer = false;
  let mining: { stage: number; index: number; elapsed: number; batchAt: number } | null = null;
  let notice = "";
  let noticeUntil = 0;
  let cartZ = baseStation.z;
  let cartLane = centerLane;
  let cartX = railLanes[centerLane];
  let fallTime: number | null = null;
  let railSpeed = state.rules.cartSpeed(state.data.speedLevel);
  let railGaps = createRailGaps(track.stages.length, railSpeed);
  world.updateRails(railGaps);
  let riding = false;
  let returning = false;
  let blockedStage = 0;
  const heldCartKeys = new Set<string>();
  let knockback: { start: Vector3; end: Vector3; elapsed: number; duration: number } | null = null;

  function notify(message: string, log = false) {
    notice = message;
    noticeUntil = time + 3.5;
    if (log) host?.print(message);
  }

  function setCamera(camera: CameraMode) {
    if (camera !== "first-person") previousCamera = camera;
    cameras.setMode(camera, player.yaw);
    cameras.update(player.position);
    avatar.root.setEnabled(camera !== "first-person");
  }
  settings.bindFirstPerson({
    getEnabled: () => cameras.mode === "first-person",
    setEnabled: (enabled) => setCamera(enabled ? "first-person" : previousCamera),
  });

  function refreshInventory(select?: number) {
    const { ores, blanks, weapons } = state.data;
    const { mutationIncome } = state.rules;
    inventory.setItems([
      ...ores.map((ore) => oreInventoryItem(ore, mutationIncome[ore.mutation])),
      ...blanks.map((blank) => blankInventoryItem(blank, mutationIncome[blank.mutation])),
      ...weapons.map((weapon) => weaponInventoryItem(weapon, state.income(weapon), mutationIncome[weapon.mutation])),
    ]);
    if (select !== undefined) inventory.select(String(select));
  }

  function selected<T extends { id: number }>(items: T[]) {
    return items.find(({ id }) => String(id) === inventory.selectedItem?.id) ?? items[0];
  }

  function switchMode(next: Mode) {
    mode = next;
    mining = null;
    player.setMovementEnabled(next !== "forge" && !riding && !knockback);
    interactions.setPromptsEnabled(next === "walk" && !riding && !knockback);
    focus();
  }

  function leave() {
    if (mode === "forge" && hammerTime > 0) return;
    switchMode("walk");
  }

  function teleportForward(position: Vector3) {
    player.teleport(position, 0);
    const camera = scene.activeCamera;
    if (camera instanceof ArcRotateCamera) {
      camera.alpha = -Math.PI / 2;
    } else if (camera instanceof UniversalCamera) {
      camera.rotation.set(0, 0, 0);
    }
    cameras.update(player.position);
  }

  function stationAtCart() {
    return stations.find(({ z }, index) => index <= state.data.openedThrough && Math.abs(cartZ - z) <= stationStopDistance);
  }

  function boardCart(station: Vector3) {
    if (stationAtCart() !== station) return;
    cartZ = station.z;
    riding = true;
    blockedStage = 0;
    switchMode("walk");
    teleportForward(new Vector3(cartX, 0.51, cartZ));
  }

  function dismountCart() {
    const station = stationAtCart();
    if (!riding || returning || fallTime !== null || !station) return;
    cartZ = station.z;
    cartX = railLanes[cartLane];
    riding = false;
    heldCartKeys.clear();
    if (station === baseStation) {
      returnToBase(baseStation);
    } else {
      switchMode("walk");
      player.teleport(station);
    }
  }

  function startReturn() {
    if (!riding || returning || fallTime !== null || cartZ <= baseStation.z) return;
    returning = true;
    blockedStage = 0;
    heldCartKeys.clear();
    focus();
  }

  function driveCart(dt: number) {
    if (fallTime !== null) {
      fallTime += dt;
      if (fallTime >= 0.8) {
        respawnAfterFall();
      } else {
        player.teleport(new Vector3(cartX, 0.51 - 13 * fallTime ** 2, cartZ), 0);
      }
      return;
    }

    let direction = returning ? -1 : Number(heldCartKeys.has("KeyW") || heldCartKeys.has("ArrowUp"))
      - Number(heldCartKeys.has("KeyS") || heldCartKeys.has("ArrowDown"));
    const speed = railSpeed;
    if (returning) {
      const gap = railGaps.filter(({ start, end }) => start <= cartZ && end >= cartZ - speed * 0.65).at(-1);
      if (gap?.lane === cartLane) cartLane = cartLane === centerLane ? centerLane + 1 : centerLane;
      if (gap && Math.abs(railLanes[cartLane] - cartX) > 0.05) direction = 0;
    }
    const laneStep = laneChangeSpeed * dt;
    const nextX = cartX + Math.max(-laneStep, Math.min(laneStep, railLanes[cartLane] - cartX));
    let next = Math.max(baseStation.z, Math.min(track.end - 1.4, cartZ + direction * speed * dt));
    if (direction < 0) blockedStage = 0;
    if (direction > 0) {
      for (const { gate, number } of track.stages) {
        const stopAt = gate.z - 1.55;
        if (number <= state.data.openedThrough || next < stopAt) continue;
        if (state.openGate(number)) {
          playSound("stone");
          notify("撞开第 " + number + " 矿区的矿石门。", true);
        } else {
          next = stopAt;
          if (blockedStage !== number) notify("矿车力量不足 · 矿石门需要 " + formatDisplayNumber(mineLevel(number)) + " 级。");
          blockedStage = number;
        }
        break;
      }
    }
    if (returning && next === baseStation.z) {
      returnToBase(baseStation);
      return;
    }
    if (railGaps.some((gap) => crossesGap(gap, cartX, cartZ, nextX, next))) {
      state.data.carriedOre = null;
      heldCartKeys.clear();
      fallTime = 0;
      notify("矿车掉进了断轨！");
    }
    cartX = nextX;
    cartZ = next;
    player.teleport(new Vector3(cartX, 0.51, cartZ), 0);
  }

  const cartInput = new AbortController();
  const inputOptions = { signal: cartInput.signal };
  canvas.addEventListener("keydown", (event) => {
    const laneDirection = laneKeys.get(event.code);
    if (!riding || (!cartKeys.has(event.code) && laneDirection === undefined && event.code !== "KeyE")) return;
    event.preventDefault();
    event.stopImmediatePropagation();
    if (returning || fallTime !== null) return;
    if (event.code === "KeyE") {
      if (!event.repeat) dismountCart();
    } else if (laneDirection !== undefined) {
      if (!event.repeat) cartLane = Math.max(0, Math.min(railLanes.length - 1, cartLane + laneDirection));
    } else {
      heldCartKeys.add(event.code);
    }
  }, { ...inputOptions, capture: true });
  window.addEventListener("keyup", (event) => heldCartKeys.delete(event.code), inputOptions);
  window.addEventListener("blur", () => heldCartKeys.clear(), inputOptions);
  canvas.addEventListener("blur", () => heldCartKeys.clear(), inputOptions);
  scene.onDisposeObservable.addOnce(() => cartInput.abort());

  function returnToBase(arrival = spawn) {
    riding = false;
    returning = false;
    fallTime = null;
    knockback = null;
    cartZ = baseStation.z;
    cartLane = centerLane;
    cartX = railLanes[centerLane];
    blockedStage = 0;
    heldCartKeys.clear();
    switchMode("walk");
    teleportForward(arrival);
    const ore = state.deliverOre();
    if (ore) {
      playSound("collect");
      refreshInventory(ore.id);
      notify(`已带回 ${formatDisplayNumber(ore.stage)} 级${mutations[ore.mutation].name}矿石。`, true);
    }
  }

  function respawnAfterFall() {
    state.data.carriedOre = null;
    returnToBase();
    notify("坠落身亡，已在基地重生。", true);
  }

  function updateKnockback(dt: number) {
    if (!knockback) return 0;
    knockback.elapsed += dt;
    const { start, end, elapsed, duration } = knockback;
    const progress = Math.min(1, elapsed / duration);
    const position = Vector3.Lerp(start, end, progress * (2 - progress));
    position.y = start.y * (1 - progress) + 4 * 2.15 * progress * (1 - progress);
    player.teleport(position);
    if (progress === 1) {
      knockback = null;
      switchMode("walk");
    }
    return Math.sin(Math.PI * progress);
  }

  function startMining(stage: number, index: number) {
    if (state.data.carriedOre || (mining?.stage === stage && mining.index === index)) return;
    mining = { stage, index, elapsed: 0, batchAt: state.data.mineRefreshAt };
  }

  function updateMining(dt: number, now: number, mine: Stage | undefined) {
    const target = mining;
    if (!target) return;
    if (mode !== "walk" || !mine || target.stage !== mine.number || target.batchAt !== state.data.mineRefreshAt ||
        Vector3.DistanceSquared(player.position, mine.orePositions[target.index]) > mineInteractionDistance ** 2) {
      mining = null;
      return;
    }
    target.elapsed += dt;
    while (target.elapsed + 1e-9 >= state.rules.mineHitSeconds) {
      target.elapsed -= state.rules.mineHitSeconds;
      const health = state.hitOre(target.stage, target.index, now);
      if (health === undefined) {
        mining = null;
        return;
      }
      playSound(health === 0 ? "forgeDamage" : "stone");
      if (health === 0) {
        mining = null;
        notify("矿石已碎，带回基地后会存入背包。", true);
        return;
      }
    }
  }

  function openSmelt() {
    if (!state.data.smelting && !state.data.ores.length) {
      notify("先采集一块矿石带回基地。");
      return;
    }
    switchMode("smelt");
  }

  function openForge() {
    const { blanks, forging, forged } = state.data;
    if (!forging && !forged && !blanks.length) {
      notify("先在熔炉制成剑胚。");
      return;
    }
    switchMode("forge");
  }

  function beginHammer() {
    if (hammerTime === 0 && state.data.forging) hammerTime = hammerSeconds;
  }

  const close = { label: "离开", run: leave };
  const smelt = { label: "出炉 · 锁定体型", run: () => {
    state.lockSmelting();
    if (state.data.smelting?.result) playSound("smelt");
  } };
  const claimBlank = {
    label: "领取剑胚",
    run: () => {
      const blank = state.claimBlank();
      if (!blank) return;
      refreshInventory(blank.id);
      leave();
      notify(`剑胚入包 · ${formatDisplayNumber(blank.stage)} 级 · 体型 ${formatDisplayNumber(blank.size)}%`, true);
    },
  };
  const claimWeapon = {
    label: "收下武器",
    run: () => {
      const weapon = state.claimWeapon();
      if (!weapon) return;
      playSound("equip");
      refreshInventory(weapon.id);
      leave();
      notify(`拿到品质 ${formatDisplayNumber(weapon.quality)} 的武器，可以摆进基地槽位。`, true);
    },
  };

  interactions.addPrompt({
    position: upgradeStand, actionText: "查看", objectText: "玩家升级", maxActivationDistance: upgradeInteractionDistance,
    onTriggered: () => switchMode("upgrades"),
  });
  interactions.addZone({
    position: upgradeStand, radius: upgradeInteractionDistance,
    onExit: () => { if (mode === "upgrades") leave(); },
  });

  const stationPrompts = stations.map((station) => interactions.addPrompt({
    position: station, actionText: "乘坐", objectText: "矿车", maxActivationDistance: 3,
    onTriggered: () => boardCart(station),
  }));
  const dropPrompts: { id: number; prompt: ReturnType<typeof interactions.addPrompt> }[] = [];

  function updateDropPrompts(mine: Stage | undefined) {
    const drops = mine ? state.data.droppedOres.filter(({ position }) => isInMine(mine.mine, Vector3.FromArray(position))) : [];
    if (drops.length === dropPrompts.length && drops.every(({ ore }, index) => ore.id === dropPrompts[index].id)) return;
    for (const { prompt } of dropPrompts) prompt.dispose();
    dropPrompts.length = 0;
    for (const { ore, position } of drops) {
      dropPrompts.push({ id: ore.id, prompt: interactions.addPrompt({
        position: Vector3.FromArray(position), actionText: "拾取", objectText: "掉落的矿石", maxActivationDistance: mineInteractionDistance,
        onTriggered: () => {
          if (state.pickUpDroppedOre(ore.id)) {
            mining = null;
            playSound("collect");
          }
        },
      }) });
    }
  }
  let activeSpots: readonly MineSpot[] | undefined;
  let orePrompts: ReturnType<typeof interactions.addPrompt>[] = [];

  function updateOrePrompts(stage: Stage | undefined) {
    const spots = stage && state.data.mines[stage.number - 1];
    if (spots === activeSpots) return;
    activeSpots = spots;
    orePrompts.forEach((prompt) => prompt.dispose());
    orePrompts = stage && spots ? spots.flatMap((spot, index) => "mutation" in spot ? [interactions.addPrompt({
      position: stage.orePositions[index], actionText: "开采",
      objectText: `矿${stage.number} · ${mutationLabel(spot.mutation, state.rules.mutationIncome[spot.mutation])}`,
      maxActivationDistance: mineInteractionDistance, onTriggered: () => startMining(stage.number, index),
    })] : []) : [];
  }

  interactions.addPrompt({
    position: furnace, actionText: "使用", objectText: "熔炉", maxActivationDistance: furnaceInteractionDistance,
    onTriggered: openSmelt,
  });
  interactions.addZone({
    position: furnace, radius: furnaceInteractionDistance,
    onExit: () => { if (mode === "smelt") leave(); },
  });
  interactions.addPrompt({ position: workbench, actionText: "使用", objectText: "锻造台", maxActivationDistance: 3.0, onTriggered: openForge });
  slots.forEach((point, index) => {
    interactions.addPrompt({
      position: point, actionText: "查看", objectText: `武器槽位 ${index + 1}`, maxActivationDistance: slotInteractionDistance,
      onTriggered: () => {
        activeSlot = index;
        switchMode("slot");
      },
    });
    interactions.addZone({
      position: point, radius: slotInteractionDistance,
      onExit: () => { if (mode === "slot" && activeSlot === index) leave(); },
    });
    interactions.addZone({
      position: point.add(new Vector3(0, 0, 1.34)), radius: 0.67,
      onEnter: () => {
        collectSlotCoins(index);
      },
    });
  });
  hud.bindDismount(dismountCart);
  hud.bindReturn(startReturn);

  function collectSlotCoins(index: number) {
    const amount = state.collect(index);
    if (!amount) return;
    playSound("collect");
    notify(`收取金币 +${formatCoinAmount(amount)}`, true);
  }

  function slotMenu() {
    const slot = state.data.slots[activeSlot];
    const index = activeSlot;
    const title = `武器槽位 ${index + 1}${index % 10 >= 8 ? " · 安全" : ""}`;
    if (!slot.unlocked) {
      const cost = state.rules.slotPrice(index + 1);
      return { title, text: `此槽位待解锁 · ${formatCoinAmount(cost)} 金币`, choices: [
        { label: "解锁槽位", disabled: state.data.coins < cost, run: () => { if (state.unlockSlot(index)) { playSound("upgrade"); notify("已解锁槽位。", true); } } },
        close,
      ] };
    }
    const carriedWeapon = selected(state.data.weapons);
    const weapon = slot.weapon;
    const price = weapon ? state.weaponPrice(weapon) : Infinity;
    const canUpgrade = Number.isFinite(price) && state.data.coins >= price;
    const text = weapon
      ? `品质 ${formatDisplayNumber(weapon.quality)} · 等级 ${formatDisplayNumber(weapon.level)} · ${formatDisplayNumber(state.income(weapon))} 金币/秒\n待收 ${formatCoinAmount(Math.floor(slot.cash))}`
      : "将背包里的成品摆在这里，开始产出金币。";
    return { title, text, choices: [
      {
        label: carriedWeapon ? `${weapon ? "换成" : "摆放"}品质 ${formatDisplayNumber(carriedWeapon.quality)} 武器` : "背包没有成品",
        disabled: !carriedWeapon,
        run: () => {
          if (carriedWeapon && state.putWeapon(index, carriedWeapon.id)) {
            playSound("equip");
            refreshInventory();
            notify("武器已入槽，正在产出金币。", true);
          }
        },
      },
      close,
      ...(weapon ? [
        { label: weapon.level >= state.rules.weaponMaxLevel ? "已满级" : `升级 · ${formatCoinAmount(price)} 金币`, disabled: !canUpgrade,
          run: () => { if (state.upgradeWeapon(index)) { playSound("upgrade"); notify("武器升级，金币产出提高。", true); } } },
        { label: "一键升级", disabled: !canUpgrade, run: () => {
          const levels = state.upgradeWeapon(index, true);
          if (levels) {
            playSound("upgrade");
            notify(`武器升了 ${formatDisplayNumber(levels)} 级，达到 ${formatDisplayNumber(weapon.level)} 级。`, true);
          }
        } },
        { label: "取回武器", run: () => { if (state.removeWeapon(index)) refreshInventory(weapon.id); } },
      ] : []),
      ...(slot.cash >= 1 ? [{ label: `收取 ${formatCoinAmount(Math.floor(slot.cash))} 金币`, run: () => collectSlotCoins(index) }] : []),
    ] };
  }

  function menu() {
    const data = state.data;
    if (mode === "smelt") {
      const job = data.smelting;
      const result = job?.result;
      const ore = selected(data.ores);
      return { title: "熔炉", text: result
        ? `${mutations[result.mutation].name}剑胚 · ${formatDisplayNumber(result.stage)} 级 · 体型 ${formatDisplayNumber(result.size)}%`
        : job ? "在合适的位置出炉。越靠右，剑胚体型越大。"
          : ore ? `${formatDisplayNumber(ore.stage)} 级${mutations[ore.mutation].name}矿石` : "背包没有矿石。",
        meter: job?.pointer, locked: Boolean(result),
        choices: [result ? claimBlank : job ? smelt : { label: "放入矿石", disabled: !ore, run: () => { if (ore && state.startSmelting(ore.id)) refreshInventory(); } }, close] };
    }
    if (mode === "forge") {
      const work = data.forging;
      const result = data.forged;
      if (result) return { title: result.broken ? "破损出炉" : "打造完成",
        text: `品质 ${formatDisplayNumber(result.quality)} · ${mutations[result.mutation].name} · 体型 ${formatDisplayNumber(result.size)}%`, choices: [claimWeapon, close] };
      if (work) {
        const rate = forgeProbabilities(work.blank.stage, work.forgeUpgradeLevel, work.forgeStep, work.legacyDifference)!;
        const chances = `成功 ${formatDisplayNumber(rate.success)}% · 不变 ${formatDisplayNumber(rate.unchanged)}% · 破损 ${formatDisplayNumber(rate.broken)}% · 消失 ${formatDisplayNumber(rate.destroy)}%`;
        const quality = forgeQuality(work.forgeUpgradeLevel, work.forgeStep, work.legacyOffset);
        const text = `打造 +${formatDisplayNumber(work.forgeStep)} / +${formatDisplayNumber(MAX_FORGE_STEP)} · 品质 ${formatDisplayNumber(quality)} · 剑胚 ${formatDisplayNumber(work.blank.stage)} 级\n${chances}`;
        return { title: "锻造台", text, choices: [
          { label: hammerTime > 0 ? "正在敲打…" : "敲打", disabled: hammerTime > 0, run: beginHammer },
          { label: "完成武器", disabled: hammerTime > 0, run: () => state.finishForge() },
          { ...close, disabled: hammerTime > 0 },
        ] };
      }
      const blank = selected(data.blanks);
      return { title: "锻造台", text: blank
        ? `${mutations[blank.mutation].name}剑胚 · ${formatDisplayNumber(blank.stage)} 级 · 体型 ${formatDisplayNumber(blank.size)}%`
        : "回熔炉制成新的剑胚，就可以再次打造。",
        choices: [...(blank ? [{ label: "放入剑胚", run: () => { state.startForging(blank.id); refreshInventory(); } }] : []), close] };
    }
    if (mode === "slot") return slotMenu();
    if (mode === "upgrades") {
      const levels = { income: data.incomeLevel, forging: data.forgingLevel, strength: data.strengthLevel, speed: data.speedLevel };
      return {
        title: "玩家升级",
        text: `收益倍率 ×${formatDisplayNumber(state.rules.playerIncome(data.incomeLevel))} · 锻造 ${formatDisplayNumber(data.forgingLevel)} 级\n矿车力量 ${formatDisplayNumber(data.strengthLevel)} 级 · 速度 ${formatDisplayNumber(data.speedLevel)}/${formatDisplayNumber(upgrades.speed.max)} 级（${formatDisplayNumber(state.rules.cartSpeed(data.speedLevel))} 单位/秒）`,
        choices: [...upgradeOptions.map(({ kind, label }) => {
          const level = levels[kind];
          const { max, price } = upgrades[kind];
          const full = level >= max;
          const cost = full ? Infinity : price(level);
          return {
            label: full ? `${label}已满级` : `${label}升至 ${formatDisplayNumber(level + 1)} 级 · ${formatCoinAmount(cost)} 金币`,
            disabled: full || data.coins < cost,
            run: () => {
              if (!state.upgradePlayer(kind)) return;
              playSound("upgrade");
              if (kind === "income") refreshInventory();
              notify(`${label}升至 ${formatDisplayNumber(level + 1)} 级。`, true);
            },
          };
        }), close],
      };
    }
    return null;
  }

  const baseline = new ProjectBaseline(state.toJSON());
  state.captureView = () => {
    if (fallTime !== null) return { position: spawn.asArray(), yaw: 0, camera: cameras.mode, cartZ: baseStation.z };
    const station = riding ? stations.filter(({ z }) => z <= cartZ + stationStopDistance).at(-1) ?? baseStation : undefined;
    return { position: (station ?? knockback?.end ?? player.position).asArray(), yaw: player.yaw, camera: cameras.mode, cartZ: station?.z ?? cartZ };
  };
  state.onRestore = (view) => {
    riding = false;
    returning = false;
    fallTime = null;
    knockback = null;
    blockedStage = 0;
    heldCartKeys.clear();
    cartZ = view.cartZ ?? baseStation.z;
    cartLane = centerLane;
    cartX = railLanes[centerLane];
    switchMode("walk");
    hammerTime = 0;
    noticeUntil = 0;
    player.teleport(Vector3.FromArray(view.position), view.yaw);
    world.moveCart(cartX, cartZ);
    setCamera(cameraModes.find((item) => item === view.camera) ?? "third-person");
    refreshInventory();
  };
  const gm = new ProjectGm();

  function update(dt: number) {
    time += dt;
    const now = Date.now();
    state.tick(dt, now);
    const data = state.data;
    const currentSpeed = state.rules.cartSpeed(data.speedLevel);
    if (currentSpeed !== railSpeed) {
      railSpeed = currentSpeed;
      railGaps = createRailGaps(track.stages.length, railSpeed);
      world.updateRails(railGaps);
    }
    if (hammerTime > 0) {
      hammerTime = Math.max(0, hammerTime - dt);
      if (hammerTime === 0) {
        const result = state.hammer();
        if (result) {
          playSound(alternateHammer ? "hammerAlt" : "hammer");
          alternateHammer = !alternateHammer;
          if (result === "success" || result === "max") playSound("forgeSuccess");
          if (result === "broken") playSound("forgeDamage");
          if (result === "destroyed") playSound("forgeBreak");
          notify(hammerFeedback[result], true);
        }
      }
    }
    const openThrough = Math.min(data.openedThrough, state.accessibleThrough());
    if (openThrough !== data.openedThrough) {
      data.openedThrough = openThrough;
      returnToBase();
    }
    let knockbackPose = 0;
    if (riding) {
      driveCart(dt);
    } else if (knockback) {
      knockbackPose = updateKnockback(dt);
    } else {
      const speed = data.carriedOre ? walkSpeed * 0.6 : walkSpeed;
      player.setMoveSpeed(speed);
      player.update(dt, cameras.forward());
      if (player.position.y < -4) respawnAfterFall();
    }
    world.moveCart(cartX, cartZ, fallTime === null ? 0 : -13 * fallTime ** 2);
    const station = stationAtCart();
    stationPrompts.forEach((prompt, index) => prompt.setEnabled(!riding && stations[index] === station));
    const nearby = track.stages.find(({ station }) => Math.abs(player.position.z - station.z) < stageLength / 2);
    const mine = !riding && nearby && nearby.number <= data.openedThrough && isInMine(nearby.mine, player.position) ? nearby : undefined;
    const target = mine && !knockback && isInOreArea(mine.mine, player.position)
      ? { stage: mine.number, position: player.position } : undefined;
    const guard = world.updateGuards(time, dt, nearby?.number, target);
    if (mine && guard && player.position.y < 1.65) {
      const away = new Vector3(player.position.x - guard.x, 0, player.position.z - guard.z);
      if (away.lengthSquared() <= 1.2 ** 2) {
        const dropped = state.dropCarriedOre([player.position.x, 0, player.position.z]);
        if (away.lengthSquared() < 0.001) away.x = -1;
        const start = player.position.clone();
        const end = knockbackLanding(mine.mine, start, away.normalize());
        const duration = Math.min(0.72, 0.35 + Vector3.Distance(start, end) * 0.035);
        knockback = { start, end, elapsed: 0, duration };
        player.teleport(start, Math.atan2(-away.x, -away.z));
        switchMode("walk");
        notify(dropped ? "被守卫弹开，手上的矿石掉了。" : "被守卫弹开，取矿中断。");
      }
    }
    avatar.root.position.copyFrom(player.position);
    avatar.root.rotation.set(-0.48 * knockbackPose, player.yaw, 0.18 * knockbackPose);
    avatar.update(dt, knockback || fallTime !== null ? "jump" : riding ? "idle" : player.motion);
    cameras.update(player.position);
    const canMine = mine && !knockback && isInOreArea(mine.mine, player.position);
    updateMining(dt, now, canMine ? mine : undefined);
    updateOrePrompts(!data.carriedOre && canMine ? mine : undefined);
    updateDropPrompts(!data.carriedOre && canMine ? mine : undefined);
    interactions.update(player.position);
    world.updateStages(data.openedThrough, data.mines);
    world.updateDroppedOres(data.droppedOres);
    world.updateOreLabels(player.position);
    world.updateCarriedOre(player.position, data.carriedOre);
    const jobs = mode === "smelt" ? data.smelting?.result ?? (data.smelting ? { mutation: data.smelting.ore.mutation, size: 90 } : null)
      : data.forging?.blank ?? data.forged;
    world.updateWorkshop(mode === "smelt" ? furnace : workbench, jobs, hammerTime > 0 ? Math.sin(Math.PI * hammerTime / hammerSeconds) : 0);
    let totalIncome = 0;
    data.slots.forEach((slot, index) => {
      const income = slot.weapon ? state.income(slot.weapon) : 0;
      totalIncome += income;
      world.updateSlot(index, slot.unlocked, slot.weapon, slot.cash, income);
    });

    world.updateSigns();
    const refreshSeconds = Math.max(0, Math.ceil((data.mineRefreshAt - now) / 1000));
    const refreshTime = `${Math.floor(refreshSeconds / 60)}:${String(refreshSeconds % 60).padStart(2, "0")}`;
    const keys = fallTime !== null ? "矿车坠落 · 即将重生"
      : returning ? "返程中 · 矿车自动驶回基地"
      : riding ? (station ? "W 前进 · A/D 换轨 · E 下车" : "W 前进 · A/D 换轨避开断轨")
      : data.carriedOre ? "正在搬矿 · 到站搭乘矿车回基地"
      : mining ? "正在开采 · 每 " + formatDisplayNumber(state.rules.mineHitSeconds) + " 秒造成 " + formatDisplayNumber(mineLevel(mining.stage) + 1) + " 点伤害"
      : mine && activeSpots ? "矿石 " + formatDisplayNumber(activeSpots.filter((spot) => "mutation" in spot).length) + "/" + formatDisplayNumber(mineCapacity) + " · 刷新 " + refreshTime + " · E 开采"
      : mode === "walk" ? "WASD 移动 · 右键转视角 · E 交互"
      : mode !== "forge" ? "WASD 移动 · 离开交互范围自动关闭" : "";
    const hint = riding && blockedStage && blockedStage > data.openedThrough
      ? "矿车力量不足 · 矿石门需要 " + formatDisplayNumber(mineLevel(blockedStage)) + " 级" : keys;
    hud.updateStatus(
      `矿车力量 ${formatDisplayNumber(data.strengthLevel)} · 矿车速度 ${formatDisplayNumber(data.speedLevel)} · 锻造 ${formatDisplayNumber(data.forgingLevel)} · 收益 ×${formatDisplayNumber(state.rules.playerIncome(data.incomeLevel))}\n已开放 ${formatDisplayNumber(data.openedThrough)} 个矿区 · 金币 ${formatCoinAmount(data.coins)} (+${formatDisplayNumber(totalIncome)}/秒)`,
      hint, time < noticeUntil ? notice : "", riding && !returning && fallTime === null && Boolean(station),
      riding && !returning && fallTime === null && cartZ > baseStation.z);
    hud.updateMenu(menu());
  }

  setCamera("third-person");
  runtime.start(update);
  focus();
  return { state, gm, baseline };
}
