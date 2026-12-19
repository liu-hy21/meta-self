import { speakingTools } from "@/lib/speaking/contracts";
import { runSpeaking } from "@/lib/speaking/service";
import { readFile } from "node:fs/promises";
import path from "node:path";
import { uploadDigitalAsset, uploadDigitalAssetTool } from "@/lib/mcp/digital-assets";
import { createWardrobeItemFromBase64 } from "@/lib/api-v1/wardrobe";
import { METASELF_MCP_CATALOG } from "@/lib/mcp/catalog";
import {
  addBodyMeasureLog,
  addChoreLog,
  addFinanceEntry,
  addMindLog,
  addQuote,
  addShoppingItem,
  completeChore,
  getFinanceOverview,
  listBodyLogs,
  listChores,
  listFinanceLedger,
  listIdeas,
  listKitchenEntries,
  listMindLogs,
  listQuotes,
  listSavedPlaces,
  listWorkDailyLogs,
  upsertKitchenEntry,
  upsertSavedPlace,
  upsertWorkDailyLog,
} from "@/lib/mcp/p0-domains";
import {
  addGift,
  addHomeDesignExperience,
  addRelationInteraction,
  upsertRelationPerson,
  upsertShowcaseIssue,
  upsertShowcaseProfile,
  getHomeTwin,
  getRelationPerson,
  getShowcaseOverview,
  listDigitalAssetsMetadata,
  listGifts,
  listHouseholdAssets,
  listRelationPeople,
  listWardrobeItems,
  listWorkAssetsMetadata,
  upsertHomeAsset,
  upsertHouseholdAsset,
  upsertShowcasePost,
} from "@/lib/mcp/p1-domains";
import {
  addBodyInfoLog,
  addMedicalVisit,
  addSleepLog,
  addWorkInfoLog,
  completeShoppingItem,
  getBodyProfile,
  listShoppingItems,
  listSupportContacts,
  listTechStack,
  listWorkInfoLogs,
  updateBodyDiet,
  updateBodyProfile,
  updateBodySleepHabit,
  updateWardrobeItem,
  upsertSupportContact,
  upsertTechStackItem,
} from "@/lib/mcp/p2-domains";
import { listTodayPulsesForAgent, pushTodayPulse } from "@/lib/today-pulse";
import { DOT_MCP_TOOL_NAMES, DOT_MCP_TOOLS, handleDotMcpTool } from "@/lib/mcp/dots";
import {
  OPS_MCP_RESOURCE_LIST,
  OPS_MCP_RESOURCES,
  OPS_MCP_TOOL_NAMES,
  OPS_MCP_TOOLS,
  handleOpsMcpTool,
} from "@/lib/mcp/ops";
import { recordOpsEvent } from "@/lib/ops-telemetry";
import {
  aggregateCityEvents,
  batchCreateCityEvents,
  cancelCityEvent,
  checkEventDuplicate,
  CHONGQING_DISTRICTS,
  createCityEvent,
  EVENT_CATEGORY_IDS,
  EVENT_MCP_RESOURCES,
  EVENT_STATUSES,
  getCityEvent,
  getCityEventSources,
  listCityEvents,
  PRICE_TYPES,
  searchCityEvents,
  updateCityEvent,
  type CityEventCreateInput,
  type CityEventUpdateInput,
  type ListEventsQuery,
} from "@/lib/city-events";
import {
  CARD_REGISTRY,
  exportMetaSelfAll,
  getMetaSelfCard,
  getMetaSelfHub,
  getMetaSelfOverview,
  getMetaSelfProfileSummary,
  safeJsonStringify,
  searchMetaSelf,
  type MetaSelfCardId,
  type MetaSelfHubId,
} from "@/lib/mcp/export-tree";

export interface JsonRpcRequest {
  jsonrpc: "2.0";
  id?: string | number | null;
  method: string;
  params?: Record<string, unknown>;
}

export interface JsonRpcResponse {
  jsonrpc: "2.0";
  id: string | number | null;
  result?: unknown;
  error?: { code: number; message: string; data?: unknown };
}

const PROTOCOL_VERSION = "2025-03-26";

const CARD_IDS = Object.keys(CARD_REGISTRY) as MetaSelfCardId[];
const HUB_IDS: MetaSelfHubId[] = ["family", "play", "personal"];

const PROJECT_DOC_FILES = [
  { key: "agents", filename: "AGENTS.md" },
  { key: "readme", filename: "README.md" },
  { key: "pitfalls", filename: "PITFALLS.md" },
] as const;

type ProjectDocKey = (typeof PROJECT_DOC_FILES)[number]["key"];

async function readProjectDocs(requested?: string) {
  const filter = typeof requested === "string" ? requested.trim().toLowerCase() : "all";
  const targets =
    filter === "" || filter === "all"
      ? PROJECT_DOC_FILES
      : PROJECT_DOC_FILES.filter((d) => d.key === (filter as ProjectDocKey));
  if (targets.length === 0) {
    throw new Error("doc must be one of: all, agents, readme, pitfalls");
  }
  const docs = await Promise.all(
    targets.map(async (item) => {
      const filePath = path.join(/*turbopackIgnore: true*/ process.cwd(), item.filename);
      try {
        const content = await readFile(/*turbopackIgnore: true*/ filePath, "utf8");
        return { key: item.key, filename: item.filename, exists: true, length: content.length, content };
      } catch {
        return { key: item.key, filename: item.filename, exists: false, length: 0, content: "" };
      }
    }),
  );
  return { docs };
}

