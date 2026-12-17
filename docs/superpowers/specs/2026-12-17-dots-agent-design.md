# MetaSelf Dots — 产品与技术设计文档（对标 ChatGPT Dots）

- **日期**：2026-12-17
- **目标平台**：MetaSelf iOS 原生客户端（SwiftUI）+ Next.js 后端 API + Prisma/MySQL + MCP Server
- **核心原则**：功能与信息架构 100% 对标 ChatGPT Dots，视觉语言 100% 沿用 MetaSelf（OLED Tactile Glass 深色 / Alabaster Hardware 浅色），严格遵守离线优先与零删除红线。

---

## 1. 背景与目标

### 1.1 意图
将 MetaSelf 底部新增的 **Dots** Tab 从单纯的「被动脉冲卡片展示页」，升级为与 **ChatGPT Dots** 完全对标的**常驻个人 AI 代理工作空间**：
- 它不是一次性问答窗口，而是拥有独立形象、长期记忆、后台任务动态、审批闸门、可复用技能与自定义边界的常驻数字分身。
- 它以 MetaSelf 的生活/家庭/工作/财商数据为底座，把「人主动查模块（Pull）」之外的跨模块执行、提醒与代办（Push + Delegate）统一承接在一个专属界面里。

### 1.2 Goals
1. **ChatGPT Dots 完整功能对标**：常驻主线程（对话 + 动态卡 + 审批卡 + 主动推送卡）、可定制 Dot 形象与 `@handle`、Activity 时间线、Approvals 审批队列、Memory 私密记忆笔记、Skills 可复用技能、Instructions & Rules 行为边界。
2. **双引擎驱动（方案 A）**：App 内实时对话与技能执行由 MetaSelf 后端内置 LLM（复用 `src/lib/llm-config.ts`）+ 现有只读/写入工具完成；外部 Codex / 常驻 Agent 继续通过 MCP 双向读写同一个 Dot。
3. **安全与隐私铁律**：
   - 继承 MetaSelf MCP **零删除红线**，Dot 永远不具备删除任何业务数据的能力。
   - 写操作经过 **Approvals 审批闸门**（可按策略配置「全部写入需审批」或「高风险写入需审批」）。
   - 严格尊重 `PrivacyCard` 可见性与展示模式（`isPresentationMode`），隐藏域数据不向界面暴露也不自动触发越权展示。
4. **离线优先**：所有 Dot 配置、对话历史、记忆、技能与待发指令均持久化在本地 `storageScope`，无网时可完整浏览、定制形象、编辑记忆/技能、撰写待发消息与审批意向，联网后自动合并同步，绝不被远端覆盖。
5. **MetaSelf 极简视觉**：完整沿用 `MetaSelfStyle`、`HomeStyle`、`.tactileSurface`、`.tactileRecessed`；杜绝无意义的二级说明小字，让布局和状态点自己说话。

### 1.3 Non-Goals / Anti-Goals
- **不做云端桌面/远程浏览器虚拟机**：MetaSelf 的执行域是用户自有的个人生活数据系统与外部 MCP，不内置无头浏览器爬外网。
- **不做多 Dot 社交群聊或 Slack/Teams 外部接入**（V1 聚焦个人唯一常驻 Dot，数据结构预留扩展）。
- **不做语音实时通话**（V1 聚焦文本派活、技能触发、审批卡片与后台动态；后续可扩展语音输入）。
- **绝不引入任何破坏性删除工具**。

---

## 2. 技术方案对比与选型

| 方案 | 驱动方式 | 优点 | 权衡 | 结论 |
| :--- | :--- | :--- | :--- | :--- |
| **方案 A：内置 LLM + 外部 MCP 双驱动** | MetaSelf 后端直接调用 `llm-config.ts` 大模型并挂载内部安全工具；同时提供 MCP 读写接口供 Codex 等外部 Agent 协同写入动态、记忆与审批请求 | App 内发送消息/运行技能可**实时思考并执行**；外部 Agent 也能 24/7 后台推送与发起审批，体验最完整地复刻 ChatGPT Dots | 需要后端实现工具调用循环与审批回放执行器 | **已选定** |
| 方案 B：纯外部 Agent + MCP 控制台 | 后端只存消息与队列，不调 LLM，完全等待外部脚本/Codex 轮询拉取 | 后端零 LLM 逻辑 | App 内对话无法即时响应，不符合 ChatGPT Dots 随时交互与派活体验 | 不采用 |

