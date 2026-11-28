# 懒人世界 Implementation Plan

> **For agentic workers:** Use superpowers:executing-plans to implement task-by-task.

**Goal:** 完成套餐阅读、方案编辑和持久化补货闭环。
**Architecture:** FamilyLazyPlan 关联 KitchenDish，非做饭方案保存自身内容；FamilyShoppingItem 以用户和规范名称唯一约束保证去重。服务端操作校验归属，客户端仅在成功后更新。
**Tech Stack:** Next.js 16, React 19, Prisma 6, MySQL, shared Section UI.
**Spec:** docs/superpowers/specs/2026-11-22-family-lazy-world-design.md

## Global Constraints
- 延续家庭主题，24px 间距，16px模块标题；无装饰说明。
- 初次仅预置 A 套餐，不覆盖编辑；周期家务留待后续。
- 当前分支保留既有修改，在原工作区实现，用户已要求自主连续执行。

## Review Focus
- 并发初始化不能重复建立套餐。
- 同名食材重复添加、完成、撤销和再次添加。
- 厨房编辑同步，厨房删除后不能复活示例。
- 写入失败时保留表单并显示错误。
- 手机无横向溢出，键盘可完成所有操作。

### Task 1: 数据与服务端
- [x] 添加并先运行名称规范化和原材料解析测试。
- [x] 新增两个模型和增量迁移，生成 Prisma 客户端。
- [x] 实现默认套餐初始化、方案保存、补货及完成操作，校验用户归属。
- [x] 运行 `npx tsx src/lib/family-lazy.test.ts`。

### Task 2: 页面
- [x] 新增 family/lazy 页面和客户端工作台，接入 familySections。
- [x] 使用 SectionCard、SectionDropdown；行内展开完整做法，内联编辑避免弹窗负担。
- [x] 首屏无待办隐藏左栏；补货、完成和撤销均持久化。

### Task 3: 验证
- [x] TypeScript、定向 ESLint、Prisma validate。
- [x] 浏览器桌面/手机验证，实际补货闭环与厨房同步。
- [x] 独立代码审查，修复重要问题。

## 验证结果
- `npx tsx src/lib/family-lazy.test.ts` 通过名称规范化、食材拆分与去重。
- `node --env-file=.env --import tsx scripts/verify-family-lazy-store.ts` 通过并发初始化、保留编辑、删除不复活、精确名称比较及并发补货。
- `node --env-file=.env scripts/verify-family-lazy.mjs` 通过刷新持久化、补货去重、完成/撤销/焦点、再次加入、新建方案、厨房同步、保存时保护输入、失败保留草稿、1440/375px 无横向溢出。
- Prisma validate、TypeScript 和新增文件定向 ESLint 通过。两条增量迁移已应用。
- 独立审查的并发冲突、保存中输入、失效筛选、数据库比较规则和完成后焦点问题均已修复。保留既有工作区修改，未提交。

