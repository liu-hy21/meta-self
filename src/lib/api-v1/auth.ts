import { loginInput, verifyAccountPassword } from "@/lib/account-credentials";
import { z } from "zod";
import { prisma } from "@/lib/db";
import { createSessionToken, hashSessionToken, sessionTokenPattern } from "@/lib/session-token";
import { ApiError, readJson } from "./response";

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

export async function loginMobile(request: Request) {
  const input = loginInput.safeParse(await readJson(request));
  if (!input.success) throw new ApiError("INVALID_REQUEST");

  const userId = await verifyAccountPassword(input.data);
  if (!userId) throw new ApiError("UNAUTHORIZED");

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
  return session.user;
}
