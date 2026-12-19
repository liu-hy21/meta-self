import { prisma } from "@/lib/db";
import { checkAndPostWeekendWeather } from "@/lib/dots-weekend-weather";

async function main() {
  const force = process.argv.includes("--force");
  const profiles = await prisma.dotProfile.findMany({
    select: { userId: true },
  });

  const results = [];
  let sent = 0;
  let skipped = 0;
  let failed = 0;

  for (const { userId } of profiles) {
    try {
      const res = await checkAndPostWeekendWeather(userId, { force });
      if (res.sent) sent++;
      else skipped++;
      results.push({ userId, ...res });
    } catch (err) {
      failed++;
      results.push({
        userId,
        sent: false,
        error: err instanceof Error ? err.message : String(err),
      });
    }
  }

  console.log(
    JSON.stringify({
      checked: profiles.length,
      sent,
      skipped,
      failed,
      results,
    }),
  );

  await prisma.$disconnect();
  if (failed > 0) process.exit(1);
}

main().catch(async (err) => {
  console.error(err);
  await prisma.$disconnect().catch(() => {});
  process.exit(1);
});
