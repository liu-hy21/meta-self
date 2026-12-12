import { randomBytes, timingSafeEqual } from "node:crypto";
import { mkdir, readFile, unlink, writeFile } from "node:fs/promises";
import path from "node:path";

export interface StoredMcpToken {
  userId: string;
  token: string;
  ttlDays: number;
  createdAt: string;
  expiresAt: string;
}

export interface McpTokenStatus {
  status: "active" | "expired" | "none";
  ttlDays: number | null;
  createdAt: string | null;
  expiresAt: string | null;
  remainingSeconds: number;
  token: string | null;
}

function tokenFilePath(userId: string) {
  const safeId = userId.replace(/[^a-zA-Z0-9_-]/g, "_");
  return path.join(process.cwd(), "storage", "mcp-tokens", `${safeId}.json`);
}

export async function readStoredMcpToken(userId: string): Promise<StoredMcpToken | null> {
  try {
    const raw = await readFile(tokenFilePath(userId), "utf8");
    const parsed = JSON.parse(raw) as StoredMcpToken;
    if (typeof parsed.token === "string" && typeof parsed.expiresAt === "string") {
      return parsed;
    }
    return null;
  } catch {
    return null;
  }
}

export async function getMcpTokenStatus(userId: string): Promise<McpTokenStatus> {
  const stored = await readStoredMcpToken(userId);
  if (!stored) {
    return { status: "none", ttlDays: null, createdAt: null, expiresAt: null, remainingSeconds: 0, token: null };
  }
  const expiresMs = Date.parse(stored.expiresAt);
  const remainingSeconds = Math.max(0, Math.floor((expiresMs - Date.now()) / 1000));
  if (remainingSeconds <= 0) {
    return {
      status: "expired",
      ttlDays: stored.ttlDays,
      createdAt: stored.createdAt,
      expiresAt: stored.expiresAt,
      remainingSeconds: 0,
      token: null,
    };
  }
  return {
    status: "active",
    ttlDays: stored.ttlDays,
    createdAt: stored.createdAt,
    expiresAt: stored.expiresAt,
    remainingSeconds,
    token: stored.token,
  };
}

export async function generateMcpToken(userId: string, ttlDays = 3): Promise<McpTokenStatus> {
  const days = Math.max(1, Math.min(30, Math.floor(ttlDays)));
  const now = new Date();
  const expiresAt = new Date(now.getTime() + days * 24 * 60 * 60 * 1000);
  const record: StoredMcpToken = {
    userId,
    token: randomBytes(24).toString("hex"),
    ttlDays: days,
    createdAt: now.toISOString(),
    expiresAt: expiresAt.toISOString(),
  };
  const file = tokenFilePath(userId);
  await mkdir(path.dirname(file), { recursive: true, mode: 0o700 });
  await writeFile(file, JSON.stringify(record), { mode: 0o600 });
  return getMcpTokenStatus(userId);
}

export async function revokeMcpToken(userId: string): Promise<McpTokenStatus> {
  await unlink(tokenFilePath(userId)).catch(() => undefined);
  return getMcpTokenStatus(userId);
}

function safeEqual(a: string, b: string): boolean {
  const bufA = Buffer.from(a);
  const bufB = Buffer.from(b);
  if (bufA.length !== bufB.length) return false;
  return timingSafeEqual(bufA, bufB);
}

export async function verifyStoredMcpToken(userId: string, bearer: string): Promise<"valid" | "expired" | "mismatch" | "none"> {
  const stored = await readStoredMcpToken(userId);
  if (!stored) return "none";
  if (!safeEqual(stored.token, bearer)) return "mismatch";
  if (Date.parse(stored.expiresAt) <= Date.now()) return "expired";
  return "valid";
}
