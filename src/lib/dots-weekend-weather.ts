import { Prisma } from "@prisma/client";
import { addCalendarDays, calendarPartsInTimezone, mondayIndexInTimezone } from "@/lib/dates";
import { prisma } from "@/lib/db";
import { recordOpsEvent } from "@/lib/ops-telemetry";

export const WEEKEND_WEATHER_STATE_KEY = "dot_weekend_weather_state";
export const DOT_WEATHER_LOCATION_KEY = "dot_weather_location";

const DEFAULT_TIMEZONE = process.env.APP_TIMEZONE ?? "Asia/Shanghai";
const DEFAULT_CITY = process.env.DOT_WEATHER_CITY?.trim() || "重庆";
const DEFAULT_LAT = parseFiniteNumber(process.env.DOT_WEATHER_LAT, 29.56);
const DEFAULT_LON = parseFiniteNumber(process.env.DOT_WEATHER_LON, 106.55);

const DAYTIME_START_HOUR = 8;
const DAYTIME_END_HOUR = 22; // exclusive (08:00..21:59)
const LAZY_CHECK_COOLDOWN_MS = 5 * 60 * 1000;

export type WeekendWeatherStage = "friday" | "saturday" | "saturday_update" | "sunday";
export type WeatherSkyGroup = "sunny" | "cloudy" | "fog" | "rain" | "snow" | "thunder";

export interface WeatherLocation {
  city: string;
  latitude: number;
  longitude: number;
  timeZone: string;
}

export interface QuietHoursConfig {
  enabled: boolean;
  startHour: number;
  endHour: number;
}

export interface WeekendDaySummary {
  date: string; // YYYY-MM-DD
  weekdayLabel: "周六" | "周日";
  weatherCode: number;
  condition: string; // e.g. 晴（大太阳）、多云、阴天、小雨
  skyGroup: WeatherSkyGroup;
  tempMin: number; // °C rounded
  tempMax: number; // °C rounded
  precipProbMax: number; // 0..100 integer
  precipSumMm: number; // mm rounded to 1 decimal
  avgDayCloudCover: number | null; // 0..100
  willRain: boolean;
  rainLikelihood: "大概率下雨" | "可能下雨" | "小概率零星" | "基本不下雨";
  rainWindow: string | null; // e.g. "14:00–17:00" or "全天多时段"
}

export interface WeekendForecast {
  city: string;
  timeZone: string;
  weekendKey: string; // Saturday YYYY-MM-DD
  saturday: WeekendDaySummary;
  sunday: WeekendDaySummary;
  fetchedAt: string;
}

export interface DayDigest {
  skyGroup: WeatherSkyGroup;
  willRain: boolean;
  precipProbMax: number;
  tempMin: number;
  tempMax: number;
}

export interface WeekendWeatherState {
  weekendKey: string;
  sentStages: WeekendWeatherStage[];
  lastDigest?: {
    saturday: DayDigest;
    sunday: DayDigest;
  };
  latestForecast?: WeekendForecast;
  lastSentAt?: string;
}

export interface OpenMeteoResponse {
  timezone?: string;
  daily?: {
    time?: string[];
    weather_code?: Array<number | null>;
    temperature_2m_max?: Array<number | null>;
    temperature_2m_min?: Array<number | null>;
    precipitation_probability_max?: Array<number | null>;
    precipitation_sum?: Array<number | null>;
  };
  hourly?: {
    time?: string[];
    weather_code?: Array<number | null>;
    temperature_2m?: Array<number | null>;
    precipitation_probability?: Array<number | null>;
    precipitation?: Array<number | null>;
    cloud_cover?: Array<number | null>;
  };
}

export interface WeekendTimingDecision {
  shouldCheck: boolean;
  stage: WeekendWeatherStage | null;
  weekendKey: string;
  saturdayDate: string;
  sundayDate: string;
  reason: string;
}

const lastLazyAttempt = new Map<string, number>();
const inFlightChecks = new Map<string, Promise<CheckWeekendWeatherResult>>();

