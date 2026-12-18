import assert from "node:assert/strict";
import { createHash, randomUUID } from "node:crypto";
import { test } from "node:test";
import { prisma } from "@/lib/db";
import { createSessionToken, hashSessionToken } from "@/lib/session-token";

test("idea images preserve original bytes and sync retries are scoped to the owner", {
  skip: process.env.METASELF_RUN_DB_TESTS !== "1",
}, async () => {
  const { GET: list, HEAD: support } = await import("@/app/api/v1/personal/ideas/route");
  const { GET: image, PUT: save } = await import("@/app/api/v1/personal/ideas/[id]/route");
  const ids: string[] = [];
  try {
    const tokens: string[] = [];
    for (let index = 0; index < 2; index++) {
      const account = await prisma.user.create({ data: { email: randomUUID() + "@example.test", passwordHash: "unused" } });
      ids.push(account.id);
      const token = createSessionToken();
      const expires = new Date(Date.now() + 60_000);
      await prisma.mobileSession.create({ data: {
        userId: account.id, accessTokenHash: hashSessionToken(token),
        refreshTokenHash: hashSessionToken(createSessionToken()), accessExpiresAt: expires, refreshExpiresAt: expires,
      } });
      tokens.push(token);
    }
    const address = "http://localhost/api/v1/personal/ideas";
    const photo = Buffer.from("iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAIAAAD8GO2jAAAAKklEQVR42mPQSvhIU8QwasGoBaMWjFowasGoBaMWDBULAMqL7ExUxSMLAAAAAElFTkSuQmCC", "base64");
    const id = randomUUID();
    const context = { params: Promise.resolve({ id }) };
    const request = (index: number, body?: FormData) => new Request(address, {
      method: body ? "PUT" : "GET", headers: { Authorization: "Bearer " + tokens[index] }, body,
    });
    const form = new FormData();
    form.set("text", "截屏记录一个想法");
    form.set("createdAt", "2026-12-06T03:50:00.123Z");
    form.set("image", new File([photo], "capture.png", { type: "image/png" }));
    assert.equal((await list(new Request(address))).status, 401);
    const capability = await support(new Request(address, {
      method: "HEAD", headers: { Authorization: "Bearer " + tokens[0] },
    }));
    assert.equal(capability.headers.get("X-MetaSelf-Ideas-Text"), "1");
    const responses = await Promise.all([save(request(0, form), context), save(request(0, form), context)]);
    assert.deepEqual(responses.map((response) => response.status), [200, 200]);
    const [first, retry] = await Promise.all(responses.map((response) => response.json()));
    assert.deepEqual(first.data, retry.data);
    assert.equal(first.data.sha256, createHash("sha256").update(photo).digest("hex"));
    assert.deepEqual((await (await list(request(0))).json()).data, [first.data]);
    assert.deepEqual((await (await list(request(1))).json()).data, []);
    const original = await image(request(0), context);
    assert.equal(original.headers.get("Content-Type"), "image/png");
    assert.deepEqual(Buffer.from(await original.arrayBuffer()), photo);
    assert.equal((await image(request(1), context)).status, 404);
    form.set("text", "冲突修改");
    assert.equal((await save(request(0, form), context)).status, 409);
    form.set("image", new File(["invalid"], "fake.png", { type: "image/png" }));
    assert.equal((await save(request(0, form), { params: Promise.resolve({ id: randomUUID() }) })).status, 400);
    const textOnly = new FormData();
    textOnly.set("text", "一句离线想法");
    textOnly.set("createdAt", "2026-12-06T03:50:00.123Z");
    const textContext = { params: Promise.resolve({ id: randomUUID() }) };
    const savedText = await save(request(0, textOnly), textContext);
    assert.equal(savedText.status, 200);
    const { data: thought } = await savedText.json();
    assert.equal(thought.mime, null);
    assert.equal(thought.sizeBytes, 0);
    assert.deepEqual((await (await save(request(0, textOnly), textContext)).json()).data, thought);
    assert.equal((await image(request(0), textContext)).status, 404);
    const compatible = request(0);
    compatible.headers.set("X-MetaSelf-Ideas-Text", "1");
    assert.equal((await (await list(compatible)).json()).data.length, 2);
    assert.deepEqual((await (await list(request(0))).json()).data, [first.data]);
    textOnly.set("text", "   ");
    assert.equal((await save(request(0, textOnly), { params: Promise.resolve({ id: randomUUID() }) })).status, 400);
  } finally {
    await prisma.user.deleteMany({ where: { id: { in: ids } } });
    await prisma.$disconnect();
  }
});
