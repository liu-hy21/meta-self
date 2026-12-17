import { z } from "zod";
import { prisma } from "@/lib/db";
import { getLlmSettingsStatus } from "@/lib/llm-config";
import { getRelationPerson } from "@/lib/relation/people";
import { loadChatArchive } from "@/lib/relation/chat-archive";
import { CHAT_PAGE_SIZE } from "@/lib/relation/chat-pagination";
import { analyzeRelationPerson } from "@/lib/relation/analysis";
import { listRelationMetricLedger } from "@/lib/relation/metric-ledger";
import { generateRelationAiReport, getLatestRelationAiReport } from "@/lib/relation/ai-analysis";
import { chatPersonaForUser, evaluatePersonaForUser, savePersonaNotesForUser } from "@/lib/relation/persona-workspace";
import type { PersonaPack } from "@/lib/relation/persona-core";
import { portablePackage } from "@/lib/relation/persona-distillation";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { idField, nameField, notesField, ownedRelationPerson, relationInput } from "@/lib/api-v1/relation-workspace";

type Context = { params: Promise<{ personId: string; feature: string }> };

const archiveKinds = z.enum(["all", "text", "image", "voice", "video", "emoji", "system", "location", "card", "voip", "other"]);
const archiveSearch = z.object({
  start: z.iso.date().optional(), end: z.iso.date().optional(), search: z.string().max(240).optional(),
  sender: z.enum(["all", "self", "other"]).optional(), kind: archiveKinds.optional(),
  page: z.coerce.number().int().min(1).max(100000).default(1),
});
const ledgerInput = z.object({ id: idField.optional(), name: nameField, calculation: notesField.min(1) });
const personaCommand = z.discriminatedUnion("action", [
  z.object({ action: z.literal("notes"), id: idField, notes: z.string().max(12000) }),
  z.object({ action: z.literal("chat"), id: idField, history: z.array(z.object({
    role: z.enum(["user", "assistant"]), content: z.string().min(1).max(4000),
  })).min(1).max(40) }),
  z.object({ action: z.literal("evaluate"), id: idField, index: z.number().int().min(0) }),
  z.object({ action: z.literal("export"), id: idField, format: z.enum(["md", "json"]) }),
]);

export const GET = apiRoute(async (request, { params }: Context) => {
  const { id: userId } = await requireMobileUser(request);
  const { personId, feature } = await params;
  const person = await getRelationPerson(userId, personId);
  if (!person) throw new ApiError("NOT_FOUND");

  switch (feature) {
    case "archive": {
      if (!person.archive?.available) throw new ApiError("NOT_FOUND");
      const archive = await loadChatArchive(person.archive.sourceKey, {
        start: person.archive.periodStart, end: person.archive.periodEnd, pageSize: 20000,
      });
      // Never advertise a truncated download as a complete offline archive.
      if (archive.nextCursor !== null) throw new ApiError("INVALID_REQUEST");
      return archive;
    }
    case "chat": {
      if (!person.archive) {
        return { messages: [], total: 0, nextCursor: null, meta: { available: false, error: "暂未导入聊天记录" } };
      }
      const query = archiveSearch.safeParse(Object.fromEntries(new URL(request.url).searchParams));
      if (!query.success) throw new ApiError("INVALID_REQUEST");
      const { page, start, end, ...filters } = query.data;
      if (start && end && start > end) throw new ApiError("INVALID_REQUEST");
      return loadChatArchive(person.archive.sourceKey, {
        ...filters, start: start ?? person.archive.periodStart, end: end ?? person.archive.periodEnd,
        cursor: (page - 1) * CHAT_PAGE_SIZE, pageSize: CHAT_PAGE_SIZE,
      });
    }
    case "analysis":
      return { archive: person.archive, ledger: await listRelationMetricLedger(userId, personId, person.archive?.metrics ?? null) };
    case "report":
      return {
        report: await getLatestRelationAiReport(userId, personId),
        configured: (await getLlmSettingsStatus(userId)).configured,
        ready: Boolean(person.archive?.available && person.archive.metrics),
        topics: person.archive?.metrics?.topics ?? [],
      };
    case "persona": {
      const reports = await prisma.relationAiReport.findMany({
        where: { userId, personId, status: "PERSONA" }, orderBy: { createdAt: "desc" },
        select: { id: true, evidenceJson: true }, take: 20,
      });
      return { records: reports.map(({ id, evidenceJson }) => ({ id, pack: evidenceJson })), configured: (await getLlmSettingsStatus(userId)).configured };
    }
    default:
      throw new ApiError("NOT_FOUND");
  }
});

export const POST = apiRoute(async (request, { params }: Context) => {
  const { id: userId } = await requireMobileUser(request);
  const { personId, feature } = await params;
  await ownedRelationPerson(userId, personId);

  switch (feature) {
    case "interaction": {
      const { note, feelingScore } = await relationInput(request, z.object({ note: notesField.min(1), feelingScore: z.number().int().min(1).max(5) }));
      return prisma.relationInteraction.create({ data: { userId, personId, note, feelingScore, occurredAt: new Date() } });
    }
    case "analysis": {
      const person = await getRelationPerson(userId, personId);
      if (!person?.archive?.available || !person.archive.messageCount) throw new ApiError("NOT_FOUND");
      return analyzeRelationPerson(userId, personId);
    }
    case "ledger": {
      const { id, ...entry } = await relationInput(request, ledgerInput);
      if (!id) return prisma.relationMetricLedger.create({ data: { userId, personId, ...entry } });
      const { count } = await prisma.relationMetricLedger.updateMany({ where: { id, userId, personId }, data: entry });
      if (!count) throw new ApiError("NOT_FOUND");
      return prisma.relationMetricLedger.findFirst({ where: { id, userId, personId } });
    }
    case "report": {
      const person = await getRelationPerson(userId, personId);
      if (!person?.archive?.available || !person.archive.metrics || !(await getLlmSettingsStatus(userId)).configured) {
        throw new ApiError("INVALID_REQUEST");
      }
      return generateRelationAiReport(userId, personId);
    }
    case "persona": {
      const body = await relationInput(request, personaCommand);
      const report = await prisma.relationAiReport.findFirst({ where: { id: body.id, userId, personId, status: "PERSONA" }, select: { evidenceJson: true } });
      if (!report) throw new ApiError("NOT_FOUND");
      const pack = report.evidenceJson as unknown as PersonaPack;
      switch (body.action) {
        case "notes":
          await savePersonaNotesForUser(userId, body.id, body.notes);
          return { notes: body.notes };
        case "chat":
          if (body.history.at(-1)?.role !== "user") throw new ApiError("INVALID_REQUEST");
          return { replies: await chatPersonaForUser(userId, body.id, body.history) };
        case "evaluate":
          if (!pack.tests[body.index]) throw new ApiError("INVALID_REQUEST");
          return evaluatePersonaForUser(userId, body.id, body.index);
        case "export": {
          const files = portablePackage(pack);
          return { title: pack.role + "-" + pack.cutoff, text: body.format === "md" ? files["START.md"] : JSON.stringify(files, null, 2) };
        }
      }
    }
    default:
      throw new ApiError("NOT_FOUND");
  }
});