---

## 3. 界面与交互设计（ChatGPT Dots 结构 × MetaSelf 视觉）

### 3.1 底部主 Tab 与动态形象
- 底部 TabBar 保留 `Dots` 独立 Tab（位于「今天」右侧），使用自定义矢量模板图标 `DotsTabIcon`。
- 新增原生 SwiftUI 矢量组件 `DotAvatarView`，按用户的形象配置实时渲染：
  - **外形（Shape）**：`cloud`（默认蓬松云朵）、`pebble`（鹅卵石）、`blob`（灵动气泡）、`star`（柔角星）、`clover`（四叶草）。
  - **配色（Color）**：7 种 MetaSelf 体系色（钛墨 / 霓虹紫 / 琥珀 / 冰青 / 珊瑚 / 霓粉 / 湛蓝）。
  - **眼睛（Eyes）**：`happy`（默认弯弯笑眼）、`dot`（圆点）、`star`（星眼）、`wink`（眨眼）、`calm`（平静）。
  - **配饰（Accessory）**：`none`（无）、`glasses`（细框眼镜）、`shades`（墨镜）、`headphones`（头戴耳机）、`halo`（光环）。
  - **状态点**：右下角微光指示灯（待命 / 后台运行中 / 待你审批）。

### 3.2 主界面：`DotsScreen`（常驻单线程）

```text
+--------------------------------------------------+
| [Avatar•] Dot 名称  @handle     [动态]  [形象✎]  |  <- 点击左侧身份栏进入 Dot 控制面板
+--------------------------------------------------+
|  [待审批横幅：有 N 项操作等你批准 →]（仅待审批>0）|
+--------------------------------------------------+
|                                                  |
|   [Dot 卡片 · 后台动态]                           |
|   ● 已完成「每周家务与补货梳理」                    |
|     查看结果 · 3 步工具调用                        |
|                                                  |
|   [Dot 卡片 · 待审批 (Approval)]                  |
|   ● 准备记录一笔大额消费：体检 ¥680                |
|     [   批准执行   ]   [   拒绝   ]               |
|                                                  |
|   [用户气泡]                                      |
|   帮我看看这周末重庆有什么值得去的免费展览          |
|                                                  |
|   [Dot 回复气泡]                                  |
|   帮你筛了近 7 天主城九区的活动，有 2 场免费展...  |
|   [ 跳转：好吃加好玩 · 活动 → ]                   |
|                                                  |
+--------------------------------------------------+
| [⚡技能]  给 Dot 发消息或派活...         [发送↑]  |  <- 底部常驻输入栏
+--------------------------------------------------+
```

- **顶部身份栏**：点击头像/名称打开 **Dot 控制面板（`DotControlSheet`）**；右侧提供两个轻量图标按钮直达「动态时间线」与「形象定制」。
- **信息流四类消息体**（全部使用 `MetaSelfStyle.surface` / `.tactileSurface` 卡片，无冗余小字）：
  1. **对话气泡（Chat）**：用户右侧强调色气泡、Dot 左侧质感卡片；工具执行时展示极简步骤标签（如「已查活动」「已查家务」），支持关联模块一键直达。
  2. **任务进度卡（Activity）**：展示后台或技能执行的状态（运行中 / 已完成 / 失败）及精炼结果摘要。
  3. **审批卡（Approval）**：操作暂停并高亮展示将要写入的内容摘要，提供 **「批准」** 与 **「拒绝」** 两个主按钮；点击批准后服务端立刻执行该工具并把结果回写到卡片状态（`已执行` / `已拒绝`）。
  4. **主动洞察卡（Pulse）**：无缝融合现有 `TodayPulseCard` 主动推送，保留跳转与「有用 / 忽略」反馈。
