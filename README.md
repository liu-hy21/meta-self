# MetaSelf

> **Attention is all I need.**

MetaSelf 是一个自托管的个人生活系统，由 **数据底座** 与 **全能助手** 两部分组成。当前只维护 **iOS 原生客户端** 及为其服务的 `/api/v1` 与 `/api/mcp` 后端接口（历史 Web 页面不再作为维护重点）。

---

## 核心理念：95 / 5 原则

> 95% 与 5% 是用来划分注意力的比喻，并非严格量化指标。

1. **95% · 数据底座（平时不看，只负责维护）**
   - 沉淀家庭、玩转、个人各维度的真实生活状态（衣橱、厨房、家务、住宅数字孪生、重庆活动、收藏地点、展示面、工作日报与资产、身体、心态、财商、亲密关系、名言等）。
   - 平时**不需要**打开软件翻看这些数据。
   - 主要的维护方式是：**不定时给外部 Agent 打语音，由外部 Agent 通过 MCP 把数据静默维护进系统**；在手机上仅做少量高频勾选、拍照或手动确认。

2. **5% · 全能助手（只看最终形态信息）**
   - 平时只看助手交付的**最终形态信息**——即**对当下做决策和提醒最有效的信息**。
   - 这些信息背后可以由任何合适的方法加工出来：纯确定性规则/传统算法、统计聚合、间隔重复、Dots 的本地推荐，或外部 Agent 的跨模块推理。
   - 最终形态收敛为两种呈现：**最有效的少量看板 + 最有效的系统主动提醒**。

---

## 架构总览

MetaSelf 把**个人记录、业务规则和操作权限**放在自己控制的系统里，把交互交给适合当下的入口。比如，同一笔午餐消费可以在 iPhone 表单中录入，也可以由 ChatGPT 根据一句话代为记录。两个入口都要遵守同一套账本规则，事后都能从同一本账里查到结果。

### 产品架构 · 人在什么时候使用什么

| 使用场景 | 入口 | 产品职责 |
| --- | --- | --- |
| 随口记录、跨领域提问 | ChatGPT 中的私人插件 MetaSelf | 理解意图，选择已授权的工具，解释查询结果或反馈写入状态 |
| 拍照、上传、核对和修改 | MetaSelf iOS | 提供原生表单、文件预览、手动确认和离线保存 |
| 日常扫一眼 | 今天、高频、桌面小组件 | 展示近期提醒、摘要和最多五个高频入口 |
| 被动回顾 | Dots 与 iOS 本地通知 | 本地算法从名言和想法资产中挑选一条，不调用大模型，不提供聊天输入框 |
| 集中整理 | 家庭、玩转、个人 | 按领域维护详细资料，查看长期变化 |
| 管理授权与执行记录 | 设置 | 管理直连 MCP 的令牌，查看已有 Agent 审批与动态。私人插件的授权单独管理 |

**记录和解释有不同的生命周期。** 一笔消费、一件衣服、一条想法可以使用多年。模型给出的穿搭建议或消费分析只服务于一次决策。只有经业务接口成功保存的内容才进入对应档案。更换对话工具时，原有档案仍可继续使用。

### 系统架构 · 哪些系统参与一次请求

下图的箭头表示调用方向，查询结果沿原路返回。虚线表示特定功能才会使用的外部依赖。

```mermaid
flowchart TB
    subgraph Entry["用户入口"]
        Phone["MetaSelf iOS"]
        Chat["ChatGPT 手机端或网页端"]
        Direct["支持远程 MCP 的客户端"]
    end
    subgraph Cloud["OpenAI 云端"]
        Agent["ChatGPT 理解意图和选择工具"]
        Site["MetaSelf 私人插件 · Sites 托管 MCP"]
    end
    subgraph Host["自托管 Ubuntu 服务器 · metaself.bond"]
        Mobile["手机 API /api/v1/*"]
        Bridge["插件接口 /api/v1/agent/tools"]
        MCP["直连接口 /api/mcp"]
        Dispatch["工具分发 handleMcpRequest"]
        Domain["领域规则与数据访问"]
        DB[("MySQL")]
        Files[("storage 文件与文档")]
        Backup["每日备份 · 保留七天"]
    end
    Phone <--> Local[("iPhone 本地记录、文件与待同步队列")]
    Phone --> Mobile
    Chat --> Agent --> Site --> Bridge
    Direct --> MCP
    Bridge --> Dispatch
    MCP --> Dispatch
    Dispatch --> Domain
    Mobile --> Domain
    Domain --> DB
    Domain --> Files
    DB --> Backup
    Files --> Backup
    Phone -.-> Weather["Open-Meteo 天气与城市数据"]
    Domain -.-> Market["证券行情与金价服务"]
    Domain -.-> Model["按功能配置的外部模型服务"]
```

