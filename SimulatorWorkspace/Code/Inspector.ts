import { Inspector as BaseInspector, numberToText, UIButton, UILabel, UIPanel } from "@game-simulator/framework";
import type { CurveValue, InspectorSelection } from "@game-simulator/framework";
import type { ProjectConfig } from "./Main";
import type { State } from "./State";
import { playerUpgrades, type Game } from "./Game";
import { QueueSwordReplacementAction, ReplaceQueuedSwordAction, UnlockSlotAction, UpgradePlayerAction } from "./Actions";
import { calculateSlotUnlockPrice, calculateSwordQualityIncome, calculateSwordUpgradePlan } from "./Formulas";

export class SlotInspector extends BaseInspector<ProjectConfig, State> {
  BuildEditorUI({ selection }: { selection: InspectorSelection | null }): void {
    this.ClearUpdateCallback();
    this.UIRoot.ClearChildren();
    this.UIRoot.Width = 300;
    this.UIRoot.Height = 536;
    this.UIRoot.BackgroundColor = "transparent";
    this.UIRoot.BorderColor = "transparent";

    const details = new UILabel(this.UIRoot, {
      Name: "SlotDetails",
      X: 24,
      Y: 24,
      Width: 252,
      Height: 88,
      HorizontalAlign: "Left",
      VerticalAlign: "Top",
      Text: "请选择槽位",
    });
    const batch = new UIPanel(this.UIRoot, {
      Name: "BatchUpgrades", X: 8, Y: selection?.type === "slot" ? 318 : 64, Width: 284, Height: 208,
      BackgroundColor: "#f5f8fc", BorderColor: "#dbe5f1",
    });
    const heading = new UILabel(batch, {
      Name: "Title", X: 12, Y: 8, Width: 80, Height: 22,
      Text: "<b>批量升级</b>", FontSize: 14, HorizontalAlign: "Left", TextColor: "#233957",
    });
    heading.RichText = true;
    const balance = new UILabel(batch, {
      Name: "PlayerUpgradeBalance", X: 94, Y: 8, Width: 176, Height: 22,
      FontSize: 12, HorizontalAlign: "Right", TextColor: "#805312", TextWrap: false,
    });
    const result = new UILabel(batch, {
      Name: "PlayerUpgradeResult", X: 12, Y: 178, Width: 258, Height: 24,
      FontSize: 11, HorizontalAlign: "Left", TextColor: "#61748d", Text: "点「最大」可一次升到买得起的最高等级",
    });
    const options = [
      { limit: 1, x: 94, width: 50 },
      { limit: 10, x: 150, width: 56 },
      { limit: Infinity, x: 212, width: 60 },
    ];
    const rows = playerUpgrades.map((item, index) => {
      const y = 38 + index * 48;
      new UILabel(batch, {
        Name: item.kind, X: 12, Y: y, Width: 80, Height: 21, Text: item.title,
        FontSize: 13, HorizontalAlign: "Left", TextColor: "#263e5c",
      });
      const label = new UILabel(batch, {
        Name: `${item.kind}Status`, X: 12, Y: y + 21, Width: 80, Height: 18,
        FontSize: 11, HorizontalAlign: "Left", TextWrap: false,
      });
      const buttons = options.map(({ limit, x, width }) => {
        const button = new UIButton(batch, {
          Name: `Upgrade_${item.kind}_${limit}`, X: x, Y: y, Width: width, Height: 40,
          FontSize: 12, TextWrap: false, Text: limit === Infinity ? "最大" : `+${limit}`,
        });
        button.OnClick = ({ editor }) => {
          const before = this.state.playerUpgradeLevels[item.kind];
          const money = this.state.money;
          (this.game as Game).upgradePlayer(item, limit, editor);
          const gained = this.state.playerUpgradeLevels[item.kind] - before;
          result.Text = `${item.title}升了 ${gained} 级 · 花费 ${numberToText(money - this.state.money)} 金`;
          update(this.state);
        };
        return { button, primary: limit === Infinity };
      });
      return { item, label, buttons };
    });
    const updateUpgrades = (state: State) => {
      balance.Text = `余额  ${numberToText(state.money)} 金`;
      for (const { item, label, buttons } of rows) {
        const blocker = this.getActionBlocker(new UpgradePlayerAction(item.kind));
        const status = blocker?.kind === "moneyNotEnough" ? "余额不足" : blocker?.kind === "playerUpgradeMaxLevel" ? "已满级" : "不可升级";
        label.Text = `L${state.playerUpgradeLevels[item.kind]}  ${blocker ? status : "可升级"}`;
        label.TextColor = blocker?.kind === "moneyNotEnough" ? "#946123" : "#61748d";
        for (const { button, primary } of buttons) {
          button.Disabled = blocker !== null;
          button.ButtonColor = blocker ? "#e4eaf2" : primary ? "#216ee8" : "#e2eeff";
          button.BorderColor = blocker ? "#d2dce9" : primary ? "#216ee8" : "#b7d2fb";
          button.TextColor = blocker ? "#445771" : primary ? "#ffffff" : "#1854aa";
        }
      }
    };
    let update = updateUpgrades;
    if (selection?.type !== "slot") {
      updateUpgrades(this.state);
      this.RegisterUpdateUI(updateUpgrades);
      return;
    }

    const unlock = new UIButton(this.UIRoot, {
      Name: "UnlockSlot",
      X: 24,
      Y: 120,
      Width: 252,
      Height: 40,
      Text: "解锁 (W)",
    });
    const replace = new UIButton(this.UIRoot, {
      Name: "ReplaceSword",
      X: 24,
      Y: 168,
      Width: 252,
      Height: 44,
      Text: "一键置换升级 (R)",
    });
    const upgrade = new UIButton(this.UIRoot, {
      Name: "UpgradeSword",
      X: 24,
      Y: 220,
      Width: 252,
      Height: 40,
      Text: "一键升级 (W)",
    });
    const hint = new UILabel(this.UIRoot, {
      Name: "ReplaceHint",
      X: 24,
      Y: 268,
      Width: 252,
      Height: 48,
      FontSize: 12,
      TextColor: "#667085",
      HorizontalAlign: "Left",
      VerticalAlign: "Top",
    });
    update = (state: State): void => {
      updateUpgrades(state);
      const slot = state.slots.find((item) => `${item.id}` === selection.id);
      if (!slot) {
        details.Text = "请选择槽位";
        unlock.Visible = false;

        replace.Visible = false;
        upgrade.Visible = false;
        hint.Visible = false;
        return;
      }
      unlock.Visible = true;
      replace.Visible = slot.unlocked;
      upgrade.Visible = slot.unlocked;
      hint.Visible = slot.unlocked;
      const replaceBlocker = this.getActionBlocker(new QueueSwordReplacementAction(slot.id));
      const recommended = (this.game as Game).isSlotReplacementRecommended(slot.id);
      replace.Disabled = !recommended || replaceBlocker !== null;
      const queueIndex = state.pendingReplacements.findIndex((request) => request.slotId === slot.id);
      replace.Text = queueIndex >= 0 ? "已加入置换队列 (R)" : "一键置换升级 (R)";
      const forgeSlotId = state.pendingReplacements[0]?.slotId ?? slot.id;
      const executionBlocker = this.getActionBlocker(new ReplaceQueuedSwordAction(forgeSlotId));
      hint.Text = queueIndex >= 0
        ? `按矿区期望 · 排队 #${queueIndex + 1}\n${executionBlocker?.reason ?? "出炉后比较队列"}`
        : `按矿区期望 · ${recommended ? executionBlocker?.reason ?? "可加入置换队列" : "仅推荐置换槽位可置换"}`;
      const blocker = this.getActionBlocker(new UnlockSlotAction(slot.id));
      unlock.Disabled = blocker !== null;
      unlock.Text = slot.unlocked ? "已解锁" : "解锁 (W)";
      const sword = state.swords.find((item) => item.id === slot.swordId);
      const upgradeBlocker = this.getActionBlocker((this.game as Game).createSlotUpgradeAction(slot.id));
      upgrade.Disabled = upgradeBlocker !== null;
      upgrade.Text = sword ? "一键升级 (W)" : queueIndex >= 0 ? "排队中 (W)" : "获取并升级 (W)";
      if (slot.unlocked) {
        details.Text = `槽位 ${slot.id}\n${sword ? `品质 ${sword.quality}，Lv.${sword.level}，体型 ${sword.sizePercent ?? 100}%` : "空槽位"}\n金钱：${numberToText(state.money)}`;
        if (sword && !upgradeBlocker) {
          const qualityIncome = calculateSwordQualityIncome(this.config, sword.quality);
          const plan = calculateSwordUpgradePlan(this.config.swordUpgradeCurves, sword.level, state.money, qualityIncome);
          details.Text += `\n可升 ${plan.levels} 级 · ${numberToText(plan.cost)} 金币`;
        }
      } else {
        const price = calculateSlotUnlockPrice(this.config.slotUnlockCurve as CurveValue, slot.id);
        details.Text = `槽位 ${slot.id}\n解锁价格：${numberToText(price)}\n金钱：${numberToText(state.money)}`;
      }
    };
    unlock.OnClick = () => {
      const slot = this.state.slots.find((item) => `${item.id}` === selection.id);
      if (!slot) {
        return;
      }
      const action = new UnlockSlotAction(slot.id);
      if (!this.getActionBlocker(action) && this.consumeAction(action, [`解锁槽位 ${slot.id}`])) {
        this.game.UpdateUI?.();
      }
      update(this.state);
    };
    replace.OnClick = () => {
      const slot = this.state.slots.find((item) => `${item.id}` === selection.id);
      if (!slot) {
        return;
      }
      (this.game as Game).queueSwordReplacement(slot.id);
      update(this.state);
    };
    upgrade.OnClick = () => {
      const slot = this.state.slots.find((item) => `${item.id}` === selection.id);
      if (!slot) {
        return;
      }
      (this.game as Game).upgradeSlot(slot.id);
      update(this.state);
    };
    update(this.state);
    this.RegisterUpdateUI(update);
  }
}