function parseFiniteNumber(raw: string | undefined, fallback: number): number {
  if (!raw) return fallback;
  const n = Number(raw);
  return Number.isFinite(n) ? n : fallback;
}

function pad2(n: number): string {
  return String(n).padStart(2, "0");
}

function formatDateKey(parts: { year: number; month: number; day: number }): string {
  return `${parts.year}-${pad2(parts.month)}-${pad2(parts.day)}`;
}

export function hourInTimezone(date: Date, timeZone: string): number {
  const hourStr = new Intl.DateTimeFormat("en-GB", {
    timeZone,
    hour: "2-digit",
    hour12: false,
  }).format(date);
  const parsed = Number(hourStr);
  // Some runtimes format midnight as "24"
  return Number.isFinite(parsed) ? parsed % 24 : 0;
}

export function isInsideQuietHours(hour: number, quietHours: QuietHoursConfig): boolean {
  if (!quietHours.enabled) return false;
  const start = ((Math.floor(quietHours.startHour) % 24) + 24) % 24;
  const end = ((Math.floor(quietHours.endHour) % 24) + 24) % 24;
  if (start === end) return false;
  if (start < end) {
    return hour >= start && hour < end;
  }
  // Overnight quiet hours (e.g. 23 -> 8)
  return hour >= start || hour < end;
}

function parseQuietHours(raw: unknown): QuietHoursConfig {
  if (!raw || typeof raw !== "object") {
    return { enabled: false, startHour: 23, endHour: 8 };
  }
  const obj = raw as Record<string, unknown>;
  return {
    enabled: Boolean(obj.enabled),
    startHour: typeof obj.startHour === "number" ? Math.max(0, Math.min(23, Math.floor(obj.startHour))) : 23,
    endHour: typeof obj.endHour === "number" ? Math.max(0, Math.min(23, Math.floor(obj.endHour))) : 8,
  };
}

function parseState(raw: unknown): WeekendWeatherState | null {
  if (!raw || typeof raw !== "object") return null;
  const obj = raw as Record<string, unknown>;
  if (typeof obj.weekendKey !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(obj.weekendKey)) {
    return null;
  }
  const sentStages = Array.isArray(obj.sentStages)
    ? obj.sentStages.filter(
        (s): s is WeekendWeatherStage =>
          s === "friday" || s === "saturday" || s === "saturday_update" || s === "sunday",
      )
    : [];
  const rawDigest = obj.lastDigest as Record<string, unknown> | undefined;
  const lastDigest =
    rawDigest && isDayDigest(rawDigest.saturday) && isDayDigest(rawDigest.sunday)
      ? { saturday: rawDigest.saturday, sunday: rawDigest.sunday }
      : undefined;
  const rawLatest = obj.latestForecast as WeekendForecast | undefined;
  const latestForecast =
    rawLatest &&
    typeof rawLatest.city === "string" &&
    rawLatest.saturday &&
    typeof rawLatest.saturday.weatherCode === "number" &&
    rawLatest.sunday &&
    typeof rawLatest.sunday.weatherCode === "number"
      ? rawLatest
      : undefined;
  return {
    weekendKey: obj.weekendKey,
    sentStages,
    lastDigest,
    latestForecast,
    lastSentAt: typeof obj.lastSentAt === "string" ? obj.lastSentAt : undefined,
  };
}

export async function getLatestWeekendWeather(userId: string): Promise<WeekendForecast | null> {
  const doc = await prisma.userJsonDocument
    .findUnique({
      where: { userId_docKey: { userId, docKey: WEEKEND_WEATHER_STATE_KEY } },
    })
    .catch(() => null);
  const state = parseState(doc?.payload);
  return state?.latestForecast ?? null;
}

function isDayDigest(val: unknown): val is DayDigest {
  if (!val || typeof val !== "object") return false;
  const obj = val as Record<string, unknown>;
  return (
    typeof obj.skyGroup === "string" &&
    typeof obj.willRain === "boolean" &&
    typeof obj.precipProbMax === "number" &&
    typeof obj.tempMin === "number" &&
    typeof obj.tempMax === "number"
  );
}

