import { prisma } from "@/lib/db";
import { readWorkAssetMarkdown, readWorkAssetMarkdownMeta } from "@/lib/work-asset-store";

export type MetaSelfHubId = "family" | "play" | "personal";

export type MetaSelfCardId =
  // 家庭
  | "kitchen"
  | "chores"
  | "support"
  | "gifts"
  | "household_assets"
  // 玩转
  | "finance"
  | "places"
  | "quotes"
  | "wardrobe"
  | "library"
  // 个人
  | "body"
  | "mind"
  | "work"
  | "ideas"
  | "relation"
  | "annual_plan";

export interface CardEnvelope<T = Record<string, unknown>> {
  id: MetaSelfCardId;
  hub: MetaSelfHubId;
  title: string;
  count: number;
  data: T;
}

export interface HubEnvelope {
  id: MetaSelfHubId;
  title: string;
  cards: Record<string, CardEnvelope>;
}

export interface MetaSelfExportTree {
  schemaVersion: "1.0";
  exportedAt: string;
  user: {
    id: string;
    email: string;
    displayName: string | null;
    timezone: string | null;
  };
  hubs: Partial<Record<MetaSelfHubId, HubEnvelope>>;
}

export const CARD_REGISTRY: Record<MetaSelfCardId, { hub: MetaSelfHubId; title: string }> = {
  kitchen: { hub: "family", title: "厨房" },
  chores: { hub: "family", title: "家务" },
  support: { hub: "family", title: "客服" },
  gifts: { hub: "family", title: "礼物" },
  household_assets: { hub: "family", title: "家庭资产" },
  finance: { hub: "play", title: "财商" },
  places: { hub: "play", title: "好吃加好玩" },
  quotes: { hub: "play", title: "名言" },
  wardrobe: { hub: "play", title: "衣橱" },
  library: { hub: "play", title: "书影音" },
  body: { hub: "personal", title: "身体" },
  mind: { hub: "personal", title: "心态" },
  work: { hub: "personal", title: "工作" },
  ideas: { hub: "personal", title: "想法资产" },
  relation: { hub: "personal", title: "BC" },
  annual_plan: { hub: "personal", title: "年度计划" },
};

const HUB_TITLES: Record<MetaSelfHubId, string> = {
  family: "家庭",
  play: "玩转",
  personal: "个人",
};

async function safe<T>(fn: () => Promise<T>, fallback: T): Promise<T> {
  try {
    return await fn();
  } catch {
    return fallback;
  }
}

function countRecords(data: Record<string, unknown>): number {
  let total = 0;
  for (const value of Object.values(data)) {
    if (Array.isArray(value)) {
      total += value.length;
    } else if (value != null && typeof value === "object") {
      total += 1;
    }
  }
  return total;
}

