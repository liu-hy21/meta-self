# MetaSelf 踩坑记录

本文记录 MetaSelf 开发、同步、MCP 集成、UI 调整与部署过程中真实踩过的坑、根因分析以及最终解决方案（或架构说明），与 [README.md](README.md) 同级维护，方便后续排查与避免重复踩坑。

---

## 一、SwiftUI 交互与手势

### 1. `ButtonStyle` 中添加 `TapGesture` 导致全站按钮/卡片点不动
- **现象**：拉取远程提交 `6c43ba5` 并安装后，App 内几乎所有卡片和按钮（首页、高频、设置、退出登录、厨房等）点击完全无响应。
- **根因**：[MetaSelfHomePressStyle.swift](ios/MetaSelfApp/App/MetaSelfHomePressStyle.swift) 在 `makeBody(configuration:)` 中为了兜底触觉反馈加了 `.simultaneousGesture(TapGesture().onEnded { ... })`。在 SwiftUI 中，这会拦截并吞掉 `Button` / `NavigationLink` 的点击事件。
- **解决**：移除 `TapGesture`，仅保留 `.onChange(of: configuration.isPressed)` 触发 `MetaSelfHaptics.lightImpact()`（提交 `901588c`）。

### 2. `Form` 内多按钮使用 `.buttonStyle(.plain)` 互相误触
- **现象**：Dots 形象定制页点击某个配色或眼神时，会莫名跳选到同行的其他选项。
- **根因**：SwiftUI `Form` 行内多个按钮使用 `.buttonStyle(.plain)` 时点击热区会串扰，导致整行按钮同时触发。
- **解决**：在 [DotsScreen.swift](ios/MetaSelfApp/Features/DotsScreen.swift) 中改为 `.buttonStyle(.borderless)`。

### 3. 编辑人物表单点「保存」无反应且无错误提示
- **现象**：在 BC 人物编辑页填写手机号后点「保存」毫无反应。
- **根因**：
  1. [RelationPersonScreen.swift](ios/MetaSelfApp/Features/RelationPersonScreen.swift) 原先写了 `.disabled(saving || name.isEmpty || kinds.isEmpty)`；若已有角色未勾选位于表单最底部的「分类」，保存按钮会被静默禁用。
  2. 错误信息仅以灰色小字显示在 20 个输入框最下方，没有弹窗。
- **解决**：去掉静默禁用；编辑已有记录时若未改分类则省略 `kinds`（仅新增人物时必选分类）；点击保存时逐项校验（姓名、分类、生日 `YYYY-MM-DD`、身高/体重正数）及捕获接口错误，统一弹出「无法保存」`alert`。

---

## 二、iOS 视觉与 WidgetKit

### 4. 透明/液态玻璃桌面模式下小组件变成纯白块、文字消失
- **现象**：iOS 18/26 开启透明/液态玻璃桌面模式时，中号小组件上方天气与穿搭正常，下方 4 个状态格全变成纯白实心块，看不到任何文字。
- **根因**：在 `widgetRenderingMode != .fullColor` 模式下，系统会把不透明的 `Color.white` 背景渲染成纯白实心块，同时把文字渲染成白色，导致白字叠白底完全不可见。
- **解决**：在 [MetaSelfWidgets.swift](ios/MetaSelfWidgets/MetaSelfWidgets.swift) 中读取 `@Environment(\.widgetRenderingMode)`，玻璃模式下改用 `Color.white.opacity(0.15)` 半透明底色 + `Color.white.opacity(0.10)` 细描边，文字与数值使用 `.primary` / `.primary.opacity(0.68)`；彩色模式保留原浅/深色主题。

### 5. 小组件外边距过大且内部 2×2 格子被压扁
- **现象**：小组件内容离外框留白极宽，下方状态格高度被严重压缩。
- **根因**：未设置 `.contentMarginsDisabled()`，iOS 17+ WidgetKit 默认约 `16pt` 的系统容器边距叠加了代码内部的 `padding(14)`，总留白约 `30pt`。
- **解决**：在 `StaticConfiguration` 上添加 `.contentMarginsDisabled()`，外边距统一设为 `18pt`，内格圆角设为 `16pt`（与外框同心贴合）。

