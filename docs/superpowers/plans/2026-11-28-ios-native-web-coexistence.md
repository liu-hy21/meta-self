# MetaSelf 网页端与 iOS 原生 App 共存方案

> 状态：规划文档
> 日期：2026-11-28

## 目标

在保留现有 Next.js 网页端的基础上，增加 SwiftUI 原生 iOS App。网页端继续承担宽屏浏览、集中编辑和复杂表格；iOS 端负责随手记录、快速查看、拍照和离线使用。两端通过同一套后端服务访问同一份数据。

## 当前基础

- 网页端：Next.js 16.4、React 19、Tailwind CSS、分组主题 UI。
- 服务端：Next.js Server Actions 与少量 Route Handlers。
- 数据库：MySQL，Prisma 6，现有数据表和 migrations 已在仓库维护。
- 现有模块：看板、家庭、玩转、财商、身体、心态、工作、关系和资料库。
- 当前用户：服务端使用固定本地用户，适合单机使用，不能直接作为手机端身份体系。
- 图片：部分关系照片存储在服务端 `storage` 目录，数据库保存对应记录和路径。

## 方案选择

采用“现有 Next.js 作为模块化单体后端 + SwiftUI 客户端”的渐进路线。

后端继续和网页端部署在一起，在现有项目内增加版本化的 `/api/v1` 接口。业务校验和计算抽到可复用的服务层，网页 Server Actions 与 iOS API 都调用同一层。iOS 端使用 SwiftUI、URLSession、Keychain 和 SwiftData；SwiftData 只做缓存、离线草稿和待同步操作，MySQL 仍是服务端的共同数据源。

不直接让 App 连接 MySQL，也不把网页页面套进 WebView。这样可以保留网页端的完整能力，同时让手机端拥有原生导航、键盘、相机、分享和离线体验。

## 产品分工

| 模块 | 网页端 | iOS 端 |
| --- | --- | --- |
| 看板 | 三三制年度规划的大表格、集中编辑 | 今日重点、任务展开、快速更新 |
| 家庭 | 懒人世界完整方案、厨房记录和管理 | 补货清单、套餐步骤、完成/撤销 |
| 玩转 | 旅行、地点、搭讪流水线和长文本 | 今日去处、流程卡片、快速记录 |
| 财商 | 资产结构、价格、分析和较宽表格 | 当前资产、价格刷新、保存记录 |
| 身体 | 完整档案、趋势和历史数据 | 快速录入、拍照、近期记录 |
| 心态 | 详细专题和长内容 | 状态记录、专题阅读、快速回顾 |
| 工作/关系 | 完整工作区、照片和资料管理 | 快速记录、联系人、照片和待办 |
| 仓库 | 搜索和集中整理 | 最近打开、收藏、离线阅读 |

## 后端改造

### 身份与权限

1. 增加账号登录，不再以固定邮箱作为唯一身份。
2. 网页端和 iOS 端共用账号、用户 ID 和权限规则。
3. 网页使用安全 Cookie 会话；iOS 使用短期 access token 与可撤销 refresh token。
4. 每个 API 都在服务端校验用户归属，不能只依赖客户端传来的 userId。
5. 迁移现有本地用户时保留原用户 ID，避免已有资产、日志和照片失去关联。

### API 分层

统一返回结构：

```json
{
  "data": {},
  "error": null,
  "meta": { "requestId": "...", "serverTime": "..." }
}
```

优先建设以下接口：

```text
POST   /api/v1/auth/login
POST   /api/v1/auth/refresh
POST   /api/v1/auth/logout
GET    /api/v1/me

GET    /api/v1/dashboard
GET    /api/v1/annual-plan/2027
PUT    /api/v1/annual-plan/2027

GET    /api/v1/family/lazy-world
POST   /api/v1/family/shopping-items
PATCH  /api/v1/family/shopping-items/:id

GET    /api/v1/body/recent
POST   /api/v1/body/records
GET    /api/v1/mind/profile
PUT    /api/v1/mind/profile

GET    /api/v1/sync?cursor=...
POST   /api/v1/sync/operations
```

已有 Server Actions 不立即删除。先让网页和 API 共用服务层，再逐步把重复的校验、保存和 revalidate 逻辑收拢。

### 数据与同步

现有年度规划是一个 JSON 内容文档。接入手机端前增加 `version`、`updatedAt` 和 `updatedBy`，更新时带上客户端看到的版本。版本不一致时返回冲突，不静默覆盖。

高频列表类数据使用单条记录同步，避免修改一个任务覆盖整张规划。每条同步操作包含客户端操作 ID，服务端用唯一约束保证重复重试不会重复创建。

同步规则：

