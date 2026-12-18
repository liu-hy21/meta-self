import { prisma } from "@/lib/db";

export interface PushTodayPulseInput {
  title: string;
  body: string;
  target_card?: string | null;
  priority?: number;
  ttl_hours?: number;
  source_agent?: string;
}

export async function pushTodayPulse(userId: string, input: PushTodayPulseInput) {
  const title = input.title?.trim().slice(0, 80);
  const body = input.body?.trim().slice(0, 280);
  if (!title || !body) throw new Error("title and body are required");

  const rawPriority = typeof input.priority === "number" && Number.isFinite(input.priority) ? input.priority : 60;
  const rawTtl = typeof input.ttl_hours === "number" && Number.isFinite(input.ttl_hours) ? input.ttl_hours : 36;
  const priority = Math.min(100, Math.max(1, Math.round(rawPriority)));
  const ttlHours = Math.min(168, Math.max(1, Math.round(rawTtl)));
  const now = new Date();
  const expiresAt = new Date(now.getTime() + ttlHours * 60 * 60 * 1000);
  const targetCard = input.target_card?.trim().slice(0, 40) || null;
  const sourceAgent = (input.source_agent?.trim() || "agent").slice(0, 60);

  // Dedupe active card with same truncated title
  const existing = await prisma.todayPulseCard.findFirst({
    where: {
      userId,
      title,
      status: "active",
      expiresAt: { gt: now },
    },
  });

  if (existing) {
    const updated = await prisma.todayPulseCard.update({
      where: { id: existing.id },
      data: {
        body,
        targetCard: targetCard ?? existing.targetCard,
        priority,
        expiresAt,
        sourceAgent: input.source_agent?.trim() ? sourceAgent : existing.sourceAgent,
      },
    });
    return { status: "updated", card: serializePulse(updated) };
  }

  const created = await prisma.todayPulseCard.create({
    data: {
      userId,
      title,
      body,
      targetCard,
      priority,
      sourceAgent,
      status: "active",
      expiresAt,
    },
  });

  return { status: "created", card: serializePulse(created) };
}

export async function listTodayPulsesForMobile(userId: string) {
  const now = new Date();
  const rows = await prisma.todayPulseCard.findMany({
    where: {
      userId,
      status: "active",
      expiresAt: { gt: now },
    },
    orderBy: [{ priority: "desc" }, { createdAt: "desc" }],
    take: 5,
  });
  return rows.map(serializePulse);
}

export async function listTodayPulsesForAgent(
  userId: string,
  params: { status?: "active" | "useful" | "dismissed" | "all"; limit?: number } = {},
) {
  const status = params.status ?? "all";
  const take = Math.min(100, Math.max(1, Math.floor(params.limit ?? 30)));
  const rows = await prisma.todayPulseCard.findMany({
    where: {
      userId,
      ...(status === "all" ? {} : { status }),
    },
    orderBy: { createdAt: "desc" },
    take,
  });
  return { total: rows.length, items: rows.map(serializePulse) };
}

export async function setTodayPulseFeedback(
  userId: string,
  id: string,
  status: "useful" | "dismissed",
  feedbackNote?: string | null,
) {
  const existing = await prisma.todayPulseCard.findFirst({ where: { id, userId } });
  if (!existing) return null;
  const updated = await prisma.todayPulseCard.update({
    where: { id: existing.id },
    data: {
      status,
      feedbackNote: feedbackNote?.trim() || null,
    },
  });
  return serializePulse(updated);
}

function serializePulse(row: {
  id: string;
  title: string;
  body: string;
  targetCard: string | null;
  priority: number;
  sourceAgent: string;
  status: string;
  feedbackNote: string | null;
  expiresAt: Date;
  createdAt: Date;
}) {
  return {
    id: row.id,
    title: row.title,
    body: row.body,
    targetCard: row.targetCard,
    priority: row.priority,
    sourceAgent: row.sourceAgent,
    status: row.status,
    feedbackNote: row.feedbackNote,
    expiresAt: row.expiresAt.toISOString(),
    createdAt: row.createdAt.toISOString(),
  };
}
