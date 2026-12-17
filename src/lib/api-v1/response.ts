import { randomUUID } from "node:crypto";
import { getRequestUserId, inferModuleFromRoute, normalizeApiRoute, recordOpsEvent } from "@/lib/ops-telemetry";

const errors = {
  INVALID_REQUEST: { status: 400, message: "请求格式无效。" },
  UNAUTHORIZED: { status: 401, message: "登录信息无效或已失效。" },
  INVALID_WORK_ASSET: { status: 400, message: "请选择名称有效、大小不超过 150 MB 的非空文件。" },
  INVALID_DIGITAL_ASSET: { status: 400, message: "请选择名称有效、大小不超过 500 MB 的非空文件。" },
  INVALID_PHOTO: { status: 400, message: "请选择不超过 20MB 的 JPG、PNG、WebP 或 GIF 照片。" },
  INVALID_LIVE_PHOTO: { status: 400, message: "请选择完整的实况照片。静态照片最大 20 MB，MOV 视频最大 40 MB。" },
  NOT_FOUND: { status: 404, message: "找不到对应记录。" },
  OPERATION_CONFLICT: { status: 409, message: "该操作编号已用于另一条记录。" },
  SYNC_CONFLICT: { status: 409, message: "服务器已有其他修改。本机内容已保留，请处理同步冲突。" },
  VERSION_CONFLICT: { status: 409, message: "规划已更新，请获取最新版本后处理草稿。" },
  RATE_LIMITED: { status: 429, message: "登录失败次数过多，已锁定 60 分钟，请稍后再试。" },
  INTERNAL_ERROR: { status: 500, message: "服务器暂时无法处理请求。" },
} as const;

export class ApiError extends Error {
  constructor(public readonly code: keyof typeof errors) {
    super(errors[code].message);
  }
}

export async function readJson(request: Request): Promise<unknown> {
  try {
    return await request.json();
  } catch {
    throw new ApiError("INVALID_REQUEST");
  }
}

export function apiRoute<T, Context extends unknown[]>(handle: (request: Request, ...context: Context) => Promise<T>) {
  return async (request: Request, ...context: Context) => {
    const startedAt = Date.now();
    const requestId = randomUUID();
    const meta = () => ({ requestId, serverTime: new Date().toISOString() });
    const headers = new Headers({ "Cache-Control": "no-store" });
    let pathname = "/";
    try { pathname = new URL(request.url).pathname; } catch { pathname = "/"; }
    const shouldTrack = pathname !== "/api/v1/ops/events/batch";
    let statusCode = 200;
    let errorCode: string | null = null;

    try {
      const data = await handle(request, ...context);
      if (data instanceof Response) {
        statusCode = data.status;
        data.headers.set("Cache-Control", "no-store");
        return data;
      }
      return Response.json({ data, error: null, meta: meta() }, { headers });
    } catch (error) {
      const code = error instanceof ApiError ? error.code : "INTERNAL_ERROR";
      errorCode = code;
      const { status, message } = errors[code];
      statusCode = status;
      if (code === "INTERNAL_ERROR") {
        console.error("API v1 request failed", { requestId, errorType: error instanceof Error ? error.name : typeof error });
      }
      if (status === 401) headers.set("WWW-Authenticate", "Bearer");
      return Response.json({ data: null, error: { code, message }, meta: meta() }, { status, headers });
    } finally {
      if (shouldTrack) {
        const durationMs = Date.now() - startedAt;
        const route = normalizeApiRoute(pathname);
        const level = statusCode >= 500 ? "error" : (statusCode >= 400 || durationMs >= 1500 ? "warn" : "info");
        recordOpsEvent({
          userId: getRequestUserId(request),
          source: "api",
          category: "network",
          name: "api.request",
          level,
          module: inferModuleFromRoute(route),
          success: statusCode < 400,
          durationMs,
          statusCode,
          errorCode,
          requestId,
          props: { method: request.method, route },
        });
      }
    }
  };
}
