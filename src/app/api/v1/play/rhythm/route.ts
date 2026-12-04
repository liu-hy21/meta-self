import { requireMobileUser } from "@/lib/api-v1/auth";
import { saveMobilePlayRhythm } from "@/lib/api-v1/play-rhythm";
import { apiRoute } from "@/lib/api-v1/response";
import { readPlayRhythm } from "@/lib/play-rhythm-store";

export const GET = apiRoute(async (request) => {
  const user = await requireMobileUser(request);
  return readPlayRhythm(user.id);
});

export const POST = apiRoute(async (request) => {
  const user = await requireMobileUser(request);
  return saveMobilePlayRhythm(user.id, request);
});
