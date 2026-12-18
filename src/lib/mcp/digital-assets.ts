import { randomUUID } from "node:crypto";
import { z } from "zod";
import { saveDigitalAssetDirect } from "@/lib/digital-assets";

const maxBytes = 10 * 1024 * 1024;
const maxEncoded = 4 * Math.ceil(maxBytes / 3);
const input = z.strictObject({
  original_name: z.string().trim().min(1).max(190),
  operation_id: z.uuid().optional(),
  text: z.string().min(1).max(maxBytes).optional(),
  content_base64: z.string().min(1).max(maxEncoded).optional(),
});

export const uploadDigitalAssetTool = {
  name: "upload_digital_asset",
  description: "新增数字资产文件，最多 10 MiB。提供 text（UTF-8，如 HTML、Markdown）或 content_base64（标准 Base64，不带 data URL 前缀），二选一。建议每个文件生成独立 operation_id，重试沿用同一 UUID。不会覆盖或删除已有文件。",
  inputSchema: z.toJSONSchema(input),
};

export async function uploadDigitalAsset(userId: string, args: unknown) {
  const parsed = input.safeParse(args);
  if (!parsed.success) throw new Error("请检查文件名、文件内容（最多 10 MiB）和可选的 UUID。");
  const { original_name, operation_id = randomUUID(), text, content_base64 } = parsed.data;
  if ((text === undefined) === (content_base64 === undefined)) {
    throw new Error("请只提供 text 或 content_base64 中的一项。");
  }
  const bytes = content_base64 === undefined ? Buffer.from(text!, "utf8") : Buffer.from(content_base64, "base64");
  if (bytes.length > maxBytes) throw new Error("超过 10 MiB，请在 App 内上传。");
  if (content_base64 !== undefined && bytes.toString("base64") !== content_base64) {
    throw new Error("需要标准 Base64 文件内容。");
  }
  const saved = await saveDigitalAssetDirect(userId, operation_id, original_name, bytes);
  if (!saved.ok) {
    throw new Error(saved.error === "CONFLICT" ? "operation_id 已用于其他内容。" : "文件名或内容无效。");
  }
  const asset = saved.asset;
  return {
    id: asset.id, operation_id, original_name: asset.originalName,
    size_bytes: asset.sizeBytes, sha256: asset.sha256, created_at: asset.createdAt.toISOString(),
  };
}
