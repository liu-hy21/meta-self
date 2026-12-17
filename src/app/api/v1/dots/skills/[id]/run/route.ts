import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { prisma } from "@/lib/db";
import { runDotAgentTurn } from "@/lib/dots-agent";

export const runtime = "nodejs";

export const POST = apiRoute(async (request: Request, context: { params: Promise<{ id: string }> }) => {
  const user = await requireMobileUser(request);
  const { id } = await context.params;
  const skill = await prisma.dotSkill.findFirst({ where: { id, userId: user.id } });
  if (!skill) throw new ApiError("NOT_FOUND");
  return runDotAgentTurn(user.id, {
    content: skill.prompt,
    skillId: skill.id,
    skillName: skill.name,
  });
});
