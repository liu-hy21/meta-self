import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { unlink } from "node:fs/promises";
import { test } from "node:test";
import bcrypt from "bcryptjs";
import { prisma } from "@/lib/db";
import { photoFile } from "@/lib/relation/photo-storage";
import { POST as login } from "@/app/api/v1/auth/login/route";

test("relation photo uploads are idempotent and images and metadata stay account-scoped", {
  skip: process.env.METASELF_RUN_DB_TESTS !== "1",
}, async () => {
  const { GET: recent } = await import("@/app/api/v1/relation/recent/route");
  const { POST: upload, GET: wall } = await import("@/app/api/v1/relation/people/[personId]/photos/route");
  const { GET: download, DELETE: remove } = await import("@/app/api/v1/relation/photo/[id]/route");
  const password = "relation-photo-test";
  const passwordHash = await bcrypt.hash(password, 10);
  const owner = await prisma.user.create({ data: { email: `${randomUUID()}@example.com`, passwordHash } });
  const other = await prisma.user.create({ data: { email: `${randomUUID()}@example.com`, passwordHash } });
  const person = await prisma.relationPerson.create({ data: { userId: owner.id, name: "测试联系人" } });
  const base = "http://localhost/api/v1";
  const png = Uint8Array.from(Buffer.from("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jR2sAAAAASUVORK5CYII=", "base64"));
  const operationId = randomUUID();

  function headers(token?: string) {
    const result = new Headers();
    if (token) result.set("Authorization", `Bearer ${token}`);
    return result;
  }

  async function signIn(email: string) {
    const response = await login(new Request(base + "/auth/login", {
      method: "POST", body: JSON.stringify({ email, password }),
    }));
    assert.equal(response.status, 200);
    return (await response.json()).data.accessToken as string;
  }

  function send(token?: string, caption = "测试照片", image = png) {
    const form = new FormData();
    form.set("file", new File([image], "photo.png", { type: "image/png" }));
    form.set("caption", caption);
    form.set("clientOperationId", operationId);
    return upload(new Request(base + `/relation/people/${person.id}/photos`, {
      method: "POST", headers: headers(token), body: form,
    }), { params: Promise.resolve({ personId: person.id }) });
  }

  function imageResponse(id: string, token?: string) {
    return download(new Request(base + `/relation/photo/${id}`, { headers: headers(token) }), {
      params: Promise.resolve({ id }),
    });
  }

  try {
    const [token, otherToken] = await Promise.all([signIn(owner.email), signIn(other.email)]);
    assert.equal((await recent(new Request(base + "/relation/recent"))).status, 401);
    assert.equal((await send()).status, 401);
    assert.equal((await send(otherToken)).status, 404);
    assert.equal((await send(token, "伪装文件", Uint8Array.from([1, 2, 3]))).status, 400);

    const uploads = await Promise.all([send(token), send(token)]);
    assert.deepEqual(uploads.map(({ status }) => status), [200, 200]);
    const [{ data: photo }, { data: replay }] = await Promise.all(uploads.map((response) => response.json()));
    assert.equal(photo.id, replay.id);
    const mismatch = await send(token, "另一张照片");
    assert.equal(mismatch.status, 409);
    assert.equal((await mismatch.json()).error.code, "OPERATION_CONFLICT");
    assert.equal(await prisma.relationPhoto.count({ where: { personId: person.id } }), 1);

    const list = await recent(new Request(base + "/relation/recent", { headers: headers(token) }));
    const { data: ownerData } = await list.json();
    assert.deepEqual(ownerData.people, [{ id: person.id, name: "测试联系人" }]);
    assert.equal(ownerData.photos[0].caption, "测试照片");
    assert.equal(ownerData.photos[0].id, photo.id);
    assert.ok(!Object.hasOwn(ownerData.photos[0], "storedName"));
    const foreign = await recent(new Request(base + "/relation/recent", { headers: headers(otherToken) }));
    assert.deepEqual((await foreign.json()).data, { people: [], photos: [] });

    assert.equal((await imageResponse(photo.id)).status, 401);
    assert.equal((await imageResponse(photo.id, otherToken)).status, 404);
    const image = await imageResponse(photo.id, token);
    assert.equal(image.status, 200);
    assert.equal(image.headers.get("Content-Type"), "image/png");
    assert.equal(image.headers.get("Cache-Control"), "no-store");
    assert.deepEqual(new Uint8Array(await image.arrayBuffer()), png);
    const wallContext = { params: Promise.resolve({ personId: person.id }) };
    const wallUrl = base + `/relation/people/${person.id}/photos`;
    assert.equal((await wall(new Request(wallUrl, { headers: headers(otherToken) }), wallContext)).status, 404);
    const { data: wallPhotos } = await (await wall(new Request(wallUrl, { headers: headers(token) }), wallContext)).json();
    assert.deepEqual(wallPhotos.map(({ id }: { id: string }) => id), [photo.id]);

    const removePhoto = (access: string) => remove(new Request(base + `/relation/photo/${photo.id}`, {
      method: "DELETE", headers: headers(access),
    }), { params: Promise.resolve({ id: photo.id }) });
    assert.equal((await removePhoto(otherToken)).status, 404);
    assert.equal((await removePhoto(token)).status, 200);
    assert.equal((await imageResponse(photo.id, token)).status, 404);
  } finally {
    const created = await prisma.relationPhoto.findMany({ where: { personId: person.id }, select: { storedName: true } });
    await Promise.all(created.map(({ storedName }) => unlink(photoFile(storedName))));
    await prisma.user.deleteMany({ where: { id: { in: [owner.id, other.id] } } });
    await prisma.$disconnect();
  }
});