export function resolveUpcomingWeekend(
  now: Date,
  timeZone: string,
): { mondayIdx: number; saturdayDate: string; sundayDate: string } {
  const parts = calendarPartsInTimezone(now, timeZone);
  const mondayIdx = mondayIndexInTimezone(now, timeZone); // Mon=0 .. Fri=4, Sat=5, Sun=6
  const deltaToSat = mondayIdx === 6 ? -1 : 5 - mondayIdx;
  const sat = addCalendarDays(parts.year, parts.month, parts.day, deltaToSat);
  const sun = addCalendarDays(sat.year, sat.month, sat.day, 1);
  return {
    mondayIdx,
    saturdayDate: formatDateKey(sat),
    sundayDate: formatDateKey(sun),
  };
}

export function evaluateWeekendWeatherTiming(
  now: Date,
  timeZone: string,
  quietHours: QuietHoursConfig,
  state: WeekendWeatherState | null,
  options: { force?: boolean } = {},
): WeekendTimingDecision {
  const { mondayIdx, saturdayDate, sundayDate } = resolveUpcomingWeekend(now, timeZone);
  const weekendKey = saturdayDate;
  const sentStages = state && state.weekendKey === weekendKey ? state.sentStages : [];

  if (options.force) {
    const stage: WeekendWeatherStage =
      mondayIdx === 5 ? "saturday" : mondayIdx === 6 ? "sunday" : "friday";
    return {
      shouldCheck: true,
      stage,
      weekendKey,
      saturdayDate,
      sundayDate,
      reason: "forced",
    };
  }

  const hour = hourInTimezone(now, timeZone);
  if (hour < DAYTIME_START_HOUR || hour >= DAYTIME_END_HOUR) {
    return {
      shouldCheck: false,
      stage: null,
      weekendKey,
      saturdayDate,
      sundayDate,
      reason: "outside_daytime_window",
    };
  }

  if (isInsideQuietHours(hour, quietHours)) {
    return {
      shouldCheck: false,
      stage: null,
      weekendKey,
      saturdayDate,
      sundayDate,
      reason: "quiet_hours",
    };
  }

  // Friday: primary pre-weekend planning reminder
  if (mondayIdx === 4) {
    if (sentStages.includes("friday")) {
      return {
        shouldCheck: false,
        stage: null,
        weekendKey,
        saturdayDate,
        sundayDate,
        reason: "already_sent_friday",
      };
    }
    return {
      shouldCheck: true,
      stage: "friday",
      weekendKey,
      saturdayDate,
      sundayDate,
      reason: "friday_window",
    };
  }

  // Saturday: send if missed on Friday, or check for material forecast change once
  if (mondayIdx === 5) {
    if (sentStages.length === 0) {
      return {
        shouldCheck: true,
        stage: "saturday",
        weekendKey,
        saturdayDate,
        sundayDate,
        reason: "saturday_initial",
      };
    }
    if (sentStages.includes("saturday") || sentStages.includes("saturday_update")) {
      return {
        shouldCheck: false,
        stage: null,
        weekendKey,
        saturdayDate,
        sundayDate,
        reason: "already_sent_saturday",
      };
    }
    return {
      shouldCheck: true,
      stage: "saturday_update",
      weekendKey,
      saturdayDate,
      sundayDate,
      reason: "saturday_change_check",
    };
  }

  // Sunday: fallback only if neither Friday nor Saturday was delivered
  if (mondayIdx === 6) {
    if (sentStages.length > 0) {
      return {
        shouldCheck: false,
        stage: null,
        weekendKey,
        saturdayDate,
        sundayDate,
        reason: "already_sent_this_weekend",
      };
    }
    return {
      shouldCheck: true,
      stage: "sunday",
      weekendKey,
      saturdayDate,
      sundayDate,
      reason: "sunday_fallback",
    };
  }

  // Mon–Thu: too early for this weekend's forecast
  return {
    shouldCheck: false,
    stage: null,
    weekendKey,
    saturdayDate,
    sundayDate,
    reason: "not_weekend_window",
  };
}

