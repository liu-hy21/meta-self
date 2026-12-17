# MetaSelf 运营中心与全链路埋点系统 — 设计文档

- **日期**：2026-12-17
- **入口位置**：iOS 客户端 `设置 → 系统与服务 → 运营中心`（展示模式下自动隐藏）
- **定位**：**Agent-First（99% 面向 AI Agent 通过 MCP 读取、分析与巡检）**；iOS 端仅保留极简健康概览供人偶尔瞥一眼或处理告警，**重火力全部放在后端埋点、聚合分析引擎、自动诊断与 MCP 接口**。
- **覆盖范围**：iOS 客户端 + Next.js 后端 API + MCP Server + 内置 LLM / Dots + 离线同步 + 数据资产
- **核心原则**：埋点与运营一体化、全链路无侵入自动采集、零外部重型依赖、离线优先上报、严格脱敏、MCP 零删除红线。

---

## 1. 背景与目标

### 1.1 意图
MetaSelf 已经覆盖 18+ 个个人/家庭/玩转/工作模块、56+ 个 MCP 工具以及 Dots 常驻 AI 代理。本系统旨在为你建立一套**个人操作系统级别的观测与运营中枢**：
1. **看得见系统健康**：后端接口、MCP 外部代理调用、内置 LLM 耗时/Token、离线同步与错误率一目了然。
2. **用数据驱动注意力机制**：记录每个 Tab 和业务卡片的真实打开频次、停留会话与冷热分布，自动找出「高频未置顶」和「30 天未碰的沉睡模块」，反哺注意力模式优化。
3. **让 AI 能帮你运维自己的系统**：运营系统本身自带 MCP 接口，外部 Codex / 定时巡检 Agent 可以直接拉取埋点、分析异常、写告警与巡检复盘，形成闭环。

### 1.2 Goals
- **全链路自动埋点**：覆盖 iOS 交互/生命周期、后端 `/api/v1/*` API、MCP JSON-RPC、LLM/Dots 推理与审批、离线同步与客户端异常。
- **一体化运营中心（iOS 设置内）**：总览健康度、功能与注意力分析、后端接口监控、MCP 与 AI 观测、实时事件流/告警/数据资产/巡检笔记。
- **独立运营 MCP 域（`ops`）**：6 读 + 3 写（严格零删除），支持外部 Agent 做全自动巡检与分析。
- **零阻塞与离线优先**：埋点写入异步 fire-and-forget，绝不拖慢或阻塞主业务；iOS 离线事件本地持久化队列，联网自动批量幂等补传。
- **隐私脱敏**：严禁采集密码、Token、API Key、二进制图片或日记/账本/消息敏感正文；只记录动作、模块 ID、路由模板、工具名、参数键名、耗时、状态码与错误码。

### 1.3 Non-Goals
- 不引入 PostHog / Sentry / Prometheus / Grafana / ClickHouse 等外部重型运维栈。
- 不做跨用户 SaaS 多租户运营后台（所有数据严格按 `userId` 隔离）。
- 不做任何物理删除埋点/告警的 MCP 接口（数据保留期清理可通过后续服务端配置或归档完成）。

---

## 2. 技术方案选型

| 方案 | 架构 | 优点 | 权衡 | 结论 |
| :--- | :--- | :--- | :--- | :--- |
| **方案 A：统一事件表 + 切面自动埋点** | 复用现有 MySQL + Prisma（新增 `OpsEvent`、`OpsAlert`、`OpsNote` 3 张表），在 `apiRoute`、`handleMcpRequest`、`dots-agent`、`llm-config` 与 iOS 统一入口自动采集 | 零额外运维组件；与 MetaSelf 鉴权、MCP、Dots、离线优先体系原生融合；个人单用户体量下 MySQL 索引查询极快 | 超大规模（千万级）时需按天做定时归档 | **推荐并采用** |
| 方案 B：外接 PostHog + Sentry + Grafana | 部署多套第三方可观测容器 | 图表更丰富 | 维护成本高、与离线优先本地库和 MetaSelf MCP 割裂 | 不采用 |