- **底部常驻输入栏**：支持多行输入、点击左侧 `⚡` 图标弹出 **Skills 快捷触发面板**一键运行常用技能，点击发送即异步调用后端 Agent（离线时本地入队并标明待同步）。

### 3.3 Dot 控制面板：`DotControlSheet`（点击顶部身份栏进入）
严格对标 ChatGPT Dots 的 6 个管理分区，采用简洁分组列表 + 二级页面，不堆叠多余解释文案：
1. **形象与身份（Customize）**：
   - 顶部大号 `DotAvatarView` 实时预览 + 自动生成的 Handle（`@<账号>-<Dot名>`）。
   - 名称输入、Shape / Color / Eyes / Accessory 四组横向胶囊选择器，实时预览并自动保存同步。
2. **动态（Activity）**：
   - 按时间倒序展示后台执行、技能运行、外部 MCP 写入与审批执行记录，支持按状态筛选（全部 / 运行中 / 已完成）。
3. **审批（Approvals）**：
   - 待审批置顶，下方为历史审批记录；支持在列表内直接批准/拒绝并查看工具参数明细。
4. **记忆（Memory）**：
   - 展示 Dot 自动提取与用户手动添加的长期私密笔记（偏好 / 进行中事项 / 背景事实）。
   - 支持新增、编辑、置顶与归档（归档不物理销毁，可恢复）。
5. **技能（Skills）**：
   - 内置 4 个开箱即用的 MetaSelf 技能模板：
     - `本周家务与补货梳理`
     - `周末重庆活动精选`
     - `月度消费核对`
     - `工作日报复盘`
   - 支持用户自定义新技能（名称、执行步骤 Prompt、触发周期 `手动 / 每日 / 每周 / 每月`、启停开关）及一键 **「立即运行」**。
6. **指令与边界（Instructions & Rules）**：
   - **自定义指令**：多行文本，定义 Dot 的沟通风格与决策偏好。
   - **写入审批策略**：`每次写入均需审批`（最严格，默认）/ `仅高风险写入需审批`（如财商/工作记录需审批，日常家务打卡/补货项可自动执行）。
   - **免打扰时段**：开关 + 起止时间（控制主动推送卡片频率）。
   - **模块访问权限**：按域开关（家庭 / 玩转 / 个人 / 财商 / 工作），默认遵循现有 `PrivacyCard` 可见状态。

---

## 4. 数据模型设计（Prisma Schema）

在 `prisma/schema.prisma` 中新增以下 6 张表（均按 `userId` 隔离，延续现有 `cuid()` 主键风格）：

1. **`DotProfile`**（每用户 1 条，`userId @unique`）
   - `name` (`VarChar(40)`, default `"Dot"`), `handle` (`VarChar(60)`)
   - `shape` (`VarChar(20)`, default `"cloud"`), `color` (`VarChar(20)`, default `"violet"`), `eyes` (`VarChar(20)`, default `"happy"`), `accessory` (`VarChar(20)`, default `"none"`)
   - `instructions` (`Text`), `writePolicy` (`VarChar(30)`, default `"ask_every_write"`), `quietHoursJson` (`Json?`), `allowedDomainsJson` (`Json?`)
   - `status` (`VarChar(20)`, default `"idle"`)
   - `createdAt`, `updatedAt`
2. **`DotMessage`**
   - `id`, `userId`, `clientId` (`VarChar(64)?`, 用于离线幂等去重)
   - `role` (`user | assistant | system`), `kind` (`chat | activity | approval | pulse`)
   - `content` (`Text`), `targetCard` (`VarChar(40)?`), `approvalId` (`String?`), `activityId` (`String?`), `toolStepsJson` (`Json?`)
   - `createdAt`
   - 索引：`@@index([userId, createdAt])`, `@@unique([userId, clientId])`
3. **`DotActivity`**
   - `id`, `userId`, `title` (`VarChar(120)`), `summary` (`Text`)
   - `status` (`running | completed | failed | waiting_approval`)
   - `source` (`builtin_llm | skill | mcp`), `skillId` (`String?`), `targetCard` (`VarChar(40)?`), `toolStepsJson` (`Json?`)
   - `startedAt`, `finishedAt?`, `createdAt`, `updatedAt`
