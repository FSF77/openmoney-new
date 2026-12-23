import test from "node:test";
import assert from "node:assert/strict";
import { handleAiRoutes } from "../api/routes/ai.js";
import { MockD1Database } from "./mock_d1.js";

class MockAiD1Database extends MockD1Database {
  constructor() {
    super();
    this.aiUsage = new Map();
  }

  prepare(sql) {
    const normalized = sql.replace(/\s+/g, " ").trim();
    if (/user_ai_usage/i.test(normalized)) {
      const self = this;
      return {
        params: [],
        bind(...args) {
          this.params = args;
          return this;
        },
        async first() {
          if (/^SELECT request_count FROM user_ai_usage/i.test(normalized)) {
            const [userId, usageDate] = this.params;
            const count = self.aiUsage.get(`${userId}::${usageDate}`);
            return count !== undefined ? { request_count: count } : null;
          }
          return null;
        },
        async run() {
          if (/^INSERT INTO user_ai_usage/i.test(normalized)) {
            const [userId, usageDate] = this.params;
            const key = `${userId}::${usageDate}`;
            self.aiUsage.set(key, (self.aiUsage.get(key) || 0) + 1);
            return { success: true };
          }
          return { success: true };
        },
      };
    }
    return super.prepare(sql);
  }
}

function makeCtx({ request, env, userId = "u-ai-test" }) {
  const url = new URL(request.url);
  return {
    request,
    env,
    url,
    path: url.pathname,
    origin: "https://openmoney.app.br",
    isPublicOrAi: true,
    userId,
    claims: { sub: userId, email: "ai@test.local" },
  };
}