| 边界 | 由谁负责 | 离线或服务中断时的影响 |
| --- | --- | --- |
| iPhone 与个人服务器 | iPhone 保存本机变更，服务器汇集已同步记录 | 支持离线的操作可继续，外部 Agent 暂时看不到尚未上传的内容 |
| 个人服务器与 ChatGPT | 服务器校验身份并执行业务，云端处理对话和工具结果 | 插件不可用时，原生 App 仍可独立使用。返回给插件的数据会进入外部处理范围 |
| 个人服务器与其他 Agent | 客户端负责推理与调度，通过远程 MCP 调用工具 | 某个客户端关机只影响依赖该客户端的任务 |
| 外部数据与模型供应商 | [天气](ios/MetaSelfApp/Features/TodayForecast.swift)、[行情](src/lib/finance-market-quotes.ts)和[模型配置](src/lib/llm-config.ts)各自独立 | 某项外部服务不可用时，应区分数据缺失和真实的零值，无需重建个人档案 |
| Mac、GitHub 与生产服务器 | Mac 开发和验收，GitHub 保存版本，Ubuntu 运行已部署服务 | 日常手机查询无需 Mac 开机，也无需手机接入家庭局域网。家庭服务器及公网入口须保持在线 |

### 技术架构 · 三条接入路径，共用业务数据

| 路径 | 身份凭证 | 请求如何执行 |
| --- | --- | --- |
| 原生 App | 手机登录会话 | SwiftUI → MetaSelfCore → [Next.js 手机接口](src/app/api/v1) → 对应领域服务 |
| 远程 MCP 直连 | 客户端配置中的 Bearer 令牌 | MCP 客户端 → [JSON-RPC 入口](src/app/api/mcp/route.ts) → [工具分发器](src/lib/mcp/protocol.ts) |
| ChatGPT 私人插件 | Sites 登录身份与独立的服务端密钥 | ChatGPT → Sites 的 `/mcp` → [单次工具接口](src/app/api/v1/agent/tools/route.ts) → 同一个工具分发器 |

**插件是安装和使用工具的入口，MCP 规定了工具如何被发现和调用。** ChatGPT 通过 `tools/list` 获取工具名称、说明和参数，再通过 `tools/call` 发起调用。Sites 把这两种请求转换成 HTTPS 请求，业务代码留在 MetaSelf 服务器。手机生成的 MCP JSON 只配置直连客户端，重新生成它不会轮换插件凭证。

**数据层**由 [Prisma 数据模型](prisma/schema.prisma)、MySQL 和文件存储组成。结构化记录及部分图片二进制保存在数据库，数字资产等文件存入 `storage/`，通过数据库元数据关联。备份同时覆盖数据库和文件。手机端的 [OfflineStore](ios/MetaSelfCore/Sources/MetaSelfCore/OfflineStore.swift) 保留本地记录和待同步操作，远端刷新必须合并保留本机变更。

#### 从一句话到一笔可核对的记录

1. 用户在 ChatGPT 说「中午吃面花了 18 元」。ChatGPT 结合账本分类选择 `add_finance_expense`，缺少必要信息时先补齐。
2. Sites 验证调用者身份，将工具名与参数送到个人服务器。服务器校验独立凭证并确定数据所属用户。账户归属由服务端控制。
3. 分发器将该工具限定为消费，业务层校验并入账。模型不能借此写入收入、转账或持仓。MCP 不提供物理删除。
4. ChatGPT 根据执行结果回复。若请求超时，先查账确认是否已入账，再决定是否重试。手机在线时从同一本账读取，并保留未同步的本机记录。

#### 运行与演进

- **当前已验证**。手机 ChatGPT 可以使用私人插件。云端验收时发现 100 个工具，并实测想法、数字资产、名言和工作日志四项读取。工具数是当时的快照，不能据此推断所有写入均已端到端验收。
- **发布边界**。业务数据变化后重新查询即可。新增 REST 路由还需注册工具和实现分发。工具定义变化后，部署服务器、重新私密发布原 Site，再从 ChatGPT 新对话验收。GitHub 与 Sites 分别管理版本。
- **可选扩展**。若未来要从 MetaSelf 原生界面提交自然语言长任务，可在 Ubuntu 上另设受限的 Agent 执行环境和任务队列。现有 ChatGPT 插件查询由云端完成推理，无需这项扩展，也不依赖 Mac 上的 Codex。

