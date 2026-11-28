# 财商保存时强制刷新行情 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** 保存资产时让所有带行情的资产都请求行情接口，并在失败时保留现有缓存兜底行为。

**Architecture:** 保留 `resolveFinancePrice` 的默认 30 天缓存语义，新增可选的 `forceRefresh` 参数；财商 Server Action 在处理所有市场定价资产时传入 `true`，从而只改变保存路径，不影响其他调用方。价格解析、金额换算、数据库字段和失败重定向逻辑不变。

**Tech Stack:** Next.js 16 App Router、Server Action、TypeScript、Prisma、tsx 验证脚本。

**Spec:** `docs/superpowers/specs/2026-11-21-finance-force-refresh-design.md`

## Global Constraints

- 每次保存资产时刷新所有 `isMarketPricedHolding` 资产。
- 接口失败但已有历史价格时继续使用历史价格，并保留现有提示机制。
- 没有任何可用价格时阻止保存。
- 不实现盘中实时行情，不新增客户端行情请求、第三方依赖或交易流水。

## Review Focus

- 新鲜缓存：保存路径必须仍调用供应商并采用新价格；由 Task 1 的强制刷新回归断言覆盖。
- 接口失败且有缓存：仍返回旧价格并标记兜底；由现有解析测试覆盖。
- 接口失败且无缓存：仍返回不可用；由现有解析测试覆盖。
- 普通金额资产：不能误走行情请求；由现有 `isMarketPricedHolding` 配置和表单验证覆盖。
- 开发服务器热更新：实现不依赖客户端状态，保存后的服务端刷新仍由现有 `revalidateApp` 完成；由构建和现有验证覆盖。

### Task 1: Add the failing force-refresh regression

**Files:**
- Modify: `scripts/verify-finance-market-pricing.ts`
- Test: `scripts/verify-finance-market-pricing.ts`

**Interfaces:**
- Consumes: `resolveFinancePrice` with an optional fifth `forceRefresh` boolean.
- Produces: a failing assertion proving a fresh cached quote still invokes the provider when `forceRefresh` is `true`.

- [ ] **Step 1: Extend the local function type and add one assertion block**

  Add the fifth boolean parameter to the casted function type. Use a cache fetched one day ago, increment a provider-call counter, return a new price, invoke `resolveFinancePrice(..., now, true)`, and assert one provider call plus `refreshed: true` and the new price.

- [ ] **Step 2: Run the regression to verify it fails for the expected reason**

  Run: `npx tsx scripts/verify-finance-market-pricing.ts`

  Expected: FAIL because the current resolver returns the fresh cached price without calling the provider.

### Task 2: Force refresh from the save action

**Files:**
- Modify: `src/lib/finance-prices.ts:64-96`
- Modify: `src/app/actions/data.ts:460-466`

**Interfaces:**
- Consumes: the failing regression from Task 1.
- Produces: `resolveFinancePrice(..., now?, forceRefresh = false)`; the save action passes `true` for every market-priced holding.

- [ ] **Step 1: Add the optional `forceRefresh` parameter**

  Keep the default `false` so existing callers retain 30-day caching. Change only the fresh-cache short-circuit to require `!forceRefresh`; leave successful fetch, fallback, and unavailable results unchanged.

- [ ] **Step 2: Pass `forceRefresh: true` from `upsertFinanceHoldings`**

  Pass a stable `true` fifth argument in the existing `resolveFinancePrice` call. Because the action already iterates every `isMarketPricedHolding` config, this covers all US equities and GOLD without changing ordinary amount assets.

- [ ] **Step 3: Run the regression to verify it passes**

  Run: `npx tsx scripts/verify-finance-market-pricing.ts`

  Expected: PASS and the existing fresh-cache, stale-cache, fallback, parsing, allocation, schema, and source assertions remain green.

### Task 3: Verify the whole change

**Files:**
- No additional files.

- [ ] **Step 1: Run TypeScript validation**

  Run: `npx tsc --noEmit`

  Expected: exit code 0.

- [ ] **Step 2: Run lint**

  Run: `npm.cmd run lint`

  Expected: exit code 0 with no new lint errors.

- [ ] **Step 3: Run the production build**

  Run: `npm.cmd run build`

  Expected: exit code 0; the already-running development server remains available at `http://localhost:3000`.
