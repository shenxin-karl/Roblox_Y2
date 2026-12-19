import { Game as BaseGame, numberToText, sampleCurveGroupColumn, UIButton, UILabel, UIPanel } from "@game-simulator/framework";
import type { DailyScheduleContext, SimulatorEditor } from "@game-simulator/framework";
import { BuyPaidMultiplierAction, ClaimDailyDiamondsAction, ClaimOfflineIncomeAction, InitializeMiningOresAction, QueueSwordReplacementAction, RefreshMiningOresAction, ReplaceQueuedSwordAction, SetAutoBuyPaidMultiplierAction, SetAutoUnlockSlotsAction, UnlockSlotAction, UpgradeAllSwordsAction, UpgradePlayerAction, UpgradeSwordMaxAction, isSwordReplacementRecommended } from "./Actions";
import { calculateBaseIncome, calculateCartSpeed, calculatePaidMultiplier, calculatePlayerUpgradePrice, getNextPaidMultiplier, type PlayerUpgradeKind } from "./Formulas";
import type { ProjectConfig } from "./Main";
import type { State } from "./State";
import type { BalancedUpgradeLimit } from "./Actions";

export const playerUpgrades = [
  { kind: "income", title: "收益倍率" },
  { kind: "forging", title: "锻造" },
  { kind: "strength", title: "矿车力量" },
] as const;

export class Game extends BaseGame<ProjectConfig, State> {
  readonly UIRoot = new UIPanel();
  private readonly slotLabels: { id: UILabel; mutation: UILabel; button: UIButton; stats: UILabel; income: UILabel; queue: UILabel }[] = [];
  private readonly summaryLabel: UILabel;
  private readonly buyPaidMultiplierButton: UIButton;
  private readonly autoBuyPaidMultiplierButton: UIButton;
  private readonly replaceRecommendedButton: UIButton;
  private readonly balancedUpgradeButton: UIButton;
  private upgradeLimit: BalancedUpgradeLimit = 10;
  private readonly upgradePreview: UILabel;
  private readonly upgradeResult: UILabel;
  private readonly autoUnlockSlotsButton: UIButton;
  private readonly playerUpgradeButtons: { kind: PlayerUpgradeKind; title: string; button: UIButton }[] = [];
  private selectedSlotId: number | null = null;