export async function getMetaSelfCard(userId: string, cardId: MetaSelfCardId): Promise<CardEnvelope> {
  const meta = CARD_REGISTRY[cardId];
  let data: Record<string, unknown> = {};

  switch (cardId) {
    case "kitchen": {
      const [seasonings, vegetables, meats, dishes, cleanings, lazyPlans, shoppingItems] = await Promise.all([
        safe(() => prisma.kitchenSeasoning.findMany({ where: { userId }, orderBy: { createdAt: "desc" } }), []),
        safe(() => prisma.kitchenVegetable.findMany({ where: { userId }, orderBy: { createdAt: "desc" } }), []),
        safe(() => prisma.kitchenMeat.findMany({ where: { userId }, orderBy: { createdAt: "desc" } }), []),
        safe(() => prisma.kitchenDish.findMany({ where: { userId }, orderBy: { createdAt: "desc" } }), []),
        safe(() => prisma.kitchenCleaning.findMany({ where: { userId }, orderBy: { createdAt: "desc" } }), []),
        safe(() => prisma.familyLazyPlan.findMany({ where: { userId }, orderBy: { createdAt: "desc" } }), []),
        safe(() => prisma.familyShoppingItem.findMany({ where: { userId }, orderBy: { createdAt: "desc" } }), []),
      ]);
      data = { seasonings, vegetables, meats, dishes, cleanings, lazyPlans, shoppingItems };
      break;
    }
    case "chores": {
      const logs = await safe(() => prisma.choreLog.findMany({ where: { userId }, orderBy: { createdAt: "desc" } }), []);
      data = { logs };
      break;
    }
    case "support": {
      const contacts = await safe(() => prisma.familySupportContact.findMany({ where: { userId }, orderBy: { createdAt: "desc" } }), []);
      data = { contacts };
      break;
    }
    case "gifts": {
      const items = await safe(() => prisma.familyGift.findMany({ where: { userId }, orderBy: { createdAt: "desc" } }), []);
      data = { items };
      break;
    }
    case "household_assets": {
      const items = await safe(() => prisma.householdAsset.findMany({ where: { userId }, orderBy: { createdAt: "desc" } }), []);
      data = { items };
      break;
    }
    case "finance": {
      const [
        profile,
        holdings,
        holdingLogs,
        qqqPlans,
        goldPlans,
        largeExpenses,
        assetSnapshots,
        literacyLogs,
        infoLogs,
        ledgerBooks,
      ] = await Promise.all([
        safe(() => prisma.financeProfile.findUnique({ where: { userId } }), null),
        safe(() => prisma.financeHolding.findMany({ where: { userId }, orderBy: { updatedAt: "desc" } }), []),
        safe(() => prisma.financeHoldingLog.findMany({ where: { userId }, orderBy: { createdAt: "desc" }, take: 200 }), []),
        safe(() => prisma.financeQqqPlan.findMany({ where: { userId }, orderBy: { createdAt: "desc" } }), []),
        safe(() => prisma.financeGoldPlan.findMany({ where: { userId }, orderBy: { createdAt: "desc" } }), []),
        safe(() => prisma.financeLargeExpense.findMany({ where: { userId }, orderBy: { createdAt: "desc" } }), []),
        safe(() => prisma.financeAssetSnapshot.findMany({ where: { userId }, orderBy: { createdAt: "desc" }, take: 120 }), []),
        safe(() => prisma.financeLiteracyLog.findMany({ where: { userId }, orderBy: { createdAt: "desc" }, take: 200 }), []),
        safe(() => prisma.financeInfoLog.findMany({ where: { userId }, orderBy: { createdAt: "desc" }, take: 200 }), []),
        safe(() => prisma.financeLedgerBook.findMany({ where: { userId }, include: { entries: { orderBy: { createdAt: "desc" }, take: 500 } } }), []),
      ]);
      data = {
        profile,
        holdings,
        holdingLogs,
        qqqPlans,
        goldPlans,
        largeExpenses,
        assetSnapshots,
        literacyLogs,
        infoLogs,
        ledgerBooks,
      };
      break;
    }
    case "places": {
      const [restaurants, outings, districts, rhythmEntries, trips] = await Promise.all([
        safe(() => prisma.playRestaurant.findMany({ where: { userId }, orderBy: { createdAt: "desc" } }), []),
        safe(() => prisma.playOuting.findMany({ where: { userId }, orderBy: { createdAt: "desc" } }), []),
        safe(() => prisma.playDistrict.findMany({ where: { userId }, orderBy: { createdAt: "desc" } }), []),
        safe(() => prisma.playRhythmEntry.findMany({ where: { userId }, orderBy: { createdAt: "desc" } }), []),
        safe(() => prisma.trip.findMany({ where: { userId }, include: { entries: true }, orderBy: { createdAt: "desc" } }), []),
      ]);
      data = { restaurants, outings, districts, rhythmEntries, trips };
      break;
    }
    case "quotes": {
      const items = await safe(() => prisma.playQuote.findMany({ where: { userId }, orderBy: { createdAt: "desc" } }), []);
      data = { items };
      break;
    }
    case "wardrobe": {
      const items = await safe(
        () =>
          prisma.wardrobeItem.findMany({
            where: { userId },
            select: { id: true, category: true, name: true, mime: true, sizeBytes: true, sha256: true, createdAt: true },
            orderBy: { createdAt: "desc" },
          }),
        [],
      );
      data = { items };
      break;
    }
    case "library": {
      const [videos, articles] = await Promise.all([
        safe(
          () =>
            prisma.libraryVideo.findMany({
              where: { userId },
              select: { id: true, title: true, category: true, mime: true, sizeBytes: true, createdAt: true },
              orderBy: { createdAt: "desc" },
            }),
          [],
        ),
        safe(() => prisma.libraryArticleEntry.findMany({ where: { userId }, orderBy: { createdAt: "desc" } }), []),
      ]);
      data = { videos, articles };
      break;
    }
    case "body": {
      const [
        profile,
        diet,
        sleepHabit,
        exams,
        measureLogs,
        examLogs,
        infoLogs,
        medicalVisits,
        reimbursements,
        vitalMetrics,
        sleepLogs,
        mealLogs,
      ] = await Promise.all([
        safe(() => prisma.bodyProfile.findUnique({ where: { userId } }), null),
        safe(() => prisma.bodyDiet.findUnique({ where: { userId } }), null),
        safe(() => prisma.bodySleepHabit.findUnique({ where: { userId } }), null),
        safe(() => prisma.bodyExam.findMany({ where: { userId }, orderBy: { id: "desc" } }), []),
        safe(() => prisma.bodyMeasureLog.findMany({ where: { userId }, orderBy: { createdAt: "desc" }, take: 200 }), []),
        safe(
          () =>
            prisma.bodyExamLog.findMany({
              where: { userId },
              include: {
                images: { select: { id: true, originalName: true, mime: true, sizeBytes: true, createdAt: true } },
              },
              orderBy: { createdAt: "desc" },
            }),
          [],
        ),
        safe(() => prisma.bodyInfoLog.findMany({ where: { userId }, orderBy: { createdAt: "desc" }, take: 200 }), []),
        safe(() => prisma.medicalVisitLog.findMany({ where: { userId }, orderBy: { createdAt: "desc" } }), []),
        safe(
          () =>
            prisma.bodyReimbursement.findMany({
              where: { userId },
              include: {
                images: { select: { id: true, kind: true, mime: true, sizeBytes: true, sha256: true } },
              },
              orderBy: { createdAt: "desc" },
            }),
          [],
        ),
        safe(() => prisma.vitalMetric.findMany({ where: { userId }, orderBy: { createdAt: "desc" }, take: 200 }), []),
        safe(() => prisma.sleepLog.findMany({ where: { userId }, orderBy: { createdAt: "desc" }, take: 200 }), []),
        safe(() => prisma.mealLog.findMany({ where: { userId }, orderBy: { createdAt: "desc" }, take: 200 }), []),
      ]);
      data = {
        profile,
        diet,
        sleepHabit,
        exams,
        measureLogs,
        examLogs,
        infoLogs,
        medicalVisits,
        reimbursements,
        vitalMetrics,
        sleepLogs,
        mealLogs,
      };
      break;
    }
    case "mind": {
      const [profile, infoLogs, moodLogs] = await Promise.all([
        safe(() => prisma.mindProfile.findUnique({ where: { userId } }), null),
        safe(() => prisma.mindInfoLog.findMany({ where: { userId }, orderBy: { createdAt: "desc" }, take: 200 }), []),
        safe(() => prisma.moodLog.findMany({ where: { userId }, orderBy: { createdAt: "desc" }, take: 200 }), []),
      ]);
      data = { profile, infoLogs, moodLogs };
      break;
    }
    case "work": {
      const [profile, infoLogs, credentials, assets, companySnapshots, techStack, expressionReviews] = await Promise.all([
        safe(() => prisma.workProfile.findUnique({ where: { userId } }), null),
        safe(() => prisma.workInfoLog.findMany({ where: { userId }, orderBy: { createdAt: "desc" }, take: 200 }), []),
        safe(
          () =>
            prisma.workCredential.findMany({
              where: { userId },
              select: { id: true, name: true, originalName: true, mime: true, sizeBytes: true, createdAt: true },
              orderBy: { createdAt: "desc" },
            }),
          [],
        ),
        safe(
          async () => {
            const rows = await prisma.workAsset.findMany({
              where: { userId },
              select: { id: true, originalName: true, storedName: true, sizeBytes: true, sha256: true, createdAt: true },
              orderBy: { createdAt: "desc" },
            });
            return Promise.all(
              rows.map(async ({ storedName, ...rest }) => {
                const [meta, markdown] = await Promise.all([
                  readWorkAssetMarkdownMeta(storedName),
                  readWorkAssetMarkdown(storedName),
                ]);
                return {
                  ...rest,
                  isParsed: Boolean(meta && markdown !== null),
                  parsedAt: meta?.parsedAt ?? null,
                  parserEngine: meta?.parserEngine ?? null,
                  parsedMarkdown: markdown,
                };
              }),
            );
          },
          [],
        ),
        safe(() => prisma.workCompanySnapshot.findMany({ where: { userId }, orderBy: { id: "desc" } }), []),
        safe(() => prisma.techStackItem.findMany({ where: { userId }, orderBy: { id: "desc" } }), []),
        safe(() => prisma.expressionReview.findMany({ where: { userId }, orderBy: { createdAt: "desc" } }), []),
      ]);
      data = { profile, infoLogs, credentials, assets, companySnapshots, techStack, expressionReviews };
      break;
    }
    case "ideas": {
      const items = await safe(
        () =>
          prisma.ideaAsset.findMany({
            where: { userId },
            select: { id: true, mime: true, sizeBytes: true, sha256: true, createdAt: true },
            orderBy: { createdAt: "desc" },
          }),
        [],
      );
      data = { items };
      break;
    }
    case "relation": {
      const [profile, infoLogs, people, interactions, aiReports, metricLedgers] = await Promise.all([
        safe(() => prisma.relationProfile.findUnique({ where: { userId } }), null),
        safe(() => prisma.relationInfoLog.findMany({ where: { userId }, orderBy: { createdAt: "desc" }, take: 200 }), []),
        safe(
          () =>
            prisma.relationPerson.findMany({
              where: { userId },
              include: {
                photos: { select: { id: true, caption: true, createdAt: true } },
              },
              orderBy: { createdAt: "desc" },
            }),
          [],
        ),
        safe(() => prisma.relationInteraction.findMany({ where: { userId }, orderBy: { createdAt: "desc" }, take: 300 }), []),
        safe(() => prisma.relationAiReport.findMany({ where: { userId }, orderBy: { createdAt: "desc" }, take: 50 }), []),
        safe(() => prisma.relationMetricLedger.findMany({ where: { userId }, orderBy: { createdAt: "desc" }, take: 200 }), []),
      ]);
      data = { profile, infoLogs, people, interactions, aiReports, metricLedgers };
      break;
    }
    case "annual_plan": {
      const plans = await safe(() => prisma.annualPlan.findMany({ where: { userId }, orderBy: { year: "desc" } }), []);
      data = { plans };
      break;
    }
  }

  return {
    id: cardId,
    hub: meta.hub,
    title: meta.title,
    count: countRecords(data),
    data,
  };
}

