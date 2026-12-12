import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import { prisma } from "@/lib/db";
import { createSessionToken, hashSessionToken } from "@/lib/session-token";

test("wardrobe keeps the photo and category on upload retries and isolates accounts", {
  skip: process.env.METASELF_RUN_DB_TESTS !== "1",
}, async () => {
  const { GET: list, HEAD: capability } = await import("@/app/api/v1/play/wardrobe/route");
  const { GET: image, PUT: save } = await import("@/app/api/v1/play/wardrobe/[id]/route");
  const accounts: string[] = [];
  try {
    const tokens: string[] = [];
    for (let index = 0; index < 2; index++) {
      const account = await prisma.user.create({ data: { email: randomUUID() + "@example.test", passwordHash: "unused" } });
      accounts.push(account.id);
      const token = createSessionToken();
      const expires = new Date(Date.now() + 60_000);
      await prisma.mobileSession.create({ data: {
        userId: account.id, accessTokenHash: hashSessionToken(token),
        refreshTokenHash: hashSessionToken(createSessionToken()), accessExpiresAt: expires, refreshExpiresAt: expires,
      } });
      tokens.push(token);
    }
    const address = "http://localhost/api/v1/play/wardrobe";
    const request = (owner: number, body?: FormData) => new Request(address, {
      method: body ? "PUT" : "GET", headers: { Authorization: "Bearer " + tokens[owner] }, body,
    });
    const photo = Buffer.from("iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAIAAAD8GO2jAAAAKklEQVR42mPQSvhIU8QwasGoBaMWjFowasGoBaMWDBULAMqL7ExUxSMLAAAAAElFTkSuQmCC", "base64");
    const context = { params: Promise.resolve({ id: randomUUID() }) };
    const form = new FormData();
    form.set("category", "shoes");
    form.set("name", "黑色皮靴");
    form.set("createdAt", "2026-12-09T01:00:00.123Z");
    form.set("image", new File([photo], "boots.png", { type: "image/png" }));

    assert.equal((await list(new Request(address))).status, 401);
    assert.equal((await capability(request(0))).headers.get("X-MetaSelf-Wardrobe"), "1");
    const responses = await Promise.all([save(request(0, form), context), save(request(0, form), context)]);
    assert.deepEqual(responses.map((response) => response.status), [200, 200]);
    const [first, retry] = await Promise.all(responses.map((response) => response.json()));
    assert.deepEqual(first.data, retry.data);
    assert.equal(first.data.name, "黑色皮靴");
    assert.equal(first.data.category, "shoes");
    assert.deepEqual((await (await list(request(0))).json()).data, [first.data]);
    assert.deepEqual((await (await list(request(1))).json()).data, []);
    assert.equal((await image(request(1), context)).status, 404);
    const stored = await image(request(0), context);
    assert.equal(stored.headers.get("Content-Type"), "image/png");
    assert.deepEqual(Buffer.from(await stored.arrayBuffer()), photo);
    form.set("category", "other");
    assert.equal((await save(request(0, form), context)).status, 409);
    form.set("category", "unrecognized");
    assert.equal((await save(request(0, form), context)).status, 400);
  } finally {
    await prisma.user.deleteMany({ where: { id: { in: accounts } } });
    await prisma.$disconnect();
  }
});