4. **`DotApproval`**
   - `id`, `userId`, `title` (`VarChar(120)`), `summary` (`Text`)
   - `actionTool` (`VarChar(80)`), `actionArgsJson` (`Json`), `riskLevel` (`low | medium | high`)
   - `status` (`pending | approved | rejected | executed | failed`), `resultSummary` (`Text?`)
   - `requestedBy` (`builtin_llm | mcp`), `decidedAt?`, `createdAt`, `updatedAt`
5. **`DotMemory`**
   - `id`, `userId`, `content` (`Text`), `category` (`preference | ongoing | fact`), `source` (`auto | user | mcp`)
   - `pinned` (`Boolean`), `archived` (`Boolean`), `createdAt`, `updatedAt`
6. **`DotSkill`**
   - `id`, `userId`, `name` (`VarChar(80)`), `prompt` (`Text`), `schedule` (`manual | daily | weekly | monthly`)
   - `enabled` (`Boolean`), `builtinKey` (`VarChar(40)?`), `lastRunAt?`, `createdAt`, `updatedAt`

> 注：继续保留 `TodayPulseCard`，Dots 主流会将其活跃记录映射展示并支持既有反馈接口，保证已接入的外部 MCP 推送向后兼容。

---

## 5. 后端 API、内置 LLM 代理与 MCP 协同

### 5.1 内置 LLM 代理（`src/lib/dots-agent.ts`）
- **模型配置**：复用 `getLlmSettings(userId)`（支持 DeepSeek 及用户已有配置；若尚未配置 API Key，返回清晰引导提示且不崩溃，本地对话和 MCP 能力依然可用）。
- **上下文组装**：`DotProfile.instructions` + `writePolicy` + 未归档的 `DotMemory`（置顶优先，最多 20 条）+ 最近 16 条 `DotMessage` + 当前北京时间。
- **挂载的安全工具集（零删除）**：
  - **只读工具（自动执行）**：读取今日家务、补货清单、重庆近期活动、工作日报、大额消费与资产概览、身体/心情记录、衣橱概览。
  - **记忆工具（自动执行）**：`save_dot_memory`（当用户明确表达偏好或重要长期事项时写入 `DotMemory`）。
  - **写入工具（经过 Approval 闸门）**：`create_shopping_item`、`upsert_work_daily_log`、`create_city_event`、`create_mind_entry`、`create_chore_item`、`push_today_pulse` 等。
    - 若命中当前 `writePolicy` 审批规则：立即创建 `DotApproval(status: "pending")` + `DotActivity(status: "waiting_approval")` + `DotMessage(kind: "approval")`，向模型返回「已提交审批，等待用户确认」。
    - 用户点击 **批准** 后，`executeDotApproval(userId, approvalId)` 调用对应服务端写入函数，更新 `DotApproval(status: "executed")` 与 `DotActivity(status: "completed")`，并追加一条结果气泡。
- **工具调用轮次上限**：单次用户消息最多 5 轮 tool-call，90 秒超时保护，防止死循环。

### 5.2 移动端 REST 接口（`/api/v1/dots/*`）
- `GET /api/v1/dots/workspace`：一次性返回 `profile`、`messages`（最近 60 条）、`activities`、`approvals`、`memories`、`skills`、`pulses`（首次访问自动初始化默认 `DotProfile` 与 4 个内置 `DotSkill`）。
- `PATCH /api/v1/dots/profile`：更新形象、名称/Handle、指令、写入策略、免打扰与域权限。
- `POST /api/v1/dots/messages`：接收 `{ clientId, content }`，保存用户消息并执行 `runDotAgentTurn()`，返回最新产生的消息、动态、审批与记忆增量。
- `POST /api/v1/dots/approvals/[id]/decide`：接收 `{ decision: "approve" | "reject", note? }`，批准则真正执行挂起的工具并落库结果。
- `POST /api/v1/dots/memories` / `PATCH /api/v1/dots/memories/[id]`：新增、编辑、置顶或归档记忆。
- `POST /api/v1/dots/skills` / `PATCH /api/v1/dots/skills/[id]` / `POST /api/v1/dots/skills/[id]/run`：管理技能并把技能作为一次任务派发进主线程执行。

