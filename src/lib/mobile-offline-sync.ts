import { materialInput, saveMaterial } from "@/lib/speaking/materials";
import { createHash } from "node:crypto";
import { Prisma } from "@prisma/client";
import { z } from "zod";
import { prisma } from "@/lib/db";
import { ApiError } from "@/lib/api-v1/response";
import { choreInput, supportInput } from "@/lib/api-v1/family-chores-support";
import { ledgerRequest, saveLedger } from "@/lib/api-v1/finance-ledger";
import { playQuoteInput } from "@/lib/api-v1/play-quotes";
import { playOutingInput, playRestaurantInput } from "@/lib/api-v1/play-restaurants";
import { householdAssetInput, householdAssetPatch, householdAssetView } from "@/lib/api-v1/household-assets";
import { startOfWeekMondayInTimezone } from "@/lib/dates";
import { giftInput } from "@/lib/api-v1/family-gifts";

const text = z.string().trim().refine((s) => Buffer.byteLength(s, "utf8") <= 60_000);
const optionalText = text.nullish().transform((s) => s || null);
const short = z.string().trim().max(191).nullish().transform((s) => s || null);
const workFields = z.object({ companyName: short, department: short, role: short, joinedOn: short,
  proficient: optionalText, learning: optionalText, retired: optionalText, studyHistory: optionalText }).partial().strict();
const mindFields = z.object({ emotionWords: optionalText, emotionLevel: z.number().int().min(1).max(5).nullish(),
  psycheNote: optionalText, stressNote: optionalText }).partial().strict();
const mindLog = z.object({ emotion: optionalText, psyche: optionalText }).strict();
const workLog = z.object({ occasion: optionalText, outcome: optionalText, nextChange: optionalText }).strict();
const operationInput = z.object({
  id: z.uuid(), path: z.string().max(400), method: z.enum(["POST", "PATCH", "PUT"]),
  body: z.string().max(4_000_000), base: z.string().max(300_000).nullable().optional(), createdAt: z.iso.datetime(),
}).strict().refine(({ path, body }) => path === "/finance/ledger" || body.length <= 300_000);

function parseJSON(raw: string): unknown {
  try { return JSON.parse(raw); } catch { throw new ApiError("INVALID_REQUEST"); }
}
function validated<T>(schema: z.ZodType<T>, value: unknown): T {
  const result = schema.safeParse(value);
  if (!result.success) throw new ApiError("INVALID_REQUEST");
  return result.data;
}

/** Compare only the fields being changed. Independent edits can safely merge.
 * Serializable transaction isolation also detects concurrent desktop writes.
 */
export function assertOfflineBase(current: unknown, base: unknown, keys: string[]) {
  const a = current as Record<string, unknown> | null;
  const b = base as Record<string, unknown> | null;
  for (const key of keys) {
    if (JSON.stringify(a?.[key] ?? null) !== JSON.stringify(b?.[key] ?? null)) {
      throw new ApiError("SYNC_CONFLICT");
    }
  }
}

