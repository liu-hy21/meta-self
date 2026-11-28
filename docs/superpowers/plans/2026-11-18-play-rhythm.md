# 玩商「玩的节奏」Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** 在玩商 `/play` 页面增加可持久化的「玩的节奏」Tab，并为六个固定板块提供新增与编辑能力。

**Architecture:** 保留 `/play` 作为单一路由，用 `tab=rhythm` 切换视图；「去哪玩」继续使用现有旅游与地点组件。「玩的节奏」从 Prisma 查询 `PlayRhythmEntry`，由服务端页面按固定板块分组，新增与编辑通过 Server Actions 完成并使用查询参数保留当前板块与编辑态。

**Tech Stack:** Next.js 16 App Router、React Server Components、Server Actions、Prisma 6、MySQL、TypeScript、现有 `section-*` 玩转 UI 组件。

**Spec:** `docs/superpowers/specs/2026-11-18-play-rhythm-design.md`

## Global Constraints

- 新增板块固定为：如何发朋友圈、如何做个人形象、如何聊天、如何判断人、如何推进、如何谈的长久。
- `/play` 默认显示「去哪玩」，`/play?tab=rhythm` 显示「玩的节奏」。
- 页面归属「玩转」，沿用米白背景、细边框卡片、16px 模块标题、24px 间距与 `section-button section-tab`。
- 内容字段为标题和多行正文；不增加 AI、搜索、标签、多用户协作或删除操作。
- 所有写入按当前 `userId` 校验；更新不能仅凭客户端提交的 ID 修改其他用户记录。
- 修改通用表单工具时不改变看板、仓库和其他分组的样式。

## Review Focus

- 非法板块 key：不能创建记录；用 `src/lib/play-rhythm.test.ts` 固定 allowlist 行为。
- 空标题或空正文：Server Action 应拒绝保存并保留当前表单入口；在浏览器回归中验证。
- 伪造其他记录 ID：更新 action 必须按 `id + userId` 查询，不能更新到其他记录；以代码审查和 action 定向检查覆盖。
- Tab/编辑查询参数组合：从「玩的节奏」编辑后保存仍回到 `tab=rhythm` 和原板块；浏览器回归覆盖。
- 空板块与多条记录：六个板块始终渲染，空板块显示“暂无内容”，已有条目按最近更新顺序显示；浏览器回归覆盖。

### Task 1: 建立固定板块常量与 Prisma 数据模型

**Files:**
- Create: `src/lib/play-rhythm.ts`
- Create: `src/lib/play-rhythm.test.ts`
- Modify: `prisma/schema.prisma`（`User` 关系与新模型）
- Create: `prisma/migrations/<timestamp>_play_rhythm_entries/migration.sql`（由 Prisma 生成）

**Interfaces:**
- Produces `PLAY_RHYTHM_CATEGORIES`，包含六个 `{ key: string; label: string }`。
- Produces `PlayRhythmCategory` 联合类型与 `isPlayRhythmCategory(value: string): value is PlayRhythmCategory`。
- Produces Prisma `PlayRhythmEntry`：`id`、`userId`、`category`、`title`、`content`、`createdAt`、`updatedAt`，并建立 `userId + category + updatedAt` 索引。

- [ ] **Step 1: 写固定板块测试**
  - 断言六个 label 完整且顺序固定。
  - 断言六个合法 key 通过，空字符串、未知 key 和中文 label 作为 key 不通过。
- [ ] **Step 2: 运行 `npx tsx src/lib/play-rhythm.test.ts`，确认测试先因模块不存在而失败**
- [ ] **Step 3: 创建 `src/lib/play-rhythm.ts` 并实现常量与类型守卫**
- [ ] **Step 4: 修改 Prisma schema，增加 `User.playRhythmEntries` 和 `PlayRhythmEntry` 模型**
- [ ] **Step 5: 运行 `npx prisma migrate dev --name play_rhythm_entries`，确认迁移只创建新表及其索引**
- [ ] **Step 6: 运行 `npx tsx src/lib/play-rhythm.test.ts`，确认通过**

### Task 2: 增加安全的新增与编辑 Server Actions

**Files:**
- Modify: `src/app/actions/data.ts`
- Modify: `src/app/actions/data.ts` 的 `revalidateApp()` 路径保持 `/play` 刷新覆盖

**Interfaces:**
- Produces `createPlayRhythmEntry(formData: FormData): Promise<void>`。
- Produces `updatePlayRhythmEntry(formData: FormData): Promise<void>`。
- 两个 action 均使用 `getAppUserId()`；创建校验 `category/title/content`，更新先用 `{ id, userId }` 查找记录，再只更新当前用户自己的记录。

