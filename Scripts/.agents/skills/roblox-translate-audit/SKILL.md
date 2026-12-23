---
name: roblox-translate-audit
description: 仅在用户显式调用时检查 Roblox 游戏代码中玩家可见、尚未加入翻译收集规则的 XLSX 字段。先列出代码证据，经用户确认后通过 MCP 追加字段并同步收集导出。
---

# 翻译字段查漏

只在用户主动调用 `$roblox-translate-audit` 时执行。默认到本地导出完成为止。用户明确只查漏或只改规则时，在指定步骤结束。

## 只读查漏

1. 读 [工作区指南](../../../AGENTS.md)、[本地化](../roblox-localization/SKILL.md)、[外部工具协作](../roblox-external-tools/SKILL.md) 和 [XLSX 游戏配置](../roblox-external-tools/references/game-config.md)。从 Scripts 确认 Git 根目录，核对配置 MCP 绑定的是同一项目。
2. 按工具指南用 `sgtk.docs.read` 读取 `AGENTS.md`、`skills/roblox-dev/SKILL.md` 和 `skills/roblox-dev/references/translation.md`。调用 `sgtk.roblox_dev.execute_script`，传入 `code` 为 `return {selected: translation.getRules(), catalog: translation.getCatalog()};`。后续每次调用都将首次返回的 `projectId` 与 `code` 并列传入。将 `result.selected.rules` 展开为（相对工作簿路径、配置 Key、字段 Key）集合，合并重复选择，区分数字和字符串。核对工程 ID 和 `result.catalog.diagnostics`，列出需要进一步核实的工作簿。
3. 从 Scripts 中的配置读取和玩家展示位置双向追踪。检查 `Text.TrSource`、封装函数、UI 文本赋值、提示和格式化参数，沿别名、跨模块传值和动态索引回溯实际字段。也检查直接显示配置原文的路径。排除仅用于内部 ID、资源路径、枚举、日志的值，以及由脚本常量或静态节点提供的文案。
4. 用配置 MCP 核实源工作簿、Meta 配置 Key、字段类型和实际样例。只考虑收集器支持的 `string`、`string_option`，结构表取列 Key，键值表取行 Key。以 Meta 中的配置 Key 定位数据，用实际展示代码确认字段用途。按字段比对已选集合，即使样例文本相同也要分别核查。

## 列出差异并等待确认

- 逐项编号，给出工作簿、配置 Key、字段 Key、原文样例、玩家看到它的位置和代码路径与行号。直接显示原文的路径要注明仍需代码接入。单列证据不足的字段和未覆盖范围。
- 展示遗漏清单和待核实范围，请用户确认全部或指定编号。等用户明确确认后，再追加对应字段。
- 检查完整且无遗漏，或用户明确跳过调整并继续时，省略追加步骤，按原规则导出。

## 通过 MCP 追加已确认字段

重新调用 `translation.getRules()` 核对最新选择。跳过已选字段，变化影响确认范围时重新对齐。将用户已确认且仍缺少的字段组成增量规则数组。沿用目录中的相对工作簿路径、配置 Key 和字段 Key，保留数字或字符串类型。

以下均为 `sgtk.roblox_dev.execute_script` 的请求参数。将占位符替换为首次查询返回的工程 ID。假设已有 Name，用户只确认补选 Desc，则只传 Desc。

```json
{
  "projectId": "<projectId>",
  "code": "return translation.addFields([{workbook: 'GoodsConfig.xlsx', config: 'GoodsData', fields: ['Desc']}]);"
}
```

检查 `error` 和 `calls`，再用 `return translation.getRules();` 回读，确认仅新增已批准的缺项且原选择保留。如有差异，列出预期和实际结果，请用户确认处理方式。

## 通过 MCP 同步收集导出

```json
{
  "projectId": "<projectId>",
  "code": "return translation.generate();"
}
```

等待同步返回。检查 `error` 和 `calls`，确认 `result.success === true`。以 `Scripts/` 为起点，按 `../GameKitWorkspace/` 解析导出路径，核对 `result.files` 中的 `csv`、`context`、`report` 和报告中的 CSV 摘要。

汇报实际新增、跳过和待核实字段，列出收集统计、警告和三份文件的相对路径。默认到此结束。仅当用户明确要求完整翻译流程或导出后继续翻译时，再按 [全表翻译与审查](../roblox-translate/SKILL.md) 使用本次导出的 CSV 和 AI 上下文继续翻译。
