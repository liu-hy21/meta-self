import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import { prisma } from "@/lib/db";
import { deleteDigitalAsset, listDigitalAssets, streamDigitalAssetFile } from "@/lib/digital-assets";
import { handleMcpRequest } from "./protocol";

test("MCP digital files round trip through App storage without overwrites", {
  skip: process.env.METASELF_RUN_DB_TESTS !== "1",
}, async () => {
  const user = await prisma.user.create({ data: { email: randomUUID() + "@example.test", passwordHash: "unused" } });
  const call = async (args: object, name = "upload_digital_asset") => {
    const response = await handleMcpRequest({
      jsonrpc: "2.0", id: 1, method: "tools/call", params: { name, arguments: args },
    }, user.id);
    const result = response?.result as { isError?: boolean; content: { text: string }[] };
    if (result.isError) throw new Error(result.content[0].text);
    return JSON.parse(result.content[0].text);
  };
  try {
    const args = { original_name: "测试.html", text: "<p>你好</p>\n", operation_id: randomUUID() };
    const first = await call(args);
    assert.deepEqual(await call(args), first);
    await assert.rejects(call({ ...args, text: "changed" }), /operation_id/);
    await assert.rejects(call({ ...args, content_base64: "AA==" }), /只提供/);
    await assert.rejects(call({ original_name: "bad", content_base64: "!!!" }), /Base64/);
    await assert.rejects(call({ original_name: "big", text: "六".repeat(3500000) }), /10 MiB/);
    const binary = await call({ original_name: "model.glb", content_base64: "AP8=" });
    assert.equal((await call({}, "list_digital_assets")).total, 2);
    assert.equal((await listDigitalAssets(user.id)).length, 2);
    assert.equal(await (await streamDigitalAssetFile(user.id, first.id))?.text(), args.text);
    assert.equal(await streamDigitalAssetFile(randomUUID(), first.id), null);
    const file = await streamDigitalAssetFile(user.id, binary.id);
    assert.ok(file);
    assert.deepEqual(Buffer.from(await file.arrayBuffer()), Buffer.from([0, 255]));
  } finally {
    for (const asset of await listDigitalAssets(user.id)) await deleteDigitalAsset(user.id, asset.id);
    await prisma.user.delete({ where: { id: user.id } });
  }
});