export function describeWmoCode(
  code: number,
  avgDayCloudCover: number | null,
): { condition: string; skyGroup: WeatherSkyGroup } {
  switch (code) {
    case 0:
      return { condition: avgDayCloudCover !== null && avgDayCloudCover < 25 ? "大太阳 · 晴" : "晴", skyGroup: "sunny" };
    case 1:
      return { condition: avgDayCloudCover !== null && avgDayCloudCover < 30 ? "大太阳 · 晴间少云" : "晴间多云", skyGroup: "sunny" };
    case 2:
      return { condition: "多云", skyGroup: "cloudy" };
    case 3:
      return { condition: "阴天", skyGroup: "cloudy" };
    case 45:
    case 48:
      return { condition: "雾", skyGroup: "fog" };
    case 51:
      return { condition: "小毛毛雨", skyGroup: "rain" };
    case 53:
      return { condition: "毛毛雨", skyGroup: "rain" };
    case 55:
      return { condition: "浓毛毛雨", skyGroup: "rain" };
    case 56:
    case 57:
      return { condition: "冻毛毛雨", skyGroup: "rain" };
    case 61:
      return { condition: "小雨", skyGroup: "rain" };
    case 63:
      return { condition: "中雨", skyGroup: "rain" };
    case 65:
      return { condition: "大雨", skyGroup: "rain" };
    case 66:
    case 67:
      return { condition: "冻雨", skyGroup: "rain" };
    case 71:
      return { condition: "小雪", skyGroup: "snow" };
    case 73:
      return { condition: "中雪", skyGroup: "snow" };
    case 75:
      return { condition: "大雪", skyGroup: "snow" };
    case 77:
      return { condition: "阵雪粒", skyGroup: "snow" };
    case 80:
      return { condition: "小阵雨", skyGroup: "rain" };
    case 81:
      return { condition: "阵雨", skyGroup: "rain" };
    case 82:
      return { condition: "强阵雨", skyGroup: "rain" };
    case 85:
      return { condition: "小阵雪", skyGroup: "snow" };
    case 86:
      return { condition: "强阵雪", skyGroup: "snow" };
    case 95:
      return { condition: "雷阵雨", skyGroup: "thunder" };
    case 96:
    case 99:
      return { condition: "雷阵雨伴冰雹", skyGroup: "thunder" };
    default:
      if (avgDayCloudCover !== null) {
        if (avgDayCloudCover < 25) return { condition: "大太阳 · 晴", skyGroup: "sunny" };
        if (avgDayCloudCover >= 80) return { condition: "阴天", skyGroup: "cloudy" };
      }
      return { condition: "多云", skyGroup: "cloudy" };
  }
}

function formatRainWindow(rainyHours: number[]): string | null {
  if (rainyHours.length === 0) return null;
  const sorted = [...new Set(rainyHours)].sort((a, b) => a - b);
  if (sorted.length >= 9) return "全天多时段";

  const ranges: Array<[number, number]> = [];
  let start = sorted[0];
  let end = sorted[0];
  for (let i = 1; i < sorted.length; i++) {
    const h = sorted[i];
    if (h === end + 1) {
      end = h;
    } else {
      ranges.push([start, end]);
      start = h;
      end = h;
    }
  }
  ranges.push([start, end]);

  // Keep up to 2 most notable windows
  return ranges
    .slice(0, 2)
    .map(([s, e]) => `${pad2(s)}:00–${pad2(Math.min(23, e + 1))}:00`)
    .join("、");
}

