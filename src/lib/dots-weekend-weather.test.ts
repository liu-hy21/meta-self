import assert from "node:assert/strict";
import { test } from "node:test";
import {
  buildDaySummary,
  describeWmoCode,
  evaluateWeekendWeatherTiming,
  formatWeekendWeatherMessage,
  isInsideQuietHours,
  shouldSendSaturdayUpdate,
  toDigest,
  type OpenMeteoResponse,
} from "./dots-weekend-weather";

const TZ = "Asia/Shanghai";

function samplePayload(): OpenMeteoResponse {
  const satHours = Array.from({ length: 24 }, (_, h) => `2026-12-19T${String(h).padStart(2, "0")}:00`);
  const sunHours = Array.from({ length: 24 }, (_, h) => `2026-12-20T${String(h).padStart(2, "0")}:00`);
  return {
    timezone: TZ,
    daily: {
      time: ["2026-12-19", "2026-12-20"],
      weather_code: [61, 0],
      temperature_2m_max: [11.2, 16.4],
      temperature_2m_min: [6.8, 7.1],
      precipitation_probability_max: [80, 5],
      precipitation_sum: [4.2, 0],
    },
    hourly: {
      time: [...satHours, ...sunHours],
      precipitation_probability: [
        ...satHours.map((_, h) => (h >= 13 && h <= 16 ? 80 : 15)),
        ...sunHours.map(() => 5),
      ],
      precipitation: [
        ...satHours.map((_, h) => (h >= 13 && h <= 16 ? 1.0 : 0)),
        ...sunHours.map(() => 0),
      ],
      cloud_cover: [
        ...satHours.map(() => 95),
        ...sunHours.map(() => 10),
      ],
      temperature_2m: [
        ...satHours.map(() => 9),
        ...sunHours.map(() => 13),
      ],
    },
  };
}

test("quiet hours handles overnight and disabled states", () => {
  assert.equal(isInsideQuietHours(23, { enabled: true, startHour: 23, endHour: 8 }), true);
  assert.equal(isInsideQuietHours(2, { enabled: true, startHour: 23, endHour: 8 }), true);
  assert.equal(isInsideQuietHours(8, { enabled: true, startHour: 23, endHour: 8 }), false);
  assert.equal(isInsideQuietHours(22, { enabled: true, startHour: 23, endHour: 8 }), false);
  assert.equal(isInsideQuietHours(23, { enabled: false, startHour: 23, endHour: 8 }), false);
  assert.equal(isInsideQuietHours(13, { enabled: true, startHour: 12, endHour: 14 }), true);
});

test("evaluateWeekendWeatherTiming picks the right send window", () => {
  const noQuiet = { enabled: false, startHour: 23, endHour: 8 };

  // Thursday afternoon -> too early
  const thu = evaluateWeekendWeatherTiming(new Date("2026-12-17T15:00:00+08:00"), TZ, noQuiet, null);
  assert.equal(thu.shouldCheck, false);
  assert.equal(thu.reason, "not_weekend_window");

  // Friday 07:30 -> outside daytime window
  const friEarly = evaluateWeekendWeatherTiming(new Date("2026-12-18T07:30:00+08:00"), TZ, noQuiet, null);
  assert.equal(friEarly.shouldCheck, false);
  assert.equal(friEarly.reason, "outside_daytime_window");

  // Friday 10:00 -> primary send
  const fri = evaluateWeekendWeatherTiming(new Date("2026-12-18T10:00:00+08:00"), TZ, noQuiet, null);
  assert.equal(fri.shouldCheck, true);
  assert.equal(fri.stage, "friday");
  assert.equal(fri.weekendKey, "2026-12-19");

  // Friday already sent -> skip
  const friDone = evaluateWeekendWeatherTiming(new Date("2026-12-18T16:00:00+08:00"), TZ, noQuiet, {
    weekendKey: "2026-12-19",
    sentStages: ["friday"],
  });
  assert.equal(friDone.shouldCheck, false);

  // Saturday initial when Friday missed
  const satMiss = evaluateWeekendWeatherTiming(new Date("2026-12-19T11:20:00+08:00"), TZ, noQuiet, null);
  assert.equal(satMiss.shouldCheck, true);
  assert.equal(satMiss.stage, "saturday");

  // Saturday change check when Friday was sent
  const satUpdate = evaluateWeekendWeatherTiming(new Date("2026-12-19T09:00:00+08:00"), TZ, noQuiet, {
    weekendKey: "2026-12-19",
    sentStages: ["friday"],
  });
  assert.equal(satUpdate.shouldCheck, true);
  assert.equal(satUpdate.stage, "saturday_update");

  // Sunday fallback when nothing was sent
  const sunFallback = evaluateWeekendWeatherTiming(new Date("2026-12-20T09:00:00+08:00"), TZ, noQuiet, null);
  assert.equal(sunFallback.shouldCheck, true);
  assert.equal(sunFallback.stage, "sunday");

  // Sunday skip when already sent on Saturday
  const sunSkip = evaluateWeekendWeatherTiming(new Date("2026-12-20T09:00:00+08:00"), TZ, noQuiet, {
    weekendKey: "2026-12-19",
    sentStages: ["saturday"],
  });
  assert.equal(sunSkip.shouldCheck, false);

  // Respects quiet hours even during daytime
  const quiet = evaluateWeekendWeatherTiming(
    new Date("2026-12-18T13:00:00+08:00"),
    TZ,
    { enabled: true, startHour: 12, endHour: 14 },
    null,
  );
  assert.equal(quiet.shouldCheck, false);
  assert.equal(quiet.reason, "quiet_hours");
});

test("buildDaySummary and formatWeekendWeatherMessage include rain, probability, sky and temperature", () => {
  const payload = samplePayload();
  const sat = buildDaySummary(payload, "2026-12-19", "周六");
  const sun = buildDaySummary(payload, "2026-12-20", "周日");

  assert.equal(sat.willRain, true);
  assert.equal(sat.precipProbMax, 80);
  assert.equal(sat.rainWindow, "13:00–17:00");
  assert.equal(sat.tempMin, 7);
  assert.equal(sat.tempMax, 11);

  assert.equal(sun.willRain, false);
  assert.equal(sun.precipProbMax, 5);
  assert.equal(sun.condition, "大太阳 · 晴");
  assert.equal(sun.tempMin, 7);
  assert.equal(sun.tempMax, 16);

  assert.equal(describeWmoCode(3, 95).condition, "阴天");

  const forecast = {
    city: "重庆",
    timeZone: TZ,
    weekendKey: "2026-12-19",
    saturday: sat,
    sunday: sun,
    fetchedAt: "2026-12-18T02:00:00.000Z",
  };
  const msg = formatWeekendWeatherMessage(forecast, "friday");
  assert.match(msg.content, /周六/);
  assert.match(msg.content, /周日/);
  assert.match(msg.content, /80%/);
  assert.match(msg.content, /13:00–17:00/);
  assert.match(msg.content, /大太阳/);
  assert.match(msg.content, /7–11°C/);
  assert.match(msg.content, /7–16°C/);

  // Same digest -> no Saturday update
  assert.equal(
    shouldSendSaturdayUpdate({ saturday: toDigest(sat), sunday: toDigest(sun) }, forecast),
    false,
  );
  // Significant probability change -> trigger Saturday update
  assert.equal(
    shouldSendSaturdayUpdate(
      { saturday: { ...toDigest(sat), precipProbMax: 50 }, sunday: toDigest(sun) },
      forecast,
    ),
    true,
  );
});