  constructor() {
    super();
    const slotColumns = 6;
    const slotSize = 84;
    const slotGap = 14;
    const slotStride = slotSize + slotGap;
    const slotGridWidth = slotColumns * slotStride - slotGap;
    const slotGridY = 12;
    const controlsX = 12 + slotGridWidth + 16;
    const controlsWidth = 312;
    this.UIRoot.Name = "GameRoot";
    this.UIRoot.Width = controlsX + controlsWidth + 12;
    this.UIRoot.Height = slotGridY + Math.ceil(this.state.slots.length / slotColumns) * slotStride - slotGap + 12;
    this.UIRoot.BackgroundColor = "transparent";
    this.UIRoot.BorderColor = "transparent";

    this.summaryLabel = new UILabel(this.UIRoot, {
      Name: "GameSummary", X: controlsX + 10, Y: 30, Width: controlsWidth - 10, Height: 132,
      FontSize: 14, HorizontalAlign: "Left", VerticalAlign: "Top",
    });
    this.summaryLabel.RichText = true;

    const upgradeControls = new UIPanel(this.UIRoot, {
      Name: "UpgradeControls", X: controlsX, Y: this.summaryLabel.Y + this.summaryLabel.Height + 6,
      Width: controlsWidth, Height: 180,
      BackgroundColor: "#eff4f9", BorderColor: "#d6e0ec",
    });
    new UILabel(upgradeControls, {
      Name: "Title", X: 10, Y: 8, Width: 292, Height: 18, Text: "升级与付费",
      FontSize: 12, HorizontalAlign: "Left", TextColor: "#526782",
    });
    playerUpgrades.forEach((item, index) => {
      const { kind, title } = item;
      const button = new UIButton(upgradeControls, {
        Name: `PlayerUpgrade_${kind}`, X: 10 + (index % 2) * 150, Y: 32 + Math.floor(index / 2) * 48,
        Width: kind === "strength" ? controlsWidth - 20 : 142, Height: 40, FontSize: 11,
      });
      button.OnClick = ({ editor }) => {
        this.upgradePlayer(item, 1, editor);
      };
      this.playerUpgradeButtons.push({ kind, title, button });
    });

    this.state.slots.forEach((slot, index) => {
      const button = new UIButton(this.UIRoot, {
        Name: `Slot${slot.id}`,
        X: 12 + (index % slotColumns) * slotStride,
        Y: slotGridY + Math.floor(index / slotColumns) * slotStride,
        Width: slotSize,
        Height: slotSize,
        Text: "未解锁",
        FontSize: 12,
        ButtonColor: "#e1ecfb",
        BorderColor: "#a6c1e5",
        TextColor: "#36577f",
      });
      button.OnClick = ({ editor }) => {
        this.selectedSlotId = this.state.slots[index].id;
        editor.selectInspectable({
          type: "slot",
          id: `${this.state.slots[index].id}`,
          source: "game",
        });
        this.UpdateUI();
      };
      const id = new UILabel(button, {
        Name: "Id",
        X: 6,
        Y: 4,
        Width: 28,
        Height: 16,
        FontSize: 10,
        HorizontalAlign: "Left",
        VerticalAlign: "Top",
        TextColor: "#526782",
      });
      const mutation = new UILabel(button, {
        Name: "Mutation", X: 36, Y: 4, Width: 42, Height: 16,
        FontSize: 10, HorizontalAlign: "Right", VerticalAlign: "Top", TextColor: "#b42318",
      });
      const income = new UILabel(button, {
        Name: "Income", X: 4, Y: 22, Width: 76, Height: 26, FontSize: 13,
        TextWrap: false, TextColor: "#8b5e00",
      });
      income.RichText = true;
      const stats = new UILabel(button, {
        Name: "Stats", X: 4, Y: 68, Width: 76, Height: 12, FontSize: 10,
        TextWrap: false, TextColor: "#52645c",
      });
      stats.RichText = true;
      const queue = new UILabel(button, {
        Name: "Queue", X: 4, Y: 68, Width: 76, Height: 12, FontSize: 9,
        Text: "", TextColor: "#795611",
      });
      this.slotLabels.push({ id, mutation, button, stats, income, queue });
    });

    this.buyPaidMultiplierButton = new UIButton(upgradeControls, {
      Name: "BuyPaidMultiplier", X: 10, Y: 128, Width: 192, Height: 40, FontSize: 11, TextWrap: false,
    });
    this.buyPaidMultiplierButton.OnClick = () => {
      const action = new BuyPaidMultiplierAction();
      if (!this.getActionBlocker(action)) {
        this.consumeAction(action, ["钻石购买下一档付费倍率"]);
      }
      this.UpdateUI();
    };
    this.autoBuyPaidMultiplierButton = new UIButton(upgradeControls, {
      Name: "AutoBuyPaidMultiplier", X: 210, Y: 128, Width: 92, Height: 40, FontSize: 11, TextWrap: false,
    });
    this.autoBuyPaidMultiplierButton.OnClick = () => {
      this.consumeAction(new SetAutoBuyPaidMultiplierAction(!this.state.autoBuyPaidMultiplier));
      this.tryAutoBuyPaidMultiplier();
      this.UpdateUI();
    };
    const slotControls = new UIPanel(this.UIRoot, {
      Name: "SlotControls", X: controlsX, Y: upgradeControls.Y + upgradeControls.Height + 12, Width: controlsWidth, Height: 140,
      BackgroundColor: "#eff4f9", BorderColor: "#d6e0ec",
    });
    new UILabel(slotControls, {
      Name: "Title", X: 10, Y: 8, Width: 56, Height: 18, Text: "槽位操作",
      FontSize: 12, HorizontalAlign: "Left", TextColor: "#526782",
    });
    this.replaceRecommendedButton = new UIButton(slotControls, {
      Name: "ReplaceRecommended", X: 10, Y: 32, Width: 142, Height: 36,
      FontSize: 12, Text: "一键置换", ButtonColor: "#fff0b3",
      TextColor: "#795611", BorderColor: "#d9b64c",
    });
    this.replaceRecommendedButton.OnClick = () => {
      for (const slotId of this.getRecommendedReplacementSlotIds()) {
        const action = new QueueSwordReplacementAction(slotId);
        if (!this.getActionBlocker(action)) {
          this.consumeAction(action, [`推荐槽位 ${slotId} 加入置换升级队列`]);
        }
      }
      this.executeNextReplacement();
      this.UpdateUI();
    };
    this.autoUnlockSlotsButton = new UIButton(slotControls, {
      Name: "AutoUnlockSlots", X: 160, Y: 32, Width: 142, Height: 36,
      FontSize: 12, TextWrap: false,
    });
    this.autoUnlockSlotsButton.OnClick = () => {
      this.consumeAction(new SetAutoUnlockSlotsAction(!this.state.autoUnlockSlots));
      this.tryAutoUnlockSlots();
      this.UpdateUI();
    };
    this.balancedUpgradeButton = new UIButton(slotControls, {
      Name: "BalancedUpgrade", X: 10, Y: 76, Width: 142, Height: 36,
      FontSize: 12, Text: "均衡升级",
    });
    const limitButtons = ([10, 100, "MAX"] as const).map((value, index) => ({
      value,
      button: new UIButton(slotControls, {
        Name: `BalancedUpgradeLimit${value}`, X: 160 + index * 49, Y: 76, Width: 44, Height: 36,
        FontSize: 12, Text: String(value),
      }),
    }));
    const selectLimit = (value: BalancedUpgradeLimit) => {
      this.upgradeLimit = value;
      for (const option of limitButtons) {
        const selected = option.value === value;
        option.button.ButtonColor = selected ? "#216ee8" : "#e9eef5";
        option.button.TextColor = selected ? "#ffffff" : "#526782";
        option.button.BorderColor = selected ? "#216ee8" : "#c6d1e1";
      }
    };
    for (const { value, button } of limitButtons) {
      button.OnClick = () => {
        selectLimit(value);
        this.updateUpgradePreview();
      };
    }
    selectLimit(this.upgradeLimit);
    this.upgradePreview = new UILabel(slotControls, {
      Name: "BalancedUpgradePreview", X: 10, Y: 116, Width: 292, Height: 18,
      FontSize: 11, HorizontalAlign: "Left", Text: "",
    });
    this.upgradeResult = new UILabel(slotControls, {
      Name: "BalancedUpgradeResult", X: 66, Y: 8, Width: 236, Height: 18,
      FontSize: 11, HorizontalAlign: "Right", TextColor: "#526782", Text: "",
    });
    this.balancedUpgradeButton.OnClick = () => {
      const levels = new Map(this.state.swords.map(sword => [sword.id, sword.level]));
      const balance = this.state.money;
      if (this.consumeAction(new UpgradeAllSwordsAction({ payload: { balanced: true, limit: this.upgradeLimit } }), ["均衡升级"])) {
        let count = 0;
        let gained = 0;
        for (const sword of this.state.swords) {
          const delta = sword.level - levels.get(sword.id)!;
          if (delta > 0) {
            count++;
            gained += delta;
          }
        }
        this.upgradeResult.Text = `上次 ${count} 把共升 ${gained} 级 · ${numberToText(balance - this.state.money)} 金币`;
      }
      this.UpdateUI();
    };
  }