### 6. 浅色模式下嵌套 `.tactileRecessed` 灰色小框显得脏乱
- **现象**：厨房、身体、展示面等内页在浅色模式下大量使用 `.tactileRecessed`（`#E5E5E9`）嵌套在白卡内部，视觉层级杂乱、灰暗。
- **根因**：早期各页面未统一对齐财商页规范，过度使用「框套框」。
- **解决**：确立**常规内页统一对齐财商风格**（`FinancePanel`：`24pt` 卡间距、`18pt` 圆角、`24pt` 内边距、`16pt semibold` 纯文字标题、无嵌套灰框 + `TactileDashedDivider` 虚线平铺行），并重构了 [KitchenDashboardViews.swift](ios/MetaSelfApp/Features/KitchenDashboardViews.swift)、[BodyDashboardViews.swift](ios/MetaSelfApp/Features/BodyDashboardViews.swift)、[BodyWorkspaceScreen.swift](ios/MetaSelfApp/Features/BodyWorkspaceScreen.swift) 与 [BodyScreen.swift](ios/MetaSelfApp/Features/BodyScreen.swift)。

### 7. 免费个人开发者账号不支持 App Groups
- **现象**：为 Widget Extension 添加 App Group capability 会导致 Free Personal Team（`XYJMMUJCX8`）签名失败。
- **解决**：[MetaSelfWidgets](ios/MetaSelfWidgets) 不使用 App Group entitlements，改由主 App 将天气/穿搭推送到 `/api/v1/widget/status`，小组件直接定时拉取该接口并缓存。

---

## 三、离线优先、同步与数据一致性

### 8. 退出重登录后本地数据「归零」
- **现象**：重新登录后，原本在手机上的本地记录突然全部变成 0。
- **根因**：[AppSession.swift](ios/MetaSelfApp/App/AppSession.swift) 的 `signIn` 曾将 `storageScope` 重置为新的服务器地址（如 `https://metaself.bond\n<uid>`），导致与旧离线库（`http://192.168.1.93:3000\n<uid>`）断联并新建空库。
- **解决**：新增 `resolvedStorageScope` 并在 `UserDefaults` 中按 `accountId` 持久化固定 `storageScope`，切换服务器地址/重登录时永不断联。

### 9. 退出登录时界面卡死、按钮被禁用
- **现象**：点击「退出登录」无反应或长时间无法回到登录页。
- **根因**：[AppSession.swift](ios/MetaSelfApp/App/AppSession.swift) 的 `signOut()` 曾同步等待 `refreshTask` 和远端 `client.logout(...)` 完成后才释放 `working = false`；网络卡顿或断网时会一直阻塞。
- **解决**：`signOut()` 立即取消 `refreshTask` 与 `syncTask`，清空本机会话并直接切回登录页；远端 `logout` 改为 `Task.detached` 后台异步执行。

### 10. 本地 JSON 单例未热重载，MCP 写入后页面不刷新
- **现象**：通过 MCP 更新全流程（展示面）或我的住宅后，MySQL 已有数据，但手机页面上完全看不到。
- **根因**：[ShowcaseModelsAndStore.swift](ios/MetaSelfApp/Features/ShowcaseModelsAndStore.swift)（`ShowcaseStore`）与 [HomeTwinStore.swift](ios/MetaSelfApp/Features/HomeTwinStore.swift)（`HomeTwinStore`）只在首次 `init()` 时读一次磁盘 JSON。即使 [LocalDocumentsSync.swift](ios/MetaSelfApp/Features/LocalDocumentsSync.swift) 将新文件下载到磁盘，内存单例也不会重新加载。
- **解决**：为两个 Store 新增 `reloadFromDisk()`，`LocalDocumentsSync` 在拉取到 `updatedAt` 更晚的远端文档后立即触发热刷新，并在 [PlayWorkflowScreen.swift](ios/MetaSelfApp/Features/PlayWorkflowScreen.swift) 打开与下拉刷新时主动同步（`MyHomeScreen` 可按需补充同类 3 行触发）。

