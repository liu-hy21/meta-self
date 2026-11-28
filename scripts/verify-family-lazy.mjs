import assert from "node:assert/strict";
import { pathToFileURL } from "node:url";
import { PrismaClient } from "@prisma/client";
import { mkdir } from "node:fs/promises";

const { chromium } = await import(process.env.SECTION_UI_PLAYWRIGHT ? pathToFileURL(process.env.SECTION_UI_PLAYWRIGHT).href : "../.superpowers/browser-tools/node_modules/playwright/index.mjs");
const prisma = new PrismaClient();
const browser = await chromium.launch({ channel: "msedge", headless: true });
const page = await browser.newPage({ viewport: { width: 1440, height: 1000 } });
const errors = [];
page.on("pageerror", (error) => errors.push(error.message));
const title = `验证方案-${Date.now()}`;
const item = `验证补货-${Date.now()}`;
const output = ".superpowers/family-lazy-verification";
await mkdir(output, { recursive: true });
try {
  const response = await page.goto("http://localhost:3000/library/family/lazy", { waitUntil: "networkidle" });
  assert.equal(response.status(), 200);
  await page.getByRole("heading", { name: "懒人世界", exact: true }).waitFor();
  await page.getByText("懒人 A 套餐", { exact: true }).waitFor();
  await page.screenshot({ path: `${output}/desktop.png`, fullPage: true });
  await page.getByRole("button", { name: "＋ 补货", exact: true }).click();
  await page.getByRole("textbox", { name: "补货物品" }).fill(item);
  await page.route("**/library/family/lazy", async (route) => {
    if (route.request().method() === "POST") await new Promise((resolve) => setTimeout(resolve, 400));
    await route.continue();
  });
  await page.getByRole("button", { name: "加入", exact: true }).click();
  assert.ok(await page.getByRole("textbox", { name: "补货物品" }).isDisabled(), "shopping input freezes while saving");
  await page.getByRole("checkbox", { name: item, exact: true }).waitFor();
  await page.reload({ waitUntil: "networkidle" });
  await page.getByRole("checkbox", { name: item, exact: true }).waitFor();
  await page.getByRole("textbox", { name: "补货物品" }).fill(` ${item} `);
  await page.getByRole("button", { name: "加入", exact: true }).click();
  await page.waitForFunction(() => !document.querySelector('.lazy-add-shopping button')?.disabled);
  assert.equal(await page.getByRole("checkbox", { name: item, exact: true }).count(), 1);
  await page.getByRole("checkbox", { name: item, exact: true }).click();
  await page.waitForFunction(() => document.activeElement?.textContent === "撤销");
  await page.getByRole("button", { name: "撤销", exact: true }).click();
  await page.getByRole("checkbox", { name: item, exact: true }).waitFor();
  await page.getByRole("checkbox", { name: item, exact: true }).click();
  await page.getByRole("button", { name: "＋ 新增方案", exact: true }).click();
  await page.getByLabel("名称", { exact: true }).fill(title);
  await page.getByLabel("原材料", { exact: true }).fill(`${item}\n测试配菜 1个/次`);
  await page.getByLabel("烹饪流程", { exact: true }).fill("准备\n完成");
  await page.getByRole("button", { name: "保存方案", exact: true }).click();
  assert.ok(await page.getByLabel("名称", { exact: true }).isDisabled(), "editor freezes while saving");
  await page.locator("summary").filter({ hasText: title }).waitFor();
  await page.locator("summary").filter({ hasText: title }).click();
  await page.getByRole("button", { name: `补货 ${item}`, exact: true }).click();
  await page.getByRole("checkbox", { name: item, exact: true }).waitFor();
  const plan = await prisma.familyLazyPlan.findFirstOrThrow({ where: { name: title }, include: { dish: true } });
  assert.ok(plan.dish);
  await prisma.kitchenDish.update({ where: { id: plan.dishId }, data: { name: `${title}-厨房同步` } });
  await page.reload({ waitUntil: "networkidle" });
  await page.getByText(`${title}-厨房同步`, { exact: true }).waitFor();
  await page.getByRole("button", { name: "＋ 新增方案", exact: true }).click();
  await page.getByLabel("名称", { exact: true }).fill("失败后保留的草稿");
  await page.route("**/library/family/lazy", (route) => route.request().method() === "POST" ? route.abort() : route.continue());
  await page.getByRole("button", { name: "保存方案", exact: true }).click();
  await page.getByRole("alert").filter({ hasText: "连接失败" }).waitFor();
  assert.equal(await page.getByLabel("名称", { exact: true }).inputValue(), "失败后保留的草稿");
  await page.getByRole("button", { name: "取消", exact: true }).click();
  await page.unroute("**/library/family/lazy");
  for (const width of [1440, 375]) {
    await page.setViewportSize({ width, height: 1000 });
    const summary = page.locator("summary").filter({ hasText: "懒人 A 套餐" });
    if (!await summary.evaluate((el) => el.parentElement.open)) await summary.click();
    const geometry = await page.locator("[data-main-scroll]").evaluate((el) => ({ width: el.clientWidth, scrollWidth: el.scrollWidth }));
    assert.ok(geometry.scrollWidth <= geometry.width + 1, JSON.stringify({ width, geometry }));
    await page.screenshot({ path: `${output}/${width}.png`, fullPage: true });
  }
  assert.deepEqual(errors, []);
  console.log("PASS: persistence, deduplication, completion, undo/focus, re-add, plan creation, shared kitchen record, pending input protection, failed save retains draft, desktop/mobile overflow");
} finally {
  const plans = await prisma.familyLazyPlan.findMany({ where: { name: title } });
  await prisma.familyLazyPlan.deleteMany({ where: { name: title } });
  await prisma.kitchenDish.deleteMany({ where: { id: { in: plans.flatMap((plan) => plan.dishId ? [plan.dishId] : []) } } });
  await prisma.familyShoppingItem.deleteMany({ where: { name: item } });
  await browser.close();
  await prisma.$disconnect();
}