---

## 3. 全链路埋点采集体系（Taxonomy）

每条 `OpsEvent` 采用统一标准结构：
- `source`：`ios` | `api` | `mcp` | `llm` | `dots` | `sync` | `ops`
- `category`：`lifecycle` | `navigation` | `action` | `network` | `tool` | `inference` | `error` | `system`
- `name`：点分标准事件名（如 `app.launch`、`tab.switch`、`card.open`、`api.request`、`mcp.tool_call`、`llm.completion`）
- `level`：`info` | `warn` | `error`
- `module`：归属模块 ID（如 `today`、`dots`、`chores`、`finance`、`places`、`work`、`settings`）
- `success`：`Boolean`
- `durationMs`：`Int?`
- `statusCode`：`Int?`
- `errorCode`：`String?`
- `sessionId`：`String?`（iOS 单次前台会话 ID）
- `requestId`：`String?`（关联后端 `apiRoute` 请求 ID）
- `propsJson`：`Json?`（脱敏后的轻量属性，如 `{ route, method, tool, argKeys, model, promptTokens, completionTokens, fromMode, toMode }`）

### 3.1 四大自动埋点切面（覆盖全系统）
1. **后端 API 切面（`src/lib/api-v1/response.ts`）**：
   - 在 `apiRoute` 包装层统一记录每一个 `/api/v1/*` 请求的 HTTP 方法、归一化路由路径（将动态 ID 脱敏替换为 `:id`）、状态码、耗时（`durationMs`）、错误码、`requestId` 与 `userId`。
   - 跳过 `/api/v1/ops/events/batch` 自身的高频上报，防止自循环风暴。
   - 若单次请求 `>= 1500ms` 自动标记 `warn`（慢请求）；`status >= 500` 标记 `error`。
2. **MCP Server 切面（`src/lib/mcp/protocol.ts`）**：
   - 在 `handleMcpRequest` 统一记录 `initialize`、`tools/list`、`tools/call`（工具名 + 参数键名列表 + 耗时 + 成功/失败）、`resources/read`（URI + 耗时）。
   - 自动识别并归类工具所属域（如 `city_events`、`dots`、`ops`、`finance` 等）。
3. **LLM 与 Dots 切面（`src/lib/llm-config.ts`、`src/lib/dots-agent.ts`、`src/lib/finance-expense-agent.ts`）**：
   - 记录每次模型调用的模型名、耗时、成功/失败、以及返回体中的 `prompt_tokens` / `completion_tokens` / `total_tokens`。
   - 记录 Dots 关键业务事件：`dot.turn`、`dot.skill_run`、`dot.approval_requested`、`dot.approval_decided`（approve/reject/executed/failed）。
4. **iOS 客户端切面（`TelemetryStore.swift`）**：
   - **生命周期**：`app.launch`、`app.foreground`、`app.background`（携带本次 `durationMs`）。
   - **导航与注意力**：`tab.switch`、`card.open`（挂载在 `HomePortalLink` 全局组件上，一次性覆盖全部 18 张业务卡片！）、`mode.navigation_switch`（领域 ↔ 注意力）、`mode.presentation_switch`。
   - **网络与同步**：`network.status_change`、`sync.completed`、`sync.failed`、`offline.mode_toggle`。
   - **Dots 与关键操作**：`dot.message_sent`、`dot.control_open`、`dot.avatar_updated`、`dot.skill_triggered`、`dot.approval_tap`。
   - **客户端离线队列**：本地持久化于 `Application Support/MetaSelfOps/<sha256(scope)>.json`（最多保留 5000 条滚动缓冲），联网后按 `clientId` 幂等批量上报（每次最多 100 条）；**离线时也能直接在「运营中心」查看本机已采集的统计与事件流**。

---

