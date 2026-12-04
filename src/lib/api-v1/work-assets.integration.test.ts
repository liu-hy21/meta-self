import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { unlink } from "node:fs/promises";
import { test } from "node:test";
import { prisma } from "@/lib/db";
import { createSessionToken, hashSessionToken } from "@/lib/session-token";
import { workAssetPath } from "@/lib/work-asset-store";

test("work assets retain originals, isolate accounts, and handle upload retries", {
  skip: process.env.METASELF_RUN_DB_TESTS !== "1",
}, async () => {
  const { GET: list, POST: upload } = await import("@/app/api/v1/work/assets/route");
  const { GET: download } = await import("@/app/api/v1/work/assets/[id]/route");
  const users = await Promise.all(Array.from({ length: 2 }, () =>
    prisma.user.create({ data: { email: `${randomUUID()}@example.com`, passwordHash: "disabled" } })));
  try {
    const tokens = await Promise.all(users.map(async ({ id }) => {
      const token = createSessionToken();
      await prisma.mobileSession.create({ data: {
        userId: id, accessTokenHash: hashSessionToken(token),
        refreshTokenHash: hashSessionToken(createSessionToken()),
        accessExpiresAt: new Date(Date.now() + 60_000),
        refreshExpiresAt: new Date(Date.now() + 60_000),
      } });
      return token;
    }));
    const endpoint = "http://localhost/api/v1/work/assets";
    const bearer = (index: number) => ({ Authorization: `Bearer ${tokens[index]}` });
    const post = (name: string, body: Uint8Array<ArrayBuffer>, operationId = randomUUID(), size = body.length) =>
      new Request(endpoint, {
        method: "POST", body, headers: {
          ...bearer(0), "Content-Type": "application/octet-stream", "Content-Length": String(size),
          "X-Work-Asset-Filename": encodeURIComponent(name),
          "X-Work-Asset-Operation": operationId,
        },
      });

    assert.equal((await list(new Request(endpoint))).status, 401);
    const samples = [
      ["方案.docx", "PK\x03\x04word bytes"], ["报告.pdf", "%PDF-1.7"],
      ["网页.html", "<article>文件原文</article>"], ["项目.zip", "PK\x03\x04archive bytes"],
      ["辅助资源.bin", "\x00opaque\x01"],
    ];
    for (const [name, content] of samples) {
      const bytes = new TextEncoder().encode(content);
      const operation = randomUUID();
      const response = await upload(post(name, bytes, operation));
      assert.equal(response.status, 200);
      const { data: item } = await response.json();
      assert.equal(item.originalName, name);
      assert.equal(item.sizeBytes, bytes.length);
      assert.match(item.sha256, /^[a-f0-9]{64}$/);
      assert.equal("storedName" in item, false);
      const repeated = await upload(post(name, bytes, operation));
      assert.equal((await repeated.json()).data.id, item.id);

      const context = { params: Promise.resolve({ id: item.id }) };
      assert.equal((await download(new Request(`${endpoint}/${item.id}`, { headers: bearer(1) }), context)).status, 404);
      const file = await download(new Request(`${endpoint}/${item.id}`, { headers: bearer(0) }), context);
      assert.equal(file.headers.get("Content-Type"), "application/octet-stream");
      assert.equal(file.headers.get("Cache-Control"), "no-store");
      assert.equal(file.headers.get("Content-Disposition"), `attachment; filename*=UTF-8''${encodeURIComponent(name)}`);
      assert.deepEqual(new Uint8Array(await file.arrayBuffer()), bytes);
      assert.equal((await upload(post(name, new Uint8Array([42]), operation))).status, 409);
    }
    assert.equal((await upload(post("empty.pdf", new Uint8Array()))).status, 400);
    assert.equal((await upload(post("oversized.zip", new Uint8Array([1]), randomUUID(), 51 * 1024 * 1024))).status, 400);
    assert.equal((await upload(post("invalid.pdf", new Uint8Array([1]), randomUUID(), 2))).status, 400);
    const own = await list(new Request(endpoint, { headers: bearer(0) }));
    assert.equal((await own.json()).data.length, samples.length);
    const other = await list(new Request(endpoint, { headers: bearer(1) }));
    assert.deepEqual((await other.json()).data, []);
  } finally {
    const ids = users.map(({ id }) => id);
    const rows = await prisma.workAsset.findMany({ where: { userId: { in: ids } }, select: { storedName: true } });
    await Promise.allSettled(rows.flatMap(({ storedName }) => {
      const file = workAssetPath(storedName);
      return file ? [unlink(file)] : [];
    }));
    await prisma.user.deleteMany({ where: { id: { in: ids } } });
    await prisma.$disconnect();
  }
});
