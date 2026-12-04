import bcrypt from "bcryptjs";
import { z } from "zod";
import { prisma } from "@/lib/db";

const fallbackPasswordHash = "$2b$12$GnIutOisu0.ztVE051T6A.2F/v4dECa69kcH6EaLZ8UYDK5CSlx3y";

export const loginInput = z.object({
  email: z.union([z.literal("hangyu"), z.string().trim().email().max(191)])
    .transform((value) => value === "hangyu" ? "owner@metaself.local" : value),
  password: z.string().min(1).max(72).refine((password) => !bcrypt.truncates(password)),
});

export async function verifyAccountPassword({ email, password }: z.infer<typeof loginInput>) {
  const user = await prisma.user.findUnique({
    where: { email },
    select: { id: true, passwordHash: true },
  });
  const passwordHash = user?.passwordHash;
  const hasPassword = !!passwordHash && /^\$2[aby]\$\d{2}\$[./A-Za-z0-9]{53}$/.test(passwordHash);
  const matches = await bcrypt.compare(password, hasPassword ? passwordHash : fallbackPasswordHash);
  return user && hasPassword && matches ? user.id : null;
}
