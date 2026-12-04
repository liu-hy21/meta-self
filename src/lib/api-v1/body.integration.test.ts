import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import bcrypt from "bcryptjs";
import { prisma } from "@/lib/db";
import { POST as login } from "@/app/api/v1/auth/login/route";

test("body records keep the original calendar day and deduplicate offline retries per account", {
  skip: process.env.METASELF_RUN_DB_TESTS !== "1",
}, async () => {
  const { GET: recent } = await import("@/app/api/v1/body/recent/route");
  const { POST: record } = await import("@/app/api/v1/body/records/route");
  const { listRecentBodyMeasures } = await import("@/lib/body-measure-store");
  const password = "body-offline-test";
  const passwordHash = await bcrypt.hash(password, 10);
  const first = await prisma.user.create({ data: { email: `${randomUUID()}@example.com`, passwordHash } });
  const second = await prisma.user.create({ data: { email: `${randomUUID()}@example.com`, passwordHash } });
  const base = "http://localhost/api/v1";

  function request(path: string, payload?: unknown, token?: string) {
    const headers = new Headers({ "Content-Type": "application/json" });
    if (token) headers.set("Authorization", `Bearer ${token}`);
    return new Request(base + path, payload ? { method: "POST", headers, body: JSON.stringify(payload) } : { headers });
  }

  async function signIn(email: string) {
    const response = await login(request("/auth/login", { email, password }));
    assert.equal(response.status, 200);
    return (await response.json()).data.accessToken as string;
  }

  try {
    const [token, otherToken] = await Promise.all([signIn(first.email), signIn(second.email)]);
    const payload = { clientOperationId: randomUUID(), weightKg: 68.4, recordedAt: "2026-11-27T17:23:13.123Z" };
    assert.equal((await recent(request("/body/recent"))).status, 401);
    assert.equal((await record(request("/body/records", payload))).status, 401);
    assert.equal((await record(request("/body/records", { ...payload, weightKg: 0 }, token))).status, 400);

    const writes = await Promise.all(Array.from({ length: 2 }, () => record(request("/body/records", payload, token))));
    assert.deepEqual(writes.map(({ status }) => status), [200, 200]);
    const [{ data: saved }, { data: replay }] = await Promise.all(writes.map((response) => response.json()));
    assert.equal(saved.id, replay.id);
    assert.equal(saved.logDate, "2026-11-28T00:00:00.000Z");
    assert.equal(saved.weightKg, 68.4);
    const conflict = await record(request("/body/records", { ...payload, weightKg: 69 }, token));
    assert.equal(conflict.status, 409);
    assert.equal((await conflict.json()).error.code, "OPERATION_CONFLICT");

    const other = await record(request("/body/records", { ...payload, weightKg: 70 }, otherToken));
    assert.equal(other.status, 200);
    assert.notEqual((await other.json()).data.id, saved.id);
    const result = await recent(request("/body/recent", undefined, token));
    assert.deepEqual((await result.json()).data.map(({ id }: { id: string }) => id), [saved.id]);
    assert.deepEqual((await listRecentBodyMeasures(first.id)).map(({ weightKg }) => weightKg), [68.4]);
  } finally {
    await prisma.user.deleteMany({ where: { id: { in: [first.id, second.id] } } });
    await prisma.$disconnect();
  }
});

