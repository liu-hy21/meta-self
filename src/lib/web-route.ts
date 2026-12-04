import { getWebUser } from "@/lib/user";

const noStore = "private, no-store, no-transform";

export function webRoute<Context extends unknown[]>(
  handle: (userId: string, request: Request, ...context: Context) => Promise<Response>,
) {
  return async (request: Request, ...context: Context) => {
    const user = await getWebUser();
    if (!user) {
      return Response.json({ error: "请先登录。" }, { status: 401, headers: { "Cache-Control": noStore } });
    }

    const fetchSite = request.headers.get("sec-fetch-site");
    if (!["GET", "HEAD"].includes(request.method) && fetchSite && fetchSite !== "same-origin") {
      return Response.json({ error: "请求来源无效。" }, { status: 403, headers: { "Cache-Control": noStore } });
    }

    const response = await handle(user.id, request, ...context);
    response.headers.set("Cache-Control", noStore);
    return response;
  };
}
