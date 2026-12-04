import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { mkdtemp, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { prisma } from "@/lib/db";
import { createSessionToken, hashSessionToken } from "@/lib/session-token";
import { BC_SOURCE_KEY } from "@/lib/relation/archive-config";
import { loadAllChatMessages } from "@/lib/relation/chat-archive";
import { preparePack } from "@/lib/relation/persona-core";
import type { Prisma } from "@prisma/client";
import * as people from "@/app/api/v1/relation/people/route";
import * as details from "@/app/api/v1/relation/people/[personId]/route";
import * as features from "@/app/api/v1/relation/people/[personId]/[feature]/route";
import * as logs from "@/app/api/v1/relation/log/route";

test("relation workspace reads and writes only the signed-in account and reuses the archive analysis and persona", {
  skip: process.env.METASELF_RUN_DB_TESTS !== "1",
}, async (t) => {
  const directory = await mkdtemp(path.join(os.tmpdir(), "meta-relation-"));
  const originalArchive = process.env.RELATION_BC_ARCHIVE_PATH;
  process.env.RELATION_BC_ARCHIVE_PATH = path.join(directory, "sample.md");
  await writeFile(process.env.RELATION_BC_ARCHIVE_PATH,
    "- 2026-08-01 10:00:00 | 我 | 书店见\n- 2026-08-01 10:02:00 | 联系人 | 好，带上书\n- 2026-08-02 10:10:00 | 我 | [图片]\n");
  const accounts = await Promise.all(Array.from({ length: 2 }, () => prisma.user.create({
    data: { email: `${randomUUID()}@example.com`, passwordHash: "disabled" },
  })));
  async function token(userId: string) {
    const accessToken = createSessionToken();
    await prisma.mobileSession.create({ data: {
      userId, accessTokenHash: hashSessionToken(accessToken), refreshTokenHash: hashSessionToken(createSessionToken()),
      accessExpiresAt: new Date(Date.now() + 60000), refreshExpiresAt: new Date(Date.now() + 60000),
    } });
    return accessToken;
  }
  try {
    const own = await token(accounts[0].id);
    const foreign = await token(accounts[1].id);
    const request = (access?: string, body?: object, query = "") => new Request("http://localhost/api/v1/relation" + query, {
      headers: access ? { Authorization: `Bearer ${access}` } : {},
      method: body ? "POST" : "GET", body: body ? JSON.stringify(body) : undefined,
    });
    assert.equal((await people.GET(request())).status, 401);
    assert.equal((await people.POST(request(own, { name: "朋友", kinds: ["UNKNOWN"] }))).status, 400);
    const created = await people.POST(request(own, { name: "测试朋友", kinds: ["FRIEND", "FAMILY"] }));
    assert.equal(created.status, 200);
    const { data: person } = await created.json();
    const personContext = { params: Promise.resolve({ personId: person.id }) };
    const feature = (value: string) => ({ params: Promise.resolve({ personId: person.id, feature: value }) });
    assert.equal((await details.GET(request(foreign), personContext)).status, 404);
    assert.deepEqual((await (await people.GET(request(foreign))).json()).data, []);
    const interaction = { note: "一起吃午餐", feelingScore: 4 };
    assert.equal((await features.POST(request(foreign, interaction), feature("interaction"))).status, 404);
    assert.equal((await features.POST(request(own, interaction), feature("interaction"))).status, 200);
    const profile = await details.GET(request(own), personContext);
    assert.equal((await profile.json()).data.recentInteractions[0].note, interaction.note);

    const archive = await prisma.relationChatArchive.create({ data: {
      userId: accounts[0].id, personId: person.id, sourceType: "WECHAT", sourceKey: BC_SOURCE_KEY,
      archivePath: process.env.RELATION_BC_ARCHIVE_PATH, periodStart: new Date("2026-07-30"),
      periodEnd: new Date("2026-08-05"), messageCount: 3, importedAt: new Date(),
    } });
    const chat = await features.GET(request(own, undefined, "?kind=text&sender=other&search=书"), feature("chat"));
    assert.equal((await chat.json()).data.messages[0].text, "好，带上书");
    assert.equal((await features.GET(request(foreign), feature("chat"))).status, 404);
    assert.equal((await features.POST(request(own), feature("analysis"))).status, 200);
    assert.equal((await prisma.relationChatArchive.findUniqueOrThrow({ where: { id: archive.id } })).analysisStatus, "ANALYZED");
    const ledger = await features.POST(request(own, { name: "测试指标", calculation: "按自然日统计" }), feature("ledger"));
    assert.equal(ledger.status, 200);
    const { data: ledgerRow } = await ledger.json();
    assert.equal((await features.POST(request(foreign, { id: ledgerRow.id, name: "错误", calculation: "错误" }), feature("ledger"))).status, 404);
    const analysis = await features.GET(request(own), feature("analysis"));
    const { data: analysisData } = await analysis.json();
    assert.equal(analysisData.archive.metrics.totalMessages, 3);
    assert.ok(!Object.hasOwn(analysisData.archive, "archivePath"));
    assert.ok(!Object.hasOwn(analysisData.archive, "metricsJson"));

    await prisma.user.update({ where: { id: accounts[0].id }, data: {
      llmApiKey: "synthetic-key", llmModel: "deepseek-chat", llmBaseUrl: "https://api.deepseek.com/v1",
    } });
    t.mock.method(globalThis, "fetch", async (url: string) => {
      assert.equal(url, "https://api.deepseek.com/v1/chat/completions");
      return Response.json({ choices: [{ message: { content: "模拟回复" } }] });
    });
    const reportResult = await features.POST(request(own), feature("report"));
    assert.equal(reportResult.status, 200);
    assert.equal((await reportResult.json()).data.contentMarkdown, "模拟回复");

    const archiveMessages = await loadAllChatMessages(BC_SOURCE_KEY);
    const { pack } = preparePack(archiveMessages, "other", "测试朋友", BC_SOURCE_KEY, "2026-10-30");
    pack.tests = [{ context: [archiveMessages[0]], reply: [archiveMessages[1]] }];
    const saved = await prisma.relationAiReport.create({ data: {
      userId: accounts[0].id, personId: person.id, periodStart: new Date("2026-07-01"), periodEnd: new Date("2026-10-30"),
      model: "test", status: "PERSONA", contentMarkdown: "", evidenceJson: JSON.parse(JSON.stringify(pack)) as Prisma.InputJsonValue,
    } });
    const notes = { id: saved.id, action: "notes", notes: "补充资料" };
    assert.equal((await features.POST(request(foreign, notes), feature("persona"))).status, 404);
    assert.equal((await features.POST(request(own, notes), feature("persona"))).status, 200);
    const reply = await features.GET(request(own), feature("persona"));
    assert.equal((await reply.json()).data.records[0].pack.notes, notes.notes);
    const exported = await features.POST(request(own, { id: saved.id, action: "export", format: "md" }), feature("persona"));
    assert.equal(exported.status, 200);
    assert.ok((await exported.json()).data.text.length > 100);
    const simulation = await features.POST(request(own, { id: saved.id, action: "chat", history: [{ role: "user", content: "你好" }] }), feature("persona"));
    assert.equal(simulation.status, 200);
    assert.deepEqual((await simulation.json()).data.replies, ["模拟回复"]);
    const evaluation = await features.POST(request(own, { id: saved.id, action: "evaluate", index: 0 }), feature("persona"));
    assert.equal(evaluation.status, 200);
    assert.deepEqual((await evaluation.json()).data, { baseline: "模拟回复", simulated: "模拟回复", actual: "好，带上书" });

    const log = await logs.POST(request(own, { person: "测试朋友", happened: "写日志", feeling: 5 }));
    assert.equal(log.status, 200);
    assert.deepEqual((await (await logs.GET(request(foreign))).json()).data, []);
  } finally {
    if (originalArchive === undefined) delete process.env.RELATION_BC_ARCHIVE_PATH;
    else process.env.RELATION_BC_ARCHIVE_PATH = originalArchive;
    await rm(directory, { recursive: true, force: true });
    await prisma.user.deleteMany({ where: { id: { in: accounts.map(({ id }) => id) } } });
    await prisma.$disconnect();
  }
});