## 4. iOS 极简看板设计（`设置 → 运营中心`）

> 人 99% 的时间不会打开这里；所有深度下钻、分位数趋势、冷热对比与多维聚合全部交给 Agent 通过 MCP 完成。iOS 端不做臃肿的多分栏图表，只保留**单页极简状态面板**（复用 `MetaSelfStyle` / `.tactileSurface`）：

1. **健康状态卡**：健康分（0–100）+ 状态灯 + 埋点队列同步状态（待上报条数 / 一键上报）。
2. **核心 4 格指标**（默认近 7 天，可切换 `24h / 7天 / 30天`）：总事件 / API 成功率 / MCP 调用 / 活跃告警。
3. **未解决告警**（仅当存在时展示）：支持一键「确认」或「已解决」。
4. **最新 Agent 巡检简报**：展示最近由外部 Agent / Dots 写入的 `OpsNote` 结论（点开可看详情）。
5. **底部轻量操作**：`立即自检`（触发服务端诊断并刷新告警）与 `最近事件`（二级精简列表，仅排查故障时查看）。

---

## 5. 数据模型设计（Prisma Schema）

新增 3 张表（按 `userId` 隔离，合理建组合索引保证聚合查询速度）：

1. **`OpsEvent`**
   - `id`, `userId`, `clientId` (`VarChar(64)?`, 用于 iOS 批量补传幂等去重)
   - `source` (`VarChar(20)`), `category` (`VarChar(24)`), `name` (`VarChar(80)`), `level` (`VarChar(12)`, default `"info"`)
   - `module` (`VarChar(40)?`), `success` (`Boolean`, default `true`)
   - `durationMs` (`Int?`), `statusCode` (`Int?`), `errorCode` (`VarChar(60)?`)
   - `sessionId` (`VarChar(64)?`), `requestId` (`VarChar(64)?`)
   - `propsJson` (`Json?`)
   - `occurredAt` (`DateTime`, default `now()`), `createdAt` (`DateTime`, default `now()`)
   - 索引：`@@unique([userId, clientId])`、`@@index([userId, occurredAt])`、`@@index([userId, source, occurredAt])`、`@@index([userId, name, occurredAt])`、`@@index([userId, level, occurredAt])`
2. **`OpsAlert`**
   - `id`, `userId`, `code` (`VarChar(60)`), `severity` (`info | warn | critical`)
   - `title` (`VarChar(120)`), `detail` (`Text`), `source` (`VarChar(24)`, default `"system"`)
   - `status` (`open | acknowledged | resolved`), `occurrenceCount` (`Int`, default `1`)
   - `firstSeenAt`, `lastSeenAt`, `resolvedAt?`, `createdAt`, `updatedAt`
   - 索引：`@@index([userId, status, lastSeenAt])`
3. **`OpsNote`**
   - `id`, `userId`, `title` (`VarChar(120)`), `content` (`Text`), `tag` (`VarChar(24)`, default `"review"`), `author` (`VarChar(24)`, default `"user"`)
   - `createdAt`, `updatedAt`
   - 索引：`@@index([userId, createdAt])`

---

## 6. 后端 API 与运营 MCP 接口

### 6.1 移动端 REST API（`/api/v1/ops/*`）
- `POST /api/v1/ops/events/batch`：接收 iOS 离线/在线批量埋点（最多 100 条/批，`skipDuplicates` 幂等落库）。
- `GET /api/v1/ops/summary?window=7d`：为 iOS 极简看板提供轻量摘要（健康分、4 格核心 KPI、活跃告警、最近 5 条巡检简报）。
- `GET /api/v1/ops/events?source=&level=&limit=50`：极简最近事件列表（仅排障查看）。
- `POST /api/v1/ops/diagnostics/run`：触发全系统自动健康诊断，返回问题列表并自动 upsert 对应 `OpsAlert`。
- `PATCH /api/v1/ops/alerts/[id]`：更新告警状态（`acknowledged` / `resolved`）。

