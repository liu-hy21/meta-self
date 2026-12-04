import { requireMobileUser } from "@/lib/api-v1/auth";
import { apiRoute } from "@/lib/api-v1/response";

export const GET = apiRoute(requireMobileUser);
