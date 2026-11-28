# 财商黄金指标展示优化 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 将财商【指标】中的黄金五个指标在桌面端单行展示，并以无小数、无“约”的形式显示。

**Architecture:** 只修改黄金指标展示组件的布局与格式化逻辑。保留现有数据源、字段和买入计划组件，桌面端使用五列网格，窄屏继续响应式换行。

**Tech Stack:** Next.js 16、React 19、TypeScript、Tailwind CSS。

---

### Task 1: 调整黄金指标展示

**Files:**
- Modify: `src/components/finance/finance-asset-metrics-dashboard.tsx`

- [x] **Step 1: 更新网格和数值格式**

将黄金指标网格从四列改为桌面端五列；平均价格作为第五个普通网格项；所有指标值使用 `Math.round` 显示整数，并移除 `approximate` 对“约”的拼接。

- [x] **Step 2: 运行类型检查与黄金指标测试**

运行：`npm test -- --runInBand`（若项目未提供 `test` 脚本，则改运行 `npm run lint` 与 `npx tsc --noEmit`）。

预期：黄金指标数据测试通过，TypeScript 和 ESLint 无新增错误。

- [x] **Step 3: 验证页面返回正常**

运行：`curl.exe -I --max-time 10 http://localhost:3000/finance/profile`。

预期：返回 `HTTP/1.1 200 OK`。