- [ ] **Step 1: 增加 action 的输入解析和固定板块校验**
- [ ] **Step 2: 实现新增 action，保存后重定向到 `/play?tab=rhythm&rhythmCategory=<key>`**
- [ ] **Step 3: 实现编辑 action，保存后重定向到原板块；非法或不存在记录不执行更新**
- [ ] **Step 4: 用 TypeScript 检查 action 的 Prisma 类型、重定向和表单字段一致性**

### Task 3: 增加玩商 Tab 与「玩的节奏」服务端页面

**Files:**
- Create: `src/components/play/play-tabs.tsx`
- Create: `src/components/play/play-rhythm-view.tsx`
- Modify: `src/app/(main)/play/page.tsx`

**Interfaces:**
- `PlayTabs({ current: "places" | "rhythm" }): JSX.Element`，链接分别指向 `/play` 与 `/play?tab=rhythm`。
- `PlayRhythmView({ entries, editingId, addingCategory, error }): JSX.Element`，按 `PLAY_RHYTHM_CATEGORIES` 分组渲染六张卡片。

- [ ] **Step 1: 实现 Tab 组件，使用 `section-button section-tab`、`aria-current` 和稳定的当前态**
- [ ] **Step 2: 修改 `/play` 页面解析 `tab`、`rhythmEdit`、`rhythmAdd`、`rhythmError` 查询参数**
- [ ] **Step 3: `tab=rhythm` 时只查询当前用户的 `PlayRhythmEntry`，按 `updatedAt desc` 排序；默认视图继续查询现有旅游数据**
- [ ] **Step 4: 将 Tab 放在页面内容顶部，保持「去哪玩」原有两个卡片和 URL 行为不变**
- [ ] **Step 5: 运行 TypeScript 检查，确认服务端查询结果可序列化传给视图组件**

### Task 4: 实现六个板块的新增与编辑 UI

**Files:**
- Modify: `src/components/play/play-rhythm-view.tsx`
- Optional Modify: `src/styles/section-ui.css`，仅在现有 `section-*` 无法表达网格或焦点态时增加作用域选择器

**Interfaces:**
- 每张卡片由固定板块标签、`新增` 操作、条目列表组成。
- 每条记录显示标题、正文和图标式编辑按钮；新增/编辑表单使用标题输入框、正文文本域、保存与返回。

- [ ] **Step 1: 实现六卡片响应式网格，桌面两列、窄屏一列，沿用 24px 卡片内边距与 12px 内卡间距**
- [ ] **Step 2: 实现“新增”查询参数和当前板块内表单，表单 action 使用 `createPlayRhythmEntry`**
- [ ] **Step 3: 实现条目编辑图标按钮和编辑表单，表单 action 使用 `updatePlayRhythmEntry`**
- [ ] **Step 4: 实现空态、错误态、长正文换行和键盘可访问名称；不使用装饰性英文小字或 emoji 图标**
- [ ] **Step 5: 运行 `npx eslint` 定向检查新增/修改的 TypeScript 文件**

### Task 5: 验证页面、持久化和回归

**Files:**
- Test: `src/lib/play-rhythm.test.ts`
- Verify: `src/app/(main)/play/page.tsx`、`src/components/play/*`、`src/app/actions/data.ts`、`prisma/schema.prisma`

- [ ] **Step 1: 运行 `npx tsx src/lib/play-rhythm.test.ts`**
- [ ] **Step 2: 运行 `npx tsc --noEmit`**
- [ ] **Step 3: 运行 `npx eslint src/app/(main)/play/page.tsx src/components/play/play-tabs.tsx src/components/play/play-rhythm-view.tsx src/lib/play-rhythm.ts src/app/actions/data.ts`**
- [ ] **Step 4: 使用浏览器打开 `/play`，确认默认 Tab、现有旅游/地点功能和玩转主题没有回归**
- [ ] **Step 5: 点击「玩的节奏」，确认六个板块、空态和新增入口都存在**
- [ ] **Step 6: 新增一条内容，刷新页面并确认内容仍存在；编辑标题和正文，刷新并确认更新持久化**
- [ ] **Step 7: 检查移动宽度下 Tab 可横向访问、卡片变为一列，且焦点态不改变布局尺寸**
- [ ] **Step 8: 如生产构建受环境中的既有 Prisma 连接问题影响，记录具体命令和错误，不将其误判为本功能失败**