test("body workspace is account scoped and shares its writes with the desktop", {
  skip: process.env.METASELF_RUN_DB_TESTS !== "1",
}, async () => {
  const workspace = await import("@/app/api/v1/body/workspace/route");
  const report = await import("@/app/api/v1/body/exams/route");
  const image = await import("@/app/api/v1/body/exam-images/[id]/route");
  const { bodyExamImageFile } = await import("@/lib/body-exam-image");
  const { unlink } = await import("node:fs/promises");
  const password = "body-workspace-test";
  const passwordHash = await bcrypt.hash(password, 10);
  const first = await prisma.user.create({ data: { email: `${randomUUID()}@example.com`, passwordHash } });
  const second = await prisma.user.create({ data: { email: `${randomUUID()}@example.com`, passwordHash } });
  const base = "http://localhost/api/v1";
  const options = (token: string, method = "GET", payload?: unknown) => ({
    method, headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
    ...(payload !== undefined ? { body: JSON.stringify(payload) } : {}),
  });
  async function signIn(email: string) {
    const response = await login(new Request(base + "/auth/login", options("", "POST", { email, password })));
    assert.equal(response.status, 200);
    return (await response.json()).data.accessToken as string;
  }

  try {
    const [token, otherToken] = await Promise.all([signIn(first.email), signIn(second.email)]);
    const url = base + "/body/workspace";
    assert.equal((await workspace.GET(new Request(url))).status, 401);
    const change = (payload: unknown) => workspace.POST(new Request(url, options(token, "POST", payload)));
    assert.equal((await change({ kind: "identity", heightCm: 170, birthDate: "2026-02-30" })).status, 400);
    assert.equal((await change({ kind: "identity", heightCm: 170, birthDate: "1999-06-08" })).status, 200);
    assert.equal((await change({ kind: "diet", proteinFoods: "鸡蛋" })).status, 200);
    assert.equal((await change({ kind: "sleep", sleepStart: "23:00", wakeTime: "07:30" })).status, 200);
    assert.equal((await change({ kind: "medical", department: "眼科" })).status, 200);
    assert.equal((await change({ kind: "measurement", chestCm: 88, bodyFatPct: 22 })).status, 200);
    assert.equal((await change({ kind: "measurement" })).status, 400);

    const pic = Buffer.from("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jXioAAAAASUVORK5CYII=", "base64");
    const form = new FormData();
    form.set("logDate", "2026-11-05");
    form.append("images", new File([pic], "one.png", { type: "image/png" }));
    form.append("images", new File([pic], "two.png", { type: "image/png" }));
    const uploaded = await report.POST(new Request(base + "/body/exams", {
      method: "POST", headers: { Authorization: `Bearer ${token}` }, body: form,
    }));
    assert.equal(uploaded.status, 200);
    const { data: exam } = await uploaded.json();
    assert.deepEqual(exam.images.map((item: { originalName: string }) => item.originalName), ["one.png", "two.png"]);
    const id = exam.images[0].id as string;
    const context = { params: Promise.resolve({ id }) };
    const imageURL = base + "/body/exam-images/" + id;
    assert.equal((await image.GET(new Request(imageURL, options(otherToken)), context)).status, 404);
    const original = await image.GET(new Request(imageURL, options(token)), context);
    assert.equal(original.headers.get("Content-Type"), "image/png");
    assert.deepEqual(Buffer.from(await original.arrayBuffer()), pic);

    const { data } = await (await workspace.GET(new Request(url, options(token)))).json();
    assert.equal(data.identity.birthDate, "1999-06-08");
    assert.equal(data.diet.proteinFoods, "鸡蛋");
    assert.equal(data.sleep[0].durationHours, 8.5);
    assert.equal(data.medical[0].department, "眼科");
    assert.equal(data.measures[0].chestCm, 88);
    assert.equal(data.exams[0].logDate, "2026-11-05");
    const { data: isolated } = await (await workspace.GET(new Request(url, options(otherToken)))).json();
    assert.equal(isolated.identity, null);
    assert.deepEqual(isolated.exams, []);
  } finally {
    const files = await prisma.bodyExamLogImage.findMany({ where: { examLog: { userId: first.id } } });
    await Promise.allSettled(files.flatMap(({ storedName }) => {
      const filename = bodyExamImageFile(storedName);
      return filename ? [unlink(filename)] : [];
    }));
    await prisma.user.deleteMany({ where: { id: { in: [first.id, second.id] } } });
    await prisma.$disconnect();
  }
});
