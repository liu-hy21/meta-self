import { NextResponse } from "next/server";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { prisma } from "@/lib/db";
import { handleMcpRequest, type JsonRpcRequest } from "@/lib/mcp/protocol";

async function resolveMcpUserId(request: Request): Promise<string | null> {
  const authHeader = request.headers.get("authorization") ?? "";
  const bearer = authHeader.startsWith("Bearer ") ? authHeader.slice(7).trim() : "";

  const configuredToken = process.env.METASELF_MCP_TOKEN?.trim();
  if (configuredToken && bearer && bearer === configuredToken) {
    const email = process.env.METASELF_MCP_USER_EMAIL?.trim();
    const user = email
      ? await prisma.user.findUnique({ where: { email }, select: { id: true } })
      : await prisma.user.findFirst({ select: { id: true }, orderBy: { createdAt: "asc" } });
    return user?.id ?? null;
  }

  try {
    const auth = await requireMobileUser(request);
    return auth.id;
  } catch {
    return null;
  }
}

export async function GET() {
  return NextResponse.json({
    name: "metaself-mcp",
    version: "1.0.0",
    protocolVersion: "2025-03-26",
    transport: "streamable-http",
    endpoint: "/api/mcp",
    auth: "Authorization: Bearer <METASELF_MCP_TOKEN or MetaSelf access token>",
  });
}

export async function POST(request: Request) {
  const userId = await resolveMcpUserId(request);
  if (!userId) {
    return NextResponse.json(
      { jsonrpc: "2.0", id: null, error: { code: -32001, message: "Unauthorized: valid Bearer token required" } },
      { status: 401 },
    );
  }

  let body: unknown;
  try {
    body = await request.json();
  } catch {
    return NextResponse.json(
      { jsonrpc: "2.0", id: null, error: { code: -32700, message: "Parse error" } },
      { status: 400 },
    );
  }

  if (Array.isArray(body)) {
    const results = (await Promise.all(body.map((item) => handleMcpRequest(item as JsonRpcRequest, userId)))).filter(
      (r) => r !== null,
    );
    return NextResponse.json(results);
  }

  const response = await handleMcpRequest(body as JsonRpcRequest, userId);
  if (response === null) {
    return new NextResponse(null, { status: 202 });
  }
  return NextResponse.json(response);
}
