import assert from "node:assert/strict";
import { createHash, randomUUID } from "node:crypto";
import { unlink } from "node:fs/promises";
import path from "node:path";
import { test } from "node:test";
import { prisma } from "@/lib/db";
import { createSessionToken, hashSessionToken } from "@/lib/session-token";

test("reimbursements preserve date, material type and original bytes with account isolation", {
  skip: process.env.METASELF_RUN_DB_TESTS !== "1",
}, async () => {
  const { GET: list, POST: upload } = await import("@/app/api/v1/body/reimbursements/route");
  const { GET: image } = await import("@/app/api/v1/body/reimbursements/images/[id]/route");
  const accounts = await Promise.all([1, 2].map(() => prisma.user.create({
    data: { email: `${randomUUID()}@example.test`, passwordHash: "unused" },
  })));
  const ids = accounts.map(({ id }) => id);
  try {
    const tokens = await Promise.all(ids.map(async (userId) => {
      const token = createSessionToken();
      const expires = new Date(Date.now() + 60_000);
      await prisma.mobileSession.create({ data: {
        userId, accessTokenHash: hashSessionToken(token), refreshTokenHash: hashSessionToken(createSessionToken()),
        accessExpiresAt: expires, refreshExpiresAt: expires,
      } });
      return token;
    }));
    const address = "http://localhost/api/v1/body/reimbursements";
    const request = (account: number, body?: FormData) => new Request(address, {
      headers: { Authorization: `Bearer ${tokens[account]}` }, method: body ? "POST" : "GET", body,
    });
    const photo = Buffer.from("iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAIAAAD8GO2jAAAAKklEQVR42mPQSvhIU8QwasGoBaMWjFowasGoBaMWDBULAMqL7ExUxSMLAAAAAElFTkSuQmCC", "base64");
    const id = randomUUID();
    const form = new FormData();
    form.set("id", id);
    form.set("day", "2026-11-30");
    const kinds = ["INVOICE", "MEDICAL_RECORD", "EXPENSE_LIST"];
    for (const kind of kinds) form.append(kind, new File([photo], "fixture.png", { type: "image/png" }));

    assert.equal((await list(new Request(address))).status, 401);
    const [saved, retry] = await Promise.all([upload(request(0, form)), upload(request(0, form))]);
    assert.equal(saved.status, 200);
    assert.equal(retry.status, 200);
    const { data } = await saved.json();
    assert.deepEqual((await retry.json()).data, data);
    assert.equal(data.day, "2026-11-30");
    assert.deepEqual(data.images.map((item: { kind: string }) => item.kind), kinds);
    assert.equal(data.images[0].sha256, createHash("sha256").update(photo).digest("hex"));
    const context = { params: Promise.resolve({ id: data.images[0].id }) };
    const original = await image(request(0), context);
    assert.equal(original.headers.get("Content-Type"), "image/png");
    assert.deepEqual(Buffer.from(await original.arrayBuffer()), photo);
    assert.equal((await image(request(1), context)).status, 404);
    assert.deepEqual((await (await list(request(1))).json()).data, []);
    assert.deepEqual((await (await list(request(0))).json()).data, [data]);

    form.set("day", "2026-12-01");
    assert.equal((await upload(request(0, form))).status, 409);
    form.set("day", "2026-02-30");
    assert.equal((await upload(request(0, form))).status, 400);
  } finally {
    const stored = await prisma.bodyReimbursementImage.findMany({
      where: { reimbursement: { userId: { in: ids } } }, select: { storedName: true },
    });
    await Promise.allSettled(stored.map(({ storedName }) => unlink(path.join("storage", "body-reimbursements", storedName))));
    await prisma.user.deleteMany({ where: { id: { in: ids } } });
    await prisma.$disconnect();
  }
});
