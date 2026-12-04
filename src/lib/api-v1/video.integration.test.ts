import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { unlink } from "node:fs/promises";
import { test } from "node:test";

import bcrypt from "bcryptjs";
import { POST as login } from "@/app/api/v1/auth/login/route";
import { prisma } from "@/lib/db";
import { libraryVideoFile } from "@/lib/library-video";

test("mobile video library shares desktop assets and restricts access to their owner", {
  skip: process.env.METASELF_RUN_DB_TESTS !== "1",
}, async () => {
  const { GET: list, POST: upload } = await import("@/app/api/v1/library/videos/route");
  const { GET: play, PATCH: update } = await import("@/app/api/v1/library/videos/[id]/route");
  const password = "mobile-video-test-password";
  const passwordHash = await bcrypt.hash(password, 10);
  const user = await prisma.user.create({ data: { email: `${randomUUID()}@example.com`, passwordHash } });
  const other = await prisma.user.create({ data: { email: `${randomUUID()}@example.com`, passwordHash } });
  const path = "http://localhost/api/v1/library/videos";

  async function credentials(email: string) {
    const response = await login(new Request("http://localhost/api/v1/auth/login", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ email, password }),
    }));
    assert.equal(response.status, 200);
    const result = await response.json();
    return { Authorization: `Bearer ${result.data.accessToken}` };
  }

  try {
    assert.equal((await list(new Request(path))).status, 401);
    const auth = await credentials(user.email);
    const otherAuth = await credentials(other.email);
    const bytes = new Uint8Array([0, 1, 2, 3, 4]);
    const uploadRequest = (filename: string, body = bytes) => new Request(path, {
      method: "POST",
      headers: {
        ...auth,
        "Content-Type": "video/mp4",
        "X-MetaSelf-Video-Name": encodeURIComponent(filename),
        "X-MetaSelf-Video-Category": encodeURIComponent("理念"),
      },
      body,
    });

    const failed = await upload(uploadRequest("invalid.txt"));
    assert.equal(failed.status, 400);
    const created = await upload(uploadRequest("实战：素材.mp4"));
    assert.equal(created.status, 200);
    const { data: item } = await created.json();
    assert.equal(item.title, "素材");
    assert.equal(item.category, "实战");
    assert.equal(item.sizeBytes, bytes.length);
    assert.equal((await prisma.libraryVideo.findUniqueOrThrow({ where: { id: item.id } })).title, "实战：素材");

    const page = await list(new Request(`${path}?page=4`, { headers: auth }));
    assert.equal(page.status, 200);
    const { data: playlist } = await page.json();
    assert.deepEqual(playlist, { videos: [item], selected: item, page: 1, totalPages: 1, total: 1 });

    const otherList = await list(new Request(`${path}?id=${item.id}`, { headers: otherAuth }));
    assert.deepEqual((await otherList.json()).data, { videos: [], selected: null, page: 1, totalPages: 1, total: 0 });
    await prisma.libraryVideo.createMany({
      data: Array.from({ length: 10 }, (_, index) => ({
        userId: user.id,
        title: `示例 ${index}`,
        category: "理念",
        mime: "video/mp4",
        storedName: `${randomUUID()}.mp4`,
        sizeBytes: 1,
      })),
    });
    const firstPage = await list(new Request(path, { headers: auth }));
    assert.equal((await firstPage.json()).data.videos[0].id, item.id);
    const secondPage = await list(new Request(`${path}?page=2&id=${item.id}`, { headers: auth }));
    const { data: more } = await secondPage.json();
    assert.equal(more.page, 2);
    assert.equal(more.total, 11);
    assert.equal(more.videos.length, 1);
    assert.equal(more.selected.id, item.id);

    const ctx = { params: Promise.resolve({ id: item.id }) };
    const playRequest = (headers: Record<string, string>) => new Request(`${path}/${item.id}`, { headers });
    assert.equal((await play(playRequest(otherAuth), ctx)).status, 404);
    const partial = await play(playRequest({ ...auth, Range: "bytes=-2" }), ctx);
    assert.equal(partial.status, 206);
    assert.equal(partial.headers.get("content-range"), "bytes 3-4/5");
    assert.deepEqual(new Uint8Array(await partial.arrayBuffer()), bytes.slice(3));
    assert.equal((await play(playRequest({ ...auth, Range: "bytes=100-" }), ctx)).status, 416);

    const patch = (headers: Record<string, string>) => new Request(`${path}/${item.id}`, {
      method: "PATCH",
      headers: { ...headers, "Content-Type": "application/json" },
      body: JSON.stringify({ title: "更新标题", category: "稳住" }),
    });
    assert.equal((await update(patch(otherAuth), ctx)).status, 404);
    const updated = await update(patch(auth), ctx);
    assert.equal(updated.status, 200);
    assert.equal((await updated.json()).data.title, "更新标题");
    assert.equal((await prisma.libraryVideo.findUniqueOrThrow({ where: { id: item.id } })).category, "稳住");
  } finally {
    const fixtures = await prisma.libraryVideo.findMany({ where: { userId: user.id } });
    await Promise.all(fixtures.map(({ storedName }) => {
      const filename = libraryVideoFile(storedName);
      return filename ? unlink(filename).catch(() => undefined) : undefined;
    }));
    await prisma.user.deleteMany({ where: { id: { in: [user.id, other.id] } } });
    await prisma.$disconnect();
  }
});
