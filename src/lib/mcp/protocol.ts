import { createWardrobeItemFromBase64 } from "@/lib/api-v1/wardrobe";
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

const TOOLS = [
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
          description: "Base64-encoded image bytes (JPEG, PNG, WebP, or HEIC, max 15 MB).",
        },
        mime: {
          type: "string",
          enum: ["image/jpeg", "image/png", "image/webp", "image/heic"],
          default: "image/jpeg",
          description: "Image MIME type.",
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
];

const RESOURCES = [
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
        switch (name) {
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
          default:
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
      let payload: unknown;
      if (uri === "metaself://summary") {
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
    }

    default:
      return err(id, -32601, `Method not found: ${req.method}`);
  }
}
