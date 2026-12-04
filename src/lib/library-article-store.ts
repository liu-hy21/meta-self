import { prisma } from "@/lib/db";
import { articleBodyLineCount, articleTopicLabel } from "@/lib/library-article";

const fields = { id: true, body: true } as const;

export async function readLibraryArticles(userId: string, topic: string) {
  const entries = await prisma.libraryArticleEntry.findMany({
    where: { userId, topic },
    select: fields,
    orderBy: [{ createdAt: "asc" }, { id: "asc" }],
  });
  return entries.toSorted((a, b) => articleBodyLineCount(a.body) - articleBodyLineCount(b.body));
}

export function addLibraryArticle(userId: string, topic: string, body: string) {
  const text = body.trim();
  if (!articleTopicLabel(topic) || !text || Buffer.byteLength(text, "utf8") > 65_535) return null;
  return prisma.libraryArticleEntry.create({ data: { userId, topic, body: text }, select: fields });
}
