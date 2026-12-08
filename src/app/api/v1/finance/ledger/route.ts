import { requireMobileUser } from "@/lib/api-v1/auth";
import { ledgerRequest, ledgerSchemaUnavailable, readLedger, saveLedger } from "@/lib/api-v1/finance-ledger";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { prisma } from "@/lib/db";

function unavailable(error: unknown) {
  if (!ledgerSchemaUnavailable(error)) throw error;
  return new Response(null, { status: 503 });
}

export const HEAD = apiRoute(async (request) => {
  await requireMobileUser(request);
  try {
    await Promise.all([
      prisma.financeLedgerBook.findFirst({ select: { revision: true } }),
      prisma.financeLedgerEntry.findFirst({ select: { amountMinor: true } }),
    ]);
    return new Response(null, { headers: { "X-MetaSelf-Ledger": "1" } });
  } catch (error) {
    return unavailable(error);
  }
});

export const GET = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  try {
    return await prisma.$transaction((tx) => readLedger(tx, id));
  } catch (error) {
    return unavailable(error);
  }
});

export const POST = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  const parsed = ledgerRequest.safeParse(await readJson(request));
  if (!parsed.success) throw new ApiError("INVALID_REQUEST");
  try {
    return await prisma.$transaction(async (tx) => {
      await tx.$queryRaw`SELECT id FROM User WHERE id = ${id} FOR UPDATE`;
      return saveLedger(tx, id, parsed.data);
    });
  } catch (error) {
    return unavailable(error);
  }
});
