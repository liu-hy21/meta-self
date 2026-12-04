import { cookies } from "next/headers";
import { prisma } from "@/lib/db";
import { createSessionToken, hashSessionToken, sessionTokenPattern } from "@/lib/session-token";

const secure = process.env.NODE_ENV === "production";
const cookieName = secure ? "__Host-metaself-session" : "metaself-session";
const cookieOptions = { httpOnly: true, sameSite: "lax", secure, path: "/" } as const;
const sessionLifetimeMs = 7 * 24 * 60 * 60 * 1000;

export async function startWebSession(userId: string) {
  const jar = await cookies();
  const token = createSessionToken();
  const expiresAt = new Date(Date.now() + sessionLifetimeMs);
  await prisma.webSession.create({ data: { userId, tokenHash: hashSessionToken(token), expiresAt } });
  jar.set(cookieName, token, { ...cookieOptions, expires: expiresAt });
}

export async function readWebSessionUser() {
  const token = (await cookies()).get(cookieName)?.value;
  if (!token || !sessionTokenPattern.test(token)) return null;

  const session = await prisma.webSession.findUnique({
    where: { tokenHash: hashSessionToken(token), expiresAt: { gt: new Date() } },
    select: { user: { select: { id: true, email: true } } },
  });
  return session?.user ?? null;
}

export async function endWebSession() {
  const jar = await cookies();
  const token = jar.get(cookieName)?.value;
  if (token && sessionTokenPattern.test(token)) {
    await prisma.webSession.deleteMany({ where: { tokenHash: hashSessionToken(token) } });
  }
  jar.set(cookieName, "", { ...cookieOptions, maxAge: 0 });
}
