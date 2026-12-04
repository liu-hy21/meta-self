import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import bcrypt from "bcryptjs";
import { prisma } from "@/lib/db";

test("mobile authentication isolates accounts and rotates, expires and revokes bearer credentials", {
  skip: process.env.METASELF_RUN_DB_TESTS !== "1",
}, async () => {
  const { POST: login } = await import("@/app/api/v1/auth/login/route");
  const { POST: refresh } = await import("@/app/api/v1/auth/refresh/route");
  const { POST: logout } = await import("@/app/api/v1/auth/logout/route");
  const { GET: me } = await import("@/app/api/v1/me/route");

  const email = `api-test-${randomUUID()}@example.com`;
  const password = "mobile-test-passphrase";
  const user = await prisma.user.create({
    data: { email, passwordHash: await bcrypt.hash(password, 10), displayName: "移动端测试" },
  });

  function post(path: string, data: unknown) {
    return new Request(`http://localhost/api/v1/auth/${path}`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(data),
    });
  }

  function getMe(token?: string) {
    return me(new Request("http://localhost/api/v1/me?userId=another-account", {
      headers: token ? { Authorization: `Bearer ${token}` } : {},
    }));
  }

  try {
    const missing = await getMe();
    assert.equal(missing.status, 401);
    assert.equal(missing.headers.get("Cache-Control"), "no-store");
    assert.equal(missing.headers.get("WWW-Authenticate"), "Bearer");
    const denied = await missing.json();
    assert.equal(denied.data, null);
    assert.equal(denied.error.code, "UNAUTHORIZED");
    assert.match(denied.meta.requestId, /^[\da-f-]{36}$/i);
    assert.ok(Number.isFinite(Date.parse(denied.meta.serverTime)));

    const malformed = await login(new Request("http://localhost/api/v1/auth/login", {
      method: "POST",
      body: "{",
    }));
    assert.equal(malformed.status, 400);
    assert.equal((await malformed.json()).error.code, "INVALID_REQUEST");
    assert.equal((await login(post("login", { email, password: "wrong" }))).status, 401);

    const signedIn = await login(post("login", { email, password }));
    assert.equal(signedIn.status, 200);
    assert.equal(signedIn.headers.get("Cache-Control"), "no-store");
    const { data: first, error } = await signedIn.json();
    assert.equal(error, null);
    assert.notEqual(first.accessToken, first.refreshToken);
    assert.equal((await getMe(first.refreshToken)).status, 401);
    assert.equal((await refresh(post("refresh", { refreshToken: first.accessToken }))).status, 401);

    const profile = await getMe(first.accessToken);
    assert.equal(profile.status, 200);
    assert.deepEqual((await profile.json()).data, {
      id: user.id,
      email,
      displayName: "移动端测试",
      timezone: "Asia/Shanghai",
    });

    const rotated = await Promise.all([
      refresh(post("refresh", { refreshToken: first.refreshToken })),
      refresh(post("refresh", { refreshToken: first.refreshToken })),
    ]);
    assert.deepEqual(rotated.map(({ status }) => status).sort(), [200, 401]);
    const { data: second } = await rotated.find((response) => response.ok)!.json();
    assert.equal((await getMe(first.accessToken)).status, 401);
    assert.equal((await getMe(second.accessToken)).status, 200);

    await prisma.mobileSession.updateMany({
      where: { userId: user.id },
      data: { accessExpiresAt: new Date(0) },
    });
    assert.equal((await getMe(second.accessToken)).status, 401);
    const renewed = await refresh(post("refresh", { refreshToken: second.refreshToken }));
    assert.equal(renewed.status, 200);
    const { data: third } = await renewed.json();
    assert.equal((await getMe(third.accessToken)).status, 200);

    assert.equal((await logout(post("logout", { refreshToken: third.refreshToken }))).status, 200);
    assert.equal((await getMe(third.accessToken)).status, 401);
    assert.equal((await refresh(post("refresh", { refreshToken: third.refreshToken }))).status, 401);

    const anotherLogin = await login(post("login", { email, password }));
    const { data: fourth } = await anotherLogin.json();
    await prisma.mobileSession.updateMany({
      where: { userId: user.id },
      data: { refreshExpiresAt: new Date(0) },
    });
    assert.equal((await refresh(post("refresh", { refreshToken: fourth.refreshToken }))).status, 401);
  } finally {
    await prisma.user.delete({ where: { id: user.id } });
    await prisma.$disconnect();
  }
});
