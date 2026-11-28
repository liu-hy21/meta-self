import assert from "node:assert/strict";
import { mkdir, unlink } from "node:fs/promises";
import path from "node:path";
import { pathToFileURL } from "node:url";
import { PrismaClient } from "@prisma/client";
import sharp from "sharp";

const { chromium } = await import(process.env.SECTION_UI_PLAYWRIGHT ? pathToFileURL(process.env.SECTION_UI_PLAYWRIGHT).href : "playwright");
const db = new PrismaClient();
const user = await db.user.findUniqueOrThrow({ where: { email: "owner@metaself.local" } });
const person = await db.relationPerson.create({ data: { userId: user.id, name: "照片墙验证" } });
const output = path.resolve(".superpowers/sdd/relation-photos");
await mkdir(output, { recursive: true });
const browser = await chromium.launch({ channel: "msedge", headless: true });
const page = await browser.newPage({ viewport: { width: 1440, height: 1000 }, reducedMotion: "reduce" });
const errors = [];
page.on("pageerror", (error) => errors.push(error.message));
const url = `${process.env.SECTION_UI_URL || "http://localhost:3000"}/relation/photos/${person.id}`;
try {
  assert.equal((await page.goto(url))?.status(), 200);
  assert.equal(await page.locator('.relation-photo-album').evaluate((el) => getComputedStyle(el).padding), '24px');
  await page.screenshot({ path: path.join(output, "empty.png") });
  const tabs = await page.getByRole("navigation", { name: "照片墙验证 工作台" }).getByRole("link").allTextContents();
  assert.match(tabs[1], /照片墙/);
  assert.match(tabs[2], /原文查看/);
  await page.getByRole("button", { name: "＋ 上传照片" }).click();
  const image = await sharp({ create: { width: 900, height: 1100, channels: 3, background: "#cba4a3" } }).png().toBuffer();
  await page.getByLabel("选择照片").setInputFiles([{ name: "test-one.png", mimeType: "image/png", buffer: image }, { name: "test-two.png", mimeType: "image/png", buffer: image }]);
  await page.getByLabel("留下这一刻").fill("测试留言");
  await page.getByRole("button", { name: "保存照片", exact: true }).click();
  await page.getByText("2 张珍藏", { exact: true }).waitFor();
  await page.reload();
  await page.getByText("2 张珍藏", { exact: true }).waitFor();
  await page.screenshot({ path: path.join(output, "filled.png") });
  await page.getByRole("button", { name: /^放大照片 1(?:：|$)/ }).click();
  await page.getByRole("dialog").waitFor();
  await page.getByRole("button", { name: "下一张照片" }).click();
  await page.keyboard.press("Escape");
  assert.equal(await page.getByRole("dialog").count(), 0);
  for (const width of [768, 390]) {
    await page.setViewportSize({ width, height: 900 });
    await page.locator('[data-main-scroll]').evaluate((el) => { el.scrollTop = 0; });
    const geometry = await page.locator("[data-main-scroll]").evaluate((el) => ({ width: el.clientWidth, scroll: el.scrollWidth }));
    assert.ok(geometry.scroll <= geometry.width + 1, JSON.stringify(geometry));
    await page.screenshot({ path: path.join(output, `filled-${width}.png`) });
  }
  const invalid = await page.request.post(`${new URL(url).origin}/api/relation/photos/${person.id}`, { multipart: { file: { name: "bad.png", mimeType: "image/png", buffer: Buffer.from("not an image") } } });
  assert.equal(invalid.status(), 400);
  await page.getByRole("button", { name: /^放大照片 1(?:：|$)/ }).click();
  await page.getByRole("button", { name: "删除照片", exact: true }).click();
  await page.getByRole("button", { name: "确认删除", exact: true }).click();
  await page.getByText("1 张珍藏", { exact: true }).waitFor();
  assert.equal(await db.relationPhoto.count({ where: { personId: person.id } }), 1);
  assert.deepEqual(errors, []);
  console.log("PASS: navigation, upload, persistence, image viewer, responsive layout, invalid upload rejection, deletion");
} finally {
  await browser.close();
  const photos = await db.relationPhoto.findMany({ where: { personId: person.id } });
  for (const photo of photos) await unlink(path.resolve("storage/relation-photos", photo.storedName)).catch(() => undefined);
  await db.relationPerson.delete({ where: { id: person.id } });
  await db.$disconnect();
}