export function buildDaySummary(
  payload: OpenMeteoResponse,
  dateKey: string,
  weekdayLabel: "周六" | "周日",
): WeekendDaySummary {
  const dailyTimes = payload.daily?.time ?? [];
  const idx = dailyTimes.indexOf(dateKey);
  if (idx < 0) {
    throw new Error(`Open-Meteo response missing daily data for ${dateKey}`);
  }

  const dailyCode = payload.daily?.weather_code?.[idx];
  const dailyMax = payload.daily?.temperature_2m_max?.[idx];
  const dailyMin = payload.daily?.temperature_2m_min?.[idx];
  const dailyProb = payload.daily?.precipitation_probability_max?.[idx];
  const dailySum = payload.daily?.precipitation_sum?.[idx];

  const hourlyTimes = payload.hourly?.time ?? [];
  const hourlyProbs = payload.hourly?.precipitation_probability ?? [];
  const hourlyPrecip = payload.hourly?.precipitation ?? [];
  const hourlyCloud = payload.hourly?.cloud_cover ?? [];
  const hourlyTemps = payload.hourly?.temperature_2m ?? [];

  const rainyHours: number[] = [];
  const dayClouds: number[] = [];
  const dayTemps: number[] = [];
  let dayMaxProb = 0;

  for (let i = 0; i < hourlyTimes.length; i++) {
    const iso = hourlyTimes[i];
    if (typeof iso !== "string" || !iso.startsWith(`${dateKey}T`)) continue;
    const hour = Number(iso.slice(11, 13));
    if (!Number.isFinite(hour)) continue;

    const prob = typeof hourlyProbs[i] === "number" ? (hourlyProbs[i] as number) : 0;
    const precip = typeof hourlyPrecip[i] === "number" ? (hourlyPrecip[i] as number) : 0;
    const cloud = typeof hourlyCloud[i] === "number" ? (hourlyCloud[i] as number) : null;
    const temp = typeof hourlyTemps[i] === "number" ? (hourlyTemps[i] as number) : null;

    if (temp !== null) dayTemps.push(temp);

    if (hour >= 8 && hour <= 20 && cloud !== null) {
      dayClouds.push(cloud);
    }

    if (hour >= 7 && hour <= 22) {
      if (prob > dayMaxProb) dayMaxProb = prob;
      if (prob >= 40 || precip >= 0.2) {
        rainyHours.push(hour);
      }
    }
  }

  const avgDayCloudCover =
    dayClouds.length > 0 ? Math.round(dayClouds.reduce((a, b) => a + b, 0) / dayClouds.length) : null;
  const code = typeof dailyCode === "number" ? dailyCode : 2;
  const { condition, skyGroup } = describeWmoCode(code, avgDayCloudCover);

  const precipProbMax = Math.max(
    0,
    Math.min(100, Math.round(Math.max(typeof dailyProb === "number" ? dailyProb : 0, dayMaxProb))),
  );
  const precipSumMm = Math.round(Math.max(0, typeof dailySum === "number" ? dailySum : 0) * 10) / 10;

  const tempMinRaw =
    typeof dailyMin === "number" ? dailyMin : dayTemps.length > 0 ? Math.min(...dayTemps) : null;
  const tempMaxRaw =
    typeof dailyMax === "number" ? dailyMax : dayTemps.length > 0 ? Math.max(...dayTemps) : null;
  if (tempMinRaw === null || tempMaxRaw === null) {
    throw new Error(`Open-Meteo response missing temperature for ${dateKey}`);
  }

  const isRainCode = skyGroup === "rain" || skyGroup === "thunder";
  const willRain = isRainCode || precipProbMax >= 40 || precipSumMm >= 0.5;
  let rainLikelihood: WeekendDaySummary["rainLikelihood"];
  if (precipProbMax >= 70 || precipSumMm >= 2) {
    rainLikelihood = "大概率下雨";
  } else if (willRain) {
    rainLikelihood = "可能下雨";
  } else if (precipProbMax >= 20 || precipSumMm >= 0.1) {
    rainLikelihood = "小概率零星";
  } else {
    rainLikelihood = "基本不下雨";
  }

  const rainWindow = willRain ? formatRainWindow(rainyHours) : null;

  return {
    date: dateKey,
    weekdayLabel,
    weatherCode: code,
    condition,
    skyGroup,
    tempMin: Math.round(tempMinRaw),
    tempMax: Math.round(tempMaxRaw),
    precipProbMax,
    precipSumMm,
    avgDayCloudCover,
    willRain,
    rainLikelihood,
    rainWindow,
  };
}

export function toDigest(day: WeekendDaySummary): DayDigest {
  return {
    skyGroup: day.skyGroup,
    willRain: day.willRain,
    precipProbMax: day.precipProbMax,
    tempMin: day.tempMin,
    tempMax: day.tempMax,
  };
}

