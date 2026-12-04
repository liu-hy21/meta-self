import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { unlink } from "node:fs/promises";
import { test } from "node:test";
import { prisma } from "@/lib/db";
import { createSessionToken, hashSessionToken } from "@/lib/session-token";
import { workCredentialFile } from "@/lib/work-credential";
import { readWorkWorkspace, saveWorkProfile } from "@/lib/work-store";

test("mobile work shares profile, logs and files with the desktop and protects each account", {
  skip: process.env.METASELF_RUN_DB_TESTS !== "1",
}, async () => {
  const { GET: workspace } = await import("@/app/api/v1/work/workspace/route");
  const { PATCH: update } = await import("@/app/api/v1/work/profile/route");
  const { POST: append } = await import("@/app/api/v1/work/logs/route");
  const { POST: upload } = await import("@/app/api/v1/work/credentials/route");
  const { GET: download } = await import("@/app/api/v1/work/credentials/[id]/route");

  const accounts = await Promise.all(Array.from({ length: 2 }, () => prisma.user.create({
    data: { email: `${randomUUID()}@example.com`, passwordHash: "disabled" },
  })));
  const ids = accounts.map(({ id }) => id);
  try {
    const tokens = await Promise.all(ids.map(async (userId) => {
      const access = createSessionToken();
      await prisma.mobileSession.create({
        data: {
          userId, accessTokenHash: hashSessionToken(access), refreshTokenHash: hashSessionToken(createSessionToken()),
          accessExpiresAt: new Date(Date.now() + 60_000), refreshExpiresAt: new Date(Date.now() + 60_000),
        },
      });
      return access;
    }));
    function request(path: string, owner: 0 | 1, method = "GET", body?: object) {
      const headers = new Headers({ Authorization: `Bearer ${tokens[owner]}` });
      if (body && !(body instanceof FormData)) headers.set("Content-Type", "application/json");
      return new Request(`http://localhost/api/v1/work/${path}`, {
        method, headers, body: body instanceof FormData ? body : body && JSON.stringify(body),
      });
    }
    assert.equal((await workspace(new Request("http://localhost/api/v1/work/workspace"))).status, 401);
    await saveWorkProfile(ids[0], { companyName: "桌面公司", studyHistory: "数据库课" });
    const changed = await update(request("profile", 0, "PATCH", { companyName: " 手机公司 " }));
    assert.equal(changed.status, 200);
    assert.equal((await changed.json()).data.studyHistory, "数据库课");
    assert.equal((await readWorkWorkspace(ids[0])).profile?.companyName, "手机公司");
    assert.equal((await update(request("profile", 0, "PATCH", { userId: ids[1] }))).status, 400);
    assert.equal((await append(request("logs", 0, "POST", { occasion: " " }))).status, 400);
    assert.equal((await append(request("logs", 0, "POST", { nextChange: "梳理会议结论" }))).status, 200);

    const document = "synthetic test credential\n";
    const attachment = new FormData();
    attachment.set("name", "会议证明");
    attachment.set("file", new File([document], "会议.txt", { type: "text/plain" }));
    const saved = await upload(request("credentials", 0, "POST", attachment));
    assert.equal(saved.status, 200);
    const metadata = (await saved.json()).data;
    assert.equal(metadata.originalName, "会议.txt");
    assert.equal(metadata.mime, "text/plain");
    assert.equal(metadata.sizeBytes, Buffer.byteLength(document));
    assert.equal("storedName" in metadata, false);

    const context = { params: Promise.resolve({ id: metadata.id }) };
    assert.equal((await download(request(`credentials/${metadata.id}`, 1), context)).status, 404);
    const file = await download(request(`credentials/${metadata.id}`, 0), context);
    assert.equal(file.headers.get("Cache-Control"), "no-store");
    assert.equal(file.headers.get("Content-Disposition"), "attachment; filename*=UTF-8''%E4%BC%9A%E8%AE%AE.txt");
    assert.equal(await file.text(), document);

    const owned = (await (await workspace(request("workspace", 0))).json()).data;
    assert.equal(owned.logs[0].nextChange, "梳理会议结论");
    assert.equal(owned.credentials[0].id, metadata.id);
    assert.deepEqual((await (await workspace(request("workspace", 1))).json()).data, {
      profile: null, logs: [], credentials: [],
    });

    const photo = Buffer.from("synthetic photo attachment");
    for (const ext of ["heic", "heif"]) {
      const photoId = randomUUID();
      attachment.set("file", new File([photo], `证件.${ext}`));
      attachment.set("photoId", photoId);
      const retries = await Promise.all([0, 1].map(() => upload(request("credentials", 0, "POST", attachment))));
      for (const savedPhoto of retries) {
        assert.equal(savedPhoto.status, 200);
        const { data } = await savedPhoto.json();
        assert.equal(data.id, photoId);
        assert.equal(data.mime, `image/${ext}`);
      }
      assert.equal(await prisma.workCredential.count({ where: { id: photoId } }), 1);
      assert.equal((await upload(request("credentials", 1, "POST", attachment))).status, 409);

      attachment.set("file", new File([Buffer.alloc(photo.length)], `证件.${ext}`));
      assert.equal((await upload(request("credentials", 0, "POST", attachment))).status, 409);
      const downloadedPhoto = await download(request(`credentials/${photoId}`, 0), {
        params: Promise.resolve({ id: photoId }),
      });
      assert.equal(downloadedPhoto.headers.get("Content-Type"), `image/${ext}`);
      assert.deepEqual(Buffer.from(await downloadedPhoto.arrayBuffer()), photo);
    }

    attachment.delete("photoId");
    attachment.set("file", new File([document], "unsupported.exe"));
    assert.equal((await upload(request("credentials", 0, "POST", attachment))).status, 400);
  } finally {
    const documents = await prisma.workCredential.findMany({
      where: { userId: { in: ids } }, select: { storedName: true },
    });
    await Promise.allSettled(documents.flatMap(({ storedName }) => {
      const filename = workCredentialFile(storedName);
      return filename ? [unlink(filename)] : [];
    }));
    await prisma.user.deleteMany({ where: { id: { in: ids } } });
    await prisma.$disconnect();
  }
});