  private updateUpgradePreview(): void {
    const plan = UpgradeAllSwordsAction.plan(this.config, this.state, { balanced: true, limit: this.upgradeLimit });
    this.balancedUpgradeButton.Disabled = plan.levels === 0;
    this.upgradePreview.Text = plan.levels
      ? `预计 ${plan.upgrades.length} 把武器共升 ${plan.levels} 级，花费 ${numberToText(this.state.money - plan.money)} 金币`
      : "暂无可升级的武器";
  }

  upgradePlayer({ kind, title }: typeof playerUpgrades[number], limit: number, editor: SimulatorEditor): void {
    for (let i = 0; i < limit; i++) {
      const action = new UpgradePlayerAction(kind);
      if (this.getActionBlocker(action)) break;
      const previousTier = this.state.progressTier();
      if (!this.consumeAction(action, [title])) break;
      const currentTier = this.state.progressTier();
      for (let tier = previousTier + 1; tier <= currentTier; tier++) {
        const { strength, income, forging } = this.state.playerUpgradeLevels;
        const label = `进度${tier}`;
        editor.addRewindPoint(label);
        editor.addRewindPointMessage(label, `达到${label}｜第 ${this.state.highestMine()} 矿区｜力量 Lv.${strength}｜收益倍率 Lv.${income}｜锻造 Lv.${forging}`);
      }
    }
    this.UpdateUI();
  }