function isDayMateriallyDifferent(prev: DayDigest, curr: DayDigest): boolean {
  if (prev.willRain !== curr.willRain) return true;
  if (prev.skyGroup !== curr.skyGroup) return true;
  if (Math.abs(prev.precipProbMax - curr.precipProbMax) >= 20) return true;
  if (Math.abs(prev.tempMax - curr.tempMax) >= 3) return true;
  if (Math.abs(prev.tempMin - curr.tempMin) >= 3) return true;
  return false;
}

export function shouldSendSaturdayUpdate(
  previous: { saturday: DayDigest; sunday: DayDigest } | undefined,
  current: WeekendForecast,
): boolean {
  if (!previous) return true;
  return (
    isDayMateriallyDifferent(previous.saturday, toDigest(current.saturday)) ||
    isDayMateriallyDifferent(previous.sunday, toDigest(current.sunday))
  );
}

function shortDate(dateKey: string): string {
  const m = Number(dateKey.slice(5, 7));
  const d = Number(dateKey.slice(8, 10));
  return `${m}/${d}`;
}

function formatDayLine(day: WeekendDaySummary): string {
  const rainPart = day.rainWindow
    ? `${day.rainLikelihood}（${day.precipProbMax}%，${day.rainWindow}）`
    : `${day.rainLikelihood}（${day.precipProbMax}%）`;
  const precipNote = day.precipSumMm >= 0.5 ? `，约 ${day.precipSumMm} mm` : "";
  return `- **${day.weekdayLabel}（${shortDate(day.date)}）**：${day.condition}，${rainPart}，**${day.tempMin}–${day.tempMax}°C**${precipNote}`;
}

function buildTip(forecast: WeekendForecast, onlySunday: boolean): string {
  const sat = forecast.saturday;
  const sun = forecast.sunday;
  if (onlySunday) {
    if (sun.willRain) return "今天出门记得带伞。";
    if (sun.skyGroup === "sunny") return "今天光线很好，适合安排户外活动。";
    return "今天基本无雨，适合出门走走。";
  }
  if (sat.willRain && sun.willRain) return "两天都可能下雨，出门记得带伞，优先安排室内活动。";
  if (sat.willRain && !sun.willRain) return "周六带伞，周日更适合安排室外活动。";
  if (!sat.willRain && sun.willRain) return "周六更适合出门，周日记得带伞。";
  if (sat.skyGroup === "sunny" && sun.skyGroup === "sunny") return "两天都是好天气，适合户外安排。";
  return "周末基本无雨，适合正常安排外出。";
}

export function formatWeekendWeatherMessage(
  forecast: WeekendForecast,
  stage: WeekendWeatherStage,
): { title: string; summary: string; content: string } {
  const onlySunday = stage === "sunday";
  const prefix = stage === "saturday_update" ? "周末天气有更新" : "本周末天气";

  if (onlySunday) {
    const title = `周日天气 · ${forecast.city}`;
    const line = formatDayLine(forecast.sunday);
    const tip = buildTip(forecast, true);
    return {
      title,
      summary: `周日${forecast.sunday.condition} ${forecast.sunday.tempMin}–${forecast.sunday.tempMax}°C，降雨 ${forecast.sunday.precipProbMax}%`,
      content: `**${title}**（${shortDate(forecast.sunday.date)}）\n\n${line}\n\n${tip}`,
    };
  }

  const title = `${prefix} · ${forecast.city}`;
  const header = `**${title}**（${shortDate(forecast.saturday.date)} 周六 – ${shortDate(forecast.sunday.date)} 周日）`;
  const satLine = formatDayLine(forecast.saturday);
  const sunLine = formatDayLine(forecast.sunday);
  const tip = buildTip(forecast, false);

  return {
    title,
    summary: `周六${forecast.saturday.condition} ${forecast.saturday.precipProbMax}% · 周日${forecast.sunday.condition} ${forecast.sunday.precipProbMax}%`,
    content: `${header}\n\n${satLine}\n${sunLine}\n\n${tip}`,
  };
}

