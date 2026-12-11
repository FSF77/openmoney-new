// Auto-extracted from functions/api/[[route]].js
import { corsHeaders, jsonResponse } from "../http.js";
import { executeMcpTool, handleJsonRpcRequest, logMcpDiagnostic } from "../mcp.js";

export async function handleMcpRoutes(ctx) {
  const { request, env, url, path, origin, isPublicOrAi } = ctx;
  const { userId, claims } = ctx;
  // ==========================================================================
  // 11.1 GET /api/mcp/sse (Transporte MCP Server-Sent Events)
  // ==========================================================================
  if (path === "/api/mcp/sse" && request.method === "GET") {
    if (!env.SYNC) {
      return jsonResponse(
        { error: "Durable Object de sincronização não vinculado." },
        503,
        origin
      );
    }
    const doId = env.SYNC.idFromName(userId);
    const stub = env.SYNC.get(doId);
    return stub.fetch(request);
  }

  // ==========================================================================
  // 11.2 POST /api/mcp/messages (Mensagens JSON-RPC para sessão SSE ativa)
  // ==========================================================================
  if (path === "/api/mcp/messages" && request.method === "POST") {
    const sessionId = url.searchParams.get("sessionId");
    const body = await request.json().catch(() => ({}));
    const rpcResponse = await handleJsonRpcRequest(
      body,
      {
        userId,
        permissions: claims.permissions || "read_write",
        tokenId: claims.tokenId || null,
      },
      env,
      origin,
      sessionId
    );

    if (sessionId && env.SYNC) {
      if (rpcResponse) {
        const doId = env.SYNC.idFromName(userId);
        const stub = env.SYNC.get(doId);
        await stub.fetch("https://sync.internal/mcp/send", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ sessionId, message: rpcResponse }),
        });
      }
      return new Response(null, { status: 202, headers: corsHeaders(origin) });
    }

    return jsonResponse(
      rpcResponse || { jsonrpc: "2.0", id: body.id, result: {} },
      200,
      origin
    );
  }

  // ==========================================================================
  // 11.3 POST, GET, HEAD & DELETE /api/mcp (Transporte MCP Streamable HTTP Oficial)
  // ==========================================================================
  if (path === "/api/mcp") {
    const originalPath = request.headers.get("X-OpenMoney-Original-Path") || path;
    const mcpProtocol = request.headers.get("MCP-Protocol-Version") || "2025-03-26";
    const sessionId =
      request.headers.get("Mcp-Session-Id") || `opm-sess-${userId.slice(0, 12)}`;
    const baseHeaders = {
      ...corsHeaders(origin, true),
      "MCP-Protocol-Version": mcpProtocol,
      "Mcp-Session-Id": sessionId,
    };

    if (request.method === "HEAD") {
      await logMcpDiagnostic(env, request, originalPath, 200, "MCP HEAD");
      return new Response(null, {
        status: 200,
        headers: baseHeaders,
      });
    }

    if (request.method === "DELETE") {
      await logMcpDiagnostic(env, request, originalPath, 200, "MCP DELETE session");
      return new Response(null, {
        status: 200,
        headers: baseHeaders,
      });
    }

    if (request.method === "GET") {
      const accept = request.headers.get("Accept") || "";
      // Pela especificação oficial MCP Streamable HTTP (Sec. 3.3):
      // Servidores que operam via POST e não mantêm stream SSE reverso DEVEM retornar 405
      // Method Not Allowed ao receber GET SSE. Isso instrui clientes como Gemini a
      // operar em modo request-response sobre POST sem aguardar timeout de SSE.
      if (accept.includes("text/event-stream")) {
        await logMcpDiagnostic(
          env,
          request,
          originalPath,
          405,
          `MCP GET 405 accept=${accept}`
        );
        return new Response(
          JSON.stringify({
            error: "Method Not Allowed",
            message:
              "Server-initiated streaming is not supported. Use HTTP POST for JSON-RPC messages.",
          }),
          {
            status: 405,
            headers: {
              ...baseHeaders,
              "Allow": "POST, DELETE, OPTIONS, HEAD",
              "Content-Type": "application/json; charset=utf-8",
            },
          }
        );
      }

      await logMcpDiagnostic(env, request, originalPath, 200, `MCP GET accept=${accept}`);
      return new Response(
        JSON.stringify({
          name: "openmoney-cloud",
          version: "2.5.4",
          protocolVersion: "2025-03-26",
          transport: "http",
          status: "ready",
          description: "OpenMoney Cloud MCP Server (Streamable HTTP + OAuth 2.1)",
        }),
        {
          status: 200,
          headers: { ...baseHeaders, "Content-Type": "application/json; charset=utf-8" },
        }
      );
    }

    if (request.method === "POST") {
      const accept = request.headers.get("Accept") || "";
      const body = await request.json().catch(() => ({}));
      const rpcMethod = Array.isArray(body)
        ? body.map((b) => b?.method).join(",")
        : body?.method || "unknown";
      const rpcResponse = await handleJsonRpcRequest(
        body,
        {
          userId,
          permissions: claims.permissions || "read_write",
          tokenId: claims.tokenId || null,
        },
        env,
        origin,
        null
      );

      if (rpcResponse?.result?.protocolVersion) {
        baseHeaders["MCP-Protocol-Version"] = rpcResponse.result.protocolVersion;
      }

      // Notificação (ex: notifications/initialized) -> 202 Accepted
      if (!rpcResponse) {
        await logMcpDiagnostic(
          env,
          request,
          originalPath,
          202,
          `MCP POST notif=${rpcMethod} accept=${accept}`
        );
        return new Response(null, {
          status: 202,
          headers: baseHeaders,
        });
      }

      await logMcpDiagnostic(
        env,
        request,
        originalPath,
        200,
        `MCP POST method=${rpcMethod} ver=${body?.params?.protocolVersion || mcpProtocol} accept=${accept}`
      );

      // Se o cliente aceitar apenas text/event-stream e não application/json
      if (accept.includes("text/event-stream") && !accept.includes("application/json")) {
        const sseData = `event: message\ndata: ${JSON.stringify(rpcResponse)}\n\n`;
        return new Response(sseData, {
          status: 200,
          headers: {
            ...baseHeaders,
            "Content-Type": "text/event-stream; charset=utf-8",
            "Cache-Control": "no-cache, no-transform",
          },
        });
      }

      // Resposta padrão JSON-RPC sobre Streamable HTTP
      return new Response(JSON.stringify(rpcResponse), {
        status: 200,
        headers: {
          ...baseHeaders,
          "Content-Type": "application/json; charset=utf-8",
        },
      });
    }
  }

  // ==========================================================================
  // 12. REST Tools Endpoints para ChatGPT Actions / OpenAPI / Gemini
  // ==========================================================================
  if (path.startsWith("/api/v1/tools/")) {
    let toolName = path.replace("/api/v1/tools/", "").trim();
    if (!toolName.startsWith("openmoney_")) {
      toolName = "openmoney_" + toolName;
    }

    let toolArgs = {};
    if (request.method === "GET") {
      for (const [key, value] of url.searchParams.entries()) {
        toolArgs[key] = value;
      }
    } else if (request.method === "POST") {
      toolArgs = await request.json().catch(() => ({}));
    }

    try {
      const result = await executeMcpTool(
        toolName,
        toolArgs,
        userId,
        claims.permissions || "read_write",
        env,
        claims.tokenId || null
      );
      return jsonResponse({ ok: true, result }, 200, origin, true);
    } catch (e) {
      return jsonResponse(
        { ok: false, error: e && e.message ? e.message : String(e) },
        400,
        origin,
        true
      );
    }
  }


  return null;
}
