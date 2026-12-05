import { FreeCamera, Vector3 } from "@babylonjs/core";
import {
  cameraModes, createBarbarianAvatar, createCameraController, createCharacterController, createGameplayRuntime,
  type CameraMode, type GameplayHost,
} from "@game-simulator/gameplay";
import { ProjectBaseline } from "./Baseline";
import { ProjectGm } from "./Gm";
import { buildHud } from "./Hud";
import { MAX_FORGE_STEP, forgeProbabilities, forgeQuality, hammerSeconds, mutations, readRules, upgrades, type Upgrade } from "./Rules";
import { spawnPosition, State, type Blank, type Weapon } from "./State";
import { aimDirection, buildWorld, furnace, hitOre, hookRange, seats, slots, workbench } from "./World";

type Mode = "walk" | "mine" | "smelt" | "forge" | "slot" | "upgrades";
type ClawPhase = "aim" | "out" | "back" | "result";

const upgradeNames = { smelting: "熔炉幸运", forging: "锻造等级", income: "金币收益" };
const hammerFeedback = {
  success: "敲击成功，品质 +1。", unchanged: "品质维持不变。", broken: "破损出炉，仍可领取成品。",
  destroyed: "这次敲击使武器损毁。", max: "达到最高品质，自动出炉！",
};
const formatCoins = (amount: number) => Math.floor(amount).toLocaleString("en-US");
const slotInteractionDistance = 1.85;

