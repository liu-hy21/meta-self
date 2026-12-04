import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import bcrypt from "bcryptjs";
import { emptyAnnualPlan } from "@/lib/annual-plan";
import { saveAnnualPlanForUser } from "@/lib/annual-plan-service";
import { prisma } from "@/lib/db";

const webUrl = process.env.METASELF_WEB_TEST_URL;

test("web sessions protect pages and legacy routes, isolate accounts, and revoke only the browser session", {
  skip: process.env.METASELF_RUN_DB_TESTS !== "1" || !webUrl,
}, async () => {
  const origin = new URL(webUrl!).origin;
  const password = "web-session-test-passphrase";
  const passwordHash = await bcrypt.hash(password, 10);
  const owner = await prisma.user.create({
    data: { email: `web-test-${randomUUID()}@example.com`, passwordHash },
  });
  const second = await prisma.user.create({
    data: { email: `web-test-${randomUUID()}@example.com`, passwordHash },
  });

  function request(path: string, init?: RequestInit) {
    return fetch(new URL(path, origin), { redirect: "manual", signal: AbortSignal.timeout(30_000), ...init });
  }

  async function submitForm(path: string, html: string, fields: Record<string, string>, cookie?: string) {
    const action = html.match(/name="(\$ACTION_ID_[a-z\d]+)"/i)?.[1];
    assert.ok(action, `Expected a server action form on ${path}`);
    const form = new FormData();
    form.set(action, "");
    for (const [key, value] of Object.entries(fields)) form.set(key, value);
    return request(path, { method: "POST", body: form, headers: cookie ? { Origin: origin, Cookie: cookie } : { Origin: origin } });
  }

  function sessionCookie(response: Response) {
    const header = response.headers.getSetCookie().find((value) => /^(?:__Host-)?metaself-session=/.test(value));
    assert.ok(header, "Expected the session cookie");
    return header;
  }

  try {
    const content = emptyAnnualPlan();
    content[0].name = `Only visible to the first test account ${randomUUID()}`;
    await saveAnnualPlanForUser(owner.id, { version: 0, content });
    const protectedPage = await request("/");
    assert.equal(protectedPage.status, 307);
    assert.equal(protectedPage.headers.get("location"), "/login");
    assert.ok(!(await protectedPage.text()).includes(content[0].name));

    const protectedRoutes = [
      { path: "/api/context-export", method: "GET" },
      { path: "/api/body/exam-images/missing", method: "GET" },
      { path: "/api/work/credentials/missing", method: "GET" },
      { path: "/api/library/videos/missing", method: "GET" },
      { path: "/api/library/videos/missing", method: "POST" },
      { path: "/api/library/videos", method: "POST" },
      { path: "/api/relation/photo/missing", method: "GET" },
      { path: "/api/relation/photo/missing", method: "DELETE" },
      { path: "/api/relation/photos/missing", method: "POST" },
      { path: "/api/finance/large-expenses/chat", method: "POST" },
    ];
    const blocked = await Promise.all(protectedRoutes.map(({ path, method }) => request(path, { method })));
    assert.deepEqual(blocked.map(({ status }) => status), protectedRoutes.map(() => 401));

    const login = await request("/login");
    assert.equal(login.status, 200);
    const loginHtml = await login.text();
    const rejected = await submitForm("/login", loginHtml, { email: owner.email, password: "wrong" });
    assert.equal(rejected.status, 303);
    assert.equal(rejected.headers.get("location"), "/login?error=credentials");
    assert.deepEqual(rejected.headers.getSetCookie(), []);

    const signedIn = await submitForm("/login", loginHtml, { email: owner.email, password });
    assert.equal(signedIn.status, 303);
    assert.equal(signedIn.headers.get("location"), "/");
    const header = sessionCookie(signedIn);
    assert.match(header, /HttpOnly/i);
    assert.match(header, /SameSite=Lax/i);
    assert.match(header, /Path=\//i);
    if (process.env.METASELF_WEB_TEST_SECURE_COOKIE === "1" || header.startsWith("__Host-")) {
      assert.match(header, /^__Host-metaself-session=/);
      assert.match(header, /; Secure/i);
      assert.doesNotMatch(header, /; Domain=/i);
    }
    const cookie = header.split(";")[0];

    const home = await request("/", { headers: { Cookie: cookie } });
    assert.equal(home.status, 200);
    const html = await home.text();
    assert.ok(html.includes(content[0].name));
    const exportFile = await request("/api/context-export", { headers: { Cookie: cookie } });
    assert.equal(exportFile.status, 200);
    assert.match(exportFile.headers.get("cache-control") ?? "", /no-store/);
    assert.equal((await request("/api/v1/me", { headers: { Cookie: cookie } })).status, 401);
    const blockedOrigin = await request("/api/relation/photo/missing", {
      method: "DELETE",
      headers: { Cookie: cookie, "Sec-Fetch-Site": "same-site" },
    });
    assert.equal(blockedOrigin.status, 403);

    const otherLogin = await submitForm("/login", loginHtml, { email: second.email, password });
    const otherCookie = sessionCookie(otherLogin).split(";")[0];
    const other = await request("/", { headers: { Cookie: otherCookie } });
    assert.equal(other.status, 200);
    assert.ok(!(await other.text()).includes(content[0].name));

    const mobile = await request("/api/v1/auth/login", {
      method: "POST",
      body: JSON.stringify({ email: owner.email, password }),
      headers: { "Content-Type": "application/json" },
    });
    assert.equal(mobile.status, 200);
    const { data: { accessToken } } = await mobile.json();
    const authorization = { Authorization: `Bearer ${accessToken}` };
    assert.equal((await request("/api/context-export", { headers: authorization })).status, 401);

    const signedOut = await submitForm("/", html, {}, cookie);
    assert.equal(signedOut.status, 303);
    assert.equal(signedOut.headers.get("location"), "/login");
    assert.match(sessionCookie(signedOut), /Max-Age=0/i);
    assert.equal((await request("/api/context-export", { headers: { Cookie: cookie } })).status, 401);
    const mobileProfile = await request("/api/v1/me", { headers: authorization });
    assert.equal(mobileProfile.status, 200);
    assert.equal((await mobileProfile.json()).data.id, owner.id);

    await prisma.webSession.updateMany({ where: { userId: second.id }, data: { expiresAt: new Date(0) } });
    assert.equal((await request("/api/context-export", { headers: { Cookie: otherCookie } })).status, 401);
  } finally {
    await prisma.user.deleteMany({ where: { id: { in: [owner.id, second.id] } } });
    await prisma.$disconnect();
  }
});
