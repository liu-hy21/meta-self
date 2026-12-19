import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { prisma } from "@/lib/db";
import { materialInput, saveMaterial } from "@/lib/speaking/materials";
import { recordOpsEvent } from "@/lib/ops-telemetry";

export const GET=apiRoute(async request=>{
  const {id:userId}=await requireMobileUser(request);
  return prisma.speakingMaterial.findMany({where:{userId},orderBy:{createdAt:"desc"}});
});

export const POST=apiRoute(async request=>{
  const {id:userId}=await requireMobileUser(request);
  const result=materialInput.safeParse(await readJson(request));
  if(!result.success) throw new ApiError("INVALID_REQUEST");
  const row=await saveMaterial(prisma,userId,result.data);
  recordOpsEvent({userId,source:"api",category:"action",module:"speaking",name:"speaking.material_saved",props:{tier:row.level}});
  return row;
});