export async function createProject(container: HTMLElement, host?: GameplayHost) {
  const state = new State(await readRules(host));
  const runtime = createGameplayRuntime(container);
  const { canvas, scene, inventory, interactions, settings } = runtime;
  const world = buildWorld(scene, state.rules.mutationIncome);
  const spawn = Vector3.FromArray(spawnPosition);
  const player = createCharacterController(scene, canvas, spawn);
  const avatar = await createBarbarianAvatar(scene);
  const cameras = createCameraController(scene, canvas);
  let walkCamera = scene.activeCamera;
  const mineCamera = new FreeCamera("钩爪机视角", Vector3.Zero(), scene);
  mineCamera.fov = 0.84;
  const focus = () => canvas.focus({ preventScroll: true });
  const hud = buildHud(scene, focus);

  let mode: Mode = "walk";
  let previousCamera: CameraMode = "third-person";
  let activeSeat = -1;
  let activeSlot = 0;
  let clawPhase: ClawPhase = "aim";
  let yaw = 0;
  let shotDistance = 0;
  let turn = 0;
  let time = 0;
  let hammerTime = 0;
  let notice = "";
  let noticeUntil = 0;
  let holdingLeft = false;
  let holdingRight = false;

  function notify(message: string, log = false) {
    notice = message;
    noticeUntil = time + 3.5;
    if (log) host?.print(message);
  }

  function setCamera(camera: CameraMode) {
    if (camera !== "first-person") previousCamera = camera;
    cameras.setMode(camera, player.yaw);
    cameras.update(player.position);
    if (scene.activeCamera !== mineCamera) walkCamera = scene.activeCamera;
    if (mode === "mine") scene.activeCamera = mineCamera;
    avatar.root.setEnabled(camera !== "first-person" || mode === "mine");
  }
  settings.bindFirstPerson({
    getEnabled: () => cameras.mode === "first-person",
    setEnabled: (enabled) => setCamera(enabled ? "first-person" : previousCamera),
  });

  function refreshInventory(select?: number) {
    const { carried, blanks, weapons } = state.data;
    function item(entry: Blank | Weapon) {
      const detail = { 变异: mutations[entry.mutation].name, 体型: `${entry.size}%` };
      return "quality" in entry
        ? { id: String(entry.id), name: `武器 · 品质 ${entry.quality}`, attributes: { ...detail, 品质: entry.quality, 等级: entry.level, 破损: entry.broken } }
        : { id: String(entry.id), name: "剑胚", attributes: { ...detail, 幸运等级: entry.luck } };
    }
    inventory.setItems([
      ...(carried ? [{ id: String(carried.id), name: `${mutations[carried.mutation].name}矿石`, description: "把矿石送到个人基地的熔炉。" }] : []),
      ...blanks.map(item),
      ...weapons.map(item),
    ]);
    if (select !== undefined) inventory.select(String(select));
  }

  function selected<T extends { id: number }>(items: T[]) {
    return items.find(({ id }) => String(id) === inventory.selectedItem?.id) ?? items[0];
  }

  function switchMode(next: Mode) {
    mode = next;
    player.setMovementEnabled(next === "walk" || next === "slot" || next === "upgrades");
    interactions.setPromptsEnabled(next === "walk");
    holdingLeft = holdingRight = false;
    if (next === "walk") {
      activeSeat = -1;
      scene.activeCamera = walkCamera;
      setCamera(cameras.mode);
    }
    focus();
  }

  function enterMine(index: number) {
    if (state.data.carried) {
      notify("先把手上的矿石送去熔炉。");
      return;
    }
    activeSeat = index;
    clawPhase = state.data.hooked ? "result" : "aim";
    shotDistance = yaw = 0;
    const seat = seats[index];
    const heading = aimDirection(seat, 0);
    player.teleport(new Vector3(seat.x, 0.23, seat.z), Math.atan2(heading.x, heading.z));
    mineCamera.position.set(seat.x * 0.93, 21, seat.z * 0.93);
    mineCamera.setTarget(new Vector3(seat.x * 0.07, 0, seat.z * 0.07));
    switchMode("mine");
    setCamera(cameras.mode);
  }

  function leave() {
    if (mode === "mine") {
      if (clawPhase !== "aim") return;
      const seat = seats[activeSeat];
      player.teleport(seat.scale(1.22), player.yaw);
    }
    if (mode === "forge" && hammerTime > 0) return;
    switchMode("walk");
  }

  function rotate(amount: number) {
    if (clawPhase === "aim") yaw = Math.max(-0.83, Math.min(0.83, yaw + amount));
  }

  function fire() {
    if (clawPhase !== "aim" || state.data.carried || state.data.hooked) return;
    shotDistance = 0;
    clawPhase = "out";
  }

  function keep() {
    if (!state.keepOre()) return;
    const ore = state.data.carried!;
    refreshInventory(ore.id);
    clawPhase = "aim";
    leave();
    notify(`保留了${mutations[ore.mutation].name}矿石。带回个人基地的熔炉。`, true);
  }

  function discard() {
    state.discardOre();
    clawPhase = "aim";
    notify("已放弃这块矿石，可以继续抓矿。");
  }

  function openSmelt() {
    if (!state.data.smelting && !state.data.carried) {
      notify("先从矿场带回一块矿石。");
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
  const smelt = { label: "出炉 · 锁定体型", run: () => state.lockSmelting() };
  const claimBlank = {
    label: "领取剑胚",
    run: () => {
      const blank = state.claimBlank();
      if (!blank) return;
      refreshInventory(blank.id);
      leave();
      notify(`剑胚入包 · 幸运 ${blank.luck} · 体型 ${blank.size}%`, true);
    },
  };
  const claimWeapon = {
    label: "收下武器",
    run: () => {
      const weapon = state.claimWeapon();
      if (!weapon) return;
      refreshInventory(weapon.id);
      leave();
      notify(`拿到品质 ${weapon.quality} 的武器，可以摆进基地槽位。`, true);
    },
  };

  seats.forEach((point, index) => interactions.addPrompt({
    position: point, actionText: "坐下", objectText: `钩爪机 ${index + 1}`, maxActivationDistance: 2.7,
    onTriggered: () => enterMine(index),
  }));
  interactions.addPrompt({ position: furnace, actionText: "使用", objectText: "熔炉", maxActivationDistance: 3.0, onTriggered: openSmelt });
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
        const amount = state.collect(index);
        if (amount) notify(`收取金币 +${formatCoins(amount)}`, true);
      },
    });
  });
  hud.bindUpgrades(() => switchMode("upgrades"));

  const keysDown = (event: KeyboardEvent) => {
    if (mode !== "mine") return;
    if (event.code === "ArrowLeft" || event.code === "KeyA") holdingLeft = true;
    if (event.code === "ArrowRight" || event.code === "KeyD") holdingRight = true;
    if (event.code === "Space") {
      event.preventDefault();
      if (!event.repeat) fire();
    }
  };
  const keysUp = (event: KeyboardEvent) => {
    if (event.code === "ArrowLeft" || event.code === "KeyA") holdingLeft = false;
    if (event.code === "ArrowRight" || event.code === "KeyD") holdingRight = false;
  };
  canvas.addEventListener("keydown", keysDown);
  window.addEventListener("keyup", keysUp);
  const clearKeys = () => { holdingLeft = holdingRight = false; };
  canvas.addEventListener("blur", clearKeys);
  scene.onDisposeObservable.add(() => {
    canvas.removeEventListener("keydown", keysDown);
    window.removeEventListener("keyup", keysUp);
    canvas.removeEventListener("blur", clearKeys);
  });

  function updateClaw(dt: number) {
    const visible = mode === "mine";
    const seat = seats[activeSeat];
    const direction = visible ? aimDirection(seat, yaw) : Vector3.Forward();
    const start = visible ? seat.add(new Vector3(0, 0.96, 0)) : Vector3.Zero();
    if (visible && clawPhase === "aim") {
      const offset = Number(holdingRight) - Number(holdingLeft);
      if (offset) rotate(offset * 1.28 * dt);
    } else if (visible && clawPhase === "out") {
      const end = Math.min(hookRange, shotDistance + 13.8 * dt);
      const hit = hitOre(state.data.ores, turn, start, direction, shotDistance, end);
      shotDistance = hit.distance;
      if (hit.ore) state.hook(hit.ore);
      if (hit.ore || end === hookRange) clawPhase = "back";
    } else if (visible && clawPhase === "back") {
      const ore = state.data.hooked;
      shotDistance = Math.max(0, shotDistance - (ore ? mutations[ore.mutation].speed : 14.5) * dt);
      if (shotDistance === 0) {
        clawPhase = ore ? "result" : "aim";
        if (!ore) notify("抓空了，再瞄准一块矿石试试。");
      }
    }
    world.updateClaw(activeSeat, start, visible ? aimDirection(seat, yaw) : direction, shotDistance, clawPhase === "aim");
    const held = state.data.carried;
    const caught = visible ? state.data.hooked : null;
    const position = held
      ? player.position.add(new Vector3(0.56, 1.06, 0))
      : start.add(direction.scale(shotDistance + 0.42));
    world.updatePayload(held ?? caught, position);
  }

  function slotMenu() {
    const slot = state.data.slots[activeSlot];
    const index = activeSlot;
    const title = `武器槽位 ${index + 1}${index % 10 >= 8 ? " · 安全" : ""}`;
    if (!slot.unlocked) {
      const cost = state.rules.slotPrice(index + 1);
      return { title, text: `此槽位待解锁 · ${formatCoins(cost)} 金币`, choices: [
        { label: "解锁槽位", disabled: state.data.coins < cost, run: () => { if (state.unlockSlot(index)) notify("已解锁槽位。", true); } },
        close,
      ] };
    }
    const carriedWeapon = selected(state.data.weapons);
    const weapon = slot.weapon;
    const price = weapon ? state.weaponPrice(weapon) : Infinity;
    const canUpgrade = Number.isFinite(price) && state.data.coins >= price;
    const text = weapon
      ? `品质 ${weapon.quality} · 等级 ${weapon.level} · ${state.income(weapon).toFixed(1)} 金币/秒\n待收 ${formatCoins(slot.cash)}`
      : "将背包里的成品摆在这里，开始产出金币。";
    return { title, text, choices: [
      {
        label: carriedWeapon ? `${weapon ? "换成" : "摆放"}品质 ${carriedWeapon.quality} 武器` : "背包没有成品",
        disabled: !carriedWeapon,
        run: () => {
          if (carriedWeapon && state.putWeapon(index, carriedWeapon.id)) {
            refreshInventory();
            notify("武器已入槽，正在产出金币。", true);
          }
        },
      },
      close,
      ...(weapon ? [
        { label: weapon.level >= state.rules.weaponMaxLevel ? "已满级" : `升级 · ${formatCoins(price)} 金币`, disabled: !canUpgrade,
          run: () => { if (state.upgradeWeapon(index)) notify("武器升级，金币产出提高。", true); } },
        { label: "一键升级", disabled: !canUpgrade, run: () => {
          const levels = state.upgradeWeapon(index, true);
          if (levels) notify(`武器升了 ${levels} 级，达到 ${weapon.level} 级。`, true);
        } },
        { label: "取回武器", run: () => { if (state.removeWeapon(index)) refreshInventory(weapon.id); } },
      ] : []),
      ...(slot.cash >= 1 ? [{ label: `收取 ${formatCoins(slot.cash)} 金币`, run: () => notify(`收取金币 +${formatCoins(state.collect(index))}`, true) }] : []),
    ] };
  }

  function menu() {
    const data = state.data;
    if (mode === "mine") {
      const ore = data.hooked;
      const text = clawPhase === "aim" ? "旋转钩爪，预判矿石经过虚线的时机"
        : clawPhase === "result" && ore ? `抓到${mutations[ore.mutation].name}矿石 · 收益 ×${state.rules.mutationIncome[ore.mutation]}`
        : clawPhase === "out" ? "钩爪发射中…" : ore ? "正在拉回矿石…" : "空爪收回中…";
      return { title: "钩爪机", mine: true, text, choices: clawPhase === "aim" ? [
        { label: "◀ 左转", run: () => rotate(-0.09) }, { label: "右转 ▶", run: () => rotate(0.09) },
        { label: "发射 · 空格", run: fire }, close,
      ] : clawPhase === "result" ? [{ label: "保留并离开", run: keep }, { label: "放弃", run: discard }] : [] };
    }
    if (mode === "smelt") {
      const job = data.smelting;
      const result = job?.result;
      return { title: "熔炉", text: result
        ? `${mutations[result.mutation].name}剑胚 · 幸运 ${result.luck} · 体型 ${result.size}%`
        : job ? "在合适的位置出炉。越靠右，剑胚体型越大。"
          : `矿石 · ${mutations[data.carried!.mutation].name} ｜ 熔炉等级 ${data.levels.smelting}`,
        meter: job?.pointer, locked: Boolean(result),
        choices: [result ? claimBlank : job ? smelt : { label: "放入矿石", run: () => { state.startSmelting(); refreshInventory(); } }, close] };
    }
    if (mode === "forge") {
      const work = data.forging;
      const result = data.forged;
      if (result) return { title: result.broken ? "破损出炉" : "打造完成",
        text: `品质 ${result.quality} · ${mutations[result.mutation].name} · 体型 ${result.size}%`, choices: [claimWeapon, close] };
      if (work) {
        const rate = forgeProbabilities(work.blank.luck, work.forgeUpgradeLevel, work.forgeStep)!;
        const chances = `成功 ${+rate.success.toFixed(1)}% · 不变 ${rate.unchanged}% · 破损 ${+rate.broken.toFixed(1)}% · 消失 ${rate.destroy}%`;
        const quality = forgeQuality(work.forgeUpgradeLevel, work.forgeStep);
        const text = `打造 +${work.forgeStep} / +${MAX_FORGE_STEP} · 品质 ${quality} · 剑胚幸运 ${work.blank.luck}\n${chances}`;
        return { title: "锻造台", text, choices: [
          { label: hammerTime > 0 ? "正在敲打…" : "敲打", disabled: hammerTime > 0, run: beginHammer },
          { label: "完成武器", disabled: hammerTime > 0, run: () => state.finishForge() },
          { ...close, disabled: hammerTime > 0 },
        ] };
      }
      const blank = selected(data.blanks);
      return { title: "锻造台", text: blank
        ? `${mutations[blank.mutation].name}剑胚 · 幸运 ${blank.luck} · 体型 ${blank.size}%`
        : "回熔炉制成新的剑胚，就可以再次打造。",
        choices: [...(blank ? [{ label: "放入剑胚", run: () => { state.startForging(blank.id); refreshInventory(); } }] : []), close] };
    }
    if (mode === "slot") return slotMenu();
    if (mode === "upgrades") return {
      title: "工坊升级", text: `可用金币 ${formatCoins(data.coins)} · 升级影响下一件打造或基地收益`,
      choices: [...upgrades.flatMap((kind: Upgrade) => {
        const level = data.levels[kind];
        const max = level >= state.rules.playerMax(kind);
        const cost = max ? Infinity : state.rules.playerPrice(kind, level);
        const disabled = !Number.isFinite(cost) || data.coins < cost;
        return [
          { label: `${upgradeNames[kind]} ${level}级 · ${max ? "已满级" : formatCoins(cost)}`, disabled,
            run: () => { if (state.upgrade(kind)) notify(`${upgradeNames[kind]}升至 ${data.levels[kind]} 级。`, true); } },
          { label: "一键升级", disabled,
            run: () => { if (state.upgrade(kind, true)) notify(`${upgradeNames[kind]}升至 ${data.levels[kind]} 级。`, true); } },
        ];
      }), close],
    };
    return null;
  }

  const baseline = new ProjectBaseline(state.toJSON());
  state.captureView = () => ({
    position: player.position.asArray(), yaw: player.yaw, camera: cameras.mode,
  });
  state.onRestore = (view) => {
    switchMode("walk");
    hammerTime = 0;
    noticeUntil = 0;
    player.teleport(Vector3.FromArray(view.position), view.yaw);
    setCamera(cameraModes.find((item) => item === view.camera) ?? "third-person");
    refreshInventory();
  };
  const gm = new ProjectGm({
    refreshMine: () => { state.refreshMine(); notify("矿场已刷新。", true); },
  });

  function update(dt: number) {
    time += dt;
    turn = (turn + dt * 0.29) % (Math.PI * 2);
    state.tick(dt);
    const data = state.data;
    if (hammerTime > 0) {
      hammerTime = Math.max(0, hammerTime - dt);
      if (hammerTime === 0) {
        const result = state.hammer();
        if (result) notify(hammerFeedback[result], true);
      }
    }
    player.setMoveSpeed(data.carried ? 4.2 : 7.2);
    player.update(dt, cameras.forward());
    if (player.position.y < -4) player.teleport(spawn);
    avatar.root.position.copyFrom(player.position);
    avatar.root.rotation.y = player.yaw;
    avatar.update(dt, player.motion);
    if (mode !== "mine") cameras.update(player.position);
    interactions.update(player.position);
    updateClaw(dt);
    world.updateOre(data.ores, turn);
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
    const seconds = Math.max(0, Math.ceil((data.refreshAt - Date.now()) / 1000));
    const timer = `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, "0")}`;
    const keys = mode === "mine" ? "A / D 或方向键瞄准 · 空格发射"
      : mode === "walk" ? "WASD 移动 · 右键转视角 · E 交互"
      : mode === "slot" ? "WASD 移动 · 离开槽位范围自动关闭" : "";
    hud.updateStatus(
      `刷新 ${timer} · 剩 ${data.ores.length} 块 ｜ 金币 ${formatCoins(data.coins)}${totalIncome ? ` · ${formatCoins(totalIncome)}/秒` : ""}`,
      keys, time < noticeUntil ? notice : "", mode === "walk");
    hud.updateMenu(menu());
  }

  setCamera("third-person");
  runtime.start(update);
  focus();
  return { state, gm, baseline };
}
