// Auto-extracted from functions/api/[[route]].js
import { corsHeaders, escapeHtml, jsonResponse } from "../http.js";
import {
  base64UrlEncode,
  bytesToBase64,
  getMasterSecret,
  hashPasswordPBKDF2,
  sha256Hex,
  signJwt,
  timingSafeEqual,
} from "../crypto.js";
import {
  authenticateRequest,
  formatOAuthClientDisplayName,
  getOpenApiSpec,
  logMcpDiagnostic,
  renderOAuthConsentHtml,
} from "../mcp.js";

export async function handleOAuthRoutes(ctx) {
  const { request, env, url, path, origin, isPublicOrAi } = ctx;
  const { userId, claims } = ctx;
  // ==========================================================================
  // 0.1 GET /api/openapi.json (OpenAPI 3.0 para ChatGPT Custom Actions / Gemini)
  // ==========================================================================
  if (path === "/api/openapi.json" && request.method === "GET") {
    return jsonResponse(getOpenApiSpec(), 200, origin, true);
  }

  // ==========================================================================
  // 0.1b POST /api/oauth/register (Dynamic Client Registration — RFC 7591)
  //      Permite que Claude, ChatGPT e Gemini se registrem automaticamente
  // ==========================================================================
  if (path === "/api/oauth/register" && request.method === "POST") {
    const body = await request.json().catch(() => ({}));
    const clientName = String(body.client_name || "Assistente IA").trim().slice(0, 60);
    const encodedName = bytesToBase64(new TextEncoder().encode(clientName))
      .replace(/\+/g, "-")
      .replace(/\//g, "_")
      .replace(/=+$/, "");
    const randomSuffix = crypto.randomUUID().replace(/-/g, "").slice(0, 12);
    const clientId = `opm_c_${encodedName}_${randomSuffix}`;
    const clientSecret = `opm_s_${crypto.randomUUID().replace(/-/g, "")}`;
    const redirectUris = Array.isArray(body.redirect_uris) ? body.redirect_uris : [];
    const grantTypes = Array.isArray(body.grant_types)
      ? body.grant_types
      : ["authorization_code", "refresh_token"];
    const responseTypes = Array.isArray(body.response_types)
      ? body.response_types
      : ["code"];
    const authMethod = body.token_endpoint_auth_method || "client_secret_post";

    const registrationResponse = {
      client_id: clientId,
      client_name: clientName,
      redirect_uris: redirectUris,
      grant_types: grantTypes,
      response_types: responseTypes,
      token_endpoint_auth_method: authMethod,
      scope: body.scope || "read_write offline_access",
    };

    if (authMethod !== "none") {
      registrationResponse.client_secret = clientSecret;
      registrationResponse.client_secret_expires_at = 0;
    }

    await logMcpDiagnostic(
      env,
      request,
      path,
      201,
      `DCR client_name=${clientName} auth=${authMethod} uris=${JSON.stringify(redirectUris)}`
    );

    return jsonResponse(registrationResponse, 201, origin, true);
  }

  // ==========================================================================
  // 0.1c GET /api/oauth/jwks (JSON Web Key Set para descoberta OIDC)
  // ==========================================================================
  if (path === "/api/oauth/jwks" && (request.method === "GET" || request.method === "HEAD")) {
    return jsonResponse({ keys: [] }, 200, origin, true);
  }

  // ==========================================================================
  // 0.1d GET /api/oauth/debug-logs (Diagnóstico de conexões MCP / OAuth)
  // ==========================================================================
  if (path === "/api/oauth/debug-logs" && request.method === "GET") {
    try {
      const rows = await env.DB.prepare(
        "SELECT id, created_at, method, path, status, user_agent, note FROM mcp_debug_logs ORDER BY id DESC LIMIT 40"
      ).all();
      return jsonResponse({ ok: true, logs: rows.results || [] }, 200, origin, true);
    } catch (e) {
      return jsonResponse({ ok: false, error: e.message }, 200, origin, true);
    }
  }

  // ==========================================================================
  // 0.2 GET & POST /api/oauth/authorize (Consentimento OAuth 2.1 + PKCE)
  // ==========================================================================
  if (path === "/api/oauth/authorize") {
    if (request.method === "GET" || request.method === "HEAD") {
      const clientId = url.searchParams.get("client_id") || "ChatGPT / Claude / Gemini";
      const redirectUri = url.searchParams.get("redirect_uri") || "";
      const state = url.searchParams.get("state") || "";
      const scope = url.searchParams.get("scope") || "read_write";
      const codeChallenge = url.searchParams.get("code_challenge") || "";
      const codeChallengeMethod = url.searchParams.get("code_challenge_method") || "S256";
      await logMcpDiagnostic(
        env,
        request,
        path,
        200,
        `authorize GET client=${clientId} redirect=${redirectUri}`
      );
      return new Response(
        renderOAuthConsentHtml({
          clientId,
          redirectUri,
          state,
          scope,
          codeChallenge,
          codeChallengeMethod,
        }),
        { headers: { "Content-Type": "text/html; charset=utf-8" } }
      );
    }

    if (request.method === "POST") {
      let formData;
      try {
        formData = await request.formData();
      } catch (_) {
        const text = await request.text();
        formData = new URLSearchParams(text);
      }

      const email = (formData.get("email") || "").trim().toLowerCase();
      const password = formData.get("password") || "";
      const clientId = formData.get("client_id") || "ChatGPT / Claude / Gemini";
      const redirectUri = formData.get("redirect_uri") || "";
      const state = formData.get("state") || "";
      const scope = formData.get("scope") || "read_write";
      const codeChallenge = formData.get("code_challenge") || "";
      const codeChallengeMethod = formData.get("code_challenge_method") || "S256";

      if (!redirectUri) {
        return new Response("redirect_uri é obrigatório.", { status: 400 });
      }

      const user = await env.DB.prepare(
        "SELECT id, email, name, password_hash, password_salt, failed_attempts, locked_until FROM users WHERE email = ?1"
      ).bind(email).first();

      let loginError = "";
      if (!user) {
        loginError = "E-mail ou senha incorretos.";
      } else if (user.locked_until && new Date(user.locked_until) > new Date()) {
        loginError = "Conta temporariamente bloqueada por segurança. Tente em 15 minutos.";
      } else {
        const computedHash = await hashPasswordPBKDF2(password, user.password_salt);
        if (!timingSafeEqual(computedHash, user.password_hash)) {
          loginError = "E-mail ou senha incorretos.";
        }
      }

      if (loginError) {
        return new Response(
          renderOAuthConsentHtml({
            clientId,
            redirectUri,
            state,
            scope,
            codeChallenge,
            codeChallengeMethod,
            error: loginError,
            email,
          }),
          { status: 401, headers: { "Content-Type": "text/html; charset=utf-8" } }
        );
      }

      const code = "opm_code_" + crypto.randomUUID().replace(/-/g, "") + crypto.randomUUID().replace(/-/g, "").slice(0, 8);
      const expiresAt = new Date(Date.now() + 10 * 60 * 1000).toISOString();
      const packedScope = JSON.stringify({
        scope: scope || "read_write",
        cc: codeChallenge || "",
        ccm: codeChallengeMethod || "S256",
      });
      await env.DB.prepare(
        "INSERT INTO oauth_codes (code, user_id, client_id, redirect_uri, scope, created_at, expires_at) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)"
      ).bind(code, user.id, clientId, redirectUri, packedScope, new Date().toISOString(), expiresAt).run();

      const targetUrl = new URL(redirectUri);
      targetUrl.searchParams.set("code", code);
      if (state) targetUrl.searchParams.set("state", state);
      targetUrl.searchParams.set("iss", url.origin);

      return Response.redirect(targetUrl.toString(), 302);
    }
  }

  // ==========================================================================
  // 0.3 POST /api/oauth/token (Troca de Código por Access Token + PKCE + Refresh)
  // ==========================================================================
  if (path === "/api/oauth/token" && request.method === "POST") {
    let params;
    const contentType = request.headers.get("Content-Type") || "";
    if (contentType.includes("application/json")) {
      params = await request.json().catch(() => ({}));
    } else {
      const text = await request.text();
      params = Object.fromEntries(new URLSearchParams(text).entries());
    }

    const grantType = params.grant_type;
    let clientId = params.client_id || "";
    const authHeader = request.headers.get("Authorization") || "";
    if (!clientId && authHeader.startsWith("Basic ")) {
      try {
        const decoded = atob(authHeader.slice(6).trim());
        clientId = decoded.split(":")[0] || "";
      } catch (_) {}
    }

    if (grantType === "refresh_token") {
      const refreshToken = String(params.refresh_token || "").trim();
      if (!refreshToken.startsWith("opm_live_")) {
        return jsonResponse(
          { error: "invalid_grant", error_description: "refresh_token inválido." },
          400,
          origin,
          true
        );
      }
      const tokenHash = await sha256Hex(refreshToken);
      const tokRow = await env.DB.prepare(
        "SELECT id, permissions FROM user_api_tokens WHERE token_hash = ?1"
      ).bind(tokenHash).first();
      if (!tokRow) {
        return jsonResponse(
          { error: "invalid_grant", error_description: "Token revogado ou inexistente." },
          400,
          origin,
          true
        );
      }
      return jsonResponse(
        {
          access_token: refreshToken,
          token_type: "Bearer",
          expires_in: 31536000,
          refresh_token: refreshToken,
          scope: tokRow.permissions || "read_write",
        },
        200,
        origin,
        true
      );
    }

    const code = (params.code || "").trim();
    if (grantType !== "authorization_code" || !code) {
      return jsonResponse(
        { error: "unsupported_grant_type", error_description: "grant_type deve ser 'authorization_code' ou 'refresh_token'." },
        400,
        origin,
        true
      );
    }

    const nowIso = new Date().toISOString();
    const codeRow = await env.DB.prepare(
      "SELECT code, user_id, client_id, redirect_uri, scope, expires_at FROM oauth_codes WHERE code = ?1 AND expires_at > ?2"
    ).bind(code, nowIso).first();

    if (!codeRow) {
      return jsonResponse(
        { error: "invalid_grant", error_description: "Código de autorização inválido ou expirado." },
        400,
        origin,
        true
      );
    }

    let actualScope = "read_write";
    let savedChallenge = "";
    let savedMethod = "S256";
    try {
      if (codeRow.scope && codeRow.scope.startsWith("{")) {
        const parsed = JSON.parse(codeRow.scope);
        actualScope = parsed.scope || "read_write";
        savedChallenge = parsed.cc || "";
        savedMethod = parsed.ccm || "S256";
      } else if (codeRow.scope) {
        actualScope = codeRow.scope;
      }
    } catch (_) {}

    if (savedChallenge) {
      const verifier = String(params.code_verifier || "").trim();
      if (!verifier) {
        return jsonResponse(
          { error: "invalid_grant", error_description: "code_verifier (PKCE) obrigatório." },
          400,
          origin,
          true
        );
      }
      if (savedMethod.toUpperCase() === "S256") {
        const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(verifier));
        const computedChallenge = bytesToBase64(new Uint8Array(digest))
          .replace(/\+/g, "-")
          .replace(/\//g, "_")
          .replace(/=+$/, "");
        if (computedChallenge !== savedChallenge) {
          return jsonResponse(
            { error: "invalid_grant", error_description: "Falha na verificação PKCE S256." },
            400,
            origin,
            true
          );
        }
      } else if (verifier !== savedChallenge) {
        return jsonResponse(
          { error: "invalid_grant", error_description: "Falha na verificação PKCE." },
          400,
          origin,
          true
        );
      }
    }

    await env.DB.prepare("DELETE FROM oauth_codes WHERE code = ?1").bind(code).run().catch(() => {});

    const rawToken = "opm_live_" + crypto.randomUUID().replace(/-/g, "") + crypto.randomUUID().replace(/-/g, "");
    const tokenHash = await sha256Hex(rawToken);
    const tokenPrefix = rawToken.slice(0, 15) + "...";
    const tokenId = crypto.randomUUID();
    const displayClient = formatOAuthClientDisplayName(clientId || codeRow.client_id);
    const clientName = "OAuth: " + displayClient;
    const dbPermissions = actualScope === "read_only" ? "read_only" : "read_write";

    await env.DB.prepare(
      "INSERT INTO user_api_tokens (id, user_id, name, token_hash, token_prefix, permissions, created_at) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)"
    ).bind(
      tokenId,
      codeRow.user_id,
      clientName,
      tokenHash,
      tokenPrefix,
      dbPermissions,
      new Date().toISOString()
    ).run();

    const cleanScopeTokens = String(actualScope || "read_write")
      .split(/\s+/)
      .filter((s) => s && s !== "openid" && s !== "profile" && s !== "email");
    const responseScope =
      cleanScopeTokens.length > 0 ? cleanScopeTokens.join(" ") : "read_write";

    await logMcpDiagnostic(
      env,
      request,
      path,
      200,
      `token issued client=${displayClient} scope=${responseScope}`
    );

    return jsonResponse(
      {
        access_token: rawToken,
        token_type: "Bearer",
        expires_in: 31536000,
        refresh_token: rawToken,
        scope: responseScope,
      },
      200,
      origin,
      true
    );
  }

  // ==========================================================================
  // 0.4 GET /api/oauth/userinfo (Informações do Usuário Autenticado)
  // ==========================================================================
  if (path === "/api/oauth/userinfo" && request.method === "GET") {
    const claims = await authenticateRequest(request, env);
    if (!claims || !claims.sub) {
      return jsonResponse({ error: "Não autenticado." }, 401, origin, true);
    }
    const user = await env.DB.prepare("SELECT id, email, name FROM users WHERE id = ?1").bind(claims.sub).first();
    if (!user) {
      return jsonResponse({ error: "Usuário não encontrado." }, 404, origin, true);
    }
    return jsonResponse(
      {
        sub: user.id,
        email: user.email,
        name: user.name || user.email.split("@")[0],
      },
      200,
      origin,
      true
    );
  }


  return null;
}