const TOOLS = [
  ...speakingTools,
  {
    name: "metaself_catalog",
    description:
      "Return the complete MetaSelf MCP tool catalog, domain map, recommended handshake, and strict NO-DELETE safety policy.",
    inputSchema: {
      type: "object",
      properties: {},
      additionalProperties: false,
    },
  },
  {
    name: "metaself_get_project_docs",
    description:
      "Read MetaSelf project documentation (AGENTS.md, README.md, PITFALLS.md) directly from the server repository.",
    inputSchema: {
      type: "object",
      properties: {
        doc: {
          type: "string",
          enum: ["all", "agents", "readme", "pitfalls"],
          default: "all",
          description: "Which project document to read (defaults to 'all' to return AGENTS.md, README.md, and PITFALLS.md).",
        },
      },
      additionalProperties: false,
    },
  },
  {
    name: "metaself_profile_summary",
    description:
      "Fast, compact (~5 KB) profile summary across 家庭 / 玩转 / 个人 for an AI agent's initial handshake without pulling large raw logs.",
    inputSchema: {
      type: "object",
      properties: {},
      additionalProperties: false,
    },
  },
  {
    name: "metaself_overview",
    description:
      "Get the MetaSelf 3-hub card hierarchy (家庭 / 玩转 / 个人) with live record counts for every card.",
    inputSchema: {
      type: "object",
      properties: {},
      additionalProperties: false,
    },
  },
  {
    name: "metaself_export_all",
    description:
      "Export all MetaSelf user data structured by the 3-hub card hierarchy (family / play / personal -> cards -> data).",
    inputSchema: {
      type: "object",
      properties: {
        hubs: {
          type: "array",
          items: { type: "string", enum: HUB_IDS },
          description: "Optional list of hubs to include. Defaults to all 3 hubs.",
        },
      },
      additionalProperties: false,
    },
  },
  {
    name: "metaself_get_hub",
    description: "Get all cards and full structured data for a single hub (family, play, or personal).",
    inputSchema: {
      type: "object",
      properties: {
        hub: {
          type: "string",
          enum: HUB_IDS,
          description: "Hub identifier: family (家庭), play (玩转), or personal (个人).",
        },
      },
      required: ["hub"],
      additionalProperties: false,
    },
  },
  {
    name: "metaself_get_card",
    description: "Get full structured data for a single MetaSelf card (e.g. kitchen, finance, body, work, relation).",
    inputSchema: {
      type: "object",
      properties: {
        card: {
          type: "string",
          enum: CARD_IDS,
          description: "Card identifier.",
        },
      },
      required: ["card"],
      additionalProperties: false,
    },
  },
  {
    name: "metaself_search",
    description: "Search across all MetaSelf hubs and cards for records matching a keyword.",
    inputSchema: {
      type: "object",
      properties: {
        query: { type: "string", description: "Search keyword." },
        limit: { type: "integer", minimum: 1, maximum: 100, default: 30 },
      },
      required: ["query"],
      additionalProperties: false,
    },
  },
  {
    name: "metaself_add_wardrobe_item",
    description:
      "Add a new garment photo and metadata directly into the user's MetaSelf Wardrobe (衣橱). Accepts base64-encoded image bytes.",
    inputSchema: {
      type: "object",
      properties: {
        category: {
          type: "string",
          enum: ["outerwear", "top", "trousers", "shoes", "hat", "accessories", "other"],
          description: "Garment category (outerwear=外套, top=上衣, trousers=裤子, shoes=鞋子, hat=帽子, accessories=配饰, other=其他).",
        },
        name: {
          type: "string",
          maxLength: 60,
          description: "Garment display name (up to 60 characters).",
        },
        imageBase64: {
          type: "string",
          description: "Base64-encoded image bytes (JPEG or PNG, max 15 MB).",
        },
        mime: {
          type: "string",
          enum: ["image/jpeg", "image/png"],
          default: "image/jpeg",
          description: "Image MIME type (only JPEG and PNG are supported by iOS).",
        },
        id: {
          type: "string",
          description: "Optional UUID for idempotent retry.",
        },
        attributes: {
          type: "object",
          description:
            "Optional rich garment attributes (categoryOverride, status, subcategory, nameOverride, color, swatch, colors, pantColor, fit, length, seasonText, sleeve, thickness, wear, trouserLength, material, brand, size, comfort, remarks, liftFit, liftCm).",
        },
      },
      required: ["category", "imageBase64"],
      additionalProperties: false,
    },
  },
  // --- Chongqing Events MCP Write Tools (No physical delete) ---
  {
    name: "create_event",
    description:
      "Create a single Chongqing city event with structured fields and traceable sources. Automatically checks for duplicates and returns existing event_id if duplicated.",
    inputSchema: {
      type: "object",
      properties: {
        title: { type: "string", description: "Official event title." },
        category: { type: "string", enum: EVENT_CATEGORY_IDS, description: "Event category ID." },
        description: { type: "string", description: "Concise event description." },
        cover_url: { type: "string", nullable: true },
        start_time: { type: "string", description: "ISO-8601 start datetime." },
        end_time: { type: "string", nullable: true, description: "ISO-8601 end datetime." },
        venue: { type: "string", description: "Venue name." },
        district: { type: "string", enum: CHONGQING_DISTRICTS, description: "Chongqing central district." },
        address: { type: "string", nullable: true },
        organizer: { type: "string", nullable: true },
        price_min: { type: "number", nullable: true },
        price_max: { type: "number", nullable: true },
        price_type: { type: "string", enum: PRICE_TYPES, description: "free, paid, or unknown." },
        participation_type: { type: "string", nullable: true, enum: ["walk_in", "reservation", "ticket"] },
        registration_url: { type: "string", nullable: true },
        tags: { type: "array", items: { type: "string" } },
        status: { type: "string", enum: EVENT_STATUSES, default: "normal" },
        sources: {
          type: "array",
          items: {
            type: "object",
            properties: {
              source_name: { type: "string" },
              source_type: { type: "string", enum: ["official", "ticketing", "media", "social"] },
              source_url: { type: "string", nullable: true },
              published_at: { type: "string", nullable: true },
              verified_at: { type: "string", nullable: true },
              verification_status: { type: "string", enum: ["pending", "verified", "doubtful"] },
            },
            required: ["source_name", "source_type"],
          },
        },
      },
      required: ["title", "category", "description", "start_time", "venue", "district", "price_type"],
      additionalProperties: false,
    },
  },
  {
    name: "batch_create_events",
    description:
      "Batch-create Chongqing city events. Evaluates each item independently and returns created/duplicate/incomplete/validation_failed counts and per-item results.",
    inputSchema: {
      type: "object",
      properties: {
        events: { type: "array", items: { type: "object" } },
      },
      required: ["events"],
      additionalProperties: false,
    },
  },
  {
    name: "update_event",
    description:
      "Partially update an existing Chongqing city event by event_id. Unsubmitted fields remain unchanged; sources if provided are appended.",
    inputSchema: {
      type: "object",
      properties: {
        event_id: { type: "string" },
        title: { type: "string" },
        category: { type: "string", enum: EVENT_CATEGORY_IDS },
        description: { type: "string" },
        cover_url: { type: "string", nullable: true },
        start_time: { type: "string" },
        end_time: { type: "string", nullable: true },
        venue: { type: "string" },
        district: { type: "string", enum: CHONGQING_DISTRICTS },
        address: { type: "string", nullable: true },
        organizer: { type: "string", nullable: true },
        price_min: { type: "number", nullable: true },
        price_max: { type: "number", nullable: true },
        price_type: { type: "string", enum: PRICE_TYPES },
        participation_type: { type: "string", nullable: true },
        registration_url: { type: "string", nullable: true },
        tags: { type: "array", items: { type: "string" } },
        status: { type: "string", enum: EVENT_STATUSES },
        sources: { type: "array", items: { type: "object" } },
      },
      required: ["event_id"],
      additionalProperties: false,
    },
  },
  {
    name: "check_event_duplicate",
    description:
      "Check whether a candidate event duplicates an existing record while distinguishing different sessions of the same show.",
    inputSchema: {
      type: "object",
      properties: {
        title: { type: "string" },
        start_time: { type: "string" },
        venue: { type: "string" },
        organizer: { type: "string", nullable: true },
        registration_url: { type: "string", nullable: true },
      },
      required: ["title", "start_time", "venue"],
      additionalProperties: false,
    },
  },
  {
    name: "cancel_event",
    description: "Mark an existing Chongqing city event as cancelled (does not physically delete).",
    inputSchema: {
      type: "object",
      properties: {
        event_id: { type: "string" },
      },
      required: ["event_id"],
      additionalProperties: false,
    },
  },
  // --- Chongqing Events MCP Read Tools (Unbounded History + Future) ---
  {
    name: "get_event",
    description: "Get full structured details and sources for a specific Chongqing city event by event_id.",
    inputSchema: {
      type: "object",
      properties: { event_id: { type: "string" } },
      required: ["event_id"],
      additionalProperties: false,
    },
  },
  {
    name: "list_events",
    description:
      "Query Chongqing city events across arbitrary historical and future date ranges with flexible filters, sorting, and pagination.",
    inputSchema: {
      type: "object",
      properties: {
        start_date: { type: "string" },
        end_date: { type: "string" },
        categories: { type: "array", items: { type: "string" } },
        districts: { type: "array", items: { type: "string" } },
        price_min: { type: "number" },
        price_max: { type: "number" },
        price_type: { type: "string", enum: PRICE_TYPES },
        status: { type: "string", enum: EVENT_STATUSES },
        verification_status: { type: "string", enum: ["pending", "verified", "doubtful"] },
        tags: { type: "array", items: { type: "string" } },
        favorite_only: { type: "boolean" },
        sort_by: { type: "string", enum: ["start_time", "created_at", "price_min"] },
        sort_order: { type: "string", enum: ["asc", "desc"] },
        page: { type: "integer", minimum: 1, default: 1 },
        page_size: { type: "integer", minimum: 1, maximum: 200, default: 50 },
      },
      additionalProperties: false,
    },
  },
  {
    name: "search_events",
    description: "Keyword search across Chongqing event title, description, venue, district, organizer, and tags.",
    inputSchema: {
      type: "object",
      properties: {
        query: { type: "string" },
        limit: { type: "integer", minimum: 1, maximum: 200, default: 50 },
      },
      required: ["query"],
      additionalProperties: false,
    },
  },
  {
    name: "get_event_sources",
    description: "Get all traceable information sources for a specific event_id.",
    inputSchema: {
      type: "object",
      properties: { event_id: { type: "string" } },
      required: ["event_id"],
      additionalProperties: false,
    },
  },
  {
    name: "aggregate_events",
    description:
      "Aggregate Chongqing city event metrics (count, free_count, free_ratio, avg_price_min, favorite_count, favorite_ratio) grouped by a chosen dimension.",
    inputSchema: {
      type: "object",
      properties: {
        group_by: {
          type: "string",
          enum: ["date", "weekday", "month", "district", "category", "price_bucket", "tag"],
        },
        start_date: { type: "string" },
        end_date: { type: "string" },
        categories: { type: "array", items: { type: "string" } },
        districts: { type: "array", items: { type: "string" } },
        favorite_only: { type: "boolean" },
      },
      required: ["group_by"],
      additionalProperties: false,
    },
  },
  // --- P0 High-Frequency Life & Work Domains (READ + WRITE, STRICTLY NO DELETE) ---
  {
    name: "list_work_daily_logs",
    description: "List work daily logs (工作日报, max 1 per day) optionally filtered by YYYY-MM-DD date range.",
    inputSchema: {
      type: "object",
      properties: {
        start_date: { type: "string", description: "Optional start YYYY-MM-DD." },
        end_date: { type: "string", description: "Optional end YYYY-MM-DD." },
        limit: { type: "integer", minimum: 1, maximum: 200, default: 60 },
      },
      additionalProperties: false,
    },
  },
  {
    name: "upsert_work_daily_log",
    description: "Create or update a work daily log for a given date (defaults to today). Never deletes.",
    inputSchema: {
      type: "object",
      properties: {
        date_key: { type: "string", description: "Optional YYYY-MM-DD (defaults to today)." },
        content: { type: "string", description: "Daily work summary text." },
      },
      required: ["content"],
      additionalProperties: false,
    },
  },
  {
    name: "list_saved_places",
    description: "List saved dining restaurants (好吃的店) and/or outing places (好玩的地方).",
    inputSchema: {
      type: "object",
      properties: {
        kind: { type: "string", enum: ["dining", "outing", "all"], default: "all" },
        travel_range: { type: "string", enum: ["NEARBY", "AWAY"] },
        query: { type: "string" },
        limit: { type: "integer", minimum: 1, maximum: 200, default: 50 },
      },
      additionalProperties: false,
    },
  },
  {
    name: "upsert_saved_place",
    description: "Create or partially update a saved dining or outing place (PATCH semantics when id is given).",
    inputSchema: {
      type: "object",
      properties: {
        id: { type: "string" },
        kind: { type: "string", enum: ["dining", "outing"] },
        name: { type: "string" },
        recommendation: { type: "string", nullable: true },
        location: { type: "string", nullable: true },
        note: { type: "string", nullable: true },
        travel_range: { type: "string", enum: ["NEARBY", "AWAY"], nullable: true },
      },
      required: ["kind"],
      additionalProperties: false,
    },
  },
  {
    name: "list_kitchen_entries",
    description: "List kitchen dishes, seasonings, vegetables, meats, cleaning items, and shopping list.",
    inputSchema: {
      type: "object",
      properties: {
        kind: { type: "string", enum: ["dish", "seasoning", "vegetable", "meat", "cleaning", "shopping", "all"], default: "all" },
        limit: { type: "integer", minimum: 1, maximum: 200, default: 60 },
      },
      additionalProperties: false,
    },
  },
  {
    name: "upsert_kitchen_entry",
    description: "Create or partially update a kitchen dish, seasoning, vegetable, meat, or cleaning entry.",
    inputSchema: {
      type: "object",
      properties: {
        id: { type: "string" },
        kind: { type: "string", enum: ["dish", "seasoning", "vegetable", "meat", "cleaning"] },
        name: { type: "string" },
        difficulty: { type: "string", enum: ["LOW", "MEDIUM", "HIGH"] },
        usage_frequency: { type: "string", enum: ["HIGH", "MEDIUM", "LOW"] },
        cadence: { type: "string", enum: ["DAILY", "WEEKLY", "MONTHLY"] },
        description: { type: "string", nullable: true },
        ingredients: { type: "string", nullable: true },
        cooking_process: { type: "string", nullable: true },
      },
      required: ["kind"],
      additionalProperties: false,
    },
  },
  {
    name: "list_shopping_items",
    description: "List family shopping/restock items (optionally including completed items).",
    inputSchema: {
      type: "object",
      properties: {
        include_completed: { type: "boolean", default: false },
        limit: { type: "integer", minimum: 1, maximum: 200, default: 100 },
      },
      additionalProperties: false,
    },
  },
  {
    name: "add_shopping_item",
    description: "Add an item to the family shopping/restock list (deduplicated by normalized name).",
    inputSchema: {
      type: "object",
      properties: { name: { type: "string" } },
      required: ["name"],
      additionalProperties: false,
    },
  },
  {
    name: "complete_shopping_item",
    description: "Mark a family shopping/restock item as purchased or unpurchased (by id or exact name).",
    inputSchema: {
      type: "object",
      properties: {
        id: { type: "string" },
        name: { type: "string" },
        completed: { type: "boolean", default: true },
      },
      additionalProperties: false,
    },
  },
  {
    name: "list_chores",
    description: "List family chores by cadence and completion state.",
    inputSchema: {
      type: "object",
      properties: {
        cadence: { type: "string", enum: ["DAILY", "WEEKLY", "MONTHLY"] },
        pending_only: { type: "boolean" },
        limit: { type: "integer", minimum: 1, maximum: 200, default: 60 },
      },
      additionalProperties: false,
    },
  },
  {
    name: "add_chore_log",
    description: "Add a new family chore entry.",
    inputSchema: {
      type: "object",
      properties: {
        cadence: { type: "string", enum: ["DAILY", "WEEKLY", "MONTHLY"] },
        text: { type: "string" },
        done_on: { type: "string", description: "Optional ISO date." },
      },
      required: ["cadence", "text"],
      additionalProperties: false,
    },
  },
  {
    name: "complete_chore",
    description: "Mark an existing chore as completed or undo completion.",
    inputSchema: {
      type: "object",
      properties: {
        chore_id: { type: "string" },
        completed: { type: "boolean", default: true },
      },
      required: ["chore_id"],
      additionalProperties: false,
    },
  },
  {
    name: "list_quotes",
    description: "List saved quotes and judgments by category and keyword.",
    inputSchema: {
      type: "object",
      properties: {
        category: { type: "string", enum: ["WANG_CHUAN", "OTHER", "OWN", "JUDGMENT"] },
        query: { type: "string" },
        limit: { type: "integer", minimum: 1, maximum: 200, default: 60 },
      },
      additionalProperties: false,
    },
  },
  {
    name: "add_quote",
    description: "Add a new quote or personal judgment.",
    inputSchema: {
      type: "object",
      properties: {
        category: { type: "string", enum: ["WANG_CHUAN", "OTHER", "OWN", "JUDGMENT"] },
        text: { type: "string" },
        author: { type: "string", nullable: true },
        summary_day: { type: "string", nullable: true },
      },
      required: ["category", "text"],
      additionalProperties: false,
    },
  },
  {
    name: "list_ideas",
    description: "List idea assets (想法资产) text and metadata without raw image blobs.",
    inputSchema: {
      type: "object",
      properties: {
        query: { type: "string" },
        limit: { type: "integer", minimum: 1, maximum: 200, default: 50 },
      },
      additionalProperties: false,
    },
  },
  {
    name: "list_body_logs",
    description: "List body measurement logs (weight, body fat, circumferences) and body info notes.",
    inputSchema: {
      type: "object",
      properties: {
        start_date: { type: "string" },
        end_date: { type: "string" },
        limit: { type: "integer", minimum: 1, maximum: 200, default: 50 },
      },
      additionalProperties: false,
    },
  },
  {
    name: "get_body_profile",
    description: "Get complete body workspace: identity profile, diet, sleep habit, recent sleep logs, medical visits, exams/reimbursements metadata, and info logs.",
    inputSchema: {
      type: "object",
      properties: {},
      additionalProperties: false,
    },
  },
  {
    name: "add_body_measure_log",
    description: "Record a body measurement entry (weight_kg, body_fat_pct, chest/waist/thigh cm).",
    inputSchema: {
      type: "object",
      properties: {
        log_date: { type: "string" },
        weight_kg: { type: "number", nullable: true },
        body_fat_pct: { type: "number", nullable: true },
        chest_cm: { type: "number", nullable: true },
        waist_cm: { type: "number", nullable: true },
        thigh_cm: { type: "number", nullable: true },
      },
      additionalProperties: false,
    },
  },
  {
    name: "add_sleep_log",
    description: "Record a sleep log (sleep_start and wake_time in 24h HH:mm format) visible in the iOS Body -> Sleep tab.",
    inputSchema: {
      type: "object",
      properties: {
        sleep_start: { type: "string", description: "HH:mm (e.g. 23:30)" },
        wake_time: { type: "string", description: "HH:mm (e.g. 07:15)" },
        log_date: { type: "string", description: "YYYY-MM-DD (defaults to today CN)" },
      },
      required: ["sleep_start", "wake_time"],
      additionalProperties: false,
    },
  },
  {
    name: "add_body_info_log",
    description: "Record a free-text body info log entry (body, diet, sleep, or exam notes).",
    inputSchema: {
      type: "object",
      properties: {
        written_on: { type: "string", description: "YYYY-MM-DD or ISO timestamp" },
        body: { type: "string", nullable: true },
        diet: { type: "string", nullable: true },
        sleep: { type: "string", nullable: true },
        exam: { type: "string", nullable: true },
      },
      additionalProperties: false,
    },
  },
  {
    name: "add_medical_visit",
    description: "Record a medical/hospital visit entry (hospital, department, note, visited_on).",
    inputSchema: {
      type: "object",
      properties: {
        visited_on: { type: "string", description: "YYYY-MM-DD (defaults to today CN)" },
        hospital: { type: "string", nullable: true },
        department: { type: "string", nullable: true },
        note: { type: "string", nullable: true },
      },
      additionalProperties: false,
    },
  },
  {
    name: "update_body_profile",
    description: "Partially update body identity profile (height_cm, birth_date YYYY-MM-DD, gender, blood_type).",
    inputSchema: {
      type: "object",
      properties: {
        height_cm: { type: "number", nullable: true },
        birth_date: { type: "string", nullable: true },
        gender: { type: "string", nullable: true },
        blood_type: { type: "string", nullable: true },
      },
      additionalProperties: false,
    },
  },
  {
    name: "update_body_diet",
    description: "Partially update body diet habits (protein_foods, fat_foods, carb_foods, vitamin_foods).",
    inputSchema: {
      type: "object",
      properties: {
        protein_foods: { type: "string", nullable: true },
        fat_foods: { type: "string", nullable: true },
        carb_foods: { type: "string", nullable: true },
        vitamin_foods: { type: "string", nullable: true },
      },
      additionalProperties: false,
    },
  },
  {
    name: "update_body_sleep_habit",
    description: "Partially update typical sleep habit summary (duration_hours, bedtime, wake_time, quality).",
    inputSchema: {
      type: "object",
      properties: {
        duration_hours: { type: "number", nullable: true },
        bedtime: { type: "string", nullable: true },
        wake_time: { type: "string", nullable: true },
        quality: { type: "string", nullable: true },
      },
      additionalProperties: false,
    },
  },
  {
    name: "list_mind_logs",
    description: "List mind reflection notes and daily mood score logs.",
    inputSchema: {
      type: "object",
      properties: {
        limit: { type: "integer", minimum: 1, maximum: 200, default: 50 },
      },
      additionalProperties: false,
    },
  },
  {
    name: "add_mind_log",
    description: "Record an emotion or psyche reflection note.",
    inputSchema: {
      type: "object",
      properties: {
        emotion: { type: "string", nullable: true },
        psyche: { type: "string", nullable: true },
        written_on: { type: "string" },
      },
      additionalProperties: false,
    },
  },
  {
    name: "get_finance_overview",
    description: "Get finance profile, holdings, ledger book balances, and recent ledger entries.",
    inputSchema: {
      type: "object",
      properties: {},
      additionalProperties: false,
    },
  },
  {
    name: "list_finance_ledger",
    description: "Query finance ledger entries by date range, type (INCOME/EXPENSE/TRANSFER), and category.",
    inputSchema: {
      type: "object",
      properties: {
        start_day: { type: "string", description: "YYYY-MM-DD" },
        end_day: { type: "string", description: "YYYY-MM-DD" },
        type: { type: "string", enum: ["INCOME", "EXPENSE", "TRANSFER"] },
        category: { type: "string", enum: ["LIVING", "FOOD", "SHOPPING", "CLOTHING"] },
        limit: { type: "integer", minimum: 1, maximum: 200, default: 60 },
      },
      additionalProperties: false,
    },
  },
  // Finance MCP write is strictly restricted to EXPENSE (消费) only. Income, transfer, holdings, plans, and profile remain READ-ONLY.
  {
    name: "add_finance_expense",
    description:
      "Record a single EXPENSE (消费) entry in the finance ledger. Only EXPENSE writes are permitted via MCP; income, transfer, holdings, and all other finance records are strictly read-only.",
    inputSchema: {
      type: "object",
      properties: {
        amount_yuan: { type: "number", minimum: 0.01, maximum: 999999999.99, description: "Expense amount in RMB yuan." },
        category: {
          type: "string",
          enum: ["LIVING", "FOOD", "SHOPPING", "CLOTHING"],
          description: "Required expense category.",
        },
        day: { type: "string", description: "Expense date in YYYY-MM-DD (defaults to Beijing today)." },
        remark: { type: "string", maxLength: 240, description: "Expense description/remark." },
      },
      required: ["amount_yuan", "category"],
      additionalProperties: false,
    },
  },
  // --- P1 Assets & Deep Archive Domains (READ + WRITE, NO DELETE; Large Files Metadata-Only) ---
  {
    name: "list_household_assets",
    description: "List household assets (家庭资产) with RMB valuations and total value.",
    inputSchema: {
      type: "object",
      properties: {
        query: { type: "string" },
        limit: { type: "integer", minimum: 1, maximum: 200, default: 100 },
      },
      additionalProperties: false,
    },
  },
  {
    name: "upsert_household_asset",
    description: "Create or partially update a household asset name and RMB valuation (yuan).",
    inputSchema: {
      type: "object",
      properties: {
        id: { type: "string" },
        name: { type: "string" },
        value_yuan: { type: "number", minimum: 0 },
      },
      additionalProperties: false,
    },
  },
  {
    name: "list_gifts",
    description: "List gift ideas (礼物) for ELDERS or PARTNER.",
    inputSchema: {
      type: "object",
      properties: {
        recipient: { type: "string", enum: ["ELDERS", "PARTNER"] },
        limit: { type: "integer", minimum: 1, maximum: 200, default: 60 },
      },
      additionalProperties: false,
    },
  },
  {
    name: "add_gift",
    description: "Add a gift idea for ELDERS or PARTNER.",
    inputSchema: {
      type: "object",
      properties: {
        recipient: { type: "string", enum: ["ELDERS", "PARTNER"] },
        name: { type: "string" },
        occasion: { type: "string", nullable: true },
        note: { type: "string", nullable: true },
      },
      required: ["recipient", "name"],
      additionalProperties: false,
    },
  },
  {
    name: "list_relation_people",
    description: "List BC / relation people profiles with interaction and archive counts.",
    inputSchema: {
      type: "object",
      properties: {
        query: { type: "string" },
        limit: { type: "integer", minimum: 1, maximum: 200, default: 60 },
      },
      additionalProperties: false,
    },
  },
  {
    name: "get_relation_person",
    description: "Get a specific relation person's profile, recent interactions, and AI report titles.",
    inputSchema: {
      type: "object",
      properties: {
        person_id: { type: "string" },
        interaction_limit: { type: "integer", minimum: 1, maximum: 100, default: 25 },
      },
      required: ["person_id"],
      additionalProperties: false,
    },
  },
  {
    name: "add_relation_interaction",
    description: "Append a new interaction note and feeling score (1-10) for a relation person. Never alters chat history.",
    inputSchema: {
      type: "object",
      properties: {
        person_id: { type: "string" },
        note: { type: "string" },
        feeling_score: { type: "integer", minimum: 1, maximum: 10 },
        occurred_at: { type: "string", description: "Optional ISO datetime." },
      },
      required: ["person_id", "note", "feeling_score"],
      additionalProperties: false,
    },
  },
  {
    name: "upsert_relation_person",
    description: "Create a new character in BC or partially update (PATCH) an existing character's profile fields (birth_date, zodiac, mbti, height_cm, weight_kg, hometown, family_situation, undergraduate, graduate, major, company, job_title, kinds, note). Matches by person_id or case-insensitive name. Never deletes.",
    inputSchema: {
      type: "object",
      properties: {
        person_id: { type: "string" },
        name: { type: "string" },
        kinds: { type: "array", items: { type: "string", enum: ["FRIEND", "ROMANCE", "FAMILY", "OTHER"] } },
        birth_date: { type: ["string", "null"], description: "YYYY-MM-DD" },
        zodiac: { type: ["string", "null"] },
        mbti: { type: ["string", "null"] },
        height_cm: { type: ["number", "null"] },
        weight_kg: { type: ["number", "null"] },
        hometown: { type: ["string", "null"] },
        family_situation: { type: ["string", "null"] },
        undergraduate: { type: ["string", "null"] },
        graduate: { type: ["string", "null"] },
        major: { type: ["string", "null"] },
        company: { type: ["string", "null"] },
        job_title: { type: ["string", "null"] },
        phone: { type: ["string", "null"] },
        douyin: { type: ["string", "null"] },
        xiaohongshu: { type: ["string", "null"] },
        weibo: { type: ["string", "null"] },
        note: { type: ["string", "null"] },
      },
      additionalProperties: false,
    },
  },
  {
    name: "list_wardrobe_items",
    description: "List wardrobe garments metadata and structured attributes (no raw image blobs).",
    inputSchema: {
      type: "object",
      properties: {
        category: { type: "string" },
        query: { type: "string" },
        limit: { type: "integer", minimum: 1, maximum: 200, default: 100 },
      },
      additionalProperties: false,
    },
  },
  {
    name: "list_work_assets",
    description: "READ-ONLY metadata list of work files (工作文件库). Large files can only be uploaded in the App.",
    inputSchema: {
      type: "object",
      properties: {
        query: { type: "string" },
        limit: { type: "integer", minimum: 1, maximum: 200, default: 100 },
      },
      additionalProperties: false,
    },
  },
  uploadDigitalAssetTool,
  {
    name: "list_digital_assets",
    description: "READ-ONLY metadata list of digital assets (数字资产: 3D models, HTML, large files). Use upload_digital_asset to add files up to 10 MiB.",
    inputSchema: {
      type: "object",
      properties: {
        query: { type: "string" },
        limit: { type: "integer", minimum: 1, maximum: 200, default: 100 },
      },
      additionalProperties: false,
    },
  },
  {
    name: "get_home_twin",
    description: "Get the My Home (我的住宅) digital twin archive: profile, rooms, home assets, design principles, and checklist.",
    inputSchema: {
      type: "object",
      properties: {},
      additionalProperties: false,
    },
  },
  {
    name: "upsert_home_asset",
    description: "Create or partially update a residential furniture/appliance/fixture/material asset inside My Home.",
    inputSchema: {
      type: "object",
      properties: {
        id: { type: "string" },
        name: { type: "string" },
        category: { type: "string", enum: ["furniture", "appliance", "fixture", "material"] },
        room_id: { type: "string" },
        brand: { type: "string" },
        model: { type: "string" },
        dimensions: { type: "string" },
        price: { type: "string" },
        material: { type: "string" },
        color: { type: "string" },
        experience: { type: "string" },
        relocation_reuse: { type: "string" },
        reuse_verdict: { type: "string", enum: ["keep", "conditional", "leaveBehind", "pending"] },
      },
      additionalProperties: false,
    },
  },
  {
    name: "add_home_design_experience",
    description: "Add a structured renovation design experience into My Home.",
    inputSchema: {
      type: "object",
      properties: {
        title: { type: "string" },
        summary: { type: "string" },
        principle: { type: "string" },
        applicable_condition: { type: "string" },
        pros: { type: "string" },
        cons: { type: "string" },
        reuse_intent: { type: "string", enum: ["keepUsing", "refineThenUse", "avoidNextTime", "observing"] },
      },
      required: ["title", "principle"],
      additionalProperties: false,
    },
  },
  {
    name: "get_showcase_overview",
    description: "Get Showcase (展示面) 85/15 ratio health, platform profiles, posts, copies, BGM, and experience inspiration pool.",
    inputSchema: {
      type: "object",
      properties: {},
      additionalProperties: false,
    },
  },
  {
    name: "upsert_showcase_post",
    description: "Create or partially update a Showcase post draft/record.",
    inputSchema: {
      type: "object",
      properties: {
        id: { type: "string" },
        platform: { type: "string", enum: ["wechat", "xiaohongshu", "douyin"] },
        content_type: { type: "string", enum: ["scenery", "portrait"] },
        status: { type: "string", enum: ["draft", "published"] },
        title: { type: "string" },
        caption: { type: "string" },
        single_signal: { type: "string" },
        availability_hook: { type: "string" },
        retouch_notes: { type: "string" },
      },
      additionalProperties: false,
    },
  },
  {
    name: "upsert_showcase_issue",
    description: "Create or update a Showcase issue (展示面问题) under open/resolved status (no delete).",
    inputSchema: {
      type: "object",
      properties: {
        id: { type: "string" },
        title: { type: "string" },
        detail: { type: "string" },
        platform: { type: "string", enum: ["wechat", "xiaohongshu", "douyin"], nullable: true },
        status: { type: "string", enum: ["open", "resolved"] },
      },
      additionalProperties: false,
    },
  },
  {
    name: "upsert_showcase_profile",
    description: "Update a Showcase platform profile (nickname, bio, tone_notes) for wechat/xiaohongshu/douyin.",
    inputSchema: {
      type: "object",
      properties: {
        platform: { type: "string", enum: ["wechat", "xiaohongshu", "douyin"] },
        nickname: { type: "string" },
        bio: { type: "string" },
        tone_notes: { type: "string" },
      },
      required: ["platform"],
      additionalProperties: false,
    },
  },
  // --- P2 Safe Domain Completion (Support, Work Logs/Tech Stack, Wardrobe Metadata) ---
  {
    name: "list_support_contacts",
    description: "List family device customer support contacts (客服).",
    inputSchema: {
      type: "object",
      properties: {
        query: { type: "string" },
        limit: { type: "integer", minimum: 1, maximum: 200, default: 100 },
      },
      additionalProperties: false,
    },
  },
  {
    name: "upsert_support_contact",
    description: "Create or update a family device customer support contact (by id or device name).",
    inputSchema: {
      type: "object",
      properties: {
        id: { type: "string" },
        device: { type: "string" },
        contact: { type: "string", nullable: true },
      },
      required: ["device"],
      additionalProperties: false,
    },
  },
  {
    name: "list_work_info_logs",
    description: "List work reflection info logs (occasion, outcome, next_change).",
    inputSchema: {
      type: "object",
      properties: { limit: { type: "integer", minimum: 1, maximum: 200, default: 50 } },
      additionalProperties: false,
    },
  },
  {
    name: "add_work_info_log",
    description: "Add a work reflection info log (occasion, outcome, next_change).",
    inputSchema: {
      type: "object",
      properties: {
        written_on: { type: "string" },
        occasion: { type: "string", nullable: true },
        outcome: { type: "string", nullable: true },
        next_change: { type: "string", nullable: true },
      },
      additionalProperties: false,
    },
  },
  {
    name: "list_tech_stack",
    description: "List personal tech stack items grouped by status (PROFICIENT/LEARNING/DEPRECATED).",
    inputSchema: {
      type: "object",
      properties: {},
      additionalProperties: false,
    },
  },
  {
    name: "upsert_tech_stack_item",
    description: "Create or update a tech stack item by name.",
    inputSchema: {
      type: "object",
      properties: {
        name: { type: "string" },
        status: { type: "string", enum: ["PROFICIENT", "LEARNING", "DEPRECATED"] },
        note: { type: "string", nullable: true },
      },
      required: ["name", "status"],
      additionalProperties: false,
    },
  },
  {
    name: "update_wardrobe_item",
    description: "Partially update a wardrobe item's metadata (name, category, attributes). Does not modify the image.",
    inputSchema: {
      type: "object",
      properties: {
        id: { type: "string" },
        name: { type: "string", nullable: true },
        category: { type: "string" },
        attributes: { type: "object" },
      },
      required: ["id"],
      additionalProperties: false,
    },
  },
  // --- Today Non-Linear Proactive Pulse (Push to Today Screen) ---
  {
    name: "push_today_pulse",
    description:
      "Push a concise, high-signal proactive recommendation card to the user's Today screen (今天). Use sparingly only when cross-domain synthesis warrants immediate attention.",
    inputSchema: {
      type: "object",
      properties: {
        title: { type: "string", maxLength: 80 },
        body: { type: "string", maxLength: 280 },
        target_card: {
          type: "string",
          nullable: true,
          enum: [
            "kitchen", "chores", "support", "renovation", "gifts", "householdAssets",
            "finance", "workflow", "english", "places", "quotes", "wardrobe",
            "body", "mind", "work", "ideas", "digitalAssets", "relation",
          ],
          description: "Optional module identifier to open when tapped.",
        },
        priority: { type: "integer", minimum: 1, maximum: 100, default: 60 },
        ttl_hours: { type: "integer", minimum: 1, maximum: 168, default: 36 },
        source_agent: { type: "string", default: "agent" },
      },
      required: ["title", "body"],
      additionalProperties: false,
    },
  },
  {
    name: "list_today_pulses",
    description: "List active and past Today pulse cards along with user feedback (useful/dismissed) to calibrate future triggers.",
    inputSchema: {
      type: "object",
      properties: {
        status: { type: "string", enum: ["active", "useful", "dismissed", "all"], default: "all" },
        limit: { type: "integer", minimum: 1, maximum: 100, default: 30 },
      },
      additionalProperties: false,
    },
  },
  ...DOT_MCP_TOOLS,
  ...OPS_MCP_TOOLS,
];