export async function getMetaSelfHub(userId: string, hubId: MetaSelfHubId): Promise<HubEnvelope> {
  const cardIds = (Object.keys(CARD_REGISTRY) as MetaSelfCardId[]).filter((id) => CARD_REGISTRY[id].hub === hubId);
  const cardsList = await Promise.all(cardIds.map((id) => getMetaSelfCard(userId, id)));
  const cards: Record<string, CardEnvelope> = {};
  for (const card of cardsList) {
    cards[card.id] = card;
  }
  return {
    id: hubId,
    title: HUB_TITLES[hubId],
    cards,
  };
}

export async function exportMetaSelfAll(userId: string, hubs?: MetaSelfHubId[]): Promise<MetaSelfExportTree> {
  const targetHubs: MetaSelfHubId[] = hubs && hubs.length > 0 ? hubs : ["family", "play", "personal"];
  const [user, resolvedHubs] = await Promise.all([
    prisma.user.findUnique({
      where: { id: userId },
      select: { id: true, email: true, displayName: true, timezone: true },
    }),
    Promise.all(targetHubs.map((hubId) => getMetaSelfHub(userId, hubId))),
  ]);

  const hubsMap: Partial<Record<MetaSelfHubId, HubEnvelope>> = {};
  for (const hub of resolvedHubs) {
    hubsMap[hub.id] = hub;
  }

  return {
    schemaVersion: "1.0",
    exportedAt: new Date().toISOString(),
    user: user ?? { id: userId, email: "", displayName: null, timezone: null },
    hubs: hubsMap,
  };
}

