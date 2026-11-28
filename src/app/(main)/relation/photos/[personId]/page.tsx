import { notFound } from "next/navigation";
import { prisma } from "@/lib/db";
import { getAppUser } from "@/lib/user";
import { RelationWorkbenchNav } from "@/components/relation/relation-workbench-nav";
import { RelationPhotoWall } from "@/components/relation/relation-photo-wall";

export default async function RelationPhotosPage({ params }: { params: Promise<{ personId: string }> }) {
  const user = await getAppUser();
  const { personId } = await params;
  const person = await prisma.relationPerson.findFirst({ where: { id: personId, userId: user.id }, include: { photos: { orderBy: [{ createdAt: "desc" }, { id: "desc" }] } } });
  if (!person) notFound();
  return <div className="relation-workbench">
    <RelationWorkbenchNav personId={person.id} personName={person.name} />
    <RelationPhotoWall key={person.id} personId={person.id} personName={person.name} initialPhotos={person.photos.map(({ id, caption }) => ({ id, caption }))} />
  </div>;
}
