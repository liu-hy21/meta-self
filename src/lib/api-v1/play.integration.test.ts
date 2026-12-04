import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import bcrypt from "bcryptjs";
import { prisma } from "@/lib/db";
import { POST as login } from "@/app/api/v1/auth/login/route";

test("play API shares and updates trips, places, and rhythm notes within the signed-in account", {
  skip: process.env.METASELF_RUN_DB_TESTS !== "1",
}, async () => {
  const { GET } = await import("@/app/api/v1/play/places/route");
  const url = "http://localhost/api/v1/play/places";
  const password = "play-places-test-password";
  const passwordHash = await bcrypt.hash(password, 10);
  const user = await prisma.user.create({ data: { email: `${randomUUID()}@example.com`, passwordHash } });
  try {
    const other = await prisma.user.create({ data: { email: `${randomUUID()}@example.com`, passwordHash } });
    try {
      const firstDay = new Date("2026-11-29T00:00:00Z");
      const secondDay = new Date("2026-11-30T00:00:00Z");
      const trip = await prisma.trip.create({
        data: {
          userId: user.id,
          title: "周末旅行",
          entries: { create: [
            { sortAt: secondDay, kind: "hotel", hotelName: "山间旅馆", checkIn: secondDay },
            { sortAt: firstDay, kind: "event", body: "去海边", happenedOn: firstDay },
          ] },
        },
      });
      const foreignTrip = await prisma.trip.create({ data: { userId: other.id, title: "其他账号旅行" } });
      const district = await prisma.playDistrict.create({
        data: { userId: user.id, district: "海边", project: "散步" },
      });
      await prisma.playDistrict.create({ data: { userId: other.id, district: "其他账号地点", project: "散步" } });

      assert.equal((await GET(new Request(url))).status, 401);
      const result = await login(new Request("http://localhost/api/v1/auth/login", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ email: user.email, password }),
      }));
      assert.equal(result.status, 200);
      const { data: { accessToken } } = await result.json();
      const response = await GET(new Request(`${url}?userId=${other.id}`, {
        headers: { Authorization: `Bearer ${accessToken}` },
      }));
      assert.equal(response.status, 200);
      assert.equal(response.headers.get("Cache-Control"), "no-store");
      const { data } = await response.json();
      assert.deepEqual(data.trips.map(({ id }: { id: string }) => id), [trip.id]);
      assert.deepEqual(data.districts, [{ id: district.id, district: "海边", project: "散步" }]);
      assert.deepEqual(data.trips[0].entries.map(({ kind }: { kind: string }) => kind), ["event", "hotel"]);
      assert.equal(data.trips[0].entries[0].happenedOn, "2026-11-29");
      assert.equal(data.trips[0].entries[1].checkIn, "2026-11-30");
      const { POST: createTrip } = await import("@/app/api/v1/play/trips/route");
      const { POST: createEntry } = await import("@/app/api/v1/play/trips/[id]/entries/route");
      const { POST: createDistrict } = await import("@/app/api/v1/play/districts/route");
      const { GET: listRhythm, POST: createRhythm } = await import("@/app/api/v1/play/rhythm/route");
      const { PATCH: updateRhythm } = await import("@/app/api/v1/play/rhythm/[id]/route");
      const request = (path: string, method = "GET", body?: object) => new Request(
        "http://localhost/api/v1/play/" + path, { method, headers: {
          Authorization: `Bearer ${accessToken}`, "Content-Type": "application/json",
        }, body: body && JSON.stringify(body) },
      );
      const entry = { kind: "flight", date: "2026-11-28", origin: "重庆", destination: "北京", totalYuan: "1200.35" };
      const tripResponse = await createTrip(request("trips", "POST", { title: "返乡", traveler: "朋友" }));
      assert.equal(tripResponse.status, 200);
      const { data: createdTrip } = await tripResponse.json();
      assert.equal(createdTrip.traveler, "朋友");
      const ctx = { params: Promise.resolve({ id: createdTrip.id }) };
      assert.equal((await createEntry(request("trips/entries", "POST", { ...entry, date: "2026-02-30" }), ctx)).status, 400);
      assert.equal((await createEntry(request("trips/invalid/entries", "POST", entry), { params: Promise.resolve({ id: foreignTrip.id }) })).status, 404);
      const flight = await createEntry(request("trips/entries", "POST", entry), ctx);
      assert.equal(flight.status, 200);
      assert.equal((await flight.json()).data.totalCents, 120035);
      const hotel = await createEntry(request("trips/entries", "POST", { kind: "hotel", hotelName: "城中酒店", checkIn: "2026-11-29" }), ctx);
      assert.equal((await hotel.json()).data.checkIn, "2026-11-29");
      const event = await createEntry(request("trips/entries", "POST", { kind: "event", date: "2026-11-30", body: "看展" }), ctx);
      assert.equal((await event.json()).data.body, "看展");
      assert.equal((await createDistrict(request("districts", "POST", { district: "街区", project: "逛展" }))).status, 200);
      const rhythm = { category: "chat", title: "开场", content: "从共同话题开始" };
      const foreign = await prisma.playRhythmEntry.create({ data: { userId: other.id, ...rhythm } });
      const note = await createRhythm(request("rhythm", "POST", rhythm));
      assert.equal(note.status, 200);
      const { data: saved } = await note.json();
      assert.equal((await updateRhythm(request("rhythm", "PATCH", rhythm), { params: Promise.resolve({ id: foreign.id }) })).status, 404);
      assert.equal((await updateRhythm(request("rhythm", "PATCH", { ...rhythm, title: "共同话题" }),
        { params: Promise.resolve({ id: saved.id }) })).status, 200);
      const { data: listed } = await (await listRhythm(request("rhythm"))).json();
      assert.deepEqual(listed.map(({ id, title }: { id: string; title: string }) => ({ id, title })), [{ id: saved.id, title: "共同话题" }]);
    } finally {
      await prisma.user.delete({ where: { id: other.id } });
    }
  } finally {
    await prisma.user.delete({ where: { id: user.id } });
    await prisma.$disconnect();
  }
});
