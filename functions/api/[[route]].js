// ============================================================================
// OpenMoney Cloud — Cloudflare Pages Function (/api/*)
// Roteador fino: delega domínios e rotas para cloudflare/api/*.js
// (Módulos auxiliares ficam fora de functions/ para não virarem rotas HTTP.)
// ============================================================================

import { ensureSchema } from "../../cloudflare/api/schema.js";
import { corsHeaders, jsonResponse } from "../../cloudflare/api/http.js";
import { getMasterSecret } from "../../cloudflare/api/crypto.js";
import {
  authenticateRequest,
  getOAuthAuthorizationServerMetadata,
  getOAuthProtectedResourceMetadata,
  logMcpDiagnostic,
} from "../../cloudflare/api/mcp.js";
import { handleMarketRoutes } from "../../cloudflare/api/routes/market.js";
import { handleOAuthRoutes } from "../../cloudflare/api/routes/oauth.js";
import {
  handleProtectedAuthRoutes,
  handlePublicAuthRoutes,
} from "../../cloudflare/api/routes/auth.js";
import { handleSyncRoutes } from "../../cloudflare/api/routes/sync.js";
import { handleDbRoutes } from "../../cloudflare/api/routes/db.js";
import { handleBackupsRoutes } from "../../cloudflare/api/routes/backups.js";
import { handleAuditRoutes } from "../../cloudflare/api/routes/audit.js";
import { handleAiRoutes } from "../../cloudflare/api/routes/ai.js";
import { handleTokensRoutes } from "../../cloudflare/api/routes/tokens.js";
import { handleMcpRoutes } from "../../cloudflare/api/routes/mcp.js";

export {
  getOAuthProtectedResourceMetadata,
  getOAuthAuthorizationServerMetadata,
  logMcpDiagnostic,
};

export async function onRequest(context) {
  const { request, env } = context;
  const origin = request.headers.get("Origin") || "*";
  const url = new URL(request.url);
  const path = url.pathname.replace(/\/+$/, "");

  const isPublicOrAi =
    path.startsWith("/api/mcp") ||
    path.startsWith("/api/oauth") ||
    path.startsWith("/api/openapi") ||
    path.startsWith("/api/v1/tools") ||
    path.includes("/.well-known/");

  if (request.method === "OPTIONS") {
    return new Response(null, {
      status: 204,
      headers: corsHeaders(origin, isPublicOrAi),
    });
  }

  // ==========================================================================
  // 0.0 Descoberta Automática OAuth 2.1 / MCP (RFC 8414 & RFC 9728)
  // ==========================================================================
  if (path.includes("/.well-known/oauth-protected-resource")) {
    return jsonResponse(
      getOAuthProtectedResourceMetadata(url, "/api/mcp"),
      200,
      origin,
      true
    );
  }
  if (
    path.includes("/.well-known/oauth-authorization-server") ||
    path.includes("/.well-known/openid-configuration")
  ) {
    return jsonResponse(
      getOAuthAuthorizationServerMetadata(url),
      200,
      origin,
      true
    );
  }

  try {
    if (!env.DB) {
      return jsonResponse(
        {
          error:
            "Banco Cloudflare D1 (binding 'DB') ainda não vinculado no projeto Cloudflare Pages.",
        },
        503,
        origin
      );
    }

    try {
      await ensureSchema(env.DB);
    } catch (e) {
      return jsonResponse(
        { error: `Erro ao inicializar schema D1: ${e.message}` },
        500,
        origin
      );
    }

    try {
      getMasterSecret(env);
    } catch (e) {
      return jsonResponse({ error: e.message }, 500, origin);
    }

    const ctx = { context, request, env, url, path, origin, isPublicOrAi };

    // Rotas públicas
    for (const handler of [
      handleMarketRoutes,
      handleOAuthRoutes,
      handlePublicAuthRoutes,
    ]) {
      const res = await handler(ctx);
      if (res) return res;
    }

    // ========================================================================
    // Todas as rotas abaixo exigem Token JWT ou OAuth Bearer válido
    // ========================================================================
    const claims = await authenticateRequest(request, env);
    if (!claims || !claims.sub) {
      if (isPublicOrAi) {
        const originalPath =
          request.headers.get("X-OpenMoney-Original-Path") || path;
        await logMcpDiagnostic(
          env,
          request,
          originalPath,
          401,
          "MCP 401 challenge"
        );
        return new Response(
          JSON.stringify({
            error: "invalid_token",
            error_description:
              "Autenticação OAuth 2.1 necessária para acessar o servidor MCP do OpenMoney.",
          }),
          {
            status: 401,
            headers: {
              ...corsHeaders(origin, true),
              "WWW-Authenticate": `Bearer resource_metadata="${url.origin}/.well-known/oauth-protected-resource${originalPath}", scope="read_write"`,
            },
          }
        );
      }
      return jsonResponse(
        { error: "Sessão expirada ou não autenticada." },
        401,
        origin
      );
    }

    const authCtx = { ...ctx, claims, userId: String(claims.sub) };

    for (const handler of [
      handleProtectedAuthRoutes,
      handleSyncRoutes,
      handleDbRoutes,
      handleBackupsRoutes,
      handleAuditRoutes,
      handleAiRoutes,
      handleTokensRoutes,
      handleMcpRoutes,
    ]) {
      const res = await handler(authCtx);
      if (res) return res;
    }

    return jsonResponse({ error: "Rota não encontrada." }, 404, origin);
  } catch (err) {
    console.error("Erro interno no Pages Function:", err);
    return jsonResponse(
      {
        error: `Erro interno no servidor: ${
          err && err.message ? err.message : String(err)
        }`,
      },
      500,
      origin
    );
  }
}
