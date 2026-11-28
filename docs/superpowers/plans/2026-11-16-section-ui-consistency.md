# 三大分组 UI 统一实施计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** 让家庭、玩转、我的仓库各自具有统一、合理、可持续复用的 UI，保留现有业务流程。

**Architecture:** 使用显式路由分组和有作用域的主题 token，共用交互组件，逐组迁移页面。财商保留兼容接口；家庭以现有生活卡片收敛，我的仓库以纸白深绿档案工作台收敛。浮层与日志侧栏显式携带主题，防止跨组泄漏。

**Tech Stack:** 项目当前 Next.js 16.4.0、React 19.3.0、TypeScript、Tailwind CSS 4、CSS Modules；沿用现有依赖。

**Spec:** `docs/superpowers/specs/2026-11-16-section-ui-consistency-design.md`。实施前完整阅读该设计和 `AGENTS.md`。

## Global Constraints

- 看板 `/` 和仓库 `/library/chat`、`/library/article/**`、`/library/draw/**`、`/library/corp` 不参与改造。
- 模块标题 16px/600；模块间距 24px；内部间距 12px。三组各自的卡片、字体、配色见设计文档。
- 不改业务数据、计算、上传限制、AI 行为和访问权限；不改导航顺序。
- 财商专属规则保留，AI 蓝白面板保留；英语教学内容中的英文保留。
- 每次改 Next.js 代码前阅读 `node_modules/next/dist/docs/` 中对应指南。
- 保留已有未提交修改；本计划不授权自动提交或推送。

## Review Focus

1. `/library/video` 属于玩转，而其他多数 library 路径不属于；直接打开深层路径也应得到正确主题。
2. Portal 弹层和 EvidenceRail 不一定在页面主题 DOM 内；应正确着色并保持层级、键盘和焦点行为。
3. 侧栏同时出现、长标题、长原文及窄屏下，主区域不能被挤没，页面不能出现横向溢出。
4. 表单保存、取消、年份/模式切换和分页后，内容、选中项及滚动位置保持现有行为。
5. 全局样式变更不能影响看板与仓库；财商业务数值、隐藏状态和视频操作应保持。

## Task 1：建立页面与交互基线

**Files:** 阅读 `src/components/shell/{left-rail,main-shell,top-bar,evidence-rail}.tsx`、`src/components/ui/form-shell.tsx`、`src/app/globals.css` 和设计范围内页面；新增 `docs/ui/section-ui-baseline.md`。

**Interfaces:** 输出路由/主题/布局/弹层/表单/日志侧栏对照表与截图索引，为后续任务提供同一份验收基线。

- [x] 核对当前工作树、启动端口和真实导航，记录现有未提交文件；避免覆盖正在进行的工资、消费限额、AI 修改。
- [x] 截取家庭三页、财商主页/分析、玩商、视频、英语、身体、心态、工作、关系入口的默认态基线；典型编辑态与深层页在迁移后专项回归。看板与仓库各保留基线。
- [x] 按三组写明需要替换的 pixel-box、独立标题、原生下拉、硬阴影、位移动效以及已有可复用组件。
- [x] 记录现有 TypeScript、lint、build 结果与问题来源，作为差异回归基线。

## Task 2：搭建主题作用域与最小公共组件

**Files:** 新增 `src/lib/ui-section.ts`、`src/components/ui/section-theme.tsx`、`src/components/ui/section-ui.tsx`、`src/components/ui/section-dropdown.tsx`、`src/styles/section-ui.css`；修改 `main-shell.tsx`、`top-bar.tsx`、`evidence-rail.tsx`、`globals.css`。参考 `src/components/finance/finance-dropdown.tsx`，先核对其 Portal/键盘实现再提取。

**Interfaces:**

- `UiSection = "family" | "play" | "personal"`。
- `resolveUiSection(pathname: string): UiSection | null`：严格按设计中的路由表映射，未知/排除路径返回 null。
- `SectionTheme({ section, children }: { section: UiSection; children: React.ReactNode })`：提供命名空间变量及供 Portal 使用的主题上下文。
- `SectionCard({ title?, actions?, tone?, children, className? })`：只负责外观和标题/操作区；tone 为 `default | emphasis`，不预设页面业务布局。
- `SectionDropdown({ value, options, onChange, label, name?, compact?, disabled? })`：options 为 `{ value: string; label: string }[]`，保留表单 name 与隐藏值提交能力。
- `SectionStatus({ tone, children })`：tone 为 `success | danger | neutral`，必须包含文字。
- `section-ui.tsx` 同时输出共用按钮/字段/标题类名。随着实际页面迁移补齐使用者，不提前建设大型组件库。

- [x] 为路由归属编写有意义的测试：覆盖家庭、视频、英语、关系深层页与全部排除路径。
- [x] 实现三组主题 token 和最小组件，默认主题为空时保持旧页面样式。
- [x] 在主内容、对应顶栏和右侧栏应用局部主题。公共导航和全局设置维持原样；不要覆盖 :root 的既有变量。
- [x] 为浮层带入当前主题，检查下拉长选项、面板裁切、键盘选择、Escape 和焦点返回。
- [x] 在 375px/768px 检查公共侧栏的收起或抽屉方案，验证内容宽度与滚动；排除页面的原有布局不因主题迁移发生变化。

## Task 3：先统一玩转，保住财商基准

