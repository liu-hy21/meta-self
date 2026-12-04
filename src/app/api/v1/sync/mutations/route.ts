import { requireMobileUser } from "@/lib/api-v1/auth";
import { apiRoute, readJson } from "@/lib/api-v1/response";
import { acceptOfflineOperation } from "@/lib/mobile-offline-sync";
import { currentOfflineBase } from "@/lib/mobile-offline-current";

export const POST = apiRoute(async (request) => {
  const user = await requireMobileUser(request);
  return acceptOfflineOperation(user.id, await readJson(request));
});

export const GET = apiRoute(async (request) => {
  const user = await requireMobileUser(request);
  return currentOfflineBase(user.id, new URL(request.url).searchParams.get("path") ?? "");
});