### 11. 架构说明：为什么有些模块是 JSON 单例，有些是独立 MySQL 表？
- **常规模块**（厨房、身体、家务、BC、活动、财商等）：规整的列表/关系型记录，直接走独立 MySQL 表 + `/api/v1/*`，进页面即读最新数据。
- **复杂文档模块**（我的住宅 `HomeTwinStore`、展示面 `ShowcaseStore`）：深层嵌套的整棵文档树（如 2D 户型坐标、房间、家具、展示面草稿与问题），且伴随高频编辑与本地图片引用，为保证零延迟离线编辑存成整份本地 JSON，再通过 `HomeTwinDocument` / `ShowcaseDocument` 整份同步。

### 12. 在线模式下 MCP 写入后手机看不到（被旧缓存挡住）
- **现象**：Agent 通过 MCP 写入记录后，手机在线状态下打开对应模块仍显示旧数据。
- **根因**：[APIClient.swift](ios/MetaSelfCore/Sources/MetaSelfCore/APIClient.swift) 与 [BodyWorkspaceAPI.swift](ios/MetaSelfCore/Sources/MetaSelfCore/BodyWorkspaceAPI.swift) 原先默认优先返回 `OfflineStore` 缓存。
- **解决**：在 `APIClient` 新增 `prefersNetworkFirst(_:)`，所有含 MCP 写接口的路径在在线模式下优先请求远端最新数据，失败才退回离线缓存；`OfflineStore.save` 仍保护存在未同步本地变更的工作区不被覆盖。

### 13. 早期仅存手机本地 JSON 未同步 MySQL
- **现象**：问 AI 工作复盘时显示日报为 0 条；部分本地记录换机/重装会丢失。
- **解决**：补齐 `WorkDailyLog` 独立表双向同步（`/api/v1/work/daily-logs`）以及 `UserJsonDocument` 通用文档同步（覆盖 `home_twin`、`showcase`、`wardrobe_studio`、`wardrobe_saved_outfits`、`today_choices`、`app_preferences`、`music_index`）。全项目目前仅剩 [TodayPushSection.swift](ios/MetaSelfApp/Features/TodayPushSection.swift) 的「已忽略推送卡片集合」这一处轻量本机状态未同步。

### 14. 并发 `PATCH` 请求乱序覆盖
- **现象**：Dots 形象定制页快速连续点击配色/眼神时，界面会被旧请求的响应回滚。
- **解决**：在 `DotsStore` 中加入 350ms 防抖与 `profileRevision` 序号校验，丢弃过期响应。

### 15. 离线删除与在线删除语义不一致
- **现象**：离线删除后联网又复活，或在线删除后本地缓存残留。
- **解决**：在线删除同时删除远端与本地（远端返回 `404` 视为已删继续清本地）；离线删除先删本地并入待同步删除队列，联网后同步删远端。

---

## 四、MCP 与数据模型

### 16. 技术栈双表不一致（MCP 写了但页面看不到）
- **现象**：调用 MCP `upsert_tech_stack_item` 成功，但 iOS「工作 → 技术栈」无变化。
- **根因**：MCP 写入的是 `TechStackItem` 表，而 iOS [WorkWorkspaceScreen.swift](ios/MetaSelfApp/Features/WorkWorkspaceScreen.swift) 与 `/api/v1/work/profile` 读取的是 `WorkProfile.proficient / learning / retired`。
- **解决**：在 [p2-domains.ts](src/lib/mcp/p2-domains.ts) 的 `upsertTechStackItem` 中，写入 `TechStackItem` 后自动按状态聚合同步写回 `WorkProfile`。

### 17. 身体睡眠日志表分叉
- **现象**：数据库同时存在 `BodyInfoLog`、`BodySleepHabit`、`SleepLog`，外部 Agent 容易写错表或找不到睡眠写接口。
- **根因**：iOS「身体 → 睡眠」Tab 实际读取的是 `SleepLog`（via `body-workspace-store.ts`）。
- **解决**：MCP 补齐 `add_sleep_log` 并直接复用 `saveBodySleep`，确保与 iOS 100% 同表同格式。

