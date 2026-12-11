// Auto-extracted from functions/api/[[route]].js
import { jsonResponse } from "../http.js";
import { sha256Hex } from "../crypto.js";

export async function handleTokensRoutes(ctx) {
  const { request, env, url, path, origin, isPublicOrAi } = ctx;
  const { userId, claims } = ctx;
  // ==========================================================================
  // 10.1 GET /api/tokens (Lista os Personal Access Tokens do usuário)
  // ==========================================================================
  if (path === "/api/tokens" && request.method === "GET") {
    const rows = await env.DB.prepare(
      `SELECT id, name, token_prefix, permissions, last_used_at, created_at
       FROM user_api_tokens
       WHERE user_id = ?1
       ORDER BY created_at DESC`
    )
      .bind(userId)
      .all();
    return jsonResponse(
      { ok: true, tokens: (rows && rows.results) || [] },
      200,
      origin
    );
  }

  // ==========================================================================
  // 10.2 POST /api/tokens (Cria um novo Personal Access Token para MCP / API)
  // ==========================================================================
  if (path === "/api/tokens" && request.method === "POST") {
    const body = await request.json().catch(() => ({}));
    const name = String(body.name || "Token MCP").trim();
    const permissions =
      body.permissions === "read_only" ? "read_only" : "read_write";

    const rawBytes = new Uint8Array(24);
    crypto.getRandomValues(rawBytes);
    const tokenStr =
      "opm_live_" +
      Array.from(rawBytes)
        .map((b) => b.toString(16).padStart(2, "0"))
        .join("");
    const tokenPrefix = tokenStr.slice(0, 14) + "..." + tokenStr.slice(-4);
    const tokenHash = await sha256Hex(tokenStr);
    const tokenId =
      "tok_" + Date.now() + "_" + Math.random().toString(36).slice(2, 7);
    const nowIso = new Date().toISOString();

    await env.DB.prepare(
      `INSERT INTO user_api_tokens (id, user_id, name, token_hash, token_prefix, permissions, created_at)
       VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)`
    )
      .bind(tokenId, userId, name, tokenHash, tokenPrefix, permissions, nowIso)
      .run();

    return jsonResponse(
      {
        ok: true,
        id: tokenId,
        name,
        token: tokenStr,
        token_prefix: tokenPrefix,
        permissions,
        created_at: nowIso,
      },
      201,
      origin
    );
  }

  // ==========================================================================
  // 10.3 DELETE /api/tokens/:id ou POST /api/tokens/delete (Revoga token)
  // ==========================================================================
  if (
    (path.startsWith("/api/tokens/") && request.method === "DELETE") ||
    (path === "/api/tokens/delete" && request.method === "POST")
  ) {
    let tokenId = "";
    if (path.startsWith("/api/tokens/")) {
      tokenId = path.replace("/api/tokens/", "").trim();
    } else {
      const body = await request.json().catch(() => ({}));
      tokenId = String(body.id || body.tokenId || "").trim();
    }
    if (!tokenId) {
      return jsonResponse({ error: "ID do token não informado." }, 400, origin);
    }

    await env.DB.prepare(
      `DELETE FROM user_api_tokens WHERE id = ?1 AND user_id = ?2`
    )
      .bind(tokenId, userId)
      .run();

    return jsonResponse({ ok: true, deleted: tokenId }, 200, origin);
  }


  return null;
}
