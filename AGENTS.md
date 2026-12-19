<!-- BEGIN:nextjs-agent-rules -->

## This is NOT the Next.js you know

This version has breaking changes — APIs, conventions, and file structure may all differ from your training data. Read the relevant guide in `node_modules/next/dist/docs/` (resolved from this file's directory; in monorepos the `next` package may not be visible from the repo root) before writing any code. Heed deprecation notices.

This block is written and re-added by `next dev` — verify at `node_modules/next/dist/server/lib/generate-agent-files.js`. Removing it from a diff only re-creates the uncommitted change; committing it with your work keeps the tree clean.

<!-- END:nextjs-agent-rules -->

## 项目定位与维护范围

- **95 / 5 核心定位**：MetaSelf 是个人「数据底座（95%，平时不看，主要经由外部 Agent 语音 + MCP 静默维护）」+「全能助手（5%，只看对决策和提醒最有效的最终形态信息：少量看板 + 系统主动提醒）」。详见 [README.md](README.md) 与 [《把注意力还给人》](docs/ui/attention-and-design.md)。
- **只管 iOS 端与对应后端接口**：当前只维护 **iOS 原生客户端（`ios/`）** 及为其服务的 **`/api/v1/*` + `/api/mcp`** 后端接口；历史 Web 端页面不再作为维护重点。
- **先查踩坑记录**：涉及手势、同步、MCP、Widget 或 `project.pbxproj` 改动前，先查阅 [PITFALLS.md](PITFALLS.md) 避免重复踩坑。

## iPhone 界面与交互规范

修改 iPhone 界面前，先读 [《MetaSelf iPhone 界面风格报告》](docs/ui/iphone-style-report-2026-12.md)。它是项目唯一的 iPhone 视觉规范，具体色值、尺寸、组件角色及同状态截图均以报告为准。

- **双导航模式**：
  - **注意力模式（日常默认）**：底栏仅保留「今天」「Dots」「高频」（硬上限精挑细选 **5 个** 模块，不展示低频 Tab 与左上角音乐入口；「注意力分级」入口放在「设置」内）。
  - **领域模式（深度整理）**：家庭、玩转、个人共用首页骨架和整卡点击交互。每页一个主入口，同级入口并排，单项用横条收尾。私密内容显隐后重新排布，大字号下让卡片转为单列。
- **内页统一风格（对齐财商 / 好吃加好玩 / 工作）**：
  - 复用 `MetaSelfStyle`、`HomeStyle`、`TactileCard`、`TactileSlidingTabs`、`TactileDashedDivider`、`TactileChevronBadge`、`TactileStatusBanner`。
  - 浅色用灰白背景和白色面板，深色用黑色背景和石墨面板；局部图标、点阵和数据承担颜色，正文与按钮保持中性清晰。
  - **禁止“框套框”**：不要在白卡内部嵌套彩色描边小框或大面积 `.tactileRecessed` 灰框；常规列表优先用 `TactileDashedDivider` 虚线平铺行。
- **SwiftUI 与 Widget 避坑铁律**：
  - 严禁在 `ButtonStyle.makeBody` 中添加 `TapGesture`（会吞掉 `Button` / `NavigationLink` 点击事件）；触觉反馈使用常驻 `MetaSelfHaptics` 在 `isPressed` 变化时触发。
  - `Form` 行内多按钮必须使用 `.buttonStyle(.borderless)` 而非 `.plain`，防止点击热区串扰。
  - `MetaSelfWidgets` 必须适配 `widgetRenderingMode != .fullColor`（液态玻璃模式），且不得添加 App Group entitlements（免费个人开发者账号不支持）。
- **视觉验收**：修改共享样式时，在 iPhone 13 Pro 模拟器对照报告中的浅色、深色与大字号截图；经用户确认调整设计方向时，在同一改动中更新报告。

## MCP 安全边界与数据一致性

- **严格零删除（STRICT NO-DELETE）**：MCP 永不暴露任何物理删除工具；物理删除仅限用户在 iOS App 内手动操作。
- **财商写入边界**：财商模块仅允许通过 MCP 写入**消费（`EXPENSE`）**流水（`add_finance_expense`）；收入、转账、持仓、大额消费、QQQ/黄金计划、档案与快照均为严格只读。
- **文件写入边界**：`DigitalAsset` 支持通过 `upload_digital_asset` 新增不超过 10 MiB 的文本或二进制文件。更大文件用 App 上传。`IdeaAsset`、`WorkAsset`、`WorkCredential` 仅暴露只读元数据。
- **同表同格式**：MCP 写入必须与 iOS 读取保持同表、同枚举、同日期格式（如衣橱仅允许 `image/jpeg`、`image/png`；`HomeTwin` / `Showcase` JSON 写入必须保留未知顶层字段与必填默认值；`upsertTechStackItem` 同步写回 `WorkProfile`）。

## iPhone 离线优先与同步规范

- **绝对禁止覆盖离线模式数据（铁律）**：本机离线数据（`OfflineStore`、`AppCache` 及所有本地文件/照片）是最高优先级数据源，**永远不允许被在线模式、远端刷新或服务器地址切换覆盖或清空**。
- **写操作优先在线，连不上再退成离线**：含 MCP 写入的模块在在线模式下优先请求远端最新数据（`prefersNetworkFirst`）并优先在线提交，仅在网络错误或网关不可达（`URLError` / 502 / 503 / 504）时自动降级入离线队列；遇 `401` 必须直接抛出以触发 token 刷新。
- **单向保护与合并同步**：连上在线模式后，本机离线数据必须主动向上同步到服务端；远端拉取数据只能与本机数据**合并保留**。本地 JSON 单例（`HomeTwinStore`、`ShowcaseStore`）被 `LocalDocumentsSync` 更新后必须调用 `reloadFromDisk()` 热重载，解码失败时绝不重置覆盖磁盘。
- **固定本地存储作用域**：切换服务器地址（如局域网 IP 变更、接入 `https://metaself.bond`）时必须保留原有 `storageScope`，严禁因服务器 URL 变化导致本机离线库断联或新建空库。
- **所有文件与图片上传必须支持离线优先**：无论当前是否联网，用户都必须能够直接进入对应页面、选择并上传文件/图片，不得因 `!connectivity.isOnline` 或 `!session.isNetworkAvailable` 禁用上传入口或弹窗拦截；落盘文件必须保留合法扩展名。
- **退出登录不阻塞**：`signOut()` 立即取消在途任务、清空本机会话并切回登录页，远端 logout 放后台异步执行。

## iPhone 构建、工程与服务器部署

- **Xcode 工程保护**：修改 `ios/MetaSelfApp.xcodeproj/project.pbxproj` 时，严禁破坏 `Features` 等 `PBXGroup` 的 `children` 列表，新增 24 位 ID 须避免与已有引用碰撞。
- **iPhone 构建与安装**：每次完成 MetaSelf iOS 改动后，使用 iPhone 13 Pro 模拟器验收，然后签名并安装到用户的 iPhone 13 Pro。真机只用于安装。若真机无法连接或在非 macOS 环境，明确报告安装状态。
- **服务器部署（`192.168.1.192`）**：
  - PM2 同机运行着 `meta-self` 与 `Blysch`，重启服务**只能执行 `pm2 restart meta-self`**，严禁 `pm2 restart all`。
  - 定时备份脚本 `/home/hangyu/backups/metaself/backup.sh` 须保持 `#!/bin/bash`（避免 cron 环境下 `#!/usr/bin/env bash` 失败）。

## 标准发布流程

涉及 MCP、外部 API、ChatGPT 插件或鉴权时，先读[数据接入.md](数据接入.md)。以下是手动发布清单，不能把代码推送成功当作上线成功。

1. **比对版本**。获取 GitHub 最新提交，核对本地、远程和服务器实际部署分支 `codex/ios-native-api` 的提交与工作区。先保留各端独有改动，按差异拉取、合并或推送，不强推、不覆盖无关改动。发布前留存上一版提交、构建产物及工具清单。
2. **本地验收**。按变更范围执行类型检查、集成测试和上文 iPhone 验收。用隔离数据验证写入、重试和越权拒绝。比较前后 `tools/list` 的工具名、描述、参数、返回约定和读写标注；权限变化须复核服务端校验。
3. **部署服务器**。只提交本次文件，推送并核对 GitHub 提交。服务器快进到同一提交，直连失败可传 Git bundle。运行代码或依赖变更时先隔离构建，成功后切换，按上文只重启 MetaSelf。纯文档同步无需重启。保留数据库、环境配置、storage 和本机离线数据。
4. **同步插件目录**。工具新增、移除、改名、描述、参数或标注变化时，先验证公网工具清单，再由所有者重新私密发布原 MetaSelf Site，确认插件目录刷新。检查站点对新工具的读写标注和接口兼容性。仅数据、UI 或兼容的内部逻辑变化无需重新发布插件。
5. **上线验收**。核对三端提交、服务状态、鉴权拒绝、云端只读查询和变更工具。目录变动后用 ChatGPT 新对话点名插件实测；未验证的客户端须单列。失败时保留记录，必要时回退代码、构建及站点版本，绝不回退用户数据。更新[数据接入.md](数据接入.md)中的接入变化和新踩坑，报告版本、测试、未完成项与凭证到期情况。