### 5.3 MCP 双向扩展（`src/lib/mcp/dots.ts`，零删除）
让 Codex 等外部常驻 Agent 与 App 内置 Dot 共享同一套状态：
- **只读**：`get_dot_workspace`、`list_dot_memories`、`list_dot_skills`、`list_dot_approvals`、`list_dot_activities`
- **写入**：
  - `post_dot_message`：外部 Agent 向 Dot 线程发送主动汇报或卡片
  - `log_dot_activity`：外部 Agent 写入/更新后台任务时间线
  - `request_dot_approval`：外部 Agent 遇到需人工拍板的动作时，直接向 iOS Dots 推送审批卡片
  - `upsert_dot_memory`：外部 Agent 沉淀长期记忆笔记
  - `upsert_dot_skill`：外部 Agent 注册或更新可复用技能

---

## 6. iOS 客户端模块拆分与离线优先策略

### 6.1 模块文件规划
- **核心模型与 API**（`ios/MetaSelfCore/Sources/MetaSelfCore/`）：
  - `DotsModels.swift`：全部强类型 Codable 模型（`DotWorkspace`, `DotProfile`, `DotMessage`, `DotActivity`, `DotApproval`, `DotMemory`, `DotSkill` 及枚举）。
  - `DotsAPI.swift`：对 `/api/v1/dots/*` 的 `MetaSelfAPI` 扩展。
- **本地离线存储**（`ios/MetaSelfApp/Features/Dots/`）：
  - `DotsStore.swift`：按 `storageScope` 持久化整个 `DotWorkspace` + 待同步队列（本地消息/形象修改/记忆/技能/审批决定）；在线拉取远端时以 `id` / `clientId` **合并保留本地未同步项**，绝不清空覆盖。
- **UI 视图**（`ios/MetaSelfApp/Features/Dots/`）：
  - `DotAvatarView.swift`：可定制矢量 Dot 角色组件（支持 5 种外形 × 7 种配色 × 5 种眼神 × 5 种配饰 + 状态微光）。
  - `DotsScreen.swift`：Dots 主界面（顶部可点击身份栏 + 待审批横幅 + 混合信息流 + 底部输入栏与技能快捷选择器）。
  - `DotControlSheet.swift`：点击身份栏进入的 6 宫格/分组控制面板（含形象定制、动态、审批、记忆、技能、指令与边界子视图）。

### 6.2 验收标准
1. **Web/Backend**：`npx prisma generate` 通过，`npx tsc --noEmit` 通过，MCP catalog 自动包含新增 Dots 工具且 `deleteToolsCount === 0`。
2. **iOS 模拟器 & 真机**：
   - iPhone 13 Pro 模拟器浅色 & 深色模式布局正常，无多余小字干扰，Dynamic Type 大字号下不裁切。
   - 离线状态下可完整体验形象定制、新增/编辑记忆与技能、发送待同步消息；联网后自动同步并在配置 DeepSeek API Key 时实时获得 Dot 工具调用与审批卡回复。
   - 真机签名并安装到 `iPhone 13 Pro（万有引力号）`。

---

## 7. 交由实现者敲定的细节（我的默认决策）
- **默认 Dot 身份**：名称 `Dot`，Handle `@metaself-dot`，默认外形 `cloud`（蓬松云朵）、配色 `violet`、眼神 `happy`（弯弯笑眼）、无配饰，与你提供的参考图保持一致。
- **默认审批策略**：默认开启 `ask_every_write`（所有写入操作先弹审批卡片，你点批准才落库），你可以在控制面板里随时切换为仅高风险审批。
- **内置 LLM 降级**：若当前账号尚未配置 DeepSeek Key，发消息后 Dot 会友好提示去设置里配置模型，同时所有本地笔记、技能、定制形象及外部 MCP 推送完全可用。
- **MySQL 迁移提示**：由于当前机器不在局域网 MySQL 环境（`192.168.1.192:3306`），落地时会更新 `prisma/schema.prisma` 并完成 `prisma generate` 和完整代码构建，待你回到局域网时执行一次 `npx prisma db push` 即可建表上线。
