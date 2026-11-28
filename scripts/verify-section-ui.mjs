import assert from "node:assert/strict";
import { mkdir, writeFile } from "node:fs/promises";
import path from "node:path";
import { pathToFileURL } from "node:url";

const modulePath = process.env.SECTION_UI_PLAYWRIGHT;
const { chromium } = await import(modulePath ? pathToFileURL(modulePath).href : "playwright");
const mode = process.argv[2] ?? "verify";
const baseUrl = process.env.SECTION_UI_URL ?? "http://localhost:3001";
const output = path.resolve(".superpowers/sdd/2026-11-16-section-ui-consistency", mode);
await mkdir(output, { recursive: true });
const browser = await chromium.launch({ channel: "msedge", headless: true });
const page = await browser.newPage({ viewport: { width: 1440, height: 1000 }, reducedMotion: "reduce" });
const routes = [
  ["/library/family/kitchen", "family"], ["/library/family/chores", "family"], ["/library/family/support", "family"],
  ["/finance/profile", "play"], ["/finance/analysis", "play"], ["/play", "play"],
  ["/library/video", "play"], ["/english/travel", "play"],
  ["/body/profile", "personal"], ["/mind/profile", "personal"], ["/work/profile", "personal"], ["/relation/profile", "personal"],
  ["/", null], ["/library/chat", null], ["/library/article", null], ["/library/corp", null],
];
const results = [];
const errors = [];
page.on("pageerror", (error) => errors.push(error.message));
try {
  for (const [route, expected] of routes) {
    const response = await page.goto(`${baseUrl}${route}`, { waitUntil: "networkidle" });
    assert.equal(response?.status(), 200, route);
    const main = page.locator("[data-main-scroll]");
    await main.waitFor();
    const theme = await page.evaluate(() => document.querySelector("[data-section-theme]")?.getAttribute("data-section-theme") ?? null);
    const geometry = await main.evaluate((el) => ({ width: el.clientWidth, scrollWidth: el.scrollWidth }));
    const name = route.replaceAll("/", "-") || "home";
    await page.screenshot({ path: path.join(output, `${name}.png`) });
    if (mode === "verify") {
      assert.equal(theme, expected, `theme: ${route}`);
      if (expected) assert.ok(geometry.scrollWidth <= geometry.width + 1, `overflow: ${route} ${JSON.stringify(geometry)}`);
    }
    results.push({ route, theme, geometry });
    console.log(`${mode}: ${route} ${theme ?? "legacy"}`);
  }
  if (mode === "verify") {
    for (const width of [1280, 768, 375]) {
      await page.setViewportSize({ width, height: 1000 });
      for (const [route, expected] of routes.filter(([, theme]) => theme)) {
        await page.goto(`${baseUrl}${route}`, { waitUntil: "networkidle" });
        const geometry = await page.locator("[data-main-scroll]").evaluate((el) => ({ width: el.clientWidth, scrollWidth: el.scrollWidth }));
        assert.ok(geometry.width > 200, `content squeezed: ${route} at ${width}`);
        assert.ok(geometry.scrollWidth <= geometry.width + 1, `overflow: ${route} at ${width} ${JSON.stringify(geometry)}`);
        await page.screenshot({ path: path.join(output, `${route.replaceAll("/", "-")}-${width}.png`) });
        results.push({ route, width, theme: expected, geometry });
      }
    }
  }
} finally {
  await writeFile(path.join(output, "results.json"), JSON.stringify({ results, errors }, null, 2));
  await browser.close();
}
assert.deepEqual(errors, [], "browser errors");
