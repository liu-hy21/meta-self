import assert from "node:assert/strict";
import { pathToFileURL } from "node:url";
const { chromium } = await import(process.env.SECTION_UI_PLAYWRIGHT ? pathToFileURL(process.env.SECTION_UI_PLAYWRIGHT).href : "playwright");
const browser = await chromium.launch({ channel: "msedge", headless: true });
const page = await browser.newPage({ viewport: { width: 1440, height: 1000 } });
const base = process.env.SECTION_UI_URL ?? "http://localhost:3001";
const failures = [];
async function check(name, action) { try { await action(); console.log(`passed: ${name}`); } catch (error) { failures.push(`${name}: ${error.message}`); console.log(`FAILED: ${name}`); } }
try {
  for (const height of [667, 568]) await check(`short video ${height}`, async () => {
    await page.setViewportSize({ width: 375, height });
    await page.goto(base + "/library/video", { waitUntil: "networkidle" });
    const rect = await page.locator(".section-video-list > ul").boundingBox();
    assert.ok(rect.height >= 120, `list height ${rect.height}`);
    const upload = page.getByRole("button", { name: "上传", exact: true });
    await page.getByRole("button", { name: "上传视频", exact: true }).click();
    await upload.scrollIntoViewIfNeeded();
    assert.ok(await upload.isVisible());
  });
  await check("dropdown tab sequence", async () => {
    await page.setViewportSize({ width: 1440, height: 1000 });
    await page.goto(base + "/library/video", { waitUntil: "networkidle" });
    const dropdown = page.getByRole("button", { name: "视频分类", exact: true });
    await dropdown.click(); await page.keyboard.press("Tab");
    assert.equal(await page.evaluate(() => document.activeElement?.textContent), "上传");
    await dropdown.click(); await page.keyboard.press("Shift+Tab");
    assert.equal(await page.evaluate(() => document.activeElement?.id), "title");
  });
  await check("navigation focus and escape", async () => {
    await page.setViewportSize({ width: 375, height: 667 });
    await page.goto(base + "/library/video", { waitUntil: "networkidle" });
    const trigger = page.getByRole("button", { name: "打开导航", exact: true });
    await trigger.click();
    assert.ok(await page.locator(".section-navigation").evaluate((el) => el.contains(document.activeElement)));
    assert.equal(await page.locator("[data-main-scroll]").evaluate((el) => el.closest("[inert]") != null), true);
    await page.keyboard.press("Escape");
    assert.equal(await trigger.getAttribute("aria-expanded"), "false");
    assert.ok(await trigger.evaluate((el) => el === document.activeElement));
  });
  await check("log drawer escape", async () => {
    await page.setViewportSize({ width: 768, height: 900 });
    await page.goto(base + "/work/profile", { waitUntil: "networkidle" });
    const trigger = page.getByRole("button", { name: "工作日志", exact: true });
    await trigger.click(); await page.keyboard.press("Escape");
    assert.equal(await trigger.getAttribute("aria-expanded"), "false");
    assert.ok(await trigger.evaluate((el) => el === document.activeElement));
  });
  await check("personal portal font", async () => {
    await page.setViewportSize({ width: 1440, height: 1000 });
    await page.goto(base + "/relation/profile", { waitUntil: "networkidle" });
    const href = await page.locator('a[href^="/relation/people/"]').first().getAttribute("href");
    await page.goto(base + href.replace("/people/", "/chat/"), { waitUntil: "networkidle" });
    const trigger = page.getByRole("button", { name: "发送者", exact: true });
    const font = await trigger.evaluate((el) => getComputedStyle(el).fontFamily);
    await trigger.click();
    assert.equal(await page.getByRole("option").first().evaluate((el) => getComputedStyle(el).fontFamily), font);
  });
} finally { await browser.close(); }
assert.deepEqual(failures, []);