export async function getMetaSelfOverview(userId: string) {
  const tree = await exportMetaSelfAll(userId);
  const summaryHubs: Record<string, { id: string; title: string; cards: Array<{ id: string; title: string; count: number }> }> = {};
  for (const [hubId, hub] of Object.entries(tree.hubs)) {
    if (!hub) continue;
    summaryHubs[hubId] = {
      id: hub.id,
      title: hub.title,
      cards: Object.values(hub.cards).map((c) => ({ id: c.id, title: c.title, count: c.count })),
    };
  }
  return {
    schemaVersion: tree.schemaVersion,
    exportedAt: tree.exportedAt,
    user: tree.user,
    hubs: summaryHubs,
  };
}

export function safeJsonStringify(value: unknown, space?: number): string {
  return JSON.stringify(
    value,
    (_key, v) => {
      if (typeof v === "bigint") {
        const asNum = Number(v);
        return Number.isSafeInteger(asNum) ? asNum : v.toString();
      }
      return v;
    },
    space,
  );
}

export async function getMetaSelfProfileSummary(userId: string) {
  const [
    user,
    bodyProfile,
    latestMeasure,
    mindProfile,
    workProfile,
    techStack,
    workAssetsCount,
    financeProfile,
    holdings,
    relationProfile,
    people,
    annualPlans,
    quotesCount,
    wardrobeCount,
    householdAssetsCount,
    giftsCount,
  ] = await Promise.all([
    prisma.user.findUnique({ where: { id: userId }, select: { id: true, email: true, displayName: true, timezone: true } }),
    safe(() => prisma.bodyProfile.findUnique({ where: { userId } }), null),
    safe(() => prisma.bodyMeasureLog.findFirst({ where: { userId }, orderBy: { createdAt: "desc" } }), null),
    safe(() => prisma.mindProfile.findUnique({ where: { userId } }), null),
    safe(() => prisma.workProfile.findUnique({ where: { userId } }), null),
    safe(() => prisma.techStackItem.findMany({ where: { userId }, take: 30 }), []),
    safe(() => prisma.workAsset.count({ where: { userId } }), 0),
    safe(() => prisma.financeProfile.findUnique({ where: { userId } }), null),
    safe(() => prisma.financeHolding.findMany({ where: { userId }, take: 30 }), []),
    safe(() => prisma.relationProfile.findUnique({ where: { userId } }), null),
    safe(() => prisma.relationPerson.findMany({ where: { userId }, select: { id: true, name: true }, take: 30 }), []),
    safe(() => prisma.annualPlan.findMany({ where: { userId }, orderBy: { year: "desc" }, take: 2 }), []),
    safe(() => prisma.playQuote.count({ where: { userId } }), 0),
    safe(() => prisma.wardrobeItem.count({ where: { userId } }), 0),
    safe(() => prisma.householdAsset.count({ where: { userId } }), 0),
    safe(() => prisma.familyGift.count({ where: { userId } }), 0),
  ]);

  return {
    schemaVersion: "1.0",
    exportedAt: new Date().toISOString(),
    user,
    summary: {
      personal: {
        body: { profile: bodyProfile, latestMeasure },
        mind: { profile: mindProfile },
        work: { profile: workProfile, techStackCount: techStack.length, workAssetsCount },
        relation: { profile: relationProfile, peopleCount: people.length, people },
        annualPlans,
      },
      play: {
        finance: { profile: financeProfile, holdingsCount: holdings.length, holdings },
        quotesCount,
        wardrobeCount,
      },
      family: {
        householdAssetsCount,
        giftsCount,
      },
    },
  };
}

export async function searchMetaSelf(userId: string, query: string, limit = 30) {
  const q = query.trim().toLowerCase();
  if (!q) return { query, total: 0, matches: [] };
  const tree = await exportMetaSelfAll(userId);
  const matches: Array<{ hub: string; card: string; cardTitle: string; section: string; item: unknown }> = [];

  for (const hub of Object.values(tree.hubs)) {
    if (!hub) continue;
    for (const card of Object.values(hub.cards)) {
      for (const [section, value] of Object.entries(card.data)) {
        const list = Array.isArray(value) ? value : value ? [value] : [];
        for (const item of list) {
          if (matches.length >= limit) break;
          if (safeJsonStringify(item).toLowerCase().includes(q)) {
            matches.push({ hub: hub.id, card: card.id, cardTitle: card.title, section, item });
          }
        }
      }
    }
  }

  return { query, total: matches.length, matches };
}
