<!-- BEGIN:nextjs-agent-rules -->

## This is NOT the Next.js you know

This version has breaking changes — APIs, conventions, and file structure may all differ from your training data. Read the relevant guide in `node_modules/next/dist/docs/` (resolved from this file's directory; in monorepos the `next` package may not be visible from the repo root) before writing any code. Heed deprecation notices.

This block is written and re-added by `next dev` — verify at `node_modules/next/dist/server/lib/generate-agent-files.js`. Removing it from a diff only re-creates the uncommitted change; committing it with your work keeps the tree clean.

<!-- END:nextjs-agent-rules -->

## iPhone 界面规范

修改 iPhone 界面前，先读[《MetaSelf iPhone 界面风格报告》](docs/ui/iphone-style-report-2026-12.md)。它是项目唯一的 iPhone 视觉规范，具体色值、尺寸、组件角色及同状态截图均以报告为准。

- 家庭、玩转、个人共用首页骨架和整卡点击交互。每页一个主入口，同级入口并排，单项用横条收尾。私密内容显隐后重新排布，大字号下让卡片转为单列。
- 复用 `MetaSelfStyle`、`HomeStyle` 和现有首页卡片。浅色用灰白背景和白色面板，深色用黑色背景和石墨面板。局部图标、点阵和数据承担颜色，正文保持清晰。
- 厨房用热环、财商用像素走势、身体用脉搏识别入口。首页示意图与内页真实数据分别处理。一级页保留导航大标题，内页用紧凑标题，让用户先看到内容或主要操作。
- 礼物沿用双封面、包装与信笺，音乐围绕唱片和居中播放键排布。新增配图、辅助文字或动效时，要能说明它帮助用户识别、阅读或操作什么。
- 修改共享样式时，在 iPhone 13 Pro 模拟器对照报告中的浅色和深色截图，检查受影响的入口显隐与大字号布局。经用户确认调整设计方向时，在同一改动中更新报告及受影响的对照图。

## 桌面 Web 实现约定

### 财商页面铁律

不使用英文解释性眉题、标签或小字；只保留股票代码、币种、单位、品牌名称和技术字段等业务必需英文，其余说明用中文或直接省略。

所有模块标题统一使用 `16px`、`font-semibold` 的模块标题样式；页面级主标题可以单独使用更大的字号。

财商 UI 规范与业务规则分离：模块之间保持 `24px` 外间距；卡片统一使用 `24px` 内边距、`16px` 圆角、同一套边框和轻阴影；卡片内部使用 `12px` 间距，列表行使用 `24px` 横向和 `16px` 纵向内边距；响应式只改变布局，不随意改变间距层级；悬停、聚焦和选中态不得改变布局尺寸。

财商下拉框不得使用浏览器默认外观：统一使用自定义背景、边框、圆角、内边距、字体、箭头和聚焦态，优先复用财商共用选择器样式。

下拉选项面板本身也必须沿用财商卡片配色和交互状态；仅给原生 `select` 加外框不算完成。面板不得被卡片或滚动容器裁切，支持键盘选择与 Escape 关闭。

### 分组 UI 规范

新增或修改页面应先通过 `src/lib/ui-section.ts` 确认所属分组，复用 `src/components/ui/section-ui.tsx`、`section-dropdown.tsx` 与 `src/styles/section-ui.css`。
主题只作用于对应内容区、顶栏、辅助栏与浮层；看板、仓库和全局设置不套用分组主题。
玩转继承上述财商 UI 铁律；财商资产、消费、金额隐藏与 AI 业务规则仅在财商模块内生效。

## iPhone 离线优先与上传同步规范

- **绝对禁止覆盖离线模式数据（铁律）**：本机离线数据（`OfflineStore`、`AppCache` 及所有本地文件/照片）是最高优先级数据源，**永远不允许被在线模式、远端刷新或服务器地址切换覆盖或清空**。
- **单向保护与合并同步**：连上在线模式后，本机离线数据必须主动向上同步到服务端；远端拉取数据只能与本机数据**合并保留**，绝不允许覆盖本机已有的离线记录、照片、文件或待同步变更。
- **固定本地存储作用域**：切换服务器地址（如局域网 IP 变更、接入 Cloudflare 域名）时必须保留原有 `storageScope`，严禁因服务器 URL 变化导致本机离线库断联或新建空库。
- **所有文件与图片上传必须支持离线优先**：无论当前是否联网（包括无网环境或开启离线模式），用户都必须能够直接进入对应页面、选择并上传文件/图片，不得因 `!connectivity.isOnline` 或 `!session.isNetworkAvailable` 禁用上传入口或弹窗拦截。
- **本机立即可见 + 联网自动同步**：离线上传时，先将文件/图片持久化写入 `OfflineStore` 并在本机列表立即可见、可预览，同时写入待同步队列（`OfflineOperation`）；一旦恢复网络，通过统一的同步管线自动上传到服务端并合并状态。
- 新增任何包含文件、图片、音视频等上传能力的功能模块时，必须遵守以上离线优先约定。

## iPhone 构建与安装

每次完成 MetaSelf iOS 改动后，使用 iPhone 13 Pro 模拟器验收，然后签名并安装到用户的 iPhone 13 Pro。真机只用于安装。若真机无法连接，明确报告安装状态。
