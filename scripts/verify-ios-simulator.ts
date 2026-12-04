import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { randomBytes, randomUUID } from "node:crypto";
import { once } from "node:events";
import { mkdtemp, rm, unlink, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import path from "node:path";
import { createServer, request } from "node:http";
import { setTimeout as delay } from "node:timers/promises";
import bcrypt from "bcryptjs";
import { emptyAnnualPlan } from "@/lib/annual-plan";
import { getAnnualPlanForUser, saveAnnualPlanForUser } from "@/lib/annual-plan-service";
import { listRecentBodyMeasures } from "@/lib/body-measure-store";
import { listFamilyShopping } from "@/lib/family-lazy-store";
import { createLibraryVideo } from "@/lib/library-video-store";
import { libraryVideoFile } from "@/lib/library-video";
import { listRecentRelationPhotos } from "@/lib/relation/photo-service";
import { photoFile } from "@/lib/relation/photo-storage";
import { prisma } from "@/lib/db";

async function main() {
  const simulator = process.argv[2];
  if (!simulator || !process.env.DATABASE_URL || !process.env.METASELF_WEB_TEST_URL) {
    throw new Error("Set DATABASE_URL and METASELF_WEB_TEST_URL for the isolated test backend, then pass an iOS simulator UUID.");
  }
  const backend = new URL(process.env.METASELF_WEB_TEST_URL);
  if (backend.protocol !== "http:" || backend.hostname !== "127.0.0.1" || Number(backend.port) === 33403) {
    throw new Error("METASELF_WEB_TEST_URL must point to the local development server on 127.0.0.1, with a port other than 33403.");
  }

  const fixture = {
    email: `ios-ui-${randomUUID()}@example.com`,
    password: randomBytes(18).toString("hex"),
    initialName: "Initial plan",
    draftName: "Offline draft",
    competingName: "Server edit",
    personName: "Photo contact",
  };
  const user = await prisma.user.create({
    data: { email: fixture.email, passwordHash: await bcrypt.hash(fixture.password, 10) },
  });
  let disconnected = false;
  let mediaDirectory: string | undefined;

  const proxy = createServer(async (incoming, outgoing) => {
    try {
      const path = incoming.url ?? "";
      if (path.startsWith("/api/v1/")) {
        if (disconnected) {
          incoming.destroy();
          return;
        }
        const remote = request(new URL(path, backend), { method: incoming.method, headers: { ...incoming.headers, host: backend.host } }, (response) => {
          outgoing.writeHead(response.statusCode ?? 502, response.headers);
          response.pipe(outgoing);
        });
        remote.on("error", () => outgoing.destroy());
        incoming.pipe(remote);
        return;
      }

      const respond = (value: unknown, status = 200) => outgoing.writeHead(status, { "Content-Type": "application/json" }).end(JSON.stringify(value));
      switch (path) {
        case "/simulator-test/fixture":
          respond(fixture);
          break;
        case "/simulator-test/disconnect":
          disconnected = true;
          respond({});
          break;
        case "/simulator-test/reconnect":
          disconnected = false;
          respond({});
          break;
        case "/simulator-test/compete": {
          const plan = await getAnnualPlanForUser(user.id);
          plan.content[0].name = fixture.competingName;
          const updated = await saveAnnualPlanForUser(user.id, { content: plan.content, version: plan.version });
          respond({}, updated ? 200 : 409);
          break;
        }
        case "/simulator-test/shopping": {
          const milk = (await listFamilyShopping(user.id, { includeCompleted: true })).find(({ normalized }) => normalized === "milk");
          respond({ name: milk?.name, completedAt: milk?.completedAt });
          break;
        }
        case "/simulator-test/await-weight": {
          let measures = await listRecentBodyMeasures(user.id);
          for (let attempt = 0; attempt < 40 && !measures.length; attempt++) {
            await delay(250);
            measures = await listRecentBodyMeasures(user.id);
          }
          respond(measures);
          break;
        }
        case "/simulator-test/await-photo": {
          let result = await listRecentRelationPhotos(user.id);
          for (let attempt = 0; attempt < 40 && !result.photos.length; attempt++) {
            await delay(250);
            result = await listRecentRelationPhotos(user.id);
          }
          respond(result.photos);
          break;
        }
        case "/simulator-test/await-synced": {
          let plan = await getAnnualPlanForUser(user.id);
          for (let attempt = 0; attempt < 40 && plan.content[0].name !== fixture.draftName; attempt++) {
            await delay(250);
            plan = await getAnnualPlanForUser(user.id);
          }
          respond({ name: plan.content[0].name, version: plan.version });
          break;
        }
        default:
          respond({}, 404);
      }
    } catch {
      outgoing.writeHead(500).end();
    }
  });

  try {
    const person = await prisma.relationPerson.create({ data: { userId: user.id, name: fixture.personName } });
    await prisma.playDistrict.create({ data: { userId: user.id, district: "Harbour", project: "Evening walk" } });
    // One second of synthetic H.264 frames, with no personal media.
    const clip = Uint8Array.from(Buffer.from("AAAAHGZ0eXBtcDQyAAAAAWlzb21tcDQxbXA0MgAAAAFtZGF0AAAAAAAAAdoAAAA2BgUtR1ZK3FxMQz+U78URPNFDqAEAAAMAAQMAAAMAAQIAAeYACwAAAwAAAwAAAwFUDAORKwGAAAAASCW4IB/eCOVM/4LMHptQ27MV8XKgAh394/ye+JAn2bLNiitXr3wWm5vBF+nqtcchzQYK3XkPAA2FbnmAnhKA3HeGY8qRCJTFeAAAACUh4RBf/kANHR//3/0K02eL6w4HCTLrkYAJiKhUet7gAkKBb+zgAAAAHCGogoS/pWNme2RQaojh58AOMQbulDJ0AD/jgIkAAAAgAajBj//+JAo/3Wz9mhOCZdUH1HC/a+SXkv/gAFJoS84AAAAYAajDj/9TDGKcFaavD54kqYS6ACe040+AAAAAKCHjIaIl//5TCVSf/8H/UuP9fnZsaIKxSz174ot4Qm9a4lgAJytlK2oAAAAiIakGhL/XWWix5C6LfaPUIxbcfNsmpNPoTk7NjYACcqbxfwAAACQBqUWJP+G2Q86XkdqH/noCV0PJo11nX0gZS/pZUGAAZOSKkkAAAAARAalHiT9cnuczDHKuAAymrlAAAAAoIeUloiX//lMJVJ//xxf9TY9Y+M2RaaZ1lo+0UHgyjY20+AB/LFvEGAAAA0xtb292AAAAbG12aGQAAAAA5zHhuucx4boAAAJYAAACWAABAAABAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAACAAAC2HRyYWsAAABcdGtoZAAAAAHnMeG65zHhugAAAAEAAAAAAAACWAAAAAAAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAAAEAAAAAAAAAAAAAAAAAAEAAAAAAQAAAAEAAAAAAACRlZHRzAAAAHGVsc3QAAAAAAAAAAQAAAlgAAAB4AAEAAAAAAlBtZGlhAAAAIG1kaGQAAAAA5zHhuucx4boAAAJYAAACWFXEAAAAAAAxaGRscgAAAAAAAAAAdmlkZQAAAAAAAAAAAAAAAENvcmUgTWVkaWEgVmlkZW8AAAAB921pbmYAAAAUdm1oZAAAAAEAAAAAAAAAAAAAACRkaW5mAAAAHGRyZWYAAAAAAAAAAQAAAAx1cmwgAAAAAQAAAbdzdGJsAAAAoXN0c2QAAAAAAAAAAQAAAJFhdmMxAAAAAAAAAAEAAAAAAAAAAAAAAAAAAAAAAEAAQABIAAAASAAAAAAAAAABAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAGP//AAAAJ2F2Y0MBZAAL/+EADCdkAAusVlDDeBBhFAEABCjuPLD9+PgAAAAACmZpZWwBAAAAAApjaHJtAAAAAAAYc3R0cwAAAAAAAAABAAAACgAAADwAAABgY3R0cwAAAAAAAAAKAAAAAQAAAHgAAAABAAABLAAAAAEAAAB4AAAAAQAAAAAAAAABAAAAPAAAAAEAAAEsAAAAAQAAAHgAAAABAAAAAAAAAAEAAAA8AAAAAQAAAHgAAAAUc3RzcwAAAAAAAAABAAAAAQAAABZzZHRwAAAAACAQEBgYEBAYGBAAAAAcc3RzYwAAAAAAAAABAAAAAQAAAAoAAAABAAAAPHN0c3oAAAAAAAAAAAAAAAoAAACGAAAAKQAAACAAAAAkAAAAHAAAACwAAAAmAAAAKAAAABUAAAAsAAAAFHN0Y28AAAAAAAAAAQAAACw=", "base64"));
    await createLibraryVideo(user.id, {
      filename: "sample.mp4", title: "Simulator clip", category: "实战",
      body: new Blob([clip]).stream(), size: clip.length,
    });
    const day = new Date("2026-11-29T00:00:00Z");
    await prisma.trip.create({
      data: {
        userId: user.id,
        title: "Weekend trip",
        entries: { create: { kind: "event", sortAt: day, happenedOn: day, body: "Walk along the shore" } },
      },
    });
    mediaDirectory = await mkdtemp(path.join(tmpdir(), "metaself-simulator-"));
    const image = path.join(mediaDirectory, "metaself-test-photo.png");
    await writeFile(image, Buffer.from("iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAIAAAD8GO2jAAAAKklEQVR42mPQSvhIU8QwasGoBaMWjFowasGoBaMWjFowasGoBaMWDBULAMqL7ExUxSMLAAAAAElFTkSuQmCC", "base64"));
    await run("xcrun", ["simctl", "bootstatus", simulator, "-b"]);
    await run("xcrun", ["simctl", "addmedia", simulator, image]);

    const content = emptyAnnualPlan();
    content[0].name = fixture.initialName;
    await saveAnnualPlanForUser(user.id, { content, version: 0 });
    proxy.listen(33403, "127.0.0.1");
    await once(proxy, "listening");

    const paths = process.env.METASELF_UI_DERIVED_DATA ? ["-derivedDataPath", process.env.METASELF_UI_DERIVED_DATA] : [];
    await run("xcodebuild", [
      "-project", "ios/MetaSelfApp.xcodeproj", "-scheme", "MetaSelfApp",
      "-destination", `id=${simulator}`, "-parallel-testing-enabled", "NO",
      "-only-testing:MetaSelfAppUITests", ...paths, "test",
    ]);
    const { photos } = await listRecentRelationPhotos(user.id);
    assert.equal(photos.length, 1);
    const video = await prisma.libraryVideo.findFirstOrThrow({ where: { userId: user.id } });
    assert.equal(video.title, "Renamed simulator clip");
    const district = await prisma.playDistrict.findFirstOrThrow({ where: { userId: user.id, district: "City park" } });
    assert.equal(district.project, "Evening stroll");
    await verifyWebViews(backend, fixture, person.id, photos[0].id, video.id);
  } finally {
    proxy.closeAllConnections();
    proxy.close();
    if (mediaDirectory) await rm(mediaDirectory, { recursive: true, force: true });
    const photos = await prisma.relationPhoto.findMany({
      where: { person: { userId: user.id } }, select: { storedName: true },
    });
    await Promise.allSettled(photos.map(({ storedName }) => unlink(photoFile(storedName))));
    const videos = await prisma.libraryVideo.findMany({ where: { userId: user.id }, select: { storedName: true } });
    await Promise.allSettled(videos.flatMap(({ storedName }) => {
      const filename = libraryVideoFile(storedName);
      return filename ? [unlink(filename)] : [];
    }));
    await prisma.user.delete({ where: { id: user.id } });
    await prisma.$disconnect();
  }
}

async function verifyWebViews(
  backend: URL, fixture: { email: string; password: string; draftName: string }, personId: string, photoId: string, videoId: string,
) {
  const signIn = new URL("/login", backend);
  const loginPage = await fetch(signIn);
  const action = (await loginPage.text()).match(/name="(\$ACTION_ID_[a-z\d]+)"/i)?.[1];
  assert.ok(action, "Expected the web login form");
  const form = new FormData();
  form.set(action, "");
  form.set("email", fixture.email);
  form.set("password", fixture.password);
  const loggedIn = await fetch(signIn, {
    method: "POST", body: form, redirect: "manual", headers: { Origin: backend.origin },
  });
  assert.equal(loggedIn.status, 303);
  const cookie = loggedIn.headers.getSetCookie().find((value) => /^(?:__Host-)?metaself-session=/.test(value));
  assert.ok(cookie, "Expected a web session cookie");
  const headers = { Cookie: cookie.split(";")[0] };
  const pages = [
    ["/", fixture.draftName],
    ["/library/family/lazy", "Quick dinner"],
    ["/library/family/kitchen", "Quick dinner"],
    ["/library/family/chores?mode=record", "Wipe the desk"],
    ["/library/family/support", "Coffee maker"],
    ["/library/article/ai", "Knowledge note from iOS"],
    ["/body/profile", "68.4"],
    ["/mind/profile", "Steady"],
    ["/work/profile", "Studio North"],
    [`/relation/photos/${personId}`, "Offline photo"],
    ["/play?tab=places", "City park"],
    [`/library/video?id=${videoId}`, "Renamed simulator clip"],
  ] as const;
  await Promise.all(pages.map(async ([route, expected]) => {
    const response = await fetch(new URL(route, backend), { headers, redirect: "manual" });
    assert.equal(response.status, 200, route);
    assert.ok((await response.text()).includes(expected), `Expected synchronized content on ${route}`);
  }));

  const photo = await fetch(new URL(`/api/relation/photo/${photoId}`, backend), { headers, redirect: "manual" });
  assert.equal(photo.status, 200);
  assert.equal(photo.headers.get("Content-Type"), "image/jpeg");
  assert.ok((await photo.arrayBuffer()).byteLength > 3);
  console.log("Web verification passed: synced plan, family plan and kitchen recipe, chore, support contact, knowledge entry, weight, mind and work profiles, photo, place and video metadata.");
}

async function run(command: string, args: string[]) {
  const child = spawn(command, args, { stdio: "inherit" });
  const [status] = await once(child, "exit");
  if (status !== 0) throw new Error(`${command} failed with status ${status}`);
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