**Files:** `src/components/finance/finance-ui-tokens.ts`、`finance-dropdown.tsx`、财商分析组件；`src/components/play/{travel-block,district-block}.tsx`；`src/app/(main)/play/page.tsx`、`library/video/page.tsx`、`english/[section]/page.tsx`；`src/components/english/travel-scenes.tsx`。

**Interfaces:** 使用 Task 2 的 play 主题和组件；财商既有 token 名称及组件 props 保持兼容。

- [x] 将财商 token 映射到 play token，逐一核对资产主卡、海外/国内、历史消费与工资的截图。先通过财商基准，再迁移其余页面。
- [x] 财商数据分析页统一页头、Tab、按钮和卡片；删除无效介绍和装饰英文。保留 AI 蓝白例外。
- [x] 玩商统一旅行、地点、行程明细、录入表单的卡片和控件；保留既有导航参数与行程顺序。
- [x] 视频保留播放器/片单两区域，统一上传、编辑、分类下拉、分页与行选中态。保留每页10条、500MB、分类顺序、标签位置和播放行为。
- [x] 英语统一场景导航、话题切换、内容卡片和对话气泡，保留例句、角色与翻译；取消装饰性英文眉题和位移式选中态。
- [x] 回归资产默认隐藏和统一开关、年度消费类型状态与整数金额、AI 首次生成/追问，以及视频播放上传编辑、英语切换。

## Task 4：统一家庭及厨房侧栏

**Files:** `src/app/(main)/library/family/{kitchen,chores,support}/page.tsx`、`[section]/page.tsx`；`src/components/family/*.tsx`、`src/components/shell/evidence-rail.tsx`；家庭主题样式。

**Interfaces:** 使用 Task 2 的 family 主题；沿用厨房与家务模式解析、表单 action、做法数据及日志同步接口。

- [x] 先以家务为样板收敛 q 系列的卡片、标题、边框、阴影、按钮、字段与分段切换，随后迁移厨房和客服。
- [x] 调整厨房三列、家务周期分栏和客服列表的间距与对齐，精简重复装饰及解释文案。
- [x] 厨房做法栏迁入家庭主题，统一材料、步骤、空态与滚动边界。
- [x] 检查新增/编辑/保存、模式切换、周任务完成和菜谱侧栏选择；验证空列表、长菜名与长烹饪步骤。

## Task 5：统一我的仓库，先档案后关系工作区

**Files:** `src/app/(main)/body/**`、`mind/**`、`work/**`、`relation/**`；`src/components/body/*.tsx`、`work/work-credentials-panel.tsx`、`logs/{mind,work,relation}-log-rail.tsx`、`src/components/relation/*.tsx` 和 `persona-panel.module.css`；相关 vital/relation 样式。

**Interfaces:** 使用 Task 2 的 personal 主题；业务数据 props、表单 action、关系工作台导航和 AI 请求接口保持兼容。

- [x] 先统一心态与工作档案，建立档案卡/编辑表单/证件/日志的样板，验证右侧栏继承主题。
- [x] 身体转为同组浅色档案风格，统一指标、身份、饮食、趋势与录入弹窗；保留全部指标、记录和图片操作。
- [x] 关系人物列表与人物详情统一页头、卡片、字段和操作，保留原文/分析等入口。
- [x] 逐个迁移原文、指标、AI、角色模拟工作区；保留专属分栏和长文本空间，统一工具栏、状态、筛选、聊天输入和加载反馈。
- [x] 排查 persona 全局/CSS Module 实际引用，完成迁移后再删除确认无使用者的重复规则。
- [x] 验证档案编辑保存、身体四类弹层/图片、证件操作、日志、人物切换、原文定位、分析和角色对话；覆盖长文本、空数据与加载/错误态。

## Task 6：跨组回归与规范留存

**Files:** 更新 `AGENTS.md` 的分组规范索引；新增 `docs/ui/section-ui-rules.md` 与 `docs/ui/section-ui-verification.md`。已有财商铁律与相关 skill 作为引用源，不在本次计划中自动修改用户全局 skill。

**Interfaces:** 三组规范包含 token、组件使用方式、页面样板、局部例外和禁止项，后续新增模块据此选用。

- [x] 在 1440/1280/768/375px 核对三个分组及主要弹层；检查键盘与减少动态设置。
- [x] 按设计验收清单对比前后截图，特别检查看板、仓库未被影响，Portal、侧栏和切页不串主题。
- [x] 运行 `npx tsc --noEmit`、受影响文件 ESLint、现有相关测试、`npm run build`、`git diff --check`；区分已有失败与新增失败。不为纯样式类名顺序新增测试。
- [x] 汇总迁移覆盖表、截图、验证结果及尚存问题。建议按“基础组件→玩转→家庭→我的仓库”形成可独立评审的变更批次，提交/推送按后续指令执行。

## 实施顺序与完成条件

基线 → 主题基础 → 玩转 → 家庭 → 我的仓库 → 跨组验收。玩转先完成，验证财商规则能稳定复用于同组；复杂的关系工作区放在最后，使用已经稳定的组件。

实施完成：范围内页面、表单、浮层和辅助栏已迁移并完成无写入回归。开发模式UI与生产构建通过；生产服务运行受既有Prisma连接生命周期问题影响，详见 docs/ui/section-ui-verification.md。本次未执行Git提交或推送。