test("OpenRouter pula modelos pagos após HTTP 402 e conclui em openrouter/free sem response_format e com content string", async () => {
  const db = new MockAiD1Database();
  const env = {
    DB: db,
    AI_MANAGED_OPENROUTER_KEY: "sk-or-managed-test",
  };
  const calls = [];
  const originalFetch = globalThis.fetch;

  globalThis.fetch = async (url, init) => {
    const body = JSON.parse(init.body);
    calls.push({ url, body });

    if (body.model !== "openrouter/free") {
      return new Response(
        JSON.stringify({ error: { message: "Insufficient credits" } }),
        { status: 402, headers: { "Content-Type": "application/json" } }
      );
    }

    return new Response(
      JSON.stringify({
        choices: [{ message: { content: '{"reply":"OK","actions":[]}' } }],
      }),
      { status: 200, headers: { "Content-Type": "application/json" } }
    );
  };

  try {
    const req = new Request("https://openmoney.app.br/api/ai/chat", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        provider: "openrouter",
        useManaged: true,
        systemPrompt: "Sistema",
        userPrompt: "Ping",
      }),
    });

    const res = await handleAiRoutes(makeCtx({ request: req, env }));
    assert.equal(res.status, 200);
    const json = await res.json();
    assert.equal(json.ok, true);
    assert.equal(json.model, "openrouter/free");
    assert.equal(json.text, '{"reply":"OK","actions":[]}');

    // Deve ter tentado 1 modelo pago (402), pulado os demais pagos e ido direto para openrouter/free
    assert.equal(calls.length, 2);
    assert.equal(calls[0].body.model, "google/gemini-2.5-flash-lite");
    assert.equal(calls[1].body.model, "openrouter/free");
    assert.equal(calls[1].body.response_format, undefined);
    assert.equal(typeof calls[1].body.messages[1].content, "string");
    assert.equal(calls[1].body.messages[1].content, "Ping");
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test("Gemini faz fallback de HTTP 503 com system_instruction e interrompe imediatamente em HTTP 401", async () => {
  const db = new MockAiD1Database();
  const env = { DB: db };
  const originalFetch = globalThis.fetch;

  // Cenário 1: HTTP 503 no primeiro modelo -> fallback para o segundo
  const fallbackUrls = [];
  globalThis.fetch = async (url, init) => {
    fallbackUrls.push({ url: String(url), body: JSON.parse(init.body) });
    if (fallbackUrls.length === 1) {
      return new Response(
        JSON.stringify({ error: { message: "High demand" } }),
        { status: 503, headers: { "Content-Type": "application/json" } }
      );
    }
    return new Response(
      JSON.stringify({
        candidates: [{ content: { parts: [{ text: '{"reply":"OK"}' }] } }],
      }),
      { status: 200, headers: { "Content-Type": "application/json" } }
    );
  };

  try {
    const req1 = new Request("https://openmoney.app.br/api/ai/chat", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-OpenMoney-AI-Key": "AIzaSyTestKey",
      },
      body: JSON.stringify({
        provider: "gemini",
        useManaged: false,
        systemPrompt: "Prompt de sistema",
        userPrompt: "Olá",
      }),
    });

    const res1 = await handleAiRoutes(makeCtx({ request: req1, env }));
    assert.equal(res1.status, 200);
    const json1 = await res1.json();
    assert.equal(json1.model, "gemini-2.5-flash");
    assert.equal(fallbackUrls.length, 2);
    assert.deepEqual(fallbackUrls[0].body.system_instruction, {
      parts: [{ text: "Prompt de sistema" }],
    });
    assert.equal(fallbackUrls[0].body.contents[0].role, "user");

    // Cenário 2: HTTP 401 interrompe imediatamente na 1ª tentativa
    const authUrls = [];
    globalThis.fetch = async (url) => {
      authUrls.push(String(url));
      return new Response(
        JSON.stringify({ error: { message: "API key not valid" } }),
        { status: 401, headers: { "Content-Type": "application/json" } }
      );
    };

    const req2 = new Request("https://openmoney.app.br/api/ai/chat", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-OpenMoney-AI-Key": "invalid-key",
      },
      body: JSON.stringify({
        provider: "gemini",
        useManaged: false,
        userPrompt: "Olá",
      }),
    });

    const res2 = await handleAiRoutes(makeCtx({ request: req2, env }));
    assert.equal(res2.status, 401);
    assert.equal(authUrls.length, 1);
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test("Cota gerenciada (user_ai_usage) não é incrementada em falha e é incrementada após sucesso", async () => {
  const db = new MockAiD1Database();
  const env = {
    DB: db,
    AI_MANAGED_GEMINI_KEY: "AIzaSyManagedTest",
  };
  const originalFetch = globalThis.fetch;
  const todayIso = new Date().toISOString().substring(0, 10);
  const usageKey = `u-quota::${todayIso}`;

  try {
    // 1. Falha em todos os modelos -> cota permanece 0
    globalThis.fetch = async () =>
      new Response(
        JSON.stringify({ error: { message: "Service unavailable" } }),
        { status: 503, headers: { "Content-Type": "application/json" } }
      );

    const failReq = new Request("https://openmoney.app.br/api/ai/chat", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        provider: "gemini",
        useManaged: true,
        userPrompt: "Teste falha",
      }),
    });

    const failRes = await handleAiRoutes(
      makeCtx({ request: failReq, env, userId: "u-quota" })
    );
    assert.equal(failRes.status, 503);
    assert.equal(db.aiUsage.get(usageKey) || 0, 0);

    // 2. Sucesso -> cota incrementa para 1
    globalThis.fetch = async () =>
      new Response(
        JSON.stringify({
          candidates: [{ content: { parts: [{ text: '{"reply":"OK"}' }] } }],
        }),
        { status: 200, headers: { "Content-Type": "application/json" } }
      );

    const okReq = new Request("https://openmoney.app.br/api/ai/chat", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        provider: "gemini",
        useManaged: true,
        userPrompt: "Teste sucesso",
      }),
    });

    const okRes = await handleAiRoutes(
      makeCtx({ request: okReq, env, userId: "u-quota" })
    );
    assert.equal(okRes.status, 200);
    assert.equal(db.aiUsage.get(usageKey), 1);
  } finally {
    globalThis.fetch = originalFetch;
  }
});
