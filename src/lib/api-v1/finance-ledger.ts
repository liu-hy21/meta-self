import { Prisma } from "@prisma/client";
import { z } from "zod";
import { ApiError } from "./response";

const maxEntries = 20_000;
const money = z.number().int().min(0).max(99_999_999_999);
const id = z.uuid().transform((value) => value.toUpperCase());
const openingSchema = z.object({ salaryMinor: money, savingsMinor: money }).strict();
const entrySchema = z.object({
  id,
  type: z.enum(["INCOME", "EXPENSE", "TRANSFER"]),
  amountMinor: money.min(1),
  category: z.enum(["LIVING", "FOOD", "SHOPPING", "CLOTHING"]).nullish().transform((value) => value ?? null),
  isSalary: z.boolean(),
  refundOf: id.nullish().transform((value) => value ?? null),
  day: z.iso.date(),
  remark: z.string().max(240),
}).strict().refine((row) =>
  (row.type === "EXPENSE") === (row.category !== null) &&
  (!row.isSalary || row.type === "INCOME") &&
  (row.refundOf === null || row.type === "EXPENSE")
);
const changeSchema = z.discriminatedUnion("action", [
  z.object({ action: z.literal("save"), entry: entrySchema }).strict(),
  z.object({ action: z.literal("remove"), id }).strict(),
  z.object({ action: z.literal("opening"), opening: openingSchema }).strict(),
  z.object({
    action: z.literal("restore"),
    backup: z.object({ version: z.literal(1), opening: openingSchema, entries: z.array(entrySchema).max(maxEntries) }).strict(),
  }).strict(),
]);

export const ledgerRequest = z.object({ revision: z.number().int().nonnegative().max(2_147_483_646), change: changeSchema }).strict();

type Entry = z.output<typeof entrySchema>;
type LedgerRequest = z.output<typeof ledgerRequest>;
type Snapshot = Awaited<ReturnType<typeof readLedger>>;
const openingZero = { salaryMinor: 0, savingsMinor: 0 };
const fields = { id: true, type: true, amountMinor: true, category: true, isSalary: true, refundOf: true, day: true, remark: true } as const;

export async function readLedger(db: Prisma.TransactionClient, userId: string) {
  const book = await db.financeLedgerBook.findUnique({
    where: { userId }, include: { entries: { select: fields, orderBy: [{ createdAt: "asc" }, { id: "asc" }] } },
  });
  if (!book) return { revision: 0, opening: openingZero, entries: [] as Entry[] };
  return {
    revision: book.revision,
    opening: { salaryMinor: Number(book.salaryOpeningMinor), savingsMinor: Number(book.savingsOpeningMinor) },
    entries: book.entries.map((entry) => ({ ...entry, amountMinor: Number(entry.amountMinor) })),
  };
}

const sameOpening = (first: Snapshot["opening"], second: Snapshot["opening"]) =>
  first.salaryMinor === second.salaryMinor && first.savingsMinor === second.savingsMinor;

const sameEntry = (first: Entry, second: Entry) =>
  first.id === second.id && first.amountMinor === second.amountMinor && first.type === second.type &&
  first.category === second.category && first.isSalary === second.isSalary && first.refundOf === second.refundOf &&
  first.day === second.day && first.remark === second.remark;

export function applyLedgerChange(current: Snapshot, request: LedgerRequest): Snapshot {
  if (current.revision !== request.revision) throw new ApiError("SYNC_CONFLICT");
  const entries = new Map(current.entries.map((entry) => [entry.id, entry]));
  let opening = current.opening;
  const change = request.change;
  switch (change.action) {
    case "save": entries.set(change.entry.id, change.entry); break;
    case "remove": entries.delete(change.id); break;
    case "opening": opening = change.opening; break;
    case "restore":
      if (sameOpening(opening, openingZero)) opening = change.backup.opening;
      else if (!sameOpening(opening, change.backup.opening)) throw new ApiError("SYNC_CONFLICT");
      for (const entry of change.backup.entries) {
        const prior = entries.get(entry.id);
        if (prior && !sameEntry(prior, entry)) throw new ApiError("SYNC_CONFLICT");
        entries.set(entry.id, entry);
      }
      break;
  }
  if (entries.size > maxEntries) throw new ApiError("INVALID_REQUEST");

  const refundTotals = new Map<string, number>();
  for (const entry of entries.values()) {
    if (entry.refundOf === null) continue;
    const original = entries.get(entry.refundOf);
    if (!original || original.refundOf !== null || original.type !== "EXPENSE" ||
        original.category !== entry.category || original.day > entry.day) throw new ApiError("INVALID_REQUEST");
    const total = (refundTotals.get(original.id) ?? 0) + entry.amountMinor;
    if (total > original.amountMinor) throw new ApiError("INVALID_REQUEST");
    refundTotals.set(original.id, total);
  }
  return { revision: current.revision + 1, opening, entries: [...entries.values()] };
}

export async function saveLedger(db: Prisma.TransactionClient, userId: string, request: LedgerRequest) {
  const current = await readLedger(db, userId);
  const next = applyLedgerChange(current, request);
  const settings = {
    revision: next.revision, salaryOpeningMinor: BigInt(next.opening.salaryMinor),
    savingsOpeningMinor: BigInt(next.opening.savingsMinor),
  };
  await db.financeLedgerBook.upsert({ where: { userId }, update: settings, create: { userId, ...settings } });
  switch (request.change.action) {
    case "save": {
      const { id: entryID, ...entry } = request.change.entry;
      const data = { ...entry, amountMinor: BigInt(entry.amountMinor) };
      await db.financeLedgerEntry.upsert({
        where: { userId_id: { userId, id: entryID } }, update: data, create: { userId, id: entryID, ...data },
      });
      break;
    }
    case "remove":
      await db.financeLedgerEntry.deleteMany({ where: { userId, id: request.change.id } });
      break;
    case "restore": {
      const oldIDs = new Set(current.entries.map((entry) => entry.id));
      const added = next.entries.filter((entry) => !oldIDs.has(entry.id));
      for (let index = 0; index < added.length; index += 500) {
        await db.financeLedgerEntry.createMany({
          data: added.slice(index, index + 500).map((entry) => ({ ...entry, userId, amountMinor: BigInt(entry.amountMinor) })),
        });
      }
      break;
    }
  }
  return next;
}

export function ledgerSchemaUnavailable(error: unknown): boolean {
  return error instanceof Prisma.PrismaClientKnownRequestError && ["P2021", "P2022"].includes(error.code);
}