### 18. BC 人物重名与幽灵占位复活
- **现象**：BC 列表出现重复的 `XX` / `YY`，点进去标题跳变，且 MCP 改名延迟。
- **解决**：修复 `RelationDirectory.swift` 停止复活旧占位名；`RelationWorkspaceAPI.swift` 在线模式改为 `networkOnly`；统一重命名 MySQL 中的 4 条人物记录。

### 19. MCP 读写安全边界与财商收口
- **教训**：并非所有模块都适合开放全量 MCP 写权限。
- **规范**：
  - 全站 MCP **严格零删除**（仅 App 内手动删除）。
  - 财商模块曾一度开放 `add_finance_entry`，现按 [README.md](README.md) 严格收敛为**仅允许写入消费流水**（`add_finance_expense` / `EXPENSE`），收入、转账、持仓、计划、档案均为只读。
  - `IdeaAsset`（强依赖截图二进制 `MediumBlob`）、`WorkAsset`、`DigitalAsset`、`WorkCredential` 等大文件与凭证只读元数据。

### 20. Cloudflare 拦截 Python 默认 `User-Agent`
- **现象**：用 Python `urllib` 直接请求 `https://metaself.bond/api/mcp` 返回 `HTTP 403 Forbidden`；偶发单次 `_ssl.c: The handshake operation timed out`。
- **解决**：脚本请求显式携带 `User-Agent: curl/8.7.1`；偶发 SSL 超时为公网隧道瞬时抖动，重试即可。

---

## 五、AI / Dots 体验

### 21. 用 `max_tokens` 硬截断回答会导致语句残缺
- **现象**：为减少 Dots 回复阅读负担，曾将 `max_tokens` 压到 `420`，导致回复被强行腰斩。
- **解决**：在 [dots-agent.ts](src/lib/dots-agent.ts) 中恢复 `max_tokens: 1600`，改为通过系统提示词（`DEFAULT_DOT_INSTRUCTIONS` / `DotProfile.instructions`）引导简洁输出。

### 22. 多轮对话过长导致阅读和渲染压力
- **解决**：[DotsScreen.swift](ios/MetaSelfApp/Features/DotsScreen.swift) 默认仅展示最近 20 条消息，更早记录折叠为「展开更早的 N 条」。

---

## 六、Xcode 工程与服务器部署

### 23. `project.pbxproj` 丢失 `Features` 分组 `children` 导致 71 个文件找不到
- **现象**：拉取提交 `29490d3`（清理旧 iOS 文件）后，Xcode 报错 `Build input files cannot be found: .../ios/BodyDashboardViews.swift` 等 71 个文件。
- **根因**：`A50000000000000000000005 /* Features */` 的 `children = (...)` 列表被误删，文件引用脱离分组后按 `ios/` 根目录解析。
- **解决**：重新将 `ios/MetaSelfApp/Features/` 下全部 71 个孤立文件引用挂回 `Features` 分组（提交 `901588c`）。

### 24. `project.pbxproj` 24 位 ID 碰撞
- **现象**：新增 Widget Extension 时手工填写的 `E500...01` / `E300...01` 与已有 Music 文件引用冲突。
- **解决**：将所有 Widget 相关 ID 统一改为 `91..97` 前缀。

### 25. Widget Extension `CFBundleShortVersionString` 版本号警告
- **说明**：`MetaSelfWidgets` 为 `1.0`，主 App 为 `0.1.0`，编译时会有 1 条 warning，不影响 Debug 构建与安装（发布前统一即可）。

### 26. 局域网服务器（`192.168.1.192`）部署注意事项
- `/home/hangyu/文档/meta-self` **不是 Git 仓库**，更新后端需打包上传（如通过 OxideTerm MCP）后手动构建。
- PM2 同时运行着 `meta-self` 与 `Blysch`，重启时**只能执行 `pm2 restart meta-self`**，严禁 `pm2 restart all`。
- 非登录 SSH 的 `$PATH` 极简，执行命令前必须先加载：
  ```bash
  export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:$PATH
  [ -s ~/.nvm/nvm.sh ] && . ~/.nvm/nvm.sh
  ```
- 离开家里局域网后无法直连 `192.168.1.192:22`（SSH）与 `192.168.1.192:3306`（MySQL），仅能通过公网域名 `https://metaself.bond` 访问。