const RESOURCES = [
  {
    uri: "metaself://catalog",
    name: "MetaSelf Agent MCP Catalog",
    description: "Complete Agent handbook: all read/write tools, domain map, and strict NO-DELETE safety policy.",
    mimeType: "application/json",
  },
  {
    uri: "metaself://docs",
    name: "MetaSelf Project Docs (AGENTS / README / PITFALLS)",
    description: "Live contents of AGENTS.md, README.md, and PITFALLS.md from the MetaSelf repository.",
    mimeType: "application/json",
  },
  ...OPS_MCP_RESOURCE_LIST,
  {
    uri: "metaself://summary",
    name: "MetaSelf Profile Summary",
    description: "Fast compact (~5 KB) user profile summary for AI initial handshake.",
    mimeType: "application/json",
  },
  {
    uri: "metaself://overview",
    name: "MetaSelf Overview",
    description: "3-hub card hierarchy and record counts across 家庭 / 玩转 / 个人.",
    mimeType: "application/json",
  },
  {
    uri: "metaself://export/all",
    name: "MetaSelf Full Export",
    description: "Complete MetaSelf dataset structured by hub and card hierarchy.",
    mimeType: "application/json",
  },
  {
    uri: "metaself://hub/family",
    name: "MetaSelf Hub: 家庭",
    description: "All cards under 家庭 (kitchen, chores, support, gifts, household_assets).",
    mimeType: "application/json",
  },
  {
    uri: "metaself://hub/play",
    name: "MetaSelf Hub: 玩转",
    description: "All cards under 玩转 (finance, places, quotes, wardrobe, library).",
    mimeType: "application/json",
  },
  {
    uri: "metaself://hub/personal",
    name: "MetaSelf Hub: 个人",
    description: "All cards under 个人 (body, mind, work, ideas, relation, annual_plan).",
    mimeType: "application/json",
  },
  {
    uri: "event://schema",
    name: "Chongqing Events Schema",
    description: "Required and optional fields for Chongqing city events and sources.",
    mimeType: "application/json",
  },
  {
    uri: "event://categories",
    name: "Chongqing Events Categories",
    description: "Canonical 9 event categories dictionary.",
    mimeType: "application/json",
  },
  {
    uri: "event://districts",
    name: "Chongqing Central Districts",
    description: "Canonical 9 Chongqing central districts dictionary.",
    mimeType: "application/json",
  },
  {
    uri: "event://data-dictionary",
    name: "Chongqing Events Data Dictionary",
    description: "Field semantics, enum definitions, and lifecycle rules.",
    mimeType: "application/json",
  },
  {
    uri: "event://quality-rules",
    name: "Chongqing Events Quality & Deduplication Rules",
    description: "Data collection, verification, exclusion, and deduplication rules.",
    mimeType: "application/json",
  },
];

