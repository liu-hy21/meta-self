import { ownedBodyExamImage } from "@/lib/body-workspace-store";
import { webRoute } from "@/lib/web-route";

export const dynamic = "force-dynamic";

export const GET = webRoute(async (userId, _request: Request, context: { params: Promise<{ id: string }> }) => {
  const { id } = await context.params;
  return await ownedBodyExamImage(userId, id) ?? new Response("找不到", { status: 404 });
});
