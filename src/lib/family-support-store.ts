import { prisma } from "@/lib/db";
import { starterSupportDevices } from "@/lib/family-support";

const select = { id: true, device: true, contact: true } as const;
const orderBy = [{ createdAt: "asc" as const }, { id: "asc" as const }];
type ContactInput = { device: string; contact: string | null };

export async function readSupportContacts(userId: string) {
  const where = { userId };
  const contacts = await prisma.familySupportContact.findMany({ where, select, orderBy });
  if (contacts.length) return contacts;
  return prisma.$transaction(async (tx) => {
    // A simultaneous desktop or iOS first visit must not seed the list twice.
    await tx.$queryRaw`SELECT id FROM User WHERE id = ${userId} FOR UPDATE`;
    if (await tx.familySupportContact.count({ where }) === 0) {
      await tx.familySupportContact.createMany({ data: starterSupportDevices.map((device) => ({ userId, device })) });
    }
    return tx.familySupportContact.findMany({ where, select, orderBy });
  });
}

export function addSupportContact(userId: string, data: ContactInput) {
  return prisma.familySupportContact.create({ data: { userId, ...data }, select });
}

export async function editSupportContact(userId: string, id: string, data: ContactInput) {
  const where = { id, userId };
  const { count } = await prisma.familySupportContact.updateMany({ where, data });
  return count ? prisma.familySupportContact.findFirst({ where, select }) : null;
}