- 服务器保存最终版本和操作时间。
- 手机离线时写入 SwiftData 待同步队列。
- 网络恢复后按创建顺序重试。
- 同一条记录出现版本冲突时，保留本地草稿和服务器版本，提示用户选择。
- 删除使用 tombstone 或 deletedAt，避免离线设备把已删除记录重新上传。

### 图片和附件

先保留现有照片 API，增加鉴权、缩略图和上传状态。稳定版本再把本地 `storage` 迁移到对象存储或带备份的文件服务。数据库备份和文件备份必须同时可恢复。

## iOS App 结构

```text
MetaSelfApp
├── App/                 启动、环境、会话
├── DesignSystem/        颜色、字体、按钮、卡片、状态
├── Navigation/          Tab、路由、深链
├── Core/Network/        URLSession、鉴权、错误、重试
├── Core/Storage/        SwiftData、Keychain、同步队列
├── Features/Dashboard
├── Features/Family
├── Features/Play
├── Features/Finance
├── Features/Body
├── Features/Mind
├── Features/Work
├── Features/Relation
└── Features/Library
```

底部使用五个一级入口：看板、家庭、玩转、我的仓库、仓库。详情页面使用 NavigationStack；编辑页面使用原生表单和键盘；需要拍照的记录调用系统相机和照片选择器。

手机端优先显示“现在要做”和“最近记录”，把低频设置、完整分析和大段编辑放进二级页面。每个可操作控件至少满足 44pt 触控尺寸，支持 Dynamic Type、VoiceOver、深色模式和减少动态效果。

## 交付阶段

### 阶段一：接口基础

- 固定本地用户迁移为正式用户模型。
- 增加登录、刷新、退出和权限校验。
- 抽取共享业务服务层。
- 建立 `/api/v1` 响应规范、错误码和接口测试。

完成标准：网页原有功能不回归，未登录不能读取个人数据，API 能用独立测试验证。

### 阶段二：iOS 壳和同步基础

- 创建 SwiftUI 工程。
- 完成登录、Keychain、底部导航、主题和网络层。
- 加入 SwiftData 缓存模型与待同步队列。
- 实现 loading、空状态、错误重试和离线提示。

完成标准：真机登录，关闭网络仍能查看缓存，恢复网络后能完成一次同步。

### 阶段三：首个可用版本

- 看板：2027 三三制年度规划。
- 家庭：懒人世界和补货闭环。
- 身体：一个高频记录模块。
- 关系：照片上传和最近记录。

完成标准：手机保存后网页能看到，网页修改后手机刷新能看到；断网草稿不丢失。

### 阶段四：扩展模块

- 玩转的地点、旅行、搭讪流程。
- 财商资产、QQQ、VOO、黄金价格刷新。
- 心态专题和状态记录。
- 工作、关系、资料库的高频入口。

每完成一个模块，分别验证 API、网页回归、iOS 真机、离线和冲突场景。

### 阶段五：分发和运维

- 设置生产域名、HTTPS、数据库备份和附件备份。
- 使用 TestFlight 进行真机测试。
- 设置错误监控、请求日志和同步失败记录。
- 完成 App Store 隐私说明、相机/照片权限说明和账号删除流程。

Apple Developer Program 当前年费为 99 美元或当地等值价格；TestFlight 和 App Store 分发都通过 Apple 的开发者体系完成。

## Windows 与 Mac 的工作分配

Windows 可以完成网页、后端、Prisma、API、Swift 文件编辑、接口测试和大部分代码审查。macOS＋Xcode 用于 SwiftUI 预览、iOS 模拟器、签名、真机调试、TestFlight 和最终归档。

开发不需要迁移到 Mac。推荐在 Windows 上持续开发共用后端和 iOS 源码，通过远程 Mac 或后续 Mac 机器完成构建验证。

## 风险与处理

| 风险 | 处理 |
| --- | --- |
| 当前固定用户没有真正身份边界 | 首先完成登录与 API 权限，不让 App 复用固定身份 |
| 两端同时编辑造成覆盖 | 版本号、操作 ID、冲突提示和本地草稿 |
| 家中电脑关机导致手机不可用 | 先接受自用场景，后续迁移云端并设置备份 |
| 数据库和照片分开 | 设计统一备份与恢复演练 |
| 移动端一次迁移全部模块过大 | 先做看板、家庭、身体、关系四个闭环 |
| App UI 复制网页导致难用 | 手机使用原生导航、原生输入和按任务设计的页面 |

## 首个里程碑

第一个可验收版本是下面这条链路完整可用：

```text
登录
  → 看板查看 2027 规划
  → 修改一个子任务拆解
  → 离线保存草稿
  → 恢复网络后同步
  → 网页端看到同一处修改
```

这条链路验证身份、API、数据库、缓存、同步、冲突处理和两端一致性，之后扩展其他模块的成本最低。
