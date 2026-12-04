# MetaSelf 产品与接口文档

**MetaSelf 是一个面向个人使用的桌面 Web 工作台。** 它把年度规划、家庭事务、资产与消费、出行、个人档案和知识资料放进同一个应用。打开看板可以安排今年要做的事，进入对应模块可以记录今天发生的事，之后还能回到同一个页面查历史、看趋势或找原始材料。

**产品范围**　桌面浏览器版，按 2026 年 11 月 29 日工作区中较新的桌面 Web 实现整理。本文适合首次了解产品的人，也可以作为后续 iOS 功能对照的基线。

## 阅读导航

- [产品介绍](#产品介绍)
- [接口总览](#接口总览)
- [桌面 Web HTTP 接口](#桌面-web-http-接口)
- [移动端 HTTP 接口](#移动端-http-接口)
- [桌面 Server Actions](#桌面-server-actions)
- [产品与接口对照](#产品与接口对照)

## 产品介绍

### 谁适合使用

MetaSelf 适合希望长期保留个人记录、愿意按需维护自己资料的人。临时事项可以记进补货清单，重复的家务可以按周期管理，值得长期回看的信息可以沉淀为身体、工作或关系档案。使用者可以先从一个有实际需求的模块开始，例如每周补货、连续记体重，或整理一次旅行。

应用以左侧导航组织模块，中央用于查看、录入和分析，部分页面会在辅助栏展示相关历史。桌面大屏适合同时看结构和细节，例如在年度看板上对照各个板块，在关系工作台里切换聊天原文和指标。

## 五个一级入口

| 入口 | 主要内容 | 适合什么时候打开 |
| --- | --- | --- |
| 看板 | 2027 年三三制年度规划 | 定年度方向、拆解任务、回看已经写下的行动 |
| 家庭 | 厨房、懒人世界、家务、客服 | 做饭、补货、安排周期家务、查售后信息 |
| 玩转 | 财商、玩商、视频、英语 | 更新资产、复盘消费、安排出行、回看视频和旅行口语 |
| 我的仓库 | 身体、心态、工作、关系 | 维护个人档案、记录变化、回看历史 |
| 仓库 | 知识、数据资产入口 | 存放主题笔记，查找已整理的内容 |

### 看板

首页是 **2027 年三三制年度规划**。一张看板容纳三个年度板块，每个板块三个子任务，每个子任务三项行动，共有九个子任务和二十七个行动位置。板块、任务和行动都可以直接在表格里填写，完成一轮修改后点击「保存规划」。

例如，可以把一个板块命名为「改善身体状态」，其中一个子任务写成「建立睡眠记录」，再拆成「固定记录起床时间」「每周回看一次」「写下影响睡眠的情况」。看板保留长期方向，实际的睡眠记录在「身体」里维护。

### 家庭

- **厨房**集中记录好吃的菜、常备食材和厨房清洁。食材按调料、蔬菜、肉类整理。需要做饭时可以回看已记录的菜和食材，需要打理厨房时可以查看清洁事项。
- **懒人世界**保存可反复照做的方案。打开一条方案，可以查看原材料或准备物品、用量和步骤。缺什么就从方案加入补货，也可以直接手动加一项。买到后可标记完成，误操作可撤销。
- **家务**按频次管理家务事项，提供本周待办、完成进度和历史记录。适合把每周重复安排与偶尔进行的家务放在同一处。
- **客服**用来记下常用客服或售后联系信息，方便在报修、跟进或再次咨询时查找。

### 玩转

#### 财商

财商把资产现状、资产记录、分批买入计划和历史大额消费放在一个工作区。

- **资产结构与趋势**支持按账户更新持有量或实际余额，保存后形成当天的资产快照。可查看资产分类、金额、占比及历史趋势，并对照当前与理想资产结构。QQQ、VOO 等持仓按价格折算，价格暂不可用时页面会提示缓存情况。展示时可隐藏资产金额。
- **买入计划**为 QQQ 和黄金提供独立的计算器。输入高点价格、首笔和末笔的回撤条件以及可用资金，可查看分批买入安排。
- **历史大额消费**支持录入消费、按年份查看合计与分类，或翻看历史明细。配置模型后，可以围绕已记录的历史消费继续提问。
- **市场分析入口**已设有市场阶段、回撤、趋势确认和综合 AI 报告的位置，这部分仍待接入数据与计算。个人资产快照、买入计划和大额消费分析已有独立入口。

#### 玩商、视频与英语

- **玩商**有「搭讪」「去哪玩」「玩的节奏」三个分区。「搭讪」可浏览已有流程内容。「去哪玩」可记录旅行及航班、酒店、活动等行程，也可记录商圈和对应的游玩项目。「玩的节奏」按朋友圈、个人形象、聊天等主题收纳可编辑的笔记。
- **视频**可上传、分组和回看自己的视频资料，当前分为「实战」「稳住」「理念」。
- **英语**提供旅行场景口语，覆盖酒店入住、购物、确认预约和餐饮等场景。按场景和话题查中英文表达，适合出门前准备或现场查阅。

### 我的仓库

#### 身体

「身体」把长期档案和按时间记录的数据放在一起。可以维护身高、生日、血型等基本资料，整理饮食习惯，查看或录入核心指标、睡眠、身体测量、体检报告和就医记录。体检报告可以附图片，历史记录可用于回看变化和找原始材料。

典型用法是平时记体重和睡眠，拿到体检报告后把图片存到对应记录里，下次复查时按时间对照。

#### 心态

「心态」按「情绪」和「心理」组织个人笔记与专题，也可用日志记录观察和想法。适合把一次触发事件的记录与值得长期回看的认识放在一起。

#### 工作

「工作」分为「档案」和「证件」。档案包括公司、部门、角色、学习经历和技术栈，可分别写下已经掌握、正在学习和已停用的技术。证件支持保存文件、打开附件或下载。工作日志用于记录过程中的变化和补充信息。

#### 关系

「关系」以人物为入口。可保存人物资料、维护分类、整理照片，进入单个人物的工作台后可在以下页面之间切换。

| 页面 | 能做什么 |
| --- | --- |
| 人物详情 | 查看和维护人物档案 |
| 照片墙 | 上传和回看与这个人物相关的照片 |
| 原文查看 | 浏览已关联的聊天档案，按时间、参与方、消息类型或关键词筛选 |
| 数据分析 | 查看指标台账、数量与时间指标，按时间范围回顾互动变化 |
| AI 分析 | 对已有聊天素材发起模型分析并查看结果 |
| 角色模拟 | 基于已准备的角色资料进行模拟对话，可查看样例或评测，导出可用的角色资料 |

原文查看与聊天分析依赖已关联的档案。当前桌面实现使用项目配置接入微信聊天档案。角色模拟中的回复是模型生成的对话练习内容，历史消息以「原文查看」里的档案为准。

### 仓库

- **知识**按「AI」「商业」「财商」「主体性」收录主题条目，可写入正文，之后按主题浏览。
- **数据资产**预留了 Blender、draw.io 和 corp 的导航入口，当前页面用于占位。

### 数据、模型与使用边界

- **数据保存**　桌面版通过浏览器访问，记录由服务端写入数据库，体检报告图片、关系照片、证件和视频等文件由服务端保存。迁移或恢复这类资料时，数据库和附件需要一起保留。
- **模型配置**　左侧导航底部可配置 DeepSeek。历史大额消费问答、关系 AI 分析与角色模拟等功能依赖相应材料和模型配置。模型请求会使用当前功能所需的内容，例如相关的消费记录或聊天素材。
- **导出**　桌面服务提供 Markdown 上下文导出接口，汇总部分个人档案和历史记录。角色模拟工作台也提供角色资料导出。完整恢复数据需依赖数据库及附件备份。
- **部署与账号**　桌面端最初按个人本地自用设计。本项目的跨端联调版本增设了网页登录和账号隔离，运行方式取决于所使用的构建与部署配置。

### 从哪开始

1. 打开「看板」，写下一个真实的年度方向，并为它补上一条能执行的行动。
2. 挑一个近期会反复使用的模块。可以在「懒人世界」存一份常做方案，也可以去「身体」记下第一条体重或睡眠记录。
3. 等记录累积后回到原模块查看历史。比如在财商对照资产快照，在关系工作台从指标变化回到对应聊天原文，或在厨房复用已经写好的菜和材料。

一次使用可以只完成一件事。随着计划、记录和原始材料逐步累积，MetaSelf 就能在需要行动、查资料和复盘时提供同一个入口。

## 接口总览

本节以当前工作区的桌面与 iOS 共用服务为准。桌面产品描述以上文为准，接口则覆盖当前代码的全部自定义 HTTP 路由和已导出的 Server Actions。接口路径以部署服务的根地址为前缀。

| 接口面 | 使用方 | 鉴权及约定 |
| --- | --- | --- |
| 桌面 Web HTTP | 浏览器，用于文件、视频、导出和消费分析 | 浏览器会话 Cookie。成功响应可能是 JSON、文件、流或重定向 |
| 移动端 HTTP | iOS 等原生客户端 | 登录拿令牌，刷新和退出使用请求体中的刷新令牌，业务调用使用 Bearer 访问令牌 |
| 桌面 Server Actions | Next.js 页面表单和同应用的 React 组件 | 浏览器会话及框架生成的调用协议，读取通常由服务端页面直接完成 |

生产环境使用 HTTPS。两个客户端可使用同一账号，网页登出结束当前浏览器会话，移动端登出撤销对应的移动会话。浏览器 API 缺少有效会话返回 `401`，带有非 `same-origin` 的 `Sec-Fetch-Site` 写请求返回 `403`。桌面 API 的媒体访问还会检查记录归属。

源代码索引见 [HTTP 路由](../../src/app/api)、[服务端操作](../../src/app/actions)、[移动端 API Client](../../ios/MetaSelfCore/Sources/MetaSelfCore/APIClient.swift) 和 [数据库模型](../../prisma/schema.prisma)。

## 桌面 Web HTTP 接口

桌面网页通过 `/login` 提交邮箱和密码。成功后浏览器会话有效期为 7 天，Cookie 为 HttpOnly、SameSite=Lax，生产环境额外设为 Secure，命名为 `__Host-metaself-session`，开发环境为 `metaself-session`。

| 方法与路径 | 请求 | 成功响应 | 特定失败 |
| --- | --- | --- | --- |
| `GET /api/context-export` | 无 | `200 text/markdown`，附件名 `metaself-context-YYYY-MM-DD.md` | — |
| `GET /api/body/exam-images/{id}` | 体检图片 ID | `200`，图片原始 MIME 与长度，原文件名内联显示 | 图片记录或文件找不到 `404` |
| `GET /api/work/credentials/{id}` | 证件文件 ID | `200`，文件 MIME、长度及原文件名，作为附件下载 | 找不到记录或文件 `404` |
| `POST /api/library/videos` | multipart `file`、`category`、可选 `title` | 跳转到 `/library/video?id={id}` | 缺文件、超限、格式或分类无效跳转 `/library/video?error=file/size/type/category` 中对应的单个值 |
| `GET /api/library/videos/{id}` | 视频 ID，可带 `Range: bytes=start-end` | 完整视频 `200`，单段范围 `206`，返回 `Accept-Ranges`、长度及分段时的 `Content-Range` | 无权访问或缺文件 `404`，无效范围 `416` |
| `POST /api/library/videos/{id}` | 表单 `title`、`category`，可选 `page`（默认 1） | 跳转到 `/library/video?id={id}&page={page}` | 标题或分类无效 `400`，记录找不到 `404` |
| `POST /api/relation/photos/{personId}` | multipart `file`、可选 `caption` | `201`，`{ photo: { id, caption } }` | 文件不符合要求 `400`，人物找不到 `404`，保存失败 `500` |
| `GET /api/relation/photo/{id}` | 照片 ID | `200`，原图二进制及 MIME | 记录或文件找不到 `404` |
| `DELETE /api/relation/photo/{id}` | 照片 ID | `200`，`{ ok: true }` | 记录找不到 `404` |
| `POST /api/finance/large-expenses/chat` | JSON `{ year, mode, history }` | `200 application/x-ndjson`，按行返回事件 | 请求体或对话不合规 `400`，开始流式响应后的模型错误走 `error` 事件 |

视频支持 MP4、WebM、MOV，单文件上限 500 MiB，分类为「实战」「稳住」「理念」。上传标题默认取文件名，标题最多保留 80 字符。视频支持明确起止、开放末端和末尾字节数三种单段请求。桌面和移动端的关系照片均支持 JPG、PNG、WebP、GIF，单文件上限 20 MiB，说明去掉首尾空白后最多保留 160 字符。

**大额消费流式接口**的 `year` 必填，可传 `null` 表示全部年份，或传 1900–2200 的整数。`mode` 为 `initial` 或 `followup`。`history` 为 1–16 条 `{ role: "user" | "assistant", content: string }`，每条正文去空白后不能为空，最多 2000 字符，末条角色须为 `user`。首轮读取选定范围的历史消费，追问使用传入的对话历史。客户端按换行组装完整 JSON，再处理事件。

```jsonl
{"type":"delta","text":"部分回复"}
{"type":"done","toolSteps":["读取历史大额消费"]}
{"type":"error","message":"分析失败，请重试。"}
```

`done` 与 `error` 是两种结束情况。成功时按顺序拼接所有 `delta.text`，`done` 提供工具步骤。

## 移动端 HTTP 接口

### 请求、响应与错误

业务请求发送 `Authorization: Bearer <accessToken>`。JSON 请求使用 `Content-Type: application/json`，照片上传使用带边界的 `multipart/form-data`。访问令牌有效期 15 分钟，刷新令牌有效期 30 天。刷新成功会同时替换两枚令牌，客户端应串行刷新并保存新返回值。登出接受格式有效的刷新令牌，可重复调用。

JSON 成功响应为 `200`，包括创建记录的接口。`meta.requestId` 是请求标识，`meta.serverTime` 为服务端 ISO 8601 时间。JSON 响应带 `Cache-Control: no-store`。照片读取成功直接返回二进制。

```json
{
  "data": { "loggedOut": true },
  "error": null,
  "meta": { "requestId": "<uuid>", "serverTime": "2026-11-29T00:00:00.000Z" }
}
```

失败响应包含 `data: null`、`error: { code, message }` 和相同结构的 `meta`。程序判断使用 `error.code`。

| HTTP | 错误码 | 含义 |
| --- | --- | --- |
| 400 | `INVALID_REQUEST` | JSON、表单或字段格式无效 |
| 400 | `INVALID_PHOTO` | 照片缺失、超限或文件类型无效 |
| 401 | `UNAUTHORIZED` | 凭据错误、会话无效或已过期。响应含 `WWW-Authenticate: Bearer` |
| 404 | `NOT_FOUND` | 当前账号下没有指定记录或附件 |
| 409 | `VERSION_CONFLICT` | 年度规划的提交版本已经落后 |
| 409 | `OPERATION_CONFLICT` | 同一操作编号被用于不同内容 |
| 500 | `INTERNAL_ERROR` | 服务端处理失败，可用请求 ID 查日志 |

### 路由清单

下表的返回类型是 `data` 内的值，标记为二进制的行除外。

| 方法与路径 | 请求 | 成功返回与行为 |
| --- | --- | --- |
| `POST /api/v1/auth/login` | JSON `{ email, password }`。邮箱去首尾空白后验证格式，最长 191 字符。密码非空，最长 72 个 UTF-8 字节 | `MobileCredentials` |
| `POST /api/v1/auth/refresh` | JSON `{ refreshToken }` | 新的 `MobileCredentials`，旧令牌失效 |
| `POST /api/v1/auth/logout` | JSON `{ refreshToken }` | `{ loggedOut: true }` |
| `GET /api/v1/me` | Bearer | `AccountProfile` |
| `GET /api/v1/dashboard` | Bearer | `{ annualPlan: { year, version, updatedAt } }` |
| `GET /api/v1/annual-plan/2027` | Bearer | `AnnualPlan`。尚未创建时版本为 0、更新时间及更新者为 `null`，返回空三三制结构 |
| `PUT /api/v1/annual-plan/2027` | Bearer，JSON `{ version, content }` | 更新后的 `AnnualPlan`。版本加 1，旧版本写入返回 `VERSION_CONFLICT` |
| `GET /api/v1/family/lazy-world` | Bearer | `{ plans: FamilyPlan[], shopping: FamilyShoppingItem[] }`，含已完成补货。首次读取可初始化默认方案 |
| `POST /api/v1/family/shopping-items` | Bearer，JSON `{ name }` | `FamilyShoppingItem`。去首尾空白后非空且最多 120 字符。按规范化名称去重，已购项可重新进入待补货 |
| `PATCH /api/v1/family/shopping-items/{id}` | Bearer，路径 ID 最长 191 字符，JSON `{ completed: boolean }` | `FamilyShoppingItem`。重复标记已购保留完成时间，撤销时为 `null` |
| `GET /api/v1/body/recent` | Bearer | `BodyMeasure[]`，按记录日、创建时间和 ID 降序，最多 30 条 |
| `POST /api/v1/body/records` | Bearer，JSON `{ clientOperationId, weightKg, recordedAt }`。操作 ID 为 UUID，体重为正有限数，时间用 UTC ISO 8601，如 `2026-11-29T00:00:00Z` | `BodyMeasure`。以账号时区计算记录日，相同账号、操作 ID、日历日和体重的重复请求返回原记录 |
| `GET /api/v1/relation/recent` | Bearer | `{ people: RelationPerson[], photos: RelationPhoto[] }`。人物按名称和 ID，照片按创建时间和 ID 降序，照片最多 20 张 |
| `POST /api/v1/relation/people/{personId}/photos` | Bearer，人物 ID 最长 191 字符。multipart `clientOperationId`（UUID）、`file`、可选 `caption` | `RelationPhoto`。同一人物、操作 ID、图片字节和处理后说明重试会返回原记录 |
| `GET /api/v1/relation/photo/{id}` | Bearer，照片 ID 最长 191 字符 | `200` 原图二进制，带 MIME 和 `X-Content-Type-Options: nosniff` |
| `GET /api/v1/play/places` | Bearer | `{ trips: PlayTrip[], districts: PlayDistrict[] }`。旅行和地点按创建时间降序，行程按安排时间、创建时间及 ID 升序 |

### 玩转扩展接口

下列接口均使用 Bearer。请求默认为 JSON，视频原始文件上传和消费对话响应的格式另见表格说明。

| 方法与路径 | 请求 | 成功返回与行为 |
| --- | --- | --- |
| `POST /api/v1/play/districts` | `{ district, project }` | 新建的 `PlayDistrict` |
| `POST /api/v1/play/trips` | `{ title, traveler?, note? }` | 新建的 `PlayTrip`，初始行程为空 |
| `POST /api/v1/play/trips/{id}/entries` | 按下文旅行类型字段提交字符串，日期用 `YYYY-MM-DD`，时间用 `HH:mm`，可选字段可省略 | 新建的 `PlayTripEntry` |
| `GET /api/v1/play/rhythm` | 无 | `{ id, category, title, content }[]`，按创建顺序读取 |
| `POST /api/v1/play/rhythm` | `{ category, title, content }` | 新建的节奏笔记 |
| `PATCH /api/v1/play/rhythm/{id}` | `{ category, title, content }`，分类与原记录一致 | 更新的节奏笔记 |
| `GET /api/v1/play/quotes` | Bearer，查询当前账号 | `{ id, category, text, author, createdAt }[]`，按创建时间降序 |
| `POST /api/v1/play/quotes` | `{ category, text, author? }`。分组为 `WANG_CHUAN`（硅谷王川）或 `OTHER`（其他），作者仅用于「其他」 | 新建的名言记录。iPhone 的离线新增通过 `POST /api/v1/sync/mutations` 同步 |
| `GET /api/v1/finance` | 可选查询 `year`（1900–2200）和 `page`（正整数） | `holdings, logs, snapshots, metrics, ideal, schwabTotalUsdMinor, goldMetrics, plans, expenses`，资产与选定年份的消费工作区 |
| `GET /api/v1/finance/holdings` | 无 | `{ account, priceMinor, day, cached }[]`，读取市场定价资产的最新或缓存报价 |
| `PUT /api/v1/finance/holdings` | `{ fields }`，使用资产表单字段名和值字符串 | 成功为 `{ ok: true, fallbackAssets }`，业务校验失败为 `{ ok: false, code, assets }` |
| `POST /api/v1/finance/expenses` | `{ title, occurredOn, amountYuan, type }`。日期用 `YYYY-MM-DD`，金额为两位小数以内的正数字符串 | `{ id, title, type, amountMinor, occurredOn }`，金额以分返回 |
| `PATCH /api/v1/finance/expenses/{id}` | 同新增 | 更新后的消费记录，不属于当前帐号返回 `404` |
| `POST /api/v1/finance/expenses/chat` | `{ year, mode, history }`，同桌面大额消费对话 | `200 application/x-ndjson`，`delta`、`done`、`error` 事件格式同桌面 |
| `GET /api/v1/finance/model` | 无 | `{ configured, apiKeyMasked, baseUrl, model, reasoningEffort, source }` |
| `PUT /api/v1/finance/model` | `{ apiKey, baseUrl, model, reasoningEffort, clearStoredKey }`，清除标记为布尔值 | `{ ok: true, status }` 或 `{ ok: false, error }` |
| `POST /api/v1/finance/model/models` | `{ apiKey, baseUrl }` | `{ ok: true, models }` 或 `{ ok: false, error }` |
| `PUT /api/v1/finance/plans/{kind}` | `kind` 为 `qqq` 或 `gold`。`{ highPrice, firstDrawdownPct, fifthDrawdownPct, cash }` 各值为数字字符串 | 成功为 `{ ok: true, highPrice, firstDrawdownPct, fifthDrawdownPct, cash, rows }`，计算校验失败为 `{ ok: false, error }` |
| `GET /api/v1/library/videos` | 可选查询 `page`（正整数，默认 1）和 `id`（选中视频） | `{ videos, selected, page, totalPages, total }` |
| `POST /api/v1/library/videos` | 请求体是原始视频文件。必填头 `X-MetaSelf-Video-Name`、`X-MetaSelf-Video-Category`，可选 `X-MetaSelf-Video-Title`。头部值先进行百分号编码 | `{ id, title, category, mime, sizeBytes, createdAt }` |
| `PATCH /api/v1/library/videos/{id}` | `{ title, category }` | 更新后的视频摘要 |
| `GET /api/v1/library/videos/{id}` | 可选 `Range` 单段请求头 | 原视频字节 `200`，分段 `206`，无效范围 `416` |

旅行英语和搭讪流程作为内容资源随 iOS 安装包提供。双端共用静态内容，离线可打开。iOS 播放视频时先下载所选文件，随后在临时文件中播放和拖动。App 最低支持 iOS 17.4，以使用系统的 WebM 播放能力。

### 我的仓库扩展接口

下列接口使用 Bearer。写请求默认提交 JSON，附件上传用 multipart。

| 方法与路径 | 请求 | 成功返回与行为 |
| --- | --- | --- |
| `GET /api/v1/body/workspace` | 无 | `{ identity, diet, measures, sleep, exams, medical }`。日期型字段使用 `YYYY-MM-DD` |
| `POST /api/v1/body/workspace` | `kind` 为 `identity`、`diet`、`sleep`、`medical` 或 `measurement`，字段见下文 | `{ ok: true }`。睡眠、就医和体测使用账号时区的日历日 |
| `POST /api/v1/body/exams` | `logDate`（`YYYY-MM-DD`）与重复附件字段 `images` | 新建体检记录及各图片的元数据 |
| `GET /api/v1/body/exam-images/{id}` | 图片 ID | 返回所属账号的原图二进制 |
| `GET /api/v1/body/reimbursements` | 无 | 当前账号的报销资料包，按日期降序排列。每笔包含 `id, day, createdAt, images` |
| `POST /api/v1/body/reimbursements` | multipart `id`（UUID）、`day`（`YYYY-MM-DD`），照片按 `INVOICE`、`MEDICAL_RECORD`、`EXPENSE_LIST` 分类提交。一笔最多 12 张、每张 25 MiB、合计 75 MiB | 保存资料包并返回日期和照片元数据，相同请求重试复用原记录 |
| `GET /api/v1/body/reimbursements/images/{id}` | 报销图片 ID | 返回所属账号保存的照片二进制 |
| `GET /api/v1/mind` | 可选 `page`，默认 1，最大 1,000,000 | `{ profile, logs, page, hasMore }`，日志按写入日期和 ID 降序，每页 30 条 |
| `PATCH /api/v1/mind/profile` | `emotionWords, emotionLevel, psycheNote, stressNote` 中至少一项，显式 `null` 可清空，强度为 1–5 的整数 | 更新后的档案。字段 `updatedAt` 为 ISO 8601 时间 |
| `POST /api/v1/mind/logs` | `emotion, psyche` 中至少一项有内容 | `{ id, writtenOn, emotion, psyche }` |
| `GET /api/v1/work/workspace` | 无 | `{ profile, logs, credentials }`，未建档时 `profile` 为 `null` |
| `PATCH /api/v1/work/profile` | `companyName, department, role, joinedOn, proficient, learning, retired, studyHistory` 中至少一项，显式 `null` 可清空 | 更新后的工作档案 |
| `POST /api/v1/work/logs` | `occasion, outcome, nextChange` 中至少一项有内容 | `{ id, writtenOn, occasion, outcome, nextChange }` |
| `POST /api/v1/work/credentials` | multipart `name`、`file`，单文件最多 25 MiB。图片可附小写 UUID `photoId` | `{ id, name, originalName, mime, sizeBytes, createdAt }`。同账号以相同材料重试同一个 `photoId` 返回已有记录，编号冲突返回 `409` |
| `GET /api/v1/work/credentials/{id}` | 证件 ID | 返回所属账号的文件二进制，带原文件名 |

证件照片上传后作为资料存档。证件接口提供新增和读取，原文件与数据库记录一起备份。
| `GET /api/v1/work/assets` | 无 | iPhone 工作资产列表，每条为 `{ id, originalName, sizeBytes, sha256, createdAt }` |
| `POST /api/v1/work/assets` | 原始文件为请求体，`Content-Type: application/octet-stream`，文件名经 URL 百分号编码放入 `X-Work-Asset-Filename`，UUID 放入 `X-Work-Asset-Operation`。单文件最多 50 MiB | 返回资产元数据，同账号同操作编号的同一文件可安全重试。请求无效为 400，操作编号冲突为 409 |
| `GET /api/v1/work/assets/{id}` | 文件 ID | 下载本账号原始文件，响应以附件发送并带原文件名。找不到或无访问权为 404 |

工作资产原文件默认位于服务器项目的 `storage/work-assets`，可用 `WORK_ASSET_DIR` 指定。备份时一起保留数据库中的工作资产记录和文件目录。
| `GET /api/v1/relation/people` | 无 | 人物摘要列表，包含分类、最近互动及聊天档案状态 |
| `POST /api/v1/relation/people` | `{ name, kinds }`，可多选分类 | 新建的人物详情 |
| `GET /api/v1/relation/people/{personId}` | 人物 ID | 人物详情、分类、档案摘要和最近互动 |
| `PUT /api/v1/relation/people/{personId}` | 完整人物资料，支持显式 `null` 清空可空字段。`kinds` 可省略 | 更新后的人物详情 |
| `GET /api/v1/relation/log` | 无 | 最近 100 条 `{ id, person, happened, feeling, writtenOn }` |
| `POST /api/v1/relation/log` | `person, happened, feeling` 中至少一项，`feeling` 为 1–5 的整数 | 新建的关系日志 |
| `GET /api/v1/relation/people/{personId}/photos` | 人物 ID | `RelationPhoto[]`，按创建时间和 ID 降序 |
| `DELETE /api/v1/relation/photo/{id}` | 照片 ID | `{ ok: true }` |
| `GET /api/v1/relation/people/{personId}/{feature}` | `feature` 为 `chat`、`analysis`、`report`、`persona`，见下文 | 对应的工作台资料 |
| `POST /api/v1/relation/people/{personId}/{feature}` | `feature` 为 `interaction`、`analysis`、`ledger`、`report`、`persona`，见下文 | 新建记录、更新结果或生成内容 |

身体写入字段按操作传入。

- `identity`　`heightCm, birthDate, gender, bloodType`。生日用 `YYYY-MM-DD`。
- `diet`　`proteinFoods, fatFoods, carbFoods, vitaminFoods`。
- `sleep`　`sleepStart, wakeTime`，使用 `HH:mm`。
- `medical`　`hospital, department, note` 至少一项有内容。
- `measurement`　`weightKg, bodyFatPct, chestCm, waistCm, thighCm` 至少一项非负数。仅体重记录仍可通过已有的幂等接口离线重试。
- 体检报告支持 1–12 张图片，每张最多 25 MiB，格式与桌面一致。

人物分类使用 `FRIEND, ROMANCE, FAMILY, OTHER`。人物资料字段为 `name, birthDate, zodiac, mbti, heightCm, weightKg, hometown, familySituation, undergraduate, graduate, major, company, jobTitle`，生日用 `YYYY-MM-DD`。

| 工作台功能 | 读取 | 写入 |
| --- | --- | --- |
| `interaction` | 人物详情带最近互动 | `{ note, feelingScore }`，评分为 1–5 的整数 |
| `chat` | 可选 `start, end, search, sender, kind, page`。日期为 `YYYY-MM-DD`，参与方为 `all/self/other`，返回聊天档案分页 | — |
| `analysis` | `{ archive, ledger }`，含数量、时间指标和指标台账 | 无请求体，重新计算已有档案 |
| `ledger` | 在分析接口中读取 | `{ id?, name, calculation }`，有 ID 更新，无 ID 新建 |
| `report` | `{ report, configured, ready, topics }`。报告未生成时可为 `null` | 无请求体，从现有分析与已配置模型生成报告 |
| `persona` | `{ records, configured }`，每条角色资料为 `{ id, pack }` | `{ action, id, ... }`。`notes` 传 `notes`，`chat` 传 `history`，`evaluate` 传样本 `index`，`export` 传 `format`（`md` 或 `json`） |

关系的聊天原文、分析和角色模拟沿用已关联的聊天档案与角色资料。NPD 专题内容与桌面共用资源，安装后可离线阅读。

### 家庭与仓库扩展接口

下列路由使用 Bearer。新增与编辑请求为 JSON。

| 方法与路径 | 请求 | 成功返回与行为 |
| --- | --- | --- |
| `POST /api/v1/family/lazy-plans` | `{ name, category, materials, steps }` | 新建 `FamilyPlan`，吃饭方案同时创建厨房菜品 |
| `PATCH /api/v1/family/lazy-plans/{id}` | 同上，场景须与原记录一致 | 更新后的 `FamilyPlan`，关联菜谱同步编辑 |
| `GET /api/v1/family/kitchen` | 无 | `{ items }`。含菜品、调料、蔬菜、肉类、清洁项 |
| `POST /api/v1/family/kitchen` | `kind` 加下述对应字段 | 新建的厨房条目 |
| `PATCH /api/v1/family/kitchen/{kind}/{id}` | 路径指定类型与 ID，请求体使用对应的厨房字段 | 更新后的厨房条目 |
| `DELETE /api/v1/family/kitchen/{kind}/{id}` | 类型与 ID | `{ ok: true }`。找不到当前账号下的条目返回 `404` |
| `GET /api/v1/family/chores` | 无 | `{ items, weekEndsAt }`，含周任务完成状态和当前周结束时间 |
| `POST /api/v1/family/chores` | `{ text, cadence }` | 新建家务 |
| `PATCH /api/v1/family/chores/{id}` | `{ text, cadence }` | 更新后的家务 |
| `PUT /api/v1/family/chores/{id}/completion` | `{ completed: boolean }` | 更新后的每周家务。同周重复完成保留完成时间，可重复撤销 |
| `GET /api/v1/family/support` | 无 | `{ id, device, contact }[]`，包含账号默认设备清单 |
| `POST /api/v1/family/support` | `{ device, contact }` | 新建客服联系人 |
| `PATCH /api/v1/family/support/{id}` | `{ device, contact }` | 更新后的客服联系人 |
| `GET /api/v1/family/assets` | 无 | 当前账号家庭资产，按估值降序返回 `{ id, name, valueFen }[]` |
| `POST /api/v1/family/assets` | `{ name, valueFen }`，估值以人民币分为单位 | 新建资产 |
| `PATCH /api/v1/family/assets/{id}` | `name` 或 `valueFen`，至少一项 | 更新后的资产。iPhone 也支持通过同步队列提交 |
| `GET /api/v1/library/articles/{topic}` | `topic` 为 `ai`、`business`、`finance` 或 `subjectivity` | 当前账号该主题的 `{ id, body }[]`，正文按行数从少到多 |
| `POST /api/v1/library/articles/{topic}` | `{ body }`，正文去首尾空白后非空且不超过 65,535 字节 | 新建的 `{ id, body }` |
| `GET /api/v1/context-export` | 无 | `200 text/markdown`，与桌面使用同一上下文生成器 |

厨房字段按类型提供。

- `dish`　`name, difficulty, ingredients, cookingProcess`。难度为 `LOW`、`MEDIUM` 或 `HIGH`。
- `seasoning`、`vegetable`、`meat`　`name, usageFrequency, description`。频率为 `LOW`、`MEDIUM` 或 `HIGH`。
- `cleaning`　`name, cadence, description`。清洁和家务的周期值为 `DAILY`、`WEEKLY` 或 `MONTHLY`。

家务条目包含 `id, text, cadence, doneOn, completedAt, completedThisWeek`。懒人方案材料按照桌面规则拆分，`ingredients` 每项包含 `name, amount, normalized`，其中规范名称与补货去重规则一致。

### 返回类型

可空字段在类型中显式标为 `null`。时间戳以 ISO 8601 字符串返回。旅行中的日历日期单独使用 `YYYY-MM-DD`。下面用接近 TypeScript 的写法列出 HTTP 字段。

```ts
type MobileCredentials = {
  accessToken: string
  accessExpiresAt: string
  refreshToken: string
  refreshExpiresAt: string
}

type AccountProfile = {
  id: string
  email: string
  displayName: string | null
  timezone: string
}

type AnnualPlanContent = Array<{
  name: string
  tasks: Array<{ title: string, steps: string[] }>
}>
type AnnualPlan = {
  year: 2027
  version: number
  updatedAt: string | null
  updatedBy: string | null
  content: AnnualPlanContent
}

type FamilyPlan = {
  id: string
  name: string
  category: string
  materials: string
  steps: string
  dishId: string | null
  ingredients: Array<{ name: string, amount: string, normalized: string }>
}
type FamilyShoppingItem = {
  id: string
  name: string
  normalized: string
  completedAt: string | null
}

type BodyMeasure = {
  id: string
  logDate: string
  createdAt: string
  weightKg: number | null
  bodyFatPct: number | null
  chestCm: number | null
  waistCm: number | null
  thighCm: number | null
}

type RelationPerson = { id: string, name: string }
type RelationPhoto = {
  id: string
  caption: string
  createdAt: string
  person: RelationPerson
}

type PlayDistrict = { id: string, district: string, project: string }
type PlayTrip = {
  id: string
  title: string
  traveler: string | null
  note: string | null
  entries: PlayTripEntry[]
}
type PlayTripEntry = {
  id: string
  kind: string
  origin: string | null
  destination: string | null
  flightNo: string | null
  cabin: string | null
  departTime: string | null
  arriveTime: string | null
  terminal: string | null
  fareCents: number | null
  taxCents: number | null
  totalCents: number | null
  baggage: string | null
  remark: string | null
  hotelName: string | null
  checkIn: string | null
  checkOut: string | null
  nights: number | null
  paidCents: number | null
  includes: string | null
  happenedOn: string | null
  timeLabel: string | null
  body: string | null
}
```

年度规划提交版本取 0–2,147,483,646 的整数。`content` 固定三个板块，每板块三个任务，每任务三条拆解。`name` 最多 80 字符，`title` 和每条拆解最多 3000 字符。历史任务若以字符串提交，会转换为标题及三个空拆解。版本冲突后重新读取服务端版本，再合并草稿或按选定版本提交。

补货去重键按 Unicode NFKC 归一、压缩空白并转小写。身体和照片离线重试应保留原始操作 ID 及提交数据。旅行金额字段单位为人民币分，`kind` 的现有桌面录入值为 `flight`、`hotel`、`event`。

## 桌面 Server Actions

Server Actions 由 Next.js 页面及组件调用，以下是全部导出函数的索引。表中列出源码实际读取的参数，字段是否必填以各函数的校验与对应表单为准。常见结果是完成后刷新页面数据、跳转、返回结构化状态，或在输入无效时提前返回。内部导出也会列出，页面可用性以上文产品说明为准。

### 会话、规划、模型和家庭方案

| 操作 | 参数 | 结果 |
| --- | --- | --- |
| `signIn` | 表单 `email, password` | 建立 Web 会话并跳转首页。凭据失败返回登录页 |
| `signOut` | 无 | 销毁 Web 会话并跳转登录 |
| `saveAnnualPlan` | 对象 `{ version, content }`，结构同移动端 | `{ status: "saved", version }`、`{ status: "conflict", latest: { content, version } }` 或 `{ status: "error", message }` |
| `getLlmSettingsAction` | 无 | `configured, apiKeyMasked, baseUrl, model, reasoningEffort, source` 配置状态 |
| `listLlmModelsAction` | `baseUrl: string, apiKey: string` | DeepSeek 模型 ID 列表，配置或网络错误抛出 |
| `saveLlmSettingsAction` | 表单 `apiKey, baseUrl, model, reasoningEffort, clearStoredKey` | `{ ok, message, status }` |
| `addFamilyShopping` | `name: string` | 去重并加入补货，返回 `{ ok, error? }` |
| `setFamilyShoppingCompleted` | `id: string, completed: boolean` | 完成或撤销购买，返回 `{ ok, error? }` |
| `saveFamilyLazyPlan` | 表单 `id, name, category, materials, steps`。`id` 为空时新建 | 保存方案。吃饭方案与厨房菜品共用材料和步骤，返回 `{ ok, error? }` |

模型推理强度值为 `auto`、`none`、`low`、`high` 或 `max`。`clearStoredKey` 传字符串 `true` 时清除数据库保存的 Key，环境配置仍可作为默认值。懒人方案分类为「吃饭」「清洁」「洗衣」「补货」「其他」。方案标题 1–80 字符，材料和步骤各不超过 60,000 字节，已有方案保存时保留原分类。

### 厨房、家务、客服

厨房操作均接收 `(previousState, formData)`，返回 `{ ok: true }` 或 `null`。删除只需 `id`，编辑还需 `id` 以定位所属记录。其他行接收 `FormData`。

| 操作 | 表单字段 | 结果 |
| --- | --- | --- |
| `createKitchenSeasoning`、`updateKitchenSeasoning`、`deleteKitchenSeasoning` | `id, name, usageFrequency, description` | 新增、修改、删除调料 |
| `createKitchenVegetable`、`updateKitchenVegetable`、`deleteKitchenVegetable` | `id, name, usageFrequency, description` | 新增、修改、删除蔬菜 |
| `createKitchenMeat`、`updateKitchenMeat`、`deleteKitchenMeat` | `id, name, usageFrequency, description` | 新增、修改、删除肉类 |
| `createKitchenDish`、`updateKitchenDish`、`deleteKitchenDish` | `id, name, difficulty, ingredients, cookingProcess` | 新增、修改、删除菜品 |
| `createKitchenCleaning`、`updateKitchenCleaning`、`deleteKitchenCleaning` | `id, name, cadence, description` | 新增、修改、删除厨房清洁事项 |
| `createChoreLog`、`updateChoreLog` | `id`（更新时）、`cadence, text, mode` | 保存家务后返回家务页面。周期为 `DAILY`、`WEEKLY` 或 `MONTHLY` |
| `toggleChoreWeeklyDone` | `id, mode` | 标记或撤销本周家务完成，返回家务页面 |
| `createFamilySupportContact`、`updateFamilySupportContact` | `id`（更新时）、`device, contact` | 保存售后信息，返回客服页面 |

### 身体、心态和工作

| 操作 | 表单字段 | 结果 |
| --- | --- | --- |
| `upsertBodyProfile` | `heightCm, gender, bloodType, birthDate` | 保存基本档案，返回 `{ ok: true }` |
| `upsertBodyDiet` | `proteinFoods, fatFoods, carbFoods, vitaminFoods` | 保存饮食档案，返回 `{ ok: true }` |
| `upsertBodySleepHabit` | `durationHours, bedtime, wakeTime, quality` | 保存睡眠习惯后返回身体档案 |
| `upsertBodyExam` | `examDate` 及下方列出的旧版体检字段 | 保存体检档案后返回身体档案 |
| `createBodyMeasureLog` | `weightKg, bodyFatPct, chestCm, waistCm, thighCm` | 保存当日体测，返回 `{ ok: boolean }` |
| `createBodyExamLog` | 可选 `logDate`、重复文件字段 `images` | 上传报告图片并保存记录，返回 `{ ok: boolean }` |
| `createBodyInfoLog` | `body, diet, sleep, exam` | 保存身体信息日志并返回档案 |
| `createMedicalVisitLog` | `hospital, department, note` | 保存当日就医记录，返回 `{ ok: boolean }` |
| `createSleepLog` | `sleepStart, wakeTime` | 计算睡眠时长并保存，返回 `{ ok: boolean }` |
| `createMealLog` | `description, satiety` | 保存饮食记录并刷新页面数据 |
| `createVitalMetric` | `name, value, unit` | 保存自定义身体指标并刷新页面数据 |
| `upsertMindProfile` | `emotionLevel, emotionWords, psycheNote, stressNote` | 保存心态档案并返回档案页 |
| `createMindInfoLog` | `emotion, psyche` | 保存心态信息日志并返回档案 |
| `upsertMoodLog` | `score, note` | 保存 1–5 分心情记录并刷新页面数据 |
| `upsertWorkProfile` | `companyName, department, role, joinedOn, proficient, learning, retired, studyHistory` | 保存工作档案并返回档案页 |
| `createWorkCredential` | `name, file` | 上传证件后返回证件页。无效文件通过查询参数提示 |
| `createWorkInfoLog` | `occasion, outcome, nextChange` | 保存工作日志并返回工作档案 |
| `setCompanySnapshot` | `companyName, role, note` | 保存公司快照并刷新页面数据 |
| `upsertTechStackItem` | `name, status` | 保存技术栈条目并刷新页面数据 |
| `createExpressionReview` | `context, outcome, nextImprovement` | 记录表达复盘并刷新页面数据 |
| `createQuickNote` | `domain, text, score, context` | `domain` 为 `mind` 或 `work`，分别写入心情或表达复盘 |

旧版体检档案字段为 `heart, lung, liver, gallbladder, spleen, kidney, thyroid, wbc, rbc, hemoglobin, platelets, urineProtein, urineGlucose, urineBlood, glucose, uricAcid, cholesterol, triglycerides, ldl, alt, creatinine, systolic, diastolic, restingHeartRate`。单条报告可上传 1–12 张、每张最多 25 MiB 的 PNG、JPG、JPEG、WebP、GIF、HEIC 或 HEIF。证件单文件最多 25 MiB，扩展名见 [附件格式表](../../src/lib/work-credential.ts)。

### 关系、照片档案和角色模拟

关系照片上传、读取和删除走上述 HTTP 接口。人物档案、分析和模拟通过以下服务端操作处理。

| 操作 | 参数 | 结果 |
| --- | --- | --- |
| `upsertRelationProfile` | 表单 `friends, romance, family, other` | 保存关系档案并返回档案页 |
| `createRelationInfoLog` | 表单 `person, happened, feeling` | 保存关系日志并返回档案 |
| `createRelationPerson` | 表单 `name, kinds`，`kinds` 可多选 | 新建人物并刷新页面数据 |
| `updateRelationPersonProfileAction` | 表单 `personId, name, birthDate, zodiac, mbti, heightCm, weightKg, hometown, familySituation, undergraduate, graduate, major, company, jobTitle` | 保存人物资料并跳转详情 |
| `createRelationInteraction` | 表单 `personId, note, feelingScore` | 保存互动及 1–5 分感受评分 |
| `analyzeRelationPersonAction` | 表单 `personId` | 计算关系分析并刷新相关页 |
| `createRelationMetricLedgerAction` | 表单 `personId, name, calculation` | 新建指标台账条目 |
| `updateRelationMetricLedgerAction` | 表单 `personId, id, name, calculation` | 更新指标台账条目 |
| `generateRelationAiReportAction` | `previousState`、表单 `personId` | 生成并保存 AI 分析，返回 `{ ok, message }` |
| `savePersonaNotes` | `id: string, notes: string` | 保存角色资料修订，最多 12,000 字符，版本冲突抛出错误 |
| `chatPersona` | `id: string, history`，1–40 条 `{ role, content }`，每条最多 4,000 字符 | 按气泡拆分后的模拟回复字符串数组 |
| `evaluatePersona` | `id: string, index: number` | 返回基线输出、角色模拟输出与原文 `{ baseline, simulated, actual }` |

角色模拟操作的 `id` 指角色资料记录 ID。人物、角色包和聊天档案是各自的记录，客户端应传入对应 ID。

### 财商、玩商、知识和报告

| 操作 | 参数 | 结果 |
| --- | --- | --- |
| `upsertFinanceProfile` | 表单 `cashYuan, investmentYuan, liabilityYuan` | 保存基础财务档案并返回财商 |
| `upsertFinanceHoldings` | 下方列出的持仓表单字段 | 校验并保存资产、更新快照，跳转时返回错误或缓存价格提示 |
| `createFinanceLargeExpense`、`updateFinanceLargeExpense` | 表单 `title, occurredOn, amountYuan, type, expenseYear`。更新另含 `id, expensePage` | 保存大额消费后保留对应年份与分页状态 |
| `saveFinanceQqqPlan` | 表单 `highPriceUsd, firstDrawdownPct, fifthDrawdownPct, cashUsd` | 校验并保存 QQQ 计划，返回 `{ ok, error? }` |
| `saveFinanceGoldPlan` | 表单 `highPriceCny, firstDrawdownPct, fifthDrawdownPct, cashCny` | 校验并保存黄金计划，返回 `{ ok, error? }` |
| `chatFinanceLargeExpensesAction` | `year: number` 或 `null`，`history` 格式同流式接口 | 单次结果 `{ content, model, toolSteps }` |
| `createAssetSnapshot` | 表单 `cashYuan, investmentYuan, liabilityYuan, note` | 创建资产快照并刷新页面数据 |
| `createLiteracyLog` | 表单 `kind, content, outcomeNote` | 保存财商学习记录并刷新页面数据 |
| `createPlayDistrict` | 表单 `district, project` | 新增地点并返回「去哪玩」 |
| `createTrip` | 表单 `title, traveler, note` | 保存旅行并打开行程编辑 |
| `createTripEntry` | 表单 `tripId, kind` 加下方类型字段 | 新增行程并返回该旅行 |
| `createPlayRhythmEntry`、`updatePlayRhythmEntry` | 表单 `category, title, content`。更新另含 `id` | 保存节奏笔记并跳转到对应分区 |
| `savePlayRhythmEntry` | 表单 `id, category, title, content`。无 `id` 时新建 | 保存节奏笔记，返回 `{ ok, error? }` |
| `createLibraryArticleEntry` | 表单 `topic, body` | 新增知识正文并返回所选主题 |
| `generateReportAction` | `type: "BIWEEKLY"` 或 `"MONTHLY"` | 生成报告并返回报告 ID |
| `generateBiweeklyReport`、`generateMonthlyReport` | 无 | 生成对应周期报告 |
| `updateReportContent` | `reportId: string, content: string` | 更新所属账号的非定稿报告 |
| `finalizeReport` | `reportId: string` | 将所属账号的草稿标为定稿 |

资产表单字段为 `schwabOther, schwabGoog, schwabAapl, schwabMsft, schwabAmzn, schwabMeta, schwabMcd, schwabCoke, schwabQqq, schwabVoo, schwabCash, hkCard, eastmoney, bn, gold, bankCard, alipay, housingFund`。单位、币种和价格折算规则见 [资产字段配置](../../src/lib/finance-holdings.ts)。大额消费类型为 `TRAVEL, ITEM, OUTFIT, DATE, MEDICAL, DAILY`，金额输入以元为单位。

旅行行程的类型字段如下。

- `flight`　`date, origin, destination, departTime, flightNo, cabin, arriveTime, terminal, fareYuan, taxYuan, totalYuan, baggage, remark`。需要日期、出发地和目的地。
- `hotel`　`hotelName, checkIn, checkOut, nights, paidYuan, includes`。需要酒店名和入住日期。
- `event`　`date, body`。需要日期和正文。

知识主题值为 `ai, business, finance, subjectivity`。节奏笔记分类值为 `moments, image, chat, judge, advance, longterm`，标题最多 160 字符，正文不能为空且最多 60,000 UTF-8 字节。

## 产品与接口对照

| 功能 | 桌面入口 | iOS 当前可调用的能力 |
| --- | --- | --- |
| 账号 | `/login` | 登录、刷新、退出、当前账号、模型设置和 Markdown 上下文导出 |
| 看板 | `/` | 看板摘要、读取及版本化保存 2027 年规划 |
| 家庭 | `/library/family/kitchen`、`/library/family/lazy`、`/library/family/chores`、`/library/family/support` | 厨房看板、食材及清洁管理，懒人方案增改和按材料补货，周期家务及完成撤销，客服设备与联系方式 |
| 玩转 | `/finance/profile`、`/finance/analysis`、`/play`、`/library/video`、`/english/travel` | 读取和新增地点、旅行及行程，查看搭讪流程、查看与编辑节奏笔记，资产和消费管理、买入计划、消费分析，视频管理和旅行英语 |
| 身体 | `/body/profile` | 基础档案和饮食编辑、趋势、体测和睡眠、就医、体检图片、离线体重记录 |
| 心态 | `/mind/profile` | 情绪、心理档案、日志及离线专题 |
| 工作 | `/work/profile` | 公司、技术、学习档案、工作日志和证件文件 |
| 关系 | `/relation/profile` 和人物工作台 | 人物档案、互动、关系日志、照片墙与批量上传，支持聊天原文、指标与证据链接、AI 报告及角色模拟 |
| 仓库 | `/library/article`、`/library/draw`、`/library/corp` | 四个知识主题的阅读与录入，Blender、draw.io 和 corp 保留桌面端的占位入口 |

移动端已有离线浏览和待同步队列的能力因模块而异。年度规划、体重和关系照片支持相应的草稿或操作重试。补货修改需要联网，旅行和地点可以在移动端读取缓存，新增记录需要联网。
