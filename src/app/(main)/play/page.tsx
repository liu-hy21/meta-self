import { DistrictBlock } from "@/components/play/district-block";
import { PlayRhythmView } from "@/components/play/play-rhythm-view";
import { PlayTabs } from "@/components/play/play-tabs";
import { ApproachPipeline } from "@/components/play/approach-pipeline";
import { TravelBlock } from "@/components/play/travel-block";
import { pageWrap } from "@/components/ui/form-shell";
import { parsePlayTab } from "@/lib/play-rhythm";
import { prisma } from "@/lib/db";
import { getAppUser } from "@/lib/user";

export default async function PlayPage({
  searchParams,
}: {
  searchParams: Promise<{
    tab?: string;
    edit?: string;
    trip?: string;
    add?: string;
    rhythmEdit?: string;
    rhythmAdd?: string;
    rhythmError?: string;
  }>;
}) {
  const user = await getAppUser();
  const params = await searchParams;
  const tab = parsePlayTab(params.tab ?? (params.edit || params.trip || params.add ? "places" : undefined));

  if (tab === "approach") {
    return <div className={pageWrap}><PlayTabs current={tab} /><ApproachPipeline /></div>;
  }

  if (tab === "rhythm") {
    const entries = await prisma.playRhythmEntry.findMany({
      where: { userId: user.id },
      orderBy: [{ createdAt: "asc" }, { id: "asc" }],
    });

    return (
      <div className={pageWrap}>
        <PlayTabs current={tab} />
        <PlayRhythmView entries={entries} editingId={params.rhythmEdit} addingCategory={params.rhythmAdd} error={params.rhythmError} />
      </div>
    );
  }

  const [trips, districts] = await Promise.all([
    prisma.trip.findMany({
      where: { userId: user.id },
      orderBy: { createdAt: "desc" },
      include: { entries: { orderBy: [{ sortAt: "asc" }, { createdAt: "asc" }] } },
    }),
    prisma.playDistrict.findMany({
      where: { userId: user.id },
      orderBy: { createdAt: "desc" },
    }),
  ]);

  return (
    <div className={pageWrap}>
      <PlayTabs current={tab} />
      <TravelBlock trips={trips} edit={params.edit} tripId={params.trip} add={params.add} />
      <DistrictBlock districts={districts} edit={params.edit} />
    </div>
  );
}
