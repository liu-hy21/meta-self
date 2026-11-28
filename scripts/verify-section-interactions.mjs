import assert from "node:assert/strict";
import { mkdir, writeFile } from "node:fs/promises";
import path from "node:path";
import { pathToFileURL } from "node:url";

const { chromium } = await import(process.env.SECTION_UI_PLAYWRIGHT ? pathToFileURL(process.env.SECTION_UI_PLAYWRIGHT).href : "playwright");
const base = process.env.SECTION_UI_URL ?? "http://localhost:3001";
const output = path.resolve(".superpowers/sdd/2026-11-16-section-ui-consistency/interactions");
await mkdir(output, { recursive: true });
const browser = await chromium.launch({ channel: "msedge", headless: true });
const page = await browser.newPage({ viewport: { width: 1440, height: 1000 }, reducedMotion: "reduce" });
const results = [];
const errors = [];
page.on("pageerror", (error) => errors.push(error.message));
async function visit(route) {
  const response = await page.goto(base + route, { waitUntil: "networkidle" });
  assert.equal(response.status(), 200, route);
}
async function capture(name) { await page.screenshot({ path: path.join(output, `${name}.png`) }); results.push(name); console.log(`passed: ${name}`); }
async function checkMenu(theme) {
  const menu = page.getByRole("listbox");
  await menu.waitFor();
  assert.equal(await menu.getAttribute("data-section-theme"), theme);
  const rect = await menu.boundingBox();
  assert.ok(rect.x >= 0 && rect.y >= 0 && rect.x + rect.width <= page.viewportSize().width + 1 && rect.y + rect.height <= page.viewportSize().height + 1);
}
try {
  await visit("/library/video");
  assert.equal(await page.getByRole("button", { name: "打开导航", exact: true }).isVisible(), false);
  const videoCategory = page.getByRole("button", { name: "视频分类", exact: true });
  await videoCategory.click();
  await checkMenu("play");
  await page.getByRole("option", { name: "实战", exact: true }).click();
  assert.equal(await page.locator('input[name="category"]').inputValue(), "实战");
  await videoCategory.press("ArrowDown");
  await page.keyboard.press("Escape");
  assert.equal(await videoCategory.getAttribute("aria-expanded"), "false");
  assert.ok(await videoCategory.evaluate((el) => el === document.activeElement));
  const editVideo = page.getByRole("link", { name: /^编辑/ }).first();
  if (await editVideo.count()) {
    await editVideo.click(); await page.waitForLoadState("networkidle");
    const editCategory = page.getByRole("button", { name: /^修改.*分类$/ });
    await editCategory.click(); await checkMenu("play"); await page.keyboard.press("Escape");
  }
  await capture("video-category-and-edit");

  await visit("/library/family/kitchen?mode=record&sw=1");
  await page.getByRole("button", { name: "使用频率", exact: true }).click();
  await checkMenu("family");
  await page.getByRole("option", { name: "低", exact: true }).click();
  assert.equal(await page.locator('input[name="usageFrequency"]').inputValue(), "LOW");
  await capture("kitchen-form");
  for (const route of ["/library/family/chores?mode=record&write=1", "/library/family/support?write=1", "/play?edit=travel", "/mind/profile?edit=emotion", "/work/profile?edit=company", "/work/profile?tab=credentials&edit=1"]) {
    await visit(route); await capture(route.replaceAll(/[/?=&]/g, "-"));
  }

  await visit("/body/profile");
  await page.getByRole("button", { name: "+ 测量", exact: true }).click();
  const dialog = page.getByRole("dialog");
  await dialog.waitFor();
  assert.equal(await dialog.evaluate((el) => getComputedStyle(el).borderRadius), "16px");
  await capture("body-modal");
  await page.keyboard.press("Escape");
  assert.equal(await dialog.count(), 0);

  await visit("/finance/profile");
  const amounts = page.locator('[aria-label="显示资产金额"]');
  if (await amounts.count()) assert.equal(await amounts.getAttribute("aria-pressed"), "false");
  const yearTrigger = page.getByRole("button", { name: "按年份筛选历史大额消费", exact: true });
  await yearTrigger.click(); await checkMenu("play");
  const year = page.getByRole("option", { name: /^\d{4}年$/ }).first();
  if (await year.count()) {
    await year.click(); await page.waitForURL(/expenseYear=\d{4}/); await page.waitForLoadState("networkidle");
    const card = page.locator("#finance-large-expenses-card");
    const medical = card.locator("button").filter({ hasText: /医疗/ });
    if (await medical.count()) assert.doesNotMatch(await medical.innerText(), /正常|超限/);
    assert.ok(await card.getByText(/正常|超限/).count() > 0);
    await capture("finance-year-status");
  } else await page.keyboard.press("Escape");
  const requests = [];
  await page.route("**/api/finance/large-expenses/chat", async (route) => {
    requests.push(route.request().postDataJSON());
    await route.fulfill({ status: 200, contentType: "application/x-ndjson", body: JSON.stringify({ type: "delta", text: "**保留**有明确用途的消费。" }) + "\n" + JSON.stringify({ type: "done", toolSteps: requests.length === 1 ? ["读取历史大额消费"] : [] }) + "\n" });
  });
  const question = page.getByRole("textbox", { name: "输入消费分析问题" });
  assert.equal(await question.isDisabled(), true);
  await page.getByRole("button", { name: "生成分析", exact: true }).click();
  await page.waitForFunction(() => !document.querySelector('#finance-expense-question')?.disabled);
  await question.fill("哪些可以减少？");
  await page.getByRole("button", { name: "发送问题", exact: true }).click();
  await page.waitForFunction(() => !document.querySelector('#finance-expense-question')?.disabled);
  assert.deepEqual(requests.map((request) => request.mode), ["initial", "followup"]);
  assert.ok(requests[1].history.some((message) => message.role === "assistant"));
  await capture("finance-chat-ui");

  await visit("/relation/profile");
  const personHref = await page.locator('a[href^="/relation/people/"]').first().getAttribute("href");
  const personId = personHref.split("/").at(-1);
  for (const route of [personHref, `/relation/chat/${personId}`, `/relation/analysis/${personId}`, `/relation/analysis/${personId}?view=ledger`, `/relation/analysis/${personId}/ai`, `/relation/persona/${personId}`]) {
    await visit(route); await capture(route.replaceAll(/[/?=&]/g, "-"));
    for (const width of [1440, 375]) {
      await page.setViewportSize({ width, height: 1000 });
      const geometry = await page.locator("[data-main-scroll]").evaluate((el) => ({ width: el.clientWidth, scrollWidth: el.scrollWidth }));
      assert.ok(geometry.scrollWidth <= geometry.width + 1, `${route} overflow at ${width}: ${JSON.stringify(geometry)}`);
    }
    await page.setViewportSize({ width: 1440, height: 1000 });
  }
  await visit("/work/profile");
  assert.equal(await page.getByRole("button", { name: "工作日志", exact: true }).isVisible(), false);
  await page.setViewportSize({ width: 768, height: 1000 });
  const railTrigger = page.getByRole("button", { name: "工作日志", exact: true });
  await railTrigger.click();
  assert.equal(await page.locator("#section-evidence").getAttribute("data-open"), "true");
  await capture("work-rail-drawer");
  await page.setViewportSize({ width: 375, height: 1000 });
  await page.getByRole("button", { name: "打开导航", exact: true }).click();
  assert.equal(await page.locator("[data-section-shell]").getAttribute("data-nav-open"), "true");
  await capture("mobile-navigation");
  await page.getByRole("button", { name: "关闭导航", exact: true }).click({ position: { x: 350, y: 80 } });
  assert.equal(await page.locator("[data-section-shell]").getAttribute("data-nav-open"), "false");
} finally {
  await writeFile(path.join(output, "results.json"), JSON.stringify({ results, errors }, null, 2));
  await browser.close();
}
assert.deepEqual(errors, [], "browser errors");
