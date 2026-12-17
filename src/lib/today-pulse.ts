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
  const title = input.title?.trim();
  const body = input.body?.trim();
  if (!title || !body) throw new Error("title and body are required");

  const priority = Math.min(100, Math.max(1, Math.round(input.priority ?? 60)));
  const ttlHours = Math.min(168, Math.max(1, Math.round(input.ttl_hours ?? 36)));
  const now = new Date();
  const expiresAt = new Date(now.getTime() + ttlHours * 60 * 60 * 1000);

  // Dedupe active card with same title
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
        targetCard: input.target_card?.trim() || existing.targetCard,
        priority,
        expiresAt,
        sourceAgent: input.source_agent?.trim() || existing.sourceAgent,
      },
    });
    return { status: "updated", card: serializePulse(updated) };
  }

  const created = await prisma.todayPulseCard.create({
    data: {
      userId,
      title: title.slice(0, 80),
      body: body.slice(0, 280),
      targetCard: input.target_card?.trim() || null,
      priority,
      sourceAgent: (input.source_agent?.trim() || "agent").slice(0, 60),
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
