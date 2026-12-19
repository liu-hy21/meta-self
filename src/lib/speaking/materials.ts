import type { Prisma, SpeakingMaterial } from "@prisma/client";
import { z } from "zod";
import { ApiError } from "@/lib/api-v1/response";

export const levels = ["L1","L2","L3","L4","L5","L6"] as const;
export const level = z.enum(levels);
export const materialInput = z.strictObject({
  id:z.uuid(), level, text:z.string().trim().min(1).max(4000), replaces:z.uuid().optional(),
});
export const cadence = [90,30,30,14,7,7];
export const prompts = [
  "个人职业：岗位、职责和一项最近的成果",
  "公司业务：公开产品、服务对象、解决的问题",
  "部门业务：车云数据的使用方、需求和交付方式",
  "专业技术：一个术语、通俗解释和技术取舍",
  "项目实践：本周难点、个人行动与可公开结果",
  "职场沟通：一次会议追问和想表达的意思",
];
export function current(rows:SpeakingMaterial[]) {
  const old=new Set(rows.map(r=>r.replaces));
  return rows.filter(r=>!old.has(r.id));
}
export async function saveMaterial(tx:Prisma.TransactionClient,userId:string,data:z.infer<typeof materialInput>,createdAt=new Date()) {
  const existing=await tx.speakingMaterial.findUnique({where:{userId_id:{userId,id:data.id}}});
  if(existing){
    if(existing.text!==data.text || existing.level!==data.level || existing.replaces!==(data.replaces??null)) throw new ApiError("OPERATION_CONFLICT");
    return existing;
  }
  if(data.replaces && !(await tx.speakingMaterial.findFirst({where:{userId,id:data.replaces,level:data.level}}))) throw new ApiError("INVALID_REQUEST");
  return tx.speakingMaterial.create({data:{...data,userId,createdAt}});
}