export async function fetchOpenMeteoWeekendForecast(
  location: WeatherLocation,
  saturdayDate: string,
  sundayDate: string,
  now: Date = new Date(),
): Promise<WeekendForecast> {
  const url = new URL("https://api.open-meteo.com/v1/forecast");
  url.searchParams.set("latitude", String(Math.round(location.latitude * 100) / 100));
  url.searchParams.set("longitude", String(Math.round(location.longitude * 100) / 100));
  url.searchParams.set(
    "daily",
    "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,precipitation_sum",
  );
  url.searchParams.set(
    "hourly",
    "weather_code,temperature_2m,precipitation_probability,precipitation,cloud_cover",
  );
  url.searchParams.set("timezone", location.timeZone);
  url.searchParams.set("forecast_days", "10");

  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 10_000);
  let payload: OpenMeteoResponse;
  try {
    const resp = await fetch(url.toString(), {
      signal: controller.signal,
      headers: { Accept: "application/json" },
      cache: "no-store",
    });
    if (!resp.ok) {
      throw new Error(`Open-Meteo HTTP ${resp.status}`);
    }
    payload = (await resp.json()) as OpenMeteoResponse;
  } finally {
    clearTimeout(timeout);
  }

  return {
    city: location.city,
    timeZone: location.timeZone,
    weekendKey: saturdayDate,
    saturday: buildDaySummary(payload, saturdayDate, "周六"),
    sunday: buildDaySummary(payload, sundayDate, "周日"),
    fetchedAt: now.toISOString(),
  };
}

async function resolveUserLocation(userId: string): Promise<WeatherLocation> {
  const doc = await prisma.userJsonDocument
    .findUnique({
      where: { userId_docKey: { userId, docKey: DOT_WEATHER_LOCATION_KEY } },
    })
    .catch(() => null);
  const raw = doc?.payload && typeof doc.payload === "object" ? (doc.payload as Record<string, unknown>) : null;
  const city = typeof raw?.city === "string" && raw.city.trim() ? raw.city.trim() : DEFAULT_CITY;
  const latitude = typeof raw?.latitude === "number" && Number.isFinite(raw.latitude) ? raw.latitude : DEFAULT_LAT;
  const longitude = typeof raw?.longitude === "number" && Number.isFinite(raw.longitude) ? raw.longitude : DEFAULT_LON;
  const timeZone = typeof raw?.timeZone === "string" && raw.timeZone.trim() ? raw.timeZone.trim() : DEFAULT_TIMEZONE;
  return { city, latitude, longitude, timeZone };
}

export interface CheckWeekendWeatherResult {
  sent: boolean;
  reason: string;
  stage?: WeekendWeatherStage;
  weekendKey?: string;
  messageId?: string;
}

