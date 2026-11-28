import { z } from "zod";
const taskSchema = z.object({ title: z.string().max(3000), steps: z.array(z.string().max(3000)).length(3) });
export const annualPlanSchema = z.array(z.object({
  name: z.string().max(80),
  tasks: z.array(z.union([taskSchema, z.string().max(3000).transform(title => ({ title, steps: ["", "", ""] }))])).length(3),
})).length(3);
export type AnnualPlanContent = z.infer<typeof annualPlanSchema>;
export function emptyAnnualPlan(): AnnualPlanContent {
  return Array.from({ length: 3 }, () => ({ name: "", tasks: Array.from({ length: 3 }, () => ({ title: "", steps: ["", "", ""] })) }));
}