  onNewGame(): void {
    if (this.state.miningRefreshElapsedSeconds < 0) {
      this.consumeAction(new InitializeMiningOresAction(), ["开局立即刷新矿石"], "system");
    }
    this.grantDailyDiamonds(this.getScheduleContext()?.day ?? 1);
    this.tryAutoBuyPaidMultiplier();
    this.tryAutoUnlockSlots();
  }

  BuildEditorUI(): void {
    this.upgradeResult.Text = "";
    this.UpdateUI();
  }

  onSessionStart(context: DailyScheduleContext): void {
    this.consumeAction(new RefreshMiningOresAction({ resetCollectCooldown: true }), ["上线刷新矿石并清空取矿冷却"], "system");
    const offlineIncome = new ClaimOfflineIncomeAction(context.offlineSeconds);
    if (!this.getActionBlocker(offlineIncome)) {
      this.consumeAction(offlineIncome, ["上线自动结算离线金币收益"], "system");
    }
    this.grantDailyDiamonds(context.day);
    this.tryAutoBuyPaidMultiplier();
    this.tryAutoUnlockSlots();
    this.executeNextReplacement();
  }

  private grantDailyDiamonds(day: number): void {
    const action = new ClaimDailyDiamondsAction(day);
    if (!this.getActionBlocker(action)) {
      this.consumeAction(action, [`第 ${day} 个模拟日赠送钻石`], "system");
    }
  }

  private tryAutoBuyPaidMultiplier(): void {
    while (this.state.autoBuyPaidMultiplier) {
      const action = new BuyPaidMultiplierAction();
      if (this.getActionBlocker(action) || !this.consumeAction(action, ["自动购买下一档付费倍率"], "system")) {
        break;
      }
    }
  }

  private tryAutoUnlockSlots(): void {
    while (this.state.autoUnlockSlots) {
      const slot = this.state.slots.find((item) => !item.unlocked);
      if (!slot) {
        break;
      }
      const action = new UnlockSlotAction(slot.id);
      if (this.getActionBlocker(action) || !this.consumeAction(action, [`自动解锁槽位 ${slot.id}`], "system")) {
        break;
      }
      const replacement = new QueueSwordReplacementAction(slot.id);
      if (!this.getActionBlocker(replacement)) {
        this.consumeAction(replacement, [`新解锁槽位 ${slot.id} 自动加入置换队列`], "system");
      }
    }
  }

  handleShortcutKey(key: string): void {
    if ((key !== "R" && key !== "W") || this.selectedSlotId === null) {
      return;
    }
    if (key === "W") {
      this.upgradeSlot(this.selectedSlotId);
      return;
    }
    this.queueSwordReplacement(this.selectedSlotId);
  }

  queueSwordReplacement(slotId: number): void {
    if (!this.isSlotReplacementRecommended(slotId)) {
      return;
    }
    const action = new QueueSwordReplacementAction(slotId);
    if (!this.getActionBlocker(action)) {
      this.consumeAction(action, [`槽位 ${slotId} 加入置换升级队列`]);
    }
    this.executeNextReplacement();
    this.UpdateUI();
  }

  isSlotReplacementRecommended(slotId: number): boolean {
    const slot = this.state.slots.find((item) => item.id === slotId);
    return slot !== undefined && isSwordReplacementRecommended(this.config, this.state, slot);
  }

  private getRecommendedReplacementSlotIds(): number[] {
    return this.state.slots.filter((slot) => this.isSlotReplacementRecommended(slot.id)).map((slot) => slot.id);
  }

  createSlotUpgradeAction(slotId: number): UnlockSlotAction | QueueSwordReplacementAction | UpgradeSwordMaxAction {
    const slot = this.state.slots.find((item) => item.id === slotId);
    if (!slot?.unlocked) {
      return new UnlockSlotAction(slotId);
    }
    return slot.swordId === null ? new QueueSwordReplacementAction(slotId) : new UpgradeSwordMaxAction(slotId);
  }

  upgradeSlot(slotId: number): void {
    const action = this.createSlotUpgradeAction(slotId);
    if (!this.getActionBlocker(action)) {
      this.consumeAction(action, [`槽位 ${slotId} 执行一键解锁、排队获取或升级`]);
      if (action instanceof QueueSwordReplacementAction) {
        this.executeNextReplacement();
      }
    }
    this.UpdateUI();
  }

  advanceOneSecond(): void {
    this.tryAutoBuyPaidMultiplier();
    this.tryAutoUnlockSlots();
    this.executeNextReplacement();
  }