export async function checkAndPostWeekendWeather(
  userId: string,
  options: { force?: boolean; now?: Date } = {},
): Promise<CheckWeekendWeatherResult> {
  const inflight = inFlightChecks.get(userId);
  if (inflight && !options.force) return inflight;

  const task = (async (): Promise<CheckWeekendWeatherResult> => {
    const now = options.now ?? new Date();
    const [profile, stateDoc, location] = await Promise.all([
      prisma.dotProfile.findUnique({ where: { userId }, select: { quietHoursJson: true } }),
      prisma.userJsonDocument.findUnique({
        where: { userId_docKey: { userId, docKey: WEEKEND_WEATHER_STATE_KEY } },
      }),
      resolveUserLocation(userId),
    ]);

    if (!profile) {
      return { sent: false, reason: "no_dot_profile" };
    }

    const quietHours = parseQuietHours(profile.quietHoursJson);
    const state = parseState(stateDoc?.payload);
    const decision = evaluateWeekendWeatherTiming(now, location.timeZone, quietHours, state, {
      force: options.force,
    });

    if (!decision.shouldCheck || !decision.stage) {
      return { sent: false, reason: decision.reason, weekendKey: decision.weekendKey };
    }

    const forecast = await fetchOpenMeteoWeekendForecast(
      location,
      decision.saturdayDate,
      decision.sundayDate,
      now,
    );

    if (
      decision.stage === "saturday_update" &&
      !options.force &&
      !shouldSendSaturdayUpdate(state?.lastDigest, forecast)
    ) {
      const nextState: WeekendWeatherState = {
        weekendKey: decision.weekendKey,
        sentStages: Array.from(new Set([...(state?.sentStages ?? []), "saturday"])),
        lastDigest: state?.lastDigest ?? {
          saturday: toDigest(forecast.saturday),
          sunday: toDigest(forecast.sunday),
        },
        latestForecast: forecast,
        lastSentAt: state?.lastSentAt,
      };
      await prisma.userJsonDocument.upsert({
        where: { userId_docKey: { userId, docKey: WEEKEND_WEATHER_STATE_KEY } },
        create: {
          userId,
          docKey: WEEKEND_WEATHER_STATE_KEY,
          payload: nextState as unknown as Prisma.InputJsonValue,
        },
        update: {
          payload: nextState as unknown as Prisma.InputJsonValue,
        },
      });
      return { sent: false, reason: "no_material_change", weekendKey: decision.weekendKey };
    }

    const formatted = formatWeekendWeatherMessage(forecast, decision.stage);

    const activity = await prisma.dotActivity.create({
      data: {
        userId,
        title: formatted.title,
        summary: formatted.summary,
        status: "completed",
        source: "system",
        toolStepsJson: [] as Prisma.InputJsonValue,
        startedAt: now,
        finishedAt: now,
      },
    });

    const msg = await prisma.dotMessage.create({
      data: {
        userId,
        role: "assistant",
        kind: "weekend_weather",
        content: formatted.content,
        activityId: activity.id,
        toolStepsJson: [] as Prisma.InputJsonValue,
      },
    });

    const prevStages = state && state.weekendKey === decision.weekendKey ? state.sentStages : [];
    const nextState: WeekendWeatherState = {
      weekendKey: decision.weekendKey,
      sentStages: Array.from(new Set([...prevStages, decision.stage])),
      lastDigest: {
        saturday: toDigest(forecast.saturday),
        sunday: toDigest(forecast.sunday),
      },
      latestForecast: forecast,
      lastSentAt: now.toISOString(),
    };

    await prisma.userJsonDocument.upsert({
      where: { userId_docKey: { userId, docKey: WEEKEND_WEATHER_STATE_KEY } },
      create: {
        userId,
        docKey: WEEKEND_WEATHER_STATE_KEY,
        payload: nextState as unknown as Prisma.InputJsonValue,
      },
      update: {
        payload: nextState as unknown as Prisma.InputJsonValue,
      },
    });

    recordOpsEvent({
      userId,
      source: "dots",
      category: "system",
      name: "dots.weekend_weather.sent",
      module: "dots",
      success: true,
      props: {
        stage: decision.stage,
        city: location.city,
        weekendKey: decision.weekendKey,
        satProb: forecast.saturday.precipProbMax,
        sunProb: forecast.sunday.precipProbMax,
      },
    });

    return {
      sent: true,
      reason: decision.reason,
      stage: decision.stage,
      weekendKey: decision.weekendKey,
      messageId: msg.id,
    };
  })();

  if (!options.force) {
    inFlightChecks.set(userId, task);
  }
  try {
    return await task;
  } finally {
    if (inFlightChecks.get(userId) === task) {
      inFlightChecks.delete(userId);
    }
  }
}

/** Non-blocking lazy check triggered when the user opens Dots. */
export function scheduleLazyWeekendWeatherCheck(userId: string): void {
  const nowMs = Date.now();
  const prev = lastLazyAttempt.get(userId) ?? 0;
  if (nowMs - prev < LAZY_CHECK_COOLDOWN_MS) return;
  lastLazyAttempt.set(userId, nowMs);

  void checkAndPostWeekendWeather(userId).catch((err) => {
    console.warn("[dots-weekend-weather] lazy check failed:", err instanceof Error ? err.message : String(err));
  });
}