function ok(id: string | number | null, result: unknown): JsonRpcResponse {
  return { jsonrpc: "2.0", id, result };
}

function err(id: string | number | null, code: number, message: string, data?: unknown): JsonRpcResponse {
  return { jsonrpc: "2.0", id, error: { code, message, data } };
}

function toolJson(payload: unknown) {
  return {
    content: [
      {
        type: "text",
        text: safeJsonStringify(payload, 2),
      },
    ],
  };
}

export async function handleMcpRequest(req: JsonRpcRequest, userId: string): Promise<JsonRpcResponse | null> {
  if (!req || typeof req !== "object" || Array.isArray(req) || typeof req.method !== "string") {
    return err(null, -32600, "Invalid Request: expected JSON-RPC object with string method");
  }
  const startedAt = Date.now();
  const res = await dispatchMcpRequest(req, userId);
  if (res !== null && req.method !== "notifications/initialized" && req.method !== "notifications/cancelled") {
    const durationMs = Date.now() - startedAt;
    const isErr = Boolean(res.error) || Boolean((res.result as { isError?: boolean } | undefined)?.isError);
    let eventName = `mcp.${req.method.replace("/", "_")}`;
    const props: Record<string, unknown> = { method: req.method };
    if (req.method === "tools/call") {
      eventName = "mcp.tool_call";
      props.tool = typeof req.params?.name === "string" ? req.params.name : "unknown";
      if (req.params?.arguments && typeof req.params.arguments === "object") {
        props.argKeys = Object.keys(req.params.arguments as Record<string, unknown>).slice(0, 16);
      }
    } else if (req.method === "resources/read") {
      eventName = "mcp.resource_read";
      props.uri = typeof req.params?.uri === "string" ? req.params.uri : "unknown";
    }
    recordOpsEvent({
      userId,
      source: "mcp",
      category: "tool",
      name: eventName,
      level: isErr ? "error" : (durationMs >= 2000 ? "warn" : "info"),
      module: "mcp",
      success: !isErr,
      durationMs,
      errorCode: res.error ? String(res.error.code) : (isErr ? "TOOL_ERROR" : null),
      props,
    });
  }
  return res;
}