  private executeNextReplacement(): void {
    const request = this.state.pendingReplacements[0];
    if (!request) {
      return;
    }
    const action = new ReplaceQueuedSwordAction(request.slotId);
    const message = `按队首槽位 ${request.slotId} 的目标打造，出炉后比较队列`;
    if (!this.getActionBlocker(action) &&
        this.consumeAction(action, [message])) {
      const placedSlotId = this.state.lastForgeResult?.slotId;
      if (placedSlotId == null) {
        return;
      }
      const upgrade = new UpgradeSwordMaxAction(placedSlotId, {}, 5);
      if (!this.getActionBlocker(upgrade)) {
        this.consumeAction(upgrade, [`自动补升槽位 ${placedSlotId} 的新武器，最高 5 级`]);
      }
    }
  }

  UpdateUI(): void {
    const tier = this.state.paidMultiplierTier;
    const curves = this.config.paidMultiplierCurves;
    const income = calculateBaseIncome(this.config, this.state.slots, this.state.swords, this.state.playerUpgradeLevels.income, tier);
    const purchasedTiers = Array.from({ length: tier - curves.input.min! + 1 }, (_, index) => {
      const displayTier = curves.input.min! + index;
      const label = `×${calculatePaidMultiplier(this.config, displayTier)}`;
      return displayTier === tier ? `<span color="#28834b">${label}</span>` : label;
    });
    const paidSummary = `收益 ${numberToText(income)}/s ｜ 钻石 ${this.state.diamonds}<br>付费倍率 ${purchasedTiers.join(" ")}`;
    const next = getNextPaidMultiplier(this.config, tier);
    const buyBlocker = this.getActionBlocker(new BuyPaidMultiplierAction());
    this.buyPaidMultiplierButton.Disabled = buyBlocker !== null;
    this.buyPaidMultiplierButton.ButtonColor = buyBlocker ? "#f9e2ad" : "#f6ce7c";
    this.buyPaidMultiplierButton.TextColor = "#6d4817";
    this.buyPaidMultiplierButton.BorderColor = "#d9b979";
    this.buyPaidMultiplierButton.Text = next
      ? `付费 ×${next.multiplier} · ${next.price} 钻${buyBlocker ? "（不足）" : ""}`
      : "付费倍率已满档";
    this.autoBuyPaidMultiplierButton.Text = `自动购买：${this.state.autoBuyPaidMultiplier ? "开" : "关"}`;
    this.autoBuyPaidMultiplierButton.ButtonColor = this.state.autoBuyPaidMultiplier ? "#bbdfd4" : "#e9eef5";
    this.autoBuyPaidMultiplierButton.TextColor = this.state.autoBuyPaidMultiplier ? "#24564d" : "#526782";
    this.autoBuyPaidMultiplierButton.BorderColor = this.state.autoBuyPaidMultiplier ? "#8bbfaf" : "#c6d1e1";
    this.autoUnlockSlotsButton.Text = `自动解锁：${this.state.autoUnlockSlots ? "开" : "关"}`;
    this.autoUnlockSlotsButton.ButtonColor = this.state.autoUnlockSlots ? "#bbdfd4" : "#e9eef5";
    this.autoUnlockSlotsButton.TextColor = this.state.autoUnlockSlots ? "#24564d" : "#526782";
    this.autoUnlockSlotsButton.BorderColor = this.state.autoUnlockSlots ? "#8bbfaf" : "#c6d1e1";
    this.updateUpgradePreview();
    const recommendedSlotIds = this.getRecommendedReplacementSlotIds();
    this.replaceRecommendedButton.Disabled = !recommendedSlotIds.some((slotId) =>
      this.getActionBlocker(new QueueSwordReplacementAction(slotId)) === null);
    const mutationNames = ["普通", "银质", "黄金", "冰霜", "烈焰", "星界", "钻石", "彩虹"];
    const mutationColors = ["#64748b", "#28834b", "#2872c4", "#8542bd", "#b87908", "#c23c51", "#c557be", "#e79f24"];
    const oreCounts = new Map<number, number>();
    const available = this.state.availableOres();
    for (const ore of available) {
      oreCounts.set(ore.mutationId, (oreCounts.get(ore.mutationId) ?? 0) + 1);
    }
    const oreSummary = [...oreCounts].sort(([a], [b]) => a - b)
      .map(([id, count]) => {
        const name = [...mutationNames[id - 1]].join("\u2060");
        const multiplier = sampleCurveGroupColumn(this.config.mutationCurves, "incomeMultiplier", id);
        return `<span color="${mutationColors[id - 1]}">${name} ×${multiplier}（${count}块）</span>`;
      }).join(" · ");
    const miningSummary = oreSummary ? `<b>矿石 ${available.length}</b>｜${oreSummary}` : "矿石：暂无";
    const mine = this.state.highestMine();
    this.summaryLabel.Text = `${paidSummary}<br>采矿区 ${mine}<br>取矿冷却剩余 ${this.state.oreCollectCooldownSeconds} 秒<br>${miningSummary}`;
    this.playerUpgradeButtons.forEach(({ kind, title, button }) => {
      const level = this.state.playerUpgradeLevels[kind];
      const blocker = this.getActionBlocker(new UpgradePlayerAction(kind));
      const palette = {
        strength: { background: "#afcdf5", muted: "#cadffa", text: "#234b7a", border: "#94b6e3" },
        forging: { background: "#cbb5ee", muted: "#dfd1f7", text: "#533578", border: "#b49ad6" },
        income: { background: "#a6d8ca", muted: "#c5e7dd", text: "#24564d", border: "#8bbfaf" },
      }[kind];
      button.Disabled = blocker !== null;
      button.ButtonColor = blocker ? palette.muted : palette.background;
      button.TextColor = palette.text;
      button.BorderColor = palette.border;
      if (blocker && blocker.kind !== "moneyNotEnough" && blocker.kind !== "playerUpgradeMaxLevel") {
        button.Text = `${title} L${level}\n${blocker.reason}`;
        return;
      }
      const effect = kind === "strength"
        ? ` · ${numberToText(calculateCartSpeed(this.config, level))} stud/s`
        : "";
      if (blocker?.kind === "playerUpgradeMaxLevel") {
        button.Text = `${title} L${level}${effect}\n${blocker.reason}`;
        return;
      }
      button.Text = `${title} L${level}${effect}\n${numberToText(calculatePlayerUpgradePrice(this.config, level, kind))}${blocker ? "金·不足" : "金币"}`;
    });
    this.slotLabels.forEach((labels, index) => {
      const slot = this.state.slots[index];
      const sword = this.state.swords.find((item) => item.id === slot.swordId);
      const recommendReplacement = recommendedSlotIds.includes(slot.id);
      labels.id.Text = `${slot.id}`;
      const hasSword = slot.unlocked && sword !== undefined;
      labels.mutation.Visible = hasSword;
      labels.mutation.Text = hasSword ? `${mutationNames[sword.mutationId - 1]} ${sword.mutationId}` : "";
      if (slot.unlocked) {
        labels.button.Text = sword ? "" : "空槽位";
      } else {
        const blocker = this.getActionBlocker(new UnlockSlotAction(slot.id));
        labels.button.Text = blocker ? "未解锁" : "可解锁";
      }
      labels.stats.Visible = hasSword;
      labels.income.Visible = hasSword;
      if (hasSword) {
        const slotIncome = calculateBaseIncome(this.config, [slot], this.state.swords, this.state.playerUpgradeLevels.income, tier);
        labels.income.Text = `<b>${numberToText(slotIncome)}</b><span font-size="10">/s</span>`;
        labels.stats.Text = `<span color="#6d28a8">品质 ${sword.quality}</span> · <span color="#17633a">Lv.${sword.level}</span>`;
      }
      const queued = slot.unlocked && this.state.pendingReplacements.some((request) => request.slotId === slot.id);
      labels.queue.Visible = queued || recommendReplacement;
      labels.queue.Y = hasSword ? 50 : labels.stats.Y;
      labels.queue.Text = queued ? "排队中" : recommendReplacement ? "推荐置换" : "";
      labels.button.ButtonColor = recommendReplacement ? "#fff0b3" : slot.unlocked ? (sword ? "#edf7ef" : "#e0f2e5") : "#e1ecfb";
      labels.button.TextColor = recommendReplacement ? "#795611" : slot.unlocked ? "#285e3c" : "#36577f";
      labels.button.BorderColor = slot.id === this.selectedSlotId ? "#f79009" : recommendReplacement ? "#d9b64c" : slot.unlocked ? "#91c7a3" : "#a6c1e5";
    });
  }
}
