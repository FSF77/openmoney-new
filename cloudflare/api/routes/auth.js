// Auto-extracted from functions/api/[[route]].js
import { jsonResponse } from "../http.js";
const encoder = new TextEncoder();
const decoder = new TextDecoder();
import {
  base64ToBytes,
  base64UrlDecodeToBytes,
  base64UrlEncode,
  bytesToBase64,
  derToP1363,
  encryptUserPayload,
  generateSixDigitCode,
  getMasterSecret,
  getRpId,
  hashPasswordPBKDF2,
  hashResetCode,
  sha256Hex,
  signJwt,
  timingSafeEqual,
} from "../crypto.js";
import {
  buildChangeEmailHtml,
  buildPasswordResetEmailHtml,
  buildRegistrationEmailHtml,
  sendResendEmail,
} from "../email.js";
import { defaultOpenMoneyV7Payload, saveEncryptedPayloadToD1 } from "../storage.js";

export async function handlePublicAuthRoutes(ctx) {
  const { request, env, url, path, origin } = ctx;
  // ==========================================================================
  // 1.0. POST /api/auth/register-request (Envia código de 6 dígitos para o e-mail)
  // ==========================================================================
  if (path === "/api/auth/register-request" && request.method === "POST") {
    let body;
    try {
      body = await request.json();
    } catch (_) {
      return jsonResponse({ error: "JSON inválido." }, 400, origin);
    }

    const email = String(body.email || "")
      .trim()
      .toLowerCase();
    const name = String(body.name || "").trim();
    const password = String(body.password || "");
    const inviteCode = String(body.inviteCode || "").trim();

    const requiredInvite = String(env.INVITE_CODE || "").trim();
    if (requiredInvite && inviteCode !== requiredInvite) {
      return jsonResponse(
        { error: "Código de convite inválido ou não autorizado." },
        403,
        origin
      );
    }

    if (!email || !email.includes("@")) {
      return jsonResponse({ error: "E-mail inválido." }, 400, origin);
    }
    if (password.length < 8) {
      return jsonResponse(
        { error: "A senha deve ter no mínimo 8 caracteres." },
        400,
        origin
      );
    }

    const maxUsers = Number(env.MAX_USERS || 60);
    const countRow = await env.DB.prepare(
      "SELECT COUNT(*) as total FROM users"
    ).first();
    if (countRow && Number(countRow.total) >= maxUsers) {
      return jsonResponse(
        {
          error: `Limite máximo de usuários atingido (${maxUsers}). Contate o administrador.`,
        },
        403,
        origin
      );
    }

    const existing = await env.DB.prepare(
      "SELECT id FROM users WHERE email = ?1"
    )
      .bind(email)
      .first();

    if (existing) {
      return jsonResponse(
        { error: "Este endereço de e-mail já está cadastrado." },
        409,
        origin
      );
    }

    // Proteção Anti-Spam / Cooldown: intervalo mínimo de 60 segundos entre solicitações para o mesmo e-mail
    const recentToken = await env.DB.prepare(
      `SELECT created_at FROM email_verification_tokens
       WHERE email = ?1 AND type = 'register'
       ORDER BY created_at DESC LIMIT 1`
    )
      .bind(email)
      .first();

    if (recentToken && recentToken.created_at) {
      const diffSec = (Date.now() - new Date(recentToken.created_at).getTime()) / 1000;
      if (diffSec >= 0 && diffSec < 60) {
        return jsonResponse(
          {
            error: `Aguarde ${Math.ceil(60 - diffSec)} segundo(s) antes de solicitar um novo código de verificação.`,
          },
          429,
          origin
        );
      }
    }

    const code = generateSixDigitCode();
    const secret = getMasterSecret(env);
    const codeHash = await hashResetCode(code, email, secret);
    const tokenId = `reg_${Date.now()}_${Math.random().toString(36).substring(2, 8)}`;
    const nowIso = new Date().toISOString();
    const expiresAtIso = new Date(Date.now() + 15 * 60 * 1000).toISOString();

    const initialObj =
      body.initialPayload && typeof body.initialPayload === "object"
        ? body.initialPayload
        : defaultOpenMoneyV7Payload();

    const saltBytes = crypto.getRandomValues(new Uint8Array(16));
    const saltB64 = bytesToBase64(saltBytes);
    const passwordHash = await hashPasswordPBKDF2(password, saltB64);

    const pendingPayload = JSON.stringify({
      name,
      email,
      passwordHash,
      saltB64,
      initialObj,
    });

    await env.DB.prepare(
      "UPDATE email_verification_tokens SET used = 1 WHERE email = ?1 AND type = 'register' AND used = 0"
    )
      .bind(email)
      .run();

    await env.DB.prepare(
      `INSERT INTO email_verification_tokens (id, user_id, email, type, code_hash, pending_payload, created_at, expires_at, used)
       VALUES (?1, NULL, ?2, 'register', ?3, ?4, ?5, ?6, 0)`
    )
      .bind(tokenId, email, codeHash, pendingPayload, nowIso, expiresAtIso)
      .run();

    try {
      const htmlText = buildRegistrationEmailHtml({
        code,
        email,
        name,
      });
      await sendResendEmail({
        env,
        to: email,
        subject: `OpenMoney: Código de Confirmação de Cadastro (${code})`,
        htmlText,
      });
    } catch (err) {
      return jsonResponse(
        {
          error:
            err.message ||
            "Não foi possível enviar o e-mail de confirmação. Verifique a configuração do Resend na Cloudflare.",
        },
        500,
        origin
      );
    }

    return jsonResponse(
      {
        ok: true,
        step: "verify_code",
        message: "Código de confirmação enviado para o seu e-mail!",
      },
      200,
      origin
    );
  }

  // ==========================================================================
  // 1.1. POST /api/auth/register-confirm (Valida código e cria conta)
  // ==========================================================================
  if (path === "/api/auth/register-confirm" && request.method === "POST") {
    let body;
    try {
      body = await request.json();
    } catch (_) {
      return jsonResponse({ error: "JSON inválido." }, 400, origin);
    }

    const email = String(body.email || "")
      .trim()
      .toLowerCase();
    const code = String(body.code || "").trim();

    if (!email || !code) {
      return jsonResponse(
        { error: "E-mail e código de verificação são obrigatórios." },
        400,
        origin
      );
    }

    const nowIso = new Date().toISOString();

    const tokenRow = await env.DB.prepare(
      `SELECT id, code_hash, attempts, pending_payload FROM email_verification_tokens
       WHERE email = ?1 AND type = 'register' AND used = 0 AND expires_at > ?2
       ORDER BY created_at DESC LIMIT 1`
    )
      .bind(email, nowIso)
      .first();

    if (!tokenRow) {
      return jsonResponse(
        { error: "Código inválido ou expirado. Solicite um novo código." },
        400,
        origin
      );
    }

    const attempts = Number(tokenRow.attempts || 0);
    if (attempts >= 5) {
      await env.DB.prepare(
        "UPDATE email_verification_tokens SET used = 2 WHERE id = ?1"
      )
        .bind(tokenRow.id)
        .run();
      return jsonResponse(
        {
          error:
            "Código bloqueado por excesso de tentativas. Solicite um novo código de confirmação.",
        },
        429,
        origin
      );
    }

    const secret = getMasterSecret(env);
    const codeHash = await hashResetCode(code, email, secret);

    if (!timingSafeEqual(codeHash, tokenRow.code_hash)) {
      const nextAttempts = attempts + 1;
      await env.DB.prepare(
        "UPDATE email_verification_tokens SET attempts = ?1 WHERE id = ?2"
      )
        .bind(nextAttempts, tokenRow.id)
        .run();
      const remaining = Math.max(0, 5 - nextAttempts);
      return jsonResponse(
        {
          error:
            remaining > 0
              ? `Código de confirmação incorreto. Você tem mais ${remaining} tentativa(s).`
              : "Código bloqueado por excesso de tentativas. Solicite um novo código de confirmação.",
        },
        remaining > 0 ? 400 : 429,
        origin
      );
    }

    let pendingData = null;
    try {
      pendingData = JSON.parse(tokenRow.pending_payload);
    } catch (_) {
      return jsonResponse(
        { error: "Dados de cadastro pendente corrompidos." },
        500,
        origin
      );
    }

    const existing = await env.DB.prepare(
      "SELECT id FROM users WHERE email = ?1"
    )
      .bind(email)
      .first();

    if (existing) {
      return jsonResponse(
        { error: "Este endereço de e-mail já está cadastrado." },
        409,
        origin
      );
    }

    const userId = crypto.randomUUID();
    const encryptedPayload = await encryptUserPayload(
      JSON.stringify(pendingData.initialObj || defaultOpenMoneyV7Payload()),
      userId,
      env
    );

    await env.DB.batch([
      env.DB.prepare(
        `INSERT INTO users (id, email, name, password_hash, password_salt, failed_attempts, created_at, last_login_at)
         VALUES (?1, ?2, ?3, ?4, ?5, 0, ?6, ?6)`
      ).bind(
        userId,
        email,
        pendingData.name || "",
        pendingData.passwordHash,
        pendingData.saltB64,
        nowIso
      ),
      env.DB.prepare(
        `INSERT INTO user_databases (user_id, schema_version, revision, payload, preferences, updated_at)
         VALUES (?1, 7, 1, ?2, '{}', ?3)`
      ).bind(userId, encryptedPayload, nowIso),
      env.DB.prepare(
        "UPDATE email_verification_tokens SET used = 1 WHERE id = ?1"
      ).bind(tokenRow.id),
    ]);

    const token = await signJwt(
      { sub: userId, email, name: pendingData.name || "" },
      env
    );
    return jsonResponse(
      {
        token,
        revision: 1,
        user: { id: userId, email, name: pendingData.name || "" },
      },
      201,
      origin
    );
  }

  // ==========================================================================
  // 1. POST /api/auth/register
  // ==========================================================================
  if (path === "/api/auth/register" && request.method === "POST") {
    let body;
    try {
      body = await request.json();
    } catch (_) {
      return jsonResponse({ error: "JSON inválido." }, 400, origin);
    }

    const email = String(body.email || "")
      .trim()
      .toLowerCase();
    const name = String(body.name || "").trim();
    const password = String(body.password || "");
    const inviteCode = String(body.inviteCode || "").trim();

    const requiredInvite = String(env.INVITE_CODE || "").trim();
    if (requiredInvite && inviteCode !== requiredInvite) {
      return jsonResponse(
        { error: "Código de convite inválido ou não autorizado." },
        403,
        origin
      );
    }

    if (!email || !email.includes("@")) {
      return jsonResponse({ error: "E-mail inválido." }, 400, origin);
    }
    if (password.length < 8) {
      return jsonResponse(
        { error: "A senha deve ter no mínimo 8 caracteres." },
        400,
        origin
      );
    }

    // Limite preventivo de segurança para manter folga no plano gratuito (padrão 60 usuários)
    const maxUsers = Number(env.MAX_USERS || 60);
    const countRow = await env.DB.prepare(
      "SELECT COUNT(*) as total FROM users"
    ).first();
    if (countRow && Number(countRow.total) >= maxUsers) {
      return jsonResponse(
        {
          error: `Limite máximo de usuários atingido (${maxUsers}). Contate o administrador.`,
        },
        403,
        origin
      );
    }

    const existing = await env.DB.prepare(
      "SELECT id FROM users WHERE email = ?1"
    )
      .bind(email)
      .first();
    if (existing) {
      return jsonResponse(
        { error: "Este endereço de e-mail já está cadastrado." },
        409,
        origin
      );
    }

    const userId = crypto.randomUUID();
    const saltBytes = crypto.getRandomValues(new Uint8Array(16));
    const saltB64 = bytesToBase64(saltBytes);
    const passwordHash = await hashPasswordPBKDF2(password, saltB64);
    const nowIso = new Date().toISOString();

    const initialObj =
      body.initialPayload && typeof body.initialPayload === "object"
        ? body.initialPayload
        : defaultOpenMoneyV7Payload();
    const encryptedPayload = await encryptUserPayload(
      JSON.stringify(initialObj),
      userId,
      env
    );

    await env.DB.batch([
      env.DB.prepare(
        `INSERT INTO users (id, email, name, password_hash, password_salt, failed_attempts, created_at, last_login_at)
         VALUES (?1, ?2, ?3, ?4, ?5, 0, ?6, ?6)`
      ).bind(userId, email, name, passwordHash, saltB64, nowIso),
      env.DB.prepare(
        `INSERT INTO user_databases (user_id, schema_version, revision, payload, preferences, updated_at)
         VALUES (?1, 7, 1, ?2, '{}', ?3)`
      ).bind(userId, encryptedPayload, nowIso),
    ]);

    const token = await signJwt({ sub: userId, email, name }, env);
    return jsonResponse(
      {
        token,
        revision: 1,
        user: { id: userId, email, name },
      },
      201,
      origin
    );
  }

  // ==========================================================================
  // 2. POST /api/auth/login
  // ==========================================================================
  if (path === "/api/auth/login" && request.method === "POST") {
    let body;
    try {
      body = await request.json();
    } catch (_) {
      return jsonResponse({ error: "JSON inválido." }, 400, origin);
    }

    const email = String(body.email || "")
      .trim()
      .toLowerCase();
    const password = String(body.password || "");

    const user = await env.DB.prepare(
      "SELECT id, email, name, password_hash, password_salt, failed_attempts, locked_until FROM users WHERE email = ?1"
    )
      .bind(email)
      .first();

    if (!user) {
      return jsonResponse(
        { error: "E-mail ou senha incorretos." },
        401,
        origin
      );
    }

    if (user.locked_until) {
      const lockDate = new Date(user.locked_until);
      if (lockDate > new Date()) {
        return jsonResponse(
          {
            error:
              "Conta temporariamente bloqueada por excesso de tentativas. Tente novamente em 15 minutos.",
          },
          429,
          origin
        );
      }
    }

    const computedHash = await hashPasswordPBKDF2(password, user.password_salt);
    if (!timingSafeEqual(computedHash, user.password_hash)) {
      const attempts = Number(user.failed_attempts || 0) + 1;
      const lockedUntil =
          attempts >= 5
            ? new Date(Date.now() + 15 * 60 * 1000).toISOString()
            : null;
      await env.DB.prepare(
        "UPDATE users SET failed_attempts = ?1, locked_until = ?2 WHERE id = ?3"
      )
        .bind(attempts, lockedUntil, user.id)
        .run();
      return jsonResponse(
        { error: "E-mail ou senha incorretos." },
        401,
        origin
      );
    }

    const nowIso = new Date().toISOString();
    await env.DB.prepare(
      "UPDATE users SET failed_attempts = 0, locked_until = NULL, last_login_at = ?1 WHERE id = ?2"
    )
      .bind(nowIso, user.id)
      .run();

    const dbRow = await env.DB.prepare(
      "SELECT revision FROM user_databases WHERE user_id = ?1"
    )
      .bind(user.id)
      .first();

    const token = await signJwt(
      { sub: user.id, email: user.email, name: user.name },
      env
    );

    return jsonResponse(
      {
        token,
        revision: dbRow ? Number(dbRow.revision) : 1,
        user: { id: user.id, email: user.email, name: user.name },
      },
      200,
      origin
    );
  }

  // ==========================================================================
  // 2.1 POST /api/auth/forgot-password (Solicita código de 6 dígitos via Resend)
  // ==========================================================================
  if (path === "/api/auth/forgot-password" && request.method === "POST") {
    const body = await request.json().catch(() => ({}));
    const email = String(body.email || "").trim().toLowerCase();

    if (!email || !email.includes("@")) {
      return jsonResponse({ error: "Informe um e-mail válido." }, 400, origin);
    }

    const user = await env.DB.prepare(
      "SELECT id, name, email FROM users WHERE email = ?1"
    )
      .bind(email)
      .first();

    if (!user) {
      return jsonResponse(
        {
          ok: true,
          message:
            "Se este e-mail estiver cadastrado, você receberá o código de recuperação em instantes.",
        },
        200,
        origin
      );
    }

    // Proteção Anti-Spam / Cooldown: intervalo mínimo de 60 segundos entre solicitações para o mesmo e-mail
    const recentReset = await env.DB.prepare(
      `SELECT created_at FROM password_reset_tokens
       WHERE email = ?1
       ORDER BY created_at DESC LIMIT 1`
    )
      .bind(email)
      .first();

    if (recentReset && recentReset.created_at) {
      const diffSec = (Date.now() - new Date(recentReset.created_at).getTime()) / 1000;
      if (diffSec >= 0 && diffSec < 60) {
        return jsonResponse(
          {
            error: `Aguarde ${Math.ceil(60 - diffSec)} segundo(s) antes de solicitar um novo código de recuperação.`,
          },
          429,
          origin
        );
      }
    }

    const code = generateSixDigitCode();
    const secret = getMasterSecret(env);
    const codeHash = await hashResetCode(code, email, secret);
    const tokenId = `rst_${Date.now()}_${Math.random().toString(36).substring(2, 8)}`;
    const nowIso = new Date().toISOString();
    const expiresAtIso = new Date(Date.now() + 15 * 60 * 1000).toISOString();

    await env.DB.prepare(
      "UPDATE password_reset_tokens SET used = 1 WHERE email = ?1 AND used = 0"
    )
      .bind(email)
      .run();

    await env.DB.prepare(
      `INSERT INTO password_reset_tokens (id, user_id, email, code_hash, created_at, expires_at, used)
       VALUES (?1, ?2, ?3, ?4, ?5, ?6, 0)`
    )
      .bind(tokenId, user.id, email, codeHash, nowIso, expiresAtIso)
      .run();

    try {
      const htmlText = buildPasswordResetEmailHtml({
        code,
        email,
        name: user.name,
      });
      await sendResendEmail({
        env,
        to: email,
        subject: `OpenMoney: Código de Recuperação de Senha (${code})`,
        htmlText,
      });
    } catch (err) {
      return jsonResponse(
        {
          error:
            err.message ||
            "Não foi possível enviar o e-mail de recuperação. Verifique a configuração do Resend na Cloudflare.",
        },
        500,
        origin
      );
    }

    return jsonResponse(
      {
        ok: true,
        message: "Código de recuperação enviado para o seu e-mail!",
      },
      200,
      origin
    );
  }

  // ==========================================================================
  // 2.2 POST /api/auth/verify-reset-code (Valida o código de 6 dígitos)
  // ==========================================================================
  if (path === "/api/auth/verify-reset-code" && request.method === "POST") {
    const body = await request.json().catch(() => ({}));
    const email = String(body.email || "").trim().toLowerCase();
    const code = String(body.code || "").trim();

    if (!email || !code) {
      return jsonResponse({ error: "E-mail e código são obrigatórios." }, 400, origin);
    }

    const nowIso = new Date().toISOString();

    const tokenRow = await env.DB.prepare(
      `SELECT id, code_hash, attempts FROM password_reset_tokens 
       WHERE email = ?1 AND used = 0 AND expires_at > ?2
       ORDER BY created_at DESC LIMIT 1`
    )
      .bind(email, nowIso)
      .first();

    if (!tokenRow) {
      return jsonResponse(
        { error: "Código inválido ou expirado. Solicite um novo código." },
        400,
        origin
      );
    }

    const attempts = Number(tokenRow.attempts || 0);
    if (attempts >= 5) {
      await env.DB.prepare(
        "UPDATE password_reset_tokens SET used = 2 WHERE id = ?1"
      )
        .bind(tokenRow.id)
        .run();
      return jsonResponse(
        {
          error:
            "Código bloqueado por excesso de tentativas. Solicite um novo código de recuperação.",
        },
        429,
        origin
      );
    }

    const secret = getMasterSecret(env);
    const codeHash = await hashResetCode(code, email, secret);

    if (!timingSafeEqual(codeHash, tokenRow.code_hash)) {
      const nextAttempts = attempts + 1;
      await env.DB.prepare(
        "UPDATE password_reset_tokens SET attempts = ?1 WHERE id = ?2"
      )
        .bind(nextAttempts, tokenRow.id)
        .run();
      const remaining = Math.max(0, 5 - nextAttempts);
      return jsonResponse(
        {
          error:
            remaining > 0
              ? `Código de recuperação incorreto. Você tem mais ${remaining} tentativa(s).`
              : "Código bloqueado por excesso de tentativas. Solicite um novo código de recuperação.",
        },
        remaining > 0 ? 400 : 429,
        origin
      );
    }

    return jsonResponse({ ok: true, valid: true }, 200, origin);
  }

  // ==========================================================================
  // 2.3 POST /api/auth/reset-password (Define a nova senha com o código)
  // ==========================================================================
  if (path === "/api/auth/reset-password" && request.method === "POST") {
    const body = await request.json().catch(() => ({}));
    const email = String(body.email || "").trim().toLowerCase();
    const code = String(body.code || "").trim();
    const newPassword = String(body.newPassword || "");

    if (!email || !code) {
      return jsonResponse({ error: "E-mail e código são obrigatórios." }, 400, origin);
    }
    if (newPassword.length < 8) {
      return jsonResponse(
        { error: "A nova senha deve ter pelo menos 8 caracteres." },
        400,
        origin
      );
    }

    const nowIso = new Date().toISOString();

    const tokenRow = await env.DB.prepare(
      `SELECT id, user_id, code_hash, attempts FROM password_reset_tokens 
       WHERE email = ?1 AND used = 0 AND expires_at > ?2
       ORDER BY created_at DESC LIMIT 1`
    )
      .bind(email, nowIso)
      .first();

    if (!tokenRow) {
      return jsonResponse(
        { error: "Código inválido ou expirado. Solicite um novo código." },
        400,
        origin
      );
    }

    const attempts = Number(tokenRow.attempts || 0);
    if (attempts >= 5) {
      await env.DB.prepare(
        "UPDATE password_reset_tokens SET used = 2 WHERE id = ?1"
      )
        .bind(tokenRow.id)
        .run();
      return jsonResponse(
        {
          error:
            "Código bloqueado por excesso de tentativas. Solicite um novo código de recuperação.",
        },
        429,
        origin
      );
    }

    const secret = getMasterSecret(env);
    const codeHash = await hashResetCode(code, email, secret);

    if (!timingSafeEqual(codeHash, tokenRow.code_hash)) {
      const nextAttempts = attempts + 1;
      await env.DB.prepare(
        "UPDATE password_reset_tokens SET attempts = ?1 WHERE id = ?2"
      )
        .bind(nextAttempts, tokenRow.id)
        .run();
      const remaining = Math.max(0, 5 - nextAttempts);
      return jsonResponse(
        {
          error:
            remaining > 0
              ? `Código de recuperação incorreto. Você tem mais ${remaining} tentativa(s).`
              : "Código bloqueado por excesso de tentativas. Solicite um novo código de recuperação.",
        },
        remaining > 0 ? 400 : 429,
        origin
      );
    }

    const user = await env.DB.prepare(
      "SELECT id, name, email FROM users WHERE id = ?1"
    )
      .bind(tokenRow.user_id)
      .first();

    if (!user) {
      return jsonResponse({ error: "Usuário não encontrado." }, 404, origin);
    }

    const newSalt = bytesToBase64(crypto.getRandomValues(new Uint8Array(16)));
    const newHash = await hashPasswordPBKDF2(newPassword, newSalt);

    await env.DB.batch([
      env.DB.prepare(
        "UPDATE users SET password_hash = ?1, password_salt = ?2, failed_attempts = 0, locked_until = NULL WHERE id = ?3"
      ).bind(newHash, newSalt, user.id),
      env.DB.prepare(
        "UPDATE password_reset_tokens SET used = 1 WHERE id = ?1"
      ).bind(tokenRow.id),
    ]);

    const dbRow = await env.DB.prepare(
      "SELECT revision FROM user_databases WHERE user_id = ?1"
    )
      .bind(user.id)
      .first();

    const token = await signJwt(
      { sub: user.id, email: user.email, name: user.name },
      env
    );

    return jsonResponse(
      {
        ok: true,
        token,
        revision: dbRow ? Number(dbRow.revision) : 1,
        user: { id: user.id, email: user.email, name: user.name },
        message: "Senha redefinida com sucesso!",
      },
      200,
      origin
    );
  }

  // ==========================================================================
  // 2.3. PASSKEY (WEBAUTHN / FIDO2) ENDPOINTS PÚBLICOS DE AUTENTICAÇÃO
  // ==========================================================================

  // 2.3.1. POST /api/auth/passkey/login-options (Gera desafio para login com Chave-senha)
  if (path === "/api/auth/passkey/login-options" && request.method === "POST") {
    let body = {};
    try {
      body = await request.json();
    } catch (_) {}

    try {
      const cleanEmail = String(body.email || "").trim().toLowerCase();
      const challengeBytes = crypto.getRandomValues(new Uint8Array(32));
      const challenge = base64UrlEncode(challengeBytes);
      const challengeId = "ch_" + crypto.randomUUID();
      const nowIso = new Date().toISOString();
      const expiresAt = new Date(Date.now() + 5 * 60 * 1000).toISOString();

      let allowCredentials = [];
      let targetUserId = null;

      if (cleanEmail) {
        const u = await env.DB.prepare("SELECT id FROM users WHERE email = ?1")
          .bind(cleanEmail)
          .first();
        if (u) {
          targetUserId = u.id;
          const creds = await env.DB.prepare(
            "SELECT credential_id FROM user_passkeys WHERE user_id = ?1"
          )
            .bind(u.id)
            .all();
          if (creds && creds.results) {
            allowCredentials = creds.results.map((r) => ({
              id: r.credential_id,
              type: "public-key",
            }));
          }
        }
      }

      await env.DB.prepare(
        "INSERT INTO passkey_challenges (id, challenge, user_id, type, created_at, expires_at) VALUES (?1, ?2, ?3, 'login', ?4, ?5)"
      )
        .bind(challengeId, challenge, targetUserId, nowIso, expiresAt)
        .run();

      return jsonResponse(
        {
          ok: true,
          options: {
            challenge,
            rpId: getRpId(request),
            allowCredentials,
            userVerification: "preferred",
            timeout: 60000,
          },
        },
        200,
        origin
      );
    } catch (e) {
      return jsonResponse({ error: "Erro ao gerar opções de login com Chave-senha: " + e.message }, 500, origin);
    }
  }

  // 2.3.2. POST /api/auth/passkey/login-verify (Valida assinatura biométrica da Chave-senha e emite JWT)
  if (path === "/api/auth/passkey/login-verify" && request.method === "POST") {
    let body;
    try {
      body = await request.json();
    } catch (_) {
      return jsonResponse({ error: "JSON inválido." }, 400, origin);
    }

    const credId = String(body.credentialId || "").trim();
    const clientDataB64 = String(body.clientDataJSON || "").trim();
    const authDataB64 = String(body.authenticatorData || "").trim();
    const sigB64 = String(body.signature || "").trim();
    const sessionId = String(body.sessionId || "").trim();

    if (!credId || !clientDataB64 || !authDataB64 || !sigB64) {
      return jsonResponse({ error: "Dados de autenticação incompletos." }, 400, origin);
    }

    try {
      const clientDataRaw = base64UrlDecodeToBytes(clientDataB64);
      const clientData = JSON.parse(decoder.decode(clientDataRaw));

      if (clientData.type !== "webauthn.get") {
        return jsonResponse({ error: "Tipo de assertiva inválido." }, 400, origin);
      }

      const challengeRow = await env.DB.prepare(
        "SELECT id, user_id FROM passkey_challenges WHERE challenge = ?1 AND type = 'login' AND expires_at > ?2"
      )
        .bind(clientData.challenge, new Date().toISOString())
        .first();

      if (!challengeRow) {
        return jsonResponse({ error: "Desafio de login inválido ou expirado." }, 400, origin);
      }

      const passkey = await env.DB.prepare(
        "SELECT id, user_id, public_key, counter FROM user_passkeys WHERE credential_id = ?1"
      )
        .bind(credId)
        .first();

      if (!passkey) {
        return jsonResponse({ error: "Chave-senha não encontrada." }, 404, origin);
      }

      const authDataBytes = base64UrlDecodeToBytes(authDataB64);
      const clientHash = new Uint8Array(await crypto.subtle.digest("SHA-256", clientDataRaw));
      const signedData = new Uint8Array(authDataBytes.length + clientHash.length);
      signedData.set(authDataBytes, 0);
      signedData.set(clientHash, authDataBytes.length);

      const sigBytes = base64UrlDecodeToBytes(sigB64);
      const p1363Sig = derToP1363(sigBytes);
      const spkiKeyBytes = base64UrlDecodeToBytes(passkey.public_key);

      let isVerified = false;
      try {
        const cryptoKey = await crypto.subtle.importKey(
          "spki",
          spkiKeyBytes,
          { name: "ECDSA", namedCurve: "P-256" },
          false,
          ["verify"]
        );
        isVerified = await crypto.subtle.verify(
          { name: "ECDSA", hash: "SHA-256" },
          cryptoKey,
          p1363Sig,
          signedData
        );
        if (!isVerified) {
          isVerified = await crypto.subtle.verify(
            { name: "ECDSA", hash: "SHA-256" },
            cryptoKey,
            sigBytes,
            signedData
          );
        }
      } catch (_) {
        try {
          const rsaKey = await crypto.subtle.importKey(
            "spki",
            spkiKeyBytes,
            { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
            false,
            ["verify"]
          );
          isVerified = await crypto.subtle.verify(
            "RSASSA-PKCS1-v1_5",
            rsaKey,
            sigBytes,
            signedData
          );
        } catch (_) {
          isVerified = false;
        }
      }

      if (!isVerified) {
        return jsonResponse({ error: "Assinatura biométrica da chave-senha inválida." }, 401, origin);
      }

      const user = await env.DB.prepare(
        "SELECT id, email, name FROM users WHERE id = ?1"
      )
        .bind(passkey.user_id)
        .first();

      if (!user) {
        return jsonResponse({ error: "Usuário não encontrado." }, 404, origin);
      }

      const nowIso = new Date().toISOString();
      await env.DB.prepare(
        "UPDATE user_passkeys SET last_used_at = ?1 WHERE id = ?2"
      )
        .bind(nowIso, passkey.id)
        .run();

      await env.DB.prepare(
        "UPDATE users SET last_login_at = ?1, failed_attempts = 0, locked_until = NULL WHERE id = ?2"
      )
        .bind(nowIso, user.id)
        .run();

      await env.DB.prepare("DELETE FROM passkey_challenges WHERE id = ?1")
        .bind(challengeRow.id)
        .run();

      const token = await signJwt(
        { sub: user.id, email: user.email, name: user.name },
        env
      );

      const dbRow = await env.DB.prepare(
        "SELECT revision FROM user_databases WHERE user_id = ?1"
      )
        .bind(user.id)
        .first();

      if (sessionId) {
        await env.DB.prepare(
          "UPDATE passkey_desktop_sessions SET status = 'completed', token = ?1, user_id = ?2 WHERE id = ?3"
        )
          .bind(token, user.id, sessionId)
          .run();
      }

      return jsonResponse(
        {
          ok: true,
          token,
          user: { id: user.id, email: user.email, name: user.name },
          revision: dbRow ? Number(dbRow.revision) : 1,
        },
        200,
        origin
      );
    } catch (e) {
      return jsonResponse({ error: "Erro ao validar chave-senha: " + e.message }, 400, origin);
    }
  }

  // 2.3.3. POST /api/auth/passkey/desktop-session (Cria sessão temporária para login Desktop via Browser)
  if (path === "/api/auth/passkey/desktop-session" && request.method === "POST") {
    const sessionId = "ds_" + crypto.randomUUID();
    const nowIso = new Date().toISOString();
    const expiresAt = new Date(Date.now() + 5 * 60 * 1000).toISOString();

    await env.DB.prepare(
      "INSERT INTO passkey_desktop_sessions (id, status, created_at, expires_at) VALUES (?1, 'pending', ?2, ?3)"
    )
      .bind(sessionId, nowIso, expiresAt)
      .run();

    return jsonResponse({ ok: true, sessionId }, 200, origin);
  }

  // 2.3.4. GET /api/auth/passkey/desktop-session (Verifica status da sessão Desktop)
  if (path === "/api/auth/passkey/desktop-session" && request.method === "GET") {
    const sId = url.searchParams.get("sessionId");
    if (!sId) {
      return jsonResponse({ error: "sessionId obrigatório." }, 400, origin);
    }
    const row = await env.DB.prepare(
      "SELECT token, user_id, status FROM passkey_desktop_sessions WHERE id = ?1 AND expires_at > ?2"
    )
      .bind(sId, new Date().toISOString())
      .first();

    if (!row) {
      return jsonResponse({ ok: false, status: "expired" }, 404, origin);
    }
    if (row.status === "completed" && row.token) {
      const u = await env.DB.prepare("SELECT id, email, name FROM users WHERE id = ?1")
        .bind(row.user_id)
        .first();
      const dbRow = await env.DB.prepare("SELECT revision FROM user_databases WHERE user_id = ?1")
        .bind(row.user_id)
        .first();

      await env.DB.prepare("DELETE FROM passkey_desktop_sessions WHERE id = ?1").bind(sId).run();

      return jsonResponse(
        {
          ok: true,
          status: "completed",
          token: row.token,
          user: u,
          revision: dbRow ? Number(dbRow.revision) : 1,
        },
        200,
        origin
      );
    }
    return jsonResponse({ ok: true, status: "pending" }, 200, origin);
  }


  return null;
}

export async function handleProtectedAuthRoutes(ctx) {
  const { request, env, url, path, origin, userId, claims } = ctx;
  // ==========================================================================
  // 2.3.5 POST /api/auth/refresh (Sliding refresh — renova JWT por mais 90 dias)
  // ==========================================================================
  if (path === "/api/auth/refresh" && request.method === "POST") {
    if (claims.isApiToken) {
      return jsonResponse(
        { error: "Tokens de API não podem ser renovados por este endpoint." },
        403,
        origin
      );
    }

    const user = await env.DB.prepare(
      "SELECT id, email, name FROM users WHERE id = ?1"
    )
      .bind(userId)
      .first();

    if (!user) {
      return jsonResponse({ error: "Usuário não encontrado." }, 401, origin);
    }

    const nowIso = new Date().toISOString();
    env.DB.prepare("UPDATE users SET last_login_at = ?1 WHERE id = ?2")
      .bind(nowIso, user.id)
      .run()
      .catch(() => {});

    const token = await signJwt(
      { sub: user.id, email: user.email, name: user.name },
      env
    );

    return jsonResponse(
      {
        ok: true,
        token,
        user: { id: user.id, email: user.email, name: user.name },
        expiresInDays: 90,
      },
      200,
      origin
    );
  }

  // ==========================================================================
  // 2.4 POST /api/auth/change-email-request (Solicita troca de e-mail autenticado)
  // ==========================================================================
  if (path === "/api/auth/change-email-request" && request.method === "POST") {
    const body = await request.json().catch(() => ({}));
    const newEmail = String(body.newEmail || "").trim().toLowerCase();
    const currentPassword = String(body.password || "");

    if (!newEmail || !newEmail.includes("@")) {
      return jsonResponse(
        { error: "Informe um novo endereço de e-mail válido." },
        400,
        origin
      );
    }

    if (!currentPassword) {
      return jsonResponse(
        { error: "Informe sua senha atual para confirmar a troca de e-mail." },
        400,
        origin
      );
    }

    const user = await env.DB.prepare(
      "SELECT id, email, name, password_hash, password_salt FROM users WHERE id = ?1"
    )
      .bind(userId)
      .first();

    if (!user) {
      return jsonResponse({ error: "Usuário não encontrado." }, 404, origin);
    }

    if (newEmail === String(user.email).toLowerCase()) {
      return jsonResponse(
        { error: "O novo e-mail deve ser diferente do e-mail atual." },
        400,
        origin
      );
    }

    const validPass = await verifyPasswordPBKDF2(
      currentPassword,
      user.password_hash,
      user.password_salt
    );
    if (!validPass) {
      return jsonResponse({ error: "Senha incorreta." }, 403, origin);
    }

    const existingNew = await env.DB.prepare(
      "SELECT id FROM users WHERE email = ?1"
    )
      .bind(newEmail)
      .first();

    if (existingNew) {
      return jsonResponse(
        {
          error:
            "Este novo endereço de e-mail já está sendo utilizado por outra conta.",
        },
        409,
        origin
      );
    }

    // Proteção Anti-Spam / Cooldown: intervalo mínimo de 60 segundos entre solicitações para o mesmo usuário
    const recentChange = await env.DB.prepare(
      `SELECT created_at FROM email_verification_tokens
       WHERE user_id = ?1 AND type = 'change_email'
       ORDER BY created_at DESC LIMIT 1`
    )
      .bind(user.id)
      .first();

    if (recentChange && recentChange.created_at) {
      const diffSec = (Date.now() - new Date(recentChange.created_at).getTime()) / 1000;
      if (diffSec >= 0 && diffSec < 60) {
        return jsonResponse(
          {
            error: `Aguarde ${Math.ceil(60 - diffSec)} segundo(s) antes de solicitar um novo código de confirmação.`,
          },
          429,
          origin
        );
      }
    }

    const code = generateSixDigitCode();
    const secret = getMasterSecret(env);
    const codeHash = await hashResetCode(code, newEmail, secret);
    const tokenId = `eml_${Date.now()}_${Math.random().toString(36).substring(2, 8)}`;
    const nowIso = new Date().toISOString();
    const expiresAtIso = new Date(Date.now() + 15 * 60 * 1000).toISOString();

    await env.DB.prepare(
      "UPDATE email_verification_tokens SET used = 1 WHERE user_id = ?1 AND type = 'change_email' AND used = 0"
    )
      .bind(user.id)
      .run();

    await env.DB.prepare(
      `INSERT INTO email_verification_tokens (id, user_id, email, type, code_hash, pending_payload, created_at, expires_at, used)
       VALUES (?1, ?2, ?3, 'change_email', ?4, ?5, ?6, ?7, 0)`
    )
      .bind(
        tokenId,
        user.id,
        newEmail,
        codeHash,
        JSON.stringify({ currentEmail: user.email, newEmail }),
        nowIso,
        expiresAtIso
      )
      .run();

    try {
      const htmlText = buildChangeEmailHtml({
        code,
        currentEmail: user.email,
        newEmail,
        name: user.name,
      });
      await sendResendEmail({
        env,
        to: newEmail,
        subject: `OpenMoney: Código para Confirmação do Novo E-mail (${code})`,
        htmlText,
      });
    } catch (err) {
      return jsonResponse(
        {
          error:
            err.message ||
            "Não foi possível enviar o e-mail para o novo endereço. Verifique o e-mail digitado.",
        },
        500,
        origin
      );
    }

    return jsonResponse(
      {
        ok: true,
        message: `Código de verificação enviado para o novo e-mail (${newEmail})!`,
      },
      200,
      origin
    );
  }

  // ==========================================================================
  // 2.5 POST /api/auth/change-email-confirm (Confirma e altera o e-mail)
  // ==========================================================================
  if (path === "/api/auth/change-email-confirm" && request.method === "POST") {
    const body = await request.json().catch(() => ({}));
    const newEmail = String(body.newEmail || "").trim().toLowerCase();
    const code = String(body.code || "").trim();

    if (!newEmail || !code) {
      return jsonResponse(
        { error: "Novo e-mail e código de verificação são obrigatórios." },
        400,
        origin
      );
    }

    const nowIso = new Date().toISOString();

    const tokenRow = await env.DB.prepare(
      `SELECT id, code_hash, attempts FROM email_verification_tokens
       WHERE user_id = ?1 AND email = ?2 AND type = 'change_email' AND used = 0 AND expires_at > ?3
       ORDER BY created_at DESC LIMIT 1`
    )
      .bind(userId, newEmail, nowIso)
      .first();

    if (!tokenRow) {
      return jsonResponse(
        { error: "Código inválido ou expirado. Solicite um novo código." },
        400,
        origin
      );
    }

    const attempts = Number(tokenRow.attempts || 0);
    if (attempts >= 5) {
      await env.DB.prepare(
        "UPDATE email_verification_tokens SET used = 2 WHERE id = ?1"
      )
        .bind(tokenRow.id)
        .run();
      return jsonResponse(
        {
          error:
            "Código bloqueado por excesso de tentativas. Solicite um novo código de alteração de e-mail.",
        },
        429,
        origin
      );
    }

    const secret = getMasterSecret(env);
    const codeHash = await hashResetCode(code, newEmail, secret);

    if (!timingSafeEqual(codeHash, tokenRow.code_hash)) {
      const nextAttempts = attempts + 1;
      await env.DB.prepare(
        "UPDATE email_verification_tokens SET attempts = ?1 WHERE id = ?2"
      )
        .bind(nextAttempts, tokenRow.id)
        .run();
      const remaining = Math.max(0, 5 - nextAttempts);
      return jsonResponse(
        {
          error:
            remaining > 0
              ? `Código de confirmação incorreto. Você tem mais ${remaining} tentativa(s).`
              : "Código bloqueado por excesso de tentativas. Solicite um novo código de alteração de e-mail.",
        },
        remaining > 0 ? 400 : 429,
        origin
      );
    }

    const user = await env.DB.prepare(
      "SELECT id, name FROM users WHERE id = ?1"
    )
      .bind(userId)
      .first();

    if (!user) {
      return jsonResponse({ error: "Usuário não encontrado." }, 404, origin);
    }

    await env.DB.batch([
      env.DB.prepare("UPDATE users SET email = ?1 WHERE id = ?2").bind(
        newEmail,
        user.id
      ),
      env.DB.prepare(
        "UPDATE email_verification_tokens SET used = 1 WHERE id = ?1"
      ).bind(tokenRow.id),
    ]);

    const token = await signJwt(
      { sub: user.id, email: newEmail, name: user.name },
      env
    );
    return jsonResponse(
      {
        ok: true,
        token,
        newEmail,
        user: { id: user.id, email: newEmail, name: user.name },
        message: "E-mail da conta atualizado com sucesso!",
      },
      200,
      origin
    );
  }

  // ==========================================================================
  // 3. POST /api/auth/change-password
  // ==========================================================================
  if (path === "/api/auth/change-password" && request.method === "POST") {
    const body = await request.json();
    const currentPassword = String(body.currentPassword || "");
    const newPassword = String(body.newPassword || "");

    if (newPassword.length < 8) {
      return jsonResponse(
        { error: "A nova senha deve ter pelo menos 8 caracteres." },
        400,
        origin
      );
    }

    const user = await env.DB.prepare(
      "SELECT password_hash, password_salt FROM users WHERE id = ?1"
    )
      .bind(userId)
      .first();
    if (!user) {
      return jsonResponse({ error: "Usuário não encontrado." }, 404, origin);
    }

    const currentHash = await hashPasswordPBKDF2(
      currentPassword,
      user.password_salt
    );
    if (!timingSafeEqual(currentHash, user.password_hash)) {
      return jsonResponse({ error: "A senha atual está incorreta." }, 401, origin);
    }

    const newSalt = bytesToBase64(crypto.getRandomValues(new Uint8Array(16)));
    const newHash = await hashPasswordPBKDF2(newPassword, newSalt);

    await env.DB.prepare(
      "UPDATE users SET password_hash = ?1, password_salt = ?2 WHERE id = ?3"
    )
      .bind(newHash, newSalt, userId)
      .run();

    return jsonResponse({ ok: true }, 200, origin);
  }

  // ==========================================================================
  // 3.1. PASSKEY (WEBAUTHN / FIDO2) ENDPOINTS
  // ==========================================================================

  // 3.1.1. POST /api/auth/passkey/register-options (Gera desafio para criar Chave-senha)
  if (path === "/api/auth/passkey/register-options" && request.method === "POST") {
    if (!userId) {
      return jsonResponse({ error: "Sessão não autenticada." }, 401, origin);
    }
    const u = await env.DB.prepare("SELECT email, name FROM users WHERE id = ?1")
      .bind(userId)
      .first();
    if (!u) {
      return jsonResponse({ error: "Usuário não encontrado." }, 404, origin);
    }

    const challengeBytes = crypto.getRandomValues(new Uint8Array(32));
    const challenge = base64UrlEncode(challengeBytes);
    const challengeId = "ch_" + crypto.randomUUID();
    const nowIso = new Date().toISOString();
    const expiresAt = new Date(Date.now() + 5 * 60 * 1000).toISOString();

    await env.DB.prepare(
      "INSERT INTO passkey_challenges (id, challenge, user_id, type, created_at, expires_at) VALUES (?1, ?2, ?3, 'register', ?4, ?5)"
    )
      .bind(challengeId, challenge, userId, nowIso, expiresAt)
      .run();

    const rpId = getRpId(request);

    return jsonResponse(
      {
        ok: true,
        options: {
          challenge,
          rp: { name: "OpenMoney", id: rpId },
          user: {
            id: base64UrlEncode(encoder.encode(userId)),
            name: u.email,
            displayName: u.name || u.email,
          },
          pubKeyCredParams: [
            { type: "public-key", alg: -7 },  // ES256
            { type: "public-key", alg: -257 }, // RS256
          ],
          authenticatorSelection: {
            residentKey: "preferred",
            userVerification: "preferred",
          },
          timeout: 60000,
          attestation: "none",
        },
      },
      200,
      origin
    );
  }

  // 3.1.2. POST /api/auth/passkey/register-verify (Registra a Chave-senha com a Chave Pública)
  if (path === "/api/auth/passkey/register-verify" && request.method === "POST") {
    if (!userId) {
      return jsonResponse({ error: "Sessão não autenticada." }, 401, origin);
    }
    let body;
    try {
      body = await request.json();
    } catch (_) {
      return jsonResponse({ error: "JSON inválido." }, 400, origin);
    }

    const credId = String(body.credentialId || "").trim();
    const pubKey = String(body.publicKeySpki || "").trim();
    const devName = String(body.deviceName || "Chave-senha").trim();
    const clientDataB64 = String(body.clientDataJSON || "").trim();

    if (!credId || !pubKey || !clientDataB64) {
      return jsonResponse({ error: "Dados de chave-senha incompletos." }, 400, origin);
    }

    try {
      const clientDataRaw = base64UrlDecodeToBytes(clientDataB64);
      const clientData = JSON.parse(decoder.decode(clientDataRaw));
      if (clientData.type !== "webauthn.create") {
        return jsonResponse({ error: "Tipo de credencial inválido." }, 400, origin);
      }

      const challengeRow = await env.DB.prepare(
        "SELECT id FROM passkey_challenges WHERE challenge = ?1 AND user_id = ?2 AND type = 'register' AND expires_at > ?3"
      )
        .bind(clientData.challenge, userId, new Date().toISOString())
        .first();

      if (!challengeRow) {
        return jsonResponse({ error: "Desafio de registro inválido ou expirado." }, 400, origin);
      }

      const passkeyId = "pk_" + crypto.randomUUID();
      const nowIso = new Date().toISOString();

      await env.DB.prepare(
        "INSERT INTO user_passkeys (id, user_id, credential_id, public_key, counter, device_name, created_at, last_used_at) VALUES (?1, ?2, ?3, ?4, 0, ?5, ?6, ?6)"
      )
        .bind(passkeyId, userId, credId, pubKey, devName, nowIso)
        .run();

      await env.DB.prepare("DELETE FROM passkey_challenges WHERE id = ?1")
        .bind(challengeRow.id)
        .run();

      return jsonResponse({ ok: true, message: "Chave-senha cadastrada com sucesso!" }, 200, origin);
    } catch (e) {
      return jsonResponse({ error: "Falha ao registrar chave-senha: " + e.message }, 400, origin);
    }
  }

  // 3.1.3. GET /api/auth/passkey/list (Lista Chaves-senha cadastradas do usuário)
  if (path === "/api/auth/passkey/list" && request.method === "GET") {
    if (!userId) {
      return jsonResponse({ error: "Sessão não autenticada." }, 401, origin);
    }
    const rows = await env.DB.prepare(
      "SELECT id, credential_id, device_name, created_at, last_used_at FROM user_passkeys WHERE user_id = ?1 ORDER BY created_at DESC"
    )
      .bind(userId)
      .all();

    return jsonResponse({ ok: true, passkeys: rows?.results || [] }, 200, origin);
  }

  // 3.1.8. DELETE /api/auth/passkey/:id (Exclui uma Chave-senha cadastrada)
  if (path.startsWith("/api/auth/passkey/") && request.method === "DELETE") {
    if (!userId) {
      return jsonResponse({ error: "Sessão não autenticada." }, 401, origin);
    }
    const passkeyId = path.split("/").pop();
    if (!passkeyId) {
      return jsonResponse({ error: "ID inválido." }, 400, origin);
    }
    await env.DB.prepare("DELETE FROM user_passkeys WHERE id = ?1 AND user_id = ?2")
      .bind(passkeyId, userId)
      .run();

    return jsonResponse({ ok: true, message: "Chave-senha excluída." }, 200, origin);
  }


  return null;
}