export async function acceptOfflineOperation(userId: string, raw: unknown) {
  const op = validated(operationInput, raw);
  const input = parseJSON(op.body);
  const base = op.base ? parseJSON(op.base) : null;
  const fingerprint = createHash("sha256").update(JSON.stringify(op)).digest("hex");
  // IDs are also the created record IDs, allowing dependent offline edits.
  for (let attempt = 0; ; attempt++) {
    try {
      return await prisma.$transaction(async (tx) => {
        await tx.$queryRaw`SELECT id FROM User WHERE id = ${userId} FOR UPDATE`;
        const prior = await tx.mobileSyncOperation.findUnique({ where: { userId_operationId: { userId, operationId: op.id } } });
        if (prior) {
          if (prior.fingerprint !== fingerprint) throw new ApiError("OPERATION_CONFLICT");
          return { accepted: true };
        }
        const parts = op.path.split("/").filter(Boolean);
        if (op.path === "/mind/profile" && op.method === "PATCH") {
          const data = validated(mindFields, input);
          const keys = Object.keys(data);
          if (!keys.length) throw new ApiError("INVALID_REQUEST");
          assertOfflineBase(await tx.mindProfile.findUnique({ where: { userId } }), base, keys);
          await tx.mindProfile.upsert({ where: { userId }, create: { userId, ...data }, update: data });
        } else if (op.path === "/work/profile" && op.method === "PATCH") {
          const data = validated(workFields, input);
          const keys = Object.keys(data);
          if (!keys.length) throw new ApiError("INVALID_REQUEST");
          assertOfflineBase(await tx.workProfile.findUnique({ where: { userId } }), base, keys);
          await tx.workProfile.upsert({ where: { userId }, create: { userId, ...data }, update: data });
        } else if (op.path === "/mind/logs" && op.method === "POST") {
          const data = validated(mindLog, input);
          if (!Object.values(data).some(Boolean)) throw new ApiError("INVALID_REQUEST");
          await tx.mindInfoLog.create({ data: { id: op.id, userId, ...data, writtenOn: new Date(op.createdAt) } });
        } else if (op.path === "/work/speaking" && op.method === "POST") {
          await saveMaterial(tx, userId, validated(materialInput, input), new Date(op.createdAt));
        } else if (op.path === "/work/logs" && op.method === "POST") {
          const data = validated(workLog, input);
          if (!Object.values(data).some(Boolean)) throw new ApiError("INVALID_REQUEST");
          await tx.workInfoLog.create({ data: { id: op.id, userId, ...data, writtenOn: new Date(op.createdAt) } });
        } else if (op.path === "/play/quotes" && op.method === "POST") {
          const data = validated(playQuoteInput, input);
          await tx.playQuote.create({ data: { id: op.id, userId, ...data, createdAt: new Date(op.createdAt) } });
        } else if (parts.length === 3 && parts[0] === "play" && parts[1] === "quotes" && op.method === "PATCH") {
          const { category, ...data } = validated(playQuoteInput, input);
          const row = await tx.playQuote.findFirst({ where: { id: parts[2], userId, category } });
          if (!row) throw new ApiError("NOT_FOUND");
          assertOfflineBase(row, base, Object.keys(data));
          await tx.playQuote.update({ where: { id: row.id }, data });
        } else if (op.path === "/finance/ledger" && op.method === "POST") {
          await saveLedger(tx, userId, validated(ledgerRequest, input));
        } else if (op.path === "/play/restaurants" && op.method === "POST") {
          const data = validated(playRestaurantInput, input);
          await tx.playRestaurant.create({ data: { id: op.id, userId, ...data, createdAt: new Date(op.createdAt) } });
        } else if (parts.length === 3 && parts[0] === "play" && parts[1] === "restaurants" && op.method === "PATCH") {
          const data = validated(playRestaurantInput, input);
          const row = await tx.playRestaurant.findFirst({ where: { id: parts[2], userId } });
          if (!row) throw new ApiError("NOT_FOUND");
          assertOfflineBase(row, base, Object.keys(data));
          await tx.playRestaurant.update({ where: { id: row.id }, data });
        } else if (op.path === "/play/outings" && op.method === "POST") {
          const data = validated(playOutingInput, input);
          await tx.playOuting.create({ data: { id: op.id, userId, ...data, createdAt: new Date(op.createdAt) } });
        } else if (parts.length === 3 && parts[0] === "play" && parts[1] === "outings" && op.method === "PATCH") {
          const data = validated(playOutingInput, input);
          const row = await tx.playOuting.findFirst({ where: { id: parts[2], userId } });
          if (!row) throw new ApiError("NOT_FOUND");
          assertOfflineBase(row, base, Object.keys(data));
          await tx.playOuting.update({ where: { id: row.id }, data });
        } else if (op.path === "/family/gifts" && op.method === "POST") {
          const gift = validated(giftInput, input);
          await tx.familyGift.create({ data: { id: op.id, userId, ...gift, createdAt: new Date(op.createdAt) } });
        } else if (op.path === "/family/assets" && op.method === "POST") {
          const data = validated(householdAssetInput, input);
          await tx.householdAsset.create({ data: { id: op.id, userId, ...data, createdAt: new Date(op.createdAt) } });
        } else if (parts.length === 3 && parts[0] === "family" && parts[1] === "assets" && op.method === "PATCH") {
          const data = validated(householdAssetPatch, input);
          const row = await tx.householdAsset.findFirst({ where: { id: parts[2], userId } });
          if (!row) throw new ApiError("NOT_FOUND");
          assertOfflineBase(householdAssetView(row), base, Object.keys(data));
          await tx.householdAsset.update({ where: { id: row.id }, data });
        } else if (parts.length === 4 && parts[0] === "family" && parts[1] === "chores" && parts[3] === "completion" && op.method === "PUT") {
          const { completed } = validated(z.object({ completed: z.boolean() }).strict(), input);
          const id = parts[2];
          const row = await tx.choreLog.findFirst({ where: { id, userId, cadence: "WEEKLY" } });
          if (!row) throw new ApiError("NOT_FOUND");
          if (new Date(op.createdAt) < startOfWeekMondayInTimezone(new Date())) throw new ApiError("SYNC_CONFLICT");
          assertOfflineBase(row ? { completedAt: row.completedAt?.toISOString() ?? null } : null, base, ["completedAt"]);
          await tx.choreLog.update({ where: { id }, data: { completedAt: completed ? new Date(op.createdAt) : null } });
        } else if (parts[0] === "family" && ["chores", "support"].includes(parts[1]) && parts.length <= 3) {
          const id = parts[2];
          if ((!id && op.method !== "POST") || (id && op.method !== "PATCH")) throw new ApiError("INVALID_REQUEST");
          if (parts[1] === "chores") {
            const data = validated(choreInput, input);
            if (id) {
              const row = await tx.choreLog.findFirst({ where: { id, userId } });
              if (!row) throw new ApiError("NOT_FOUND");
              assertOfflineBase(row, base, Object.keys(data));
              await tx.choreLog.update({ where: { id }, data });
            } else await tx.choreLog.create({ data: { id: op.id, userId, ...data, doneOn: new Date(op.createdAt) } });
          } else {
            const data = validated(supportInput, input);
            if (id) {
              const row = await tx.familySupportContact.findFirst({ where: { id, userId } });
              if (!row) throw new ApiError("NOT_FOUND");
              assertOfflineBase(row, base, Object.keys(data));
              await tx.familySupportContact.update({ where: { id }, data });
            } else await tx.familySupportContact.create({ data: { id: op.id, userId, ...data } });
          }
        } else throw new ApiError("INVALID_REQUEST");
        await tx.mobileSyncOperation.create({ data: { userId, operationId: op.id, fingerprint } });
        return { accepted: true };
      }, { isolationLevel: Prisma.TransactionIsolationLevel.Serializable });
    } catch (error) {
      if (attempt < 2 && error instanceof Prisma.PrismaClientKnownRequestError && error.code === "P2034") continue;
      throw error;
    }
  }
}