### 6.2 强后端分析引擎（`src/lib/ops-analytics.ts`）与运营专属 MCP 域（`ops`，严格零删除）
**新增 MCP Resources（2 个）**：
- `ops://schema`：`OpsEvent` / `OpsAlert` / `OpsNote` 完整字段定义与脱敏规则。
- `ops://taxonomy`：全系统标准事件名字典（`app.*`、`tab.*`、`card.*`、`api.*`、`mcp.*`、`llm.*`、`dot.*`、`sync.*`）。

**只读工具（10 个，Agent-First 深度观测）**：
- `ops_get_overview`：健康分 + 扣分根因拆解 + 本期 vs 上期环比 Delta% + 活跃告警。
- `ops_query_events`：按 `source` / `category` / `level` / `name` / `module` / `success` / `request_id` / `session_id` / 任意起止时间检索原始脱敏事件流。
- `ops_aggregate_events`：**自由多维聚合**（支持按 `source / category / name / module / level / hour / day / status_code / error_code` 任意 `group_by`，输出计数、错误数、错误率、平均与 P95 耗时）。
- `ops_get_timeseries`：按 `hour` 或 `day` 分桶输出事件量、错误量与平均延迟趋势序列（便于 Agent 识别高峰与突发毛刺）。
- `ops_get_api_metrics`：按归一化路由输出调用量、错误率、**P50 / P90 / P95 / P99 / Max / Avg** 延迟、错误码分布与慢请求样本。
- `ops_get_mcp_metrics`：按工具名输出调用量、成功率、P50/P95 耗时、参数键分布、最近失败样本与按域汇总。
- `ops_get_llm_and_dots_metrics`：按模型输出调用量、Prompt/Completion/Total Token、延迟、失败率，以及 Dots 技能触发排行与 Approvals 批准/拒绝/失败率。
- `ops_get_usage_analytics`：模块冷热排行、Tab 分布、会话数与平均停留时长、24 小时活跃热力、模式切换频次、沉睡模块与**注意力分级建议**。
- `ops_get_data_inventory`：全库 18+ 业务表实时记录总量与近 7 天 / 30 天增量。
- `ops_list_alerts_and_notes`：查询告警列表（含历史已解决）与过往 Agent 巡检简报。

**写入工具（4 个，严格零删除）**：
- `ops_track_event`：外部 Agent / 定时脚本主动上报自定义运维、采集或健康事件。
- `ops_run_diagnostics`：触发后端自动巡检规则引擎（检测 API 错误激增、慢接口、MCP 持续失败工具、LLM 异常、沉睡高频模块、活跃度骤降），返回结构化诊断报告并可选自动写入 `OpsAlert`。
- `ops_upsert_alert`：按 `code` 去重创建告警，或将已有告警更新为 `acknowledged` / `resolved`。
- `ops_add_note`：向运营中心写入一条巡检报告、根因分析或优化建议（人可在 iOS 设置里直接看到）。

---

## 7. 我的默认决策（供确认）
- **健康分算法**：初始 100 分；API 错误率每 1% 扣 4 分（最多扣 30），MCP 错误率每 1% 扣 3 分（最多扣 25），P95 延迟超 1500ms 扣 10 分、超 3000ms 扣 20 分，每条未解决 `critical` 告警扣 10 分、`warn` 扣 4 分。
- **脱敏边界**：绝不记录任何 `password`、`token`、`apiKey`、`secret`、`authorization`、`content`、`body`、`remark`、`imageBase64` 字段值。
- **数据库上线提示**：与其他新增表一致，落地时更新 `prisma/schema.prisma` 并运行 `npx prisma generate` 与全栈构建；待回到局域网 MySQL 后执行一次 `npx prisma db push` 即可建表；**在此之前，iOS 端已可在「运营中心」离线实时查看本机采集的所有事件、模块冷热排行与 Tab 分布**。