async function dispatchMcpRequest(req: JsonRpcRequest, userId: string): Promise<JsonRpcResponse | null> {
  const id = req.id ?? null;

  if (req.method === "notifications/initialized" || req.method === "notifications/cancelled") {
    return null;
  }

  switch (req.method) {
    case "initialize":
      return ok(id, {
        protocolVersion: PROTOCOL_VERSION,
        capabilities: {
          tools: { listChanged: false },
          resources: { subscribe: false, listChanged: false },
        },
        serverInfo: {
          name: "metaself-mcp",
          version: "1.0.0",
        },
      });

    case "ping":
      return ok(id, {});

    case "tools/list":
      return ok(id, { tools: TOOLS });

    case "tools/call": {
      const name = typeof req.params?.name === "string" ? req.params.name : "";
      const args = (req.params?.arguments ?? {}) as Record<string, unknown>;

      try {
        if (speakingTools.some(t => t.name === name)) return ok(id, toolJson(await runSpeaking(userId, name, args)));
        switch (name) {
          case "metaself_catalog": {
            return ok(id, toolJson(METASELF_MCP_CATALOG));
          }
          case "metaself_get_project_docs": {
            const data = await readProjectDocs(typeof args.doc === "string" ? args.doc : "all");
            return ok(id, toolJson(data));
          }
          case "metaself_profile_summary": {
            const data = await getMetaSelfProfileSummary(userId);
            return ok(id, toolJson(data));
          }
          case "metaself_overview": {
            const data = await getMetaSelfOverview(userId);
            return ok(id, toolJson(data));
          }
          case "metaself_export_all": {
            const rawHubs = Array.isArray(args.hubs)
              ? args.hubs.filter((h): h is MetaSelfHubId => typeof h === "string" && HUB_IDS.includes(h as MetaSelfHubId))
              : undefined;
            const data = await exportMetaSelfAll(userId, rawHubs);
            return ok(id, toolJson(data));
          }
          case "metaself_get_hub": {
            const hub = args.hub;
            if (typeof hub !== "string" || !HUB_IDS.includes(hub as MetaSelfHubId)) {
              return err(id, -32602, `Invalid hub: expected one of ${HUB_IDS.join(", ")}`);
            }
            const data = await getMetaSelfHub(userId, hub as MetaSelfHubId);
            return ok(id, toolJson(data));
          }
          case "metaself_get_card": {
            const card = args.card;
            if (typeof card !== "string" || !CARD_IDS.includes(card as MetaSelfCardId)) {
              return err(id, -32602, `Invalid card: expected one of ${CARD_IDS.join(", ")}`);
            }
            const data = await getMetaSelfCard(userId, card as MetaSelfCardId);
            return ok(id, toolJson(data));
          }
          case "metaself_search": {
            const query = typeof args.query === "string" ? args.query : "";
            const limit = typeof args.limit === "number" ? Math.max(1, Math.min(100, Math.floor(args.limit))) : 30;
            const data = await searchMetaSelf(userId, query, limit);
            return ok(id, toolJson(data));
          }
          case "metaself_add_wardrobe_item": {
            const category = typeof args.category === "string" ? args.category : "";
            const imageBase64 = typeof args.imageBase64 === "string" ? args.imageBase64 : "";
            const itemName = typeof args.name === "string" ? args.name : undefined;
            const mime = typeof args.mime === "string" ? args.mime : "image/jpeg";
            const itemId = typeof args.id === "string" ? args.id : undefined;
            const attributes =
              args.attributes && typeof args.attributes === "object" && !Array.isArray(args.attributes)
                ? (args.attributes as Record<string, unknown>)
                : undefined;
            if (!category || !imageBase64) {
              return err(id, -32602, "category and imageBase64 are required");
            }
            const created = await createWardrobeItemFromBase64(userId, {
              id: itemId,
              category,
              name: itemName,
              imageBase64,
              mime,
              attributes,
            });
            return ok(id, toolJson(created));
          }
          case "create_event": {
            const result = await createCityEvent(userId, args as unknown as CityEventCreateInput);
            return ok(id, toolJson(result));
          }
          case "batch_create_events": {
            const events = Array.isArray(args.events) ? (args.events as CityEventCreateInput[]) : [];
            const result = await batchCreateCityEvents(userId, events);
            return ok(id, toolJson(result));
          }
          case "update_event": {
            const result = await updateCityEvent(userId, args as unknown as CityEventUpdateInput);
            return ok(id, toolJson(result));
          }
          case "check_event_duplicate": {
            const result = await checkEventDuplicate(userId, {
              title: typeof args.title === "string" ? args.title : "",
              start_time: typeof args.start_time === "string" ? args.start_time : "",
              venue: typeof args.venue === "string" ? args.venue : "",
              organizer: typeof args.organizer === "string" ? args.organizer : null,
              registration_url: typeof args.registration_url === "string" ? args.registration_url : null,
            });
            return ok(id, toolJson(result));
          }
          case "cancel_event": {
            const eventId = typeof args.event_id === "string" ? args.event_id : "";
            if (!eventId) return err(id, -32602, "event_id is required");
            const result = await cancelCityEvent(userId, eventId);
            return ok(id, toolJson(result));
          }
          case "get_event": {
            const eventId = typeof args.event_id === "string" ? args.event_id : "";
            if (!eventId) return err(id, -32602, "event_id is required");
            const result = await getCityEvent(userId, eventId);
            return ok(id, toolJson(result ?? { error: "not_found" }));
          }
          case "list_events": {
            const result = await listCityEvents(userId, args as unknown as ListEventsQuery);
            return ok(id, toolJson(result));
          }
          case "search_events": {
            const query = typeof args.query === "string" ? args.query : "";
            const limit = typeof args.limit === "number" ? args.limit : 50;
            const result = await searchCityEvents(userId, query, limit);
            return ok(id, toolJson(result));
          }
          case "get_event_sources": {
            const eventId = typeof args.event_id === "string" ? args.event_id : "";
            if (!eventId) return err(id, -32602, "event_id is required");
            const result = await getCityEventSources(userId, eventId);
            return ok(id, toolJson(result ?? { error: "not_found" }));
          }
          case "aggregate_events": {
            const groupBy = args.group_by as "date" | "weekday" | "month" | "district" | "category" | "price_bucket" | "tag";
            const result = await aggregateCityEvents(userId, groupBy, args as unknown as ListEventsQuery);
            return ok(id, toolJson(result));
          }
          case "list_work_daily_logs":
            return ok(id, toolJson(await listWorkDailyLogs(userId, args as never)));
          case "upsert_work_daily_log":
            return ok(id, toolJson(await upsertWorkDailyLog(userId, args as never)));
          case "list_saved_places":
            return ok(id, toolJson(await listSavedPlaces(userId, args as never)));
          case "upsert_saved_place":
            return ok(id, toolJson(await upsertSavedPlace(userId, args as never)));
          case "list_kitchen_entries":
            return ok(id, toolJson(await listKitchenEntries(userId, args as never)));
          case "upsert_kitchen_entry":
            return ok(id, toolJson(await upsertKitchenEntry(userId, args as never)));
          case "list_shopping_items":
            return ok(id, toolJson(await listShoppingItems(userId, args as never)));
          case "add_shopping_item":
            return ok(id, toolJson(await addShoppingItem(userId, args as never)));
          case "complete_shopping_item":
            return ok(id, toolJson(await completeShoppingItem(userId, args as never)));
          case "list_chores":
            return ok(id, toolJson(await listChores(userId, args as never)));
          case "add_chore_log":
            return ok(id, toolJson(await addChoreLog(userId, args as never)));
          case "complete_chore":
            return ok(id, toolJson(await completeChore(userId, args as never)));
          case "list_quotes":
            return ok(id, toolJson(await listQuotes(userId, args as never)));
          case "add_quote":
            return ok(id, toolJson(await addQuote(userId, args as never)));
          case "list_ideas":
            return ok(id, toolJson(await listIdeas(userId, args as never)));
          case "list_body_logs":
            return ok(id, toolJson(await listBodyLogs(userId, args as never)));
          case "get_body_profile":
            return ok(id, toolJson(await getBodyProfile(userId)));
          case "add_body_measure_log":
            return ok(id, toolJson(await addBodyMeasureLog(userId, args as never)));
          case "add_sleep_log":
            return ok(id, toolJson(await addSleepLog(userId, args as never)));
          case "add_body_info_log":
            return ok(id, toolJson(await addBodyInfoLog(userId, args as never)));
          case "add_medical_visit":
            return ok(id, toolJson(await addMedicalVisit(userId, args as never)));
          case "update_body_profile":
            return ok(id, toolJson(await updateBodyProfile(userId, args as never)));
          case "update_body_diet":
            return ok(id, toolJson(await updateBodyDiet(userId, args as never)));
          case "update_body_sleep_habit":
            return ok(id, toolJson(await updateBodySleepHabit(userId, args as never)));
          case "list_mind_logs":
            return ok(id, toolJson(await listMindLogs(userId, args as never)));
          case "add_mind_log":
            return ok(id, toolJson(await addMindLog(userId, args as never)));
          case "get_finance_overview":
            return ok(id, toolJson(await getFinanceOverview(userId)));
          case "list_finance_ledger":
            return ok(id, toolJson(await listFinanceLedger(userId, args as never)));
          case "add_finance_expense":
            return ok(id, toolJson(await addFinanceEntry(userId, { ...(args as Record<string, unknown>), type: "EXPENSE" } as never)));
          case "list_household_assets":
            return ok(id, toolJson(await listHouseholdAssets(userId, args as never)));
          case "upsert_household_asset":
            return ok(id, toolJson(await upsertHouseholdAsset(userId, args as never)));
          case "list_gifts":
            return ok(id, toolJson(await listGifts(userId, args as never)));
          case "add_gift":
            return ok(id, toolJson(await addGift(userId, args as never)));
          case "list_relation_people":
            return ok(id, toolJson(await listRelationPeople(userId, args as never)));
          case "get_relation_person":
            return ok(id, toolJson(await getRelationPerson(userId, args as never)));
          case "add_relation_interaction":
            return ok(id, toolJson(await addRelationInteraction(userId, args as never)));
          case "upsert_relation_person":
            return ok(id, toolJson(await upsertRelationPerson(userId, args as never)));
          case "list_wardrobe_items":
            return ok(id, toolJson(await listWardrobeItems(userId, args as never)));
          case "list_work_assets":
            return ok(id, toolJson(await listWorkAssetsMetadata(userId, args as never)));
          case "upload_digital_asset":
            return ok(id, toolJson(await uploadDigitalAsset(userId, args)));
          case "list_digital_assets":
            return ok(id, toolJson(await listDigitalAssetsMetadata(userId, args as never)));
          case "get_home_twin":
            return ok(id, toolJson(await getHomeTwin(userId)));
          case "upsert_home_asset":
            return ok(id, toolJson(await upsertHomeAsset(userId, args as never)));
          case "add_home_design_experience":
            return ok(id, toolJson(await addHomeDesignExperience(userId, args as never)));
          case "get_showcase_overview":
            return ok(id, toolJson(await getShowcaseOverview(userId)));
          case "upsert_showcase_post":
            return ok(id, toolJson(await upsertShowcasePost(userId, args as never)));
          case "upsert_showcase_issue":
            return ok(id, toolJson(await upsertShowcaseIssue(userId, args as never)));
          case "upsert_showcase_profile":
            return ok(id, toolJson(await upsertShowcaseProfile(userId, args as never)));
          case "list_support_contacts":
            return ok(id, toolJson(await listSupportContacts(userId, args as never)));
          case "upsert_support_contact":
            return ok(id, toolJson(await upsertSupportContact(userId, args as never)));
          case "list_work_info_logs":
            return ok(id, toolJson(await listWorkInfoLogs(userId, args as never)));
          case "add_work_info_log":
            return ok(id, toolJson(await addWorkInfoLog(userId, args as never)));
          case "list_tech_stack":
            return ok(id, toolJson(await listTechStack(userId)));
          case "upsert_tech_stack_item":
            return ok(id, toolJson(await upsertTechStackItem(userId, args as never)));
          case "update_wardrobe_item":
            return ok(id, toolJson(await updateWardrobeItem(userId, args as never)));
          case "push_today_pulse":
            return ok(id, toolJson(await pushTodayPulse(userId, args as never)));
          case "list_today_pulses":
            return ok(id, toolJson(await listTodayPulsesForAgent(userId, args as never)));
          default:
            if (DOT_MCP_TOOL_NAMES.has(name)) {
              return ok(id, toolJson(await handleDotMcpTool(userId, name, args)));
            }
            if (OPS_MCP_TOOL_NAMES.has(name)) {
              return ok(id, toolJson(await handleOpsMcpTool(userId, name, args)));
            }
            return err(id, -32601, `Unknown tool: ${name}`);
        }
      } catch (e) {
        const message = e instanceof Error ? e.message : "Tool execution failed";
        return ok(id, {
          isError: true,
          content: [{ type: "text", text: message }],
        });
      }
    }

    case "resources/list":
      return ok(id, { resources: RESOURCES });

    case "resources/read": {
      const uri = typeof req.params?.uri === "string" ? req.params.uri : "";
      try {
        let payload: unknown;
        if (uri === "metaself://catalog") {
          payload = METASELF_MCP_CATALOG;
        } else if (uri === "metaself://docs") {
          payload = await readProjectDocs("all");
        } else if (uri === "metaself://summary") {
          payload = await getMetaSelfProfileSummary(userId);
        } else if (uri === "metaself://overview") {
          payload = await getMetaSelfOverview(userId);
        } else if (uri === "metaself://export/all") {
          payload = await exportMetaSelfAll(userId);
        } else if (uri === "metaself://hub/family") {
          payload = await getMetaSelfHub(userId, "family");
        } else if (uri === "metaself://hub/play") {
          payload = await getMetaSelfHub(userId, "play");
        } else if (uri === "metaself://hub/personal") {
          payload = await getMetaSelfHub(userId, "personal");
        } else if (uri.startsWith("metaself://card/")) {
          const card = uri.slice("metaself://card/".length) as MetaSelfCardId;
          if (!CARD_IDS.includes(card)) {
            return err(id, -32602, `Unknown card resource: ${uri}`);
          }
          payload = await getMetaSelfCard(userId, card);
        } else if (uri in EVENT_MCP_RESOURCES) {
          payload = EVENT_MCP_RESOURCES[uri as keyof typeof EVENT_MCP_RESOURCES];
        } else if (uri in OPS_MCP_RESOURCES) {
          payload = OPS_MCP_RESOURCES[uri];
        } else {
          return err(id, -32602, `Unknown resource URI: ${uri}`);
        }

        return ok(id, {
          contents: [
            {
              uri,
              mimeType: "application/json",
              text: safeJsonStringify(payload, 2),
            },
          ],
        });
      } catch (e) {
        const message = e instanceof Error ? e.message : "Failed to read resource";
        return err(id, -32603, message);
      }
    }

    default:
      return err(id, -32601, `Method not found: ${req.method}`);
  }
}