接入历史、认证、故障排查和续期见[数据接入](数据接入.md)。部署与验收见[标准发布流程](AGENTS.md#标准发布流程)。

---

## 核心设计原则

- **把注意力还给人**：克制不是删掉细节，而是让人少费一次心，同时保留足以改变决定的条件。
- **双导航模式**：
  - **注意力模式（日常默认）**：底栏包含 **「今天」**（天气穿搭与业务提醒）、**「Dots」**（接收名言和单条想法，开启后每日最多一条不定时 iOS 通知，点顶部形象可定制）、**「高频」**（最多 5 个常用模块）。Agent 审批和执行动态位于设置。
  - **领域模式（深度整理）**：**「家庭 / 玩转 / 个人」**，仅在专门留出整块时间整理档案或复盘时主动切换进入。
- **离线优先，永不覆盖**：本机离线数据是最高优先级数据源；涉及写入的模块优先在线提交，连不上时自动降级入离线队列，联网后按更新时间合并同步，绝不静默覆盖未同步的本地记录。
- **MCP 安全红线**：
  - **严格零删除（STRICT NO-DELETE）**：MCP 不暴露任何物理删除工具；物理删除仅限用户在 iOS App 内手动操作。
  - **财商写入边界**：财商模块仅支持通过 MCP 写入**消费（`EXPENSE`）**流水（`add_finance_expense`）；收入、转账、持仓、计划、档案等均为严格只读。
- **数据主权**：外部大模型与 Agent 可以随时更换，但个人生活数据始终掌握在自己的服务器与 iPhone 本机，并通过服务器定时任务每日自动备份数据库与 `storage/`（保留 7 天）。

---

## 目录结构

```text
├── ios/
│   ├── MetaSelfApp/          # SwiftUI iOS 主应用（注意力模式、Dots、各领域工作区）
│   ├── MetaSelfCore/         # Swift Package：API 客户端、模型、离线存储与同步队列
│   └── MetaSelfWidgets/      # iOS 桌面小组件
├── src/
│   ├── app/api/v1/           # 供 iOS 客户端调用的 REST API
│   ├── app/api/mcp/          # Streamable HTTP MCP 服务端入口（/api/mcp）
│   └── lib/
│       ├── mcp/              # MCP 协议、工具手册（catalog.ts）与各域读写实现
│       ├── dots-agent.ts     # 内置 Dots Agent 编排与审批执行
│       └── ...               # 业务逻辑、城市活动、Today Pulse、运维遥测
├── prisma/                   # MySQL Schema 与迁移脚本
└── docs/                     # 设计随笔、iPhone 界面风格报告与产品文档
```

---

## 外部 Agent 直连接入（MCP）

- **端点**：`POST /api/mcp`（Streamable HTTP，JSON-RPC 2.0）
- **鉴权**：`Authorization: Bearer <token>`（在 iOS App「设置 → MCP 服务」生成定时令牌，或使用服务端 `.env` 中的 `METASELF_MCP_TOKEN`）
- **数字资产** 使用 `upload_digital_asset` 新增文件，传 `original_name` 和 `text` 或 `content_base64` 两者之一。单文件上限 10 MiB，更大的文件在 App 上传。每次新建建议传独立的 UUID 作为 `operation_id`，重试复用该值。通过 `list_digital_assets` 核对文件名、大小和 SHA-256。
- **推荐握手顺序**：
  1. 读取资源 `metaself://catalog`（或调用 `metaself_catalog`），获取完整工具地图与零删除/财商只写消费规范。
  2. 调用 `metaself_profile_summary` 快速获取用户画像概览。
  3. 优先使用分域读写工具，避免全库导出。

---

## 后端运行与开发

```bash
npm install
npx prisma generate
npx prisma migrate deploy
npm run dev          # 本地开发
npm run build        # 生产构建
```

---

## 相关文档

- [数据接入](数据接入.md) — 外部工具、插件授权与排障
- [MetaSelf iPhone 界面风格报告](docs/ui/iphone-style-report-2026-12.md) — iOS 视觉规范与组件尺度
- [MetaSelf 本地优先存储与同步](docs/product/MetaSelf%20本地优先存储与同步.md) — 离线优先架构说明
