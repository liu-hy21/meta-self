import { loginInput, verifyAccountPassword } from "@/lib/account-credentials";
import { z } from "zod";
import { prisma } from "@/lib/db";
import { createSessionToken, hashSessionToken, sessionTokenPattern } from "@/lib/session-token";
import { ApiError, readJson } from "./response";
import { bindRequestUserId } from "@/lib/ops-telemetry";

const accessLifetimeMs = 15 * 60 * 1000;
const refreshLifetimeMs = 30 * 24 * 60 * 60 * 1000;
const profileFields = { id: true, email: true, displayName: true, timezone: true } as const;
const refreshInput = z.object({ refreshToken: z.string().regex(sessionTokenPattern) });

function issueTokens(now: Date) {
  const accessToken = createSessionToken();
  const refreshToken = createSessionToken();
  const accessExpiresAt = new Date(now.getTime() + accessLifetimeMs);
  const refreshExpiresAt = new Date(now.getTime() + refreshLifetimeMs);

  return {
    credentials: { accessToken, accessExpiresAt, refreshToken, refreshExpiresAt },
    session: {
      accessTokenHash: hashSessionToken(accessToken),
      refreshTokenHash: hashSessionToken(refreshToken),
      accessExpiresAt,
      refreshExpiresAt,
    },
  };
}

async function readRefreshTokenHash(request: Request) {
  const input = refreshInput.safeParse(await readJson(request));
  if (!input.success) throw new ApiError("INVALID_REQUEST");
  return hashSessionToken(input.data.refreshToken);
}

const MAX_LOGIN_FAILURES = 5;
const LOCKOUT_MS = 60 * 60 * 1000;

interface LoginThrottleState {
  failures: number;
  lockedUntil: number;
}

const globalForLoginThrottle = globalThis as unknown as {
  metaSelfLoginThrottle?: Map<string, LoginThrottleState>;
};
const loginThrottle = globalForLoginThrottle.metaSelfLoginThrottle ?? new Map<string, LoginThrottleState>();
globalForLoginThrottle.metaSelfLoginThrottle = loginThrottle;

function clientIpFromRequest(request: Request): string {
  const cfIp = request.headers.get("cf-connecting-ip")?.trim();
  if (cfIp) return cfIp;
  const xff = request.headers.get("x-forwarded-for")?.split(",")[0]?.trim();
  if (xff) return xff;
  const realIp = request.headers.get("x-real-ip")?.trim();
  if (realIp) return realIp;
  return "unknown";
}

function throttleKeys(request: Request, email: string): string[] {
  const ip = clientIpFromRequest(request);
  const acct = email.trim().toLowerCase();
  const keys = [`acct:${acct}`];
  if (ip !== "unknown") keys.push(`ip:${ip}`);
  return keys;
}

function assertNotLocked(keys: string[], nowMs: number) {
  for (const key of keys) {
    const entry = loginThrottle.get(key);
    if (!entry) continue;
    if (entry.lockedUntil > nowMs) {
      throw new ApiError("RATE_LIMITED");
    }
    if (entry.lockedUntil > 0 && entry.lockedUntil <= nowMs) {
      loginThrottle.delete(key);
    }
  }
}

function recordLoginFailure(keys: string[], nowMs: number) {
  if (loginThrottle.size > 5000) loginThrottle.clear();
  for (const key of keys) {
    const prev = loginThrottle.get(key);
    const failures = (prev?.failures ?? 0) + 1;
    const lockedUntil = failures >= MAX_LOGIN_FAILURES ? nowMs + LOCKOUT_MS : 0;
    loginThrottle.set(key, { failures, lockedUntil });
  }
}

function clearLoginFailures(keys: string[]) {
  for (const key of keys) {
    loginThrottle.delete(key);
  }
}

export async function loginMobile(request: Request) {
  const input = loginInput.safeParse(await readJson(request));
  if (!input.success) throw new ApiError("INVALID_REQUEST");

  const nowMs = Date.now();
  const keys = throttleKeys(request, input.data.email);
  assertNotLocked(keys, nowMs);

  const userId = await verifyAccountPassword(input.data);
  if (!userId) {
    recordLoginFailure(keys, nowMs);
    assertNotLocked(keys, nowMs);
    throw new ApiError("UNAUTHORIZED");
  }

  clearLoginFailures(keys);
  const { credentials, session } = issueTokens(new Date());
  await prisma.mobileSession.create({ data: { ...session, userId } });
  return credentials;
}

export async function refreshMobile(request: Request) {
  const refreshTokenHash = await readRefreshTokenHash(request);
  const now = new Date();
  const { credentials, session } = issueTokens(now);

  // The token hash and expiry predicates make rotation a single-use update.
  const { count } = await prisma.mobileSession.updateMany({
    where: { refreshTokenHash, refreshExpiresAt: { gt: now } },
    data: session,
  });
  if (count !== 1) throw new ApiError("UNAUTHORIZED");
  return credentials;
}

export async function logoutMobile(request: Request) {
  const refreshTokenHash = await readRefreshTokenHash(request);
  await prisma.mobileSession.deleteMany({ where: { refreshTokenHash } });
  return { loggedOut: true };
}

export async function requireMobileUser(request: Request) {
  const match = /^Bearer ([A-Za-z0-9_-]{43})$/i.exec(request.headers.get("authorization") ?? "");
  if (!match) throw new ApiError("UNAUTHORIZED");

  const now = new Date();
  const session = await prisma.mobileSession.findUnique({
    where: {
      accessTokenHash: hashSessionToken(match[1]),
      accessExpiresAt: { gt: now },
      refreshExpiresAt: { gt: now },
    },
    select: { user: { select: profileFields } },
  });
  if (!session) throw new ApiError("UNAUTHORIZED");
  bindRequestUserId(request, session.user.id);
  return session.user;
}
