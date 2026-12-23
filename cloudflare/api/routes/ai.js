// Auto-extracted from functions/api/[[route]].js
import { jsonResponse } from "../http.js";

function buildCandidateModels(preferredModel, defaults) {
  const result = [];
  const seen = new Set();
  const pref = String(preferredModel || "").trim();
  if (pref) {
    seen.add(pref);
    result.push(pref);
  }
  for (const m of defaults) {
    if (!seen.has(m)) {
      seen.add(m);
      result.push(m);
    }
  }
  return result;
}

function isFatalAuthError(status, errText) {
  if (status === 401 || status === 403) return true;
  if (status === 400) {
    const lower = String(errText || "").toLowerCase();
    return (
      lower.includes("api_key_invalid") ||
      lower.includes("api key not valid") ||
      lower.includes("invalid api key")
    );
  }
  return false;
}

function isOpenRouterFreeModel(model) {
  const m = String(model || "").trim();
  return m === "openrouter/free" || m.endsWith(":free");
}

async function extractErrorMessage(upstream) {
  let errText = `HTTP ${upstream.status}`;
  try {
    const errJson = await upstream.json();
    if (errJson && errJson.error && errJson.error.message) {
      errText = String(errJson.error.message);
    } else if (errJson && errJson.message) {
      errText = String(errJson.message);
    }
  } catch (_) {}
  return errText;
}

async function fetchWithTimeout(url, init, timeoutMs = 20000) {
  const opts = { ...init };
  if (typeof AbortSignal !== "undefined" && typeof AbortSignal.timeout === "function") {
    opts.signal = AbortSignal.timeout(timeoutMs);
  }
  return fetch(url, opts);
}

function pickBestError(errors) {
  if (!errors || errors.length === 0) return null;
  for (const e of errors) {
    if (isFatalAuthError(e.status, e.message)) return e;
  }
  for (const e of errors) {
    if (e.status === 429 || e.status === 503 || e.status === 504 || e.status === 408) {
      return e;
    }
  }
  return errors[errors.length - 1];
}

export async function handleAiRoutes(ctx) {
  const { request, env, url, path, origin, isPublicOrAi } = ctx;
  const { userId, claims } = ctx;
  // ==========================================================================
  // 9. GET /api/ai/capabilities & POST /api/ai/chat (Assistente IA & Proxy CORS)
  // ==========================================================================
  if (path === "/api/ai/capabilities" && request.method === "GET") {
    const managedProviders = [];
    if (env.AI_MANAGED_OPENROUTER_KEY) managedProviders.push("openrouter");
    if (env.AI_MANAGED_GEMINI_KEY) managedProviders.push("gemini");
    if (env.AI_MANAGED_ANTHROPIC_KEY) managedProviders.push("claude");
    if (env.AI_MANAGED_OPENAI_KEY) managedProviders.push("openai");

    const dailyLimit = Math.max(1, Number(env.AI_DAILY_LIMIT || 25));
    const todayIso = new Date().toISOString().substring(0, 10);
    const usageRow = await env.DB.prepare(
      "SELECT request_count FROM user_ai_usage WHERE user_id = ?1 AND usage_date = ?2"
    )
      .bind(userId, todayIso)
      .first();

    return jsonResponse(
      {
        ok: true,
        managedAvailable: managedProviders.length > 0,
        managedProviders,
        dailyLimit,
        usedToday: usageRow ? Number(usageRow.request_count || 0) : 0,
      },
      200,
      origin
    );
  }

  if (path === "/api/ai/chat" && request.method === "POST") {
    let body = {};
    try {
      body = await request.json();
    } catch (_) {
      return jsonResponse({ error: "Payload JSON inválido." }, 400, origin);
    }

    const provider = String(
      body.provider || request.headers.get("X-OpenMoney-AI-Provider") || "openrouter"
    )
      .trim()
      .toLowerCase();
    const useManaged = body.useManaged === true;
    const systemPrompt = String(body.systemPrompt || "").trim();
    const userPrompt = String(body.userPrompt || "").trim();
    const preferredModel = String(body.model || "").trim();
    const attachment =
      body.attachment && typeof body.attachment === "object"
        ? body.attachment
        : null;

    if (!userPrompt) {
      return jsonResponse(
        { error: "Informe a mensagem para a Assistente." },
        400,
        origin
      );
    }

    let apiKey = "";
    let todayIso = "";
    if (useManaged) {
      if (provider === "openrouter") apiKey = String(env.AI_MANAGED_OPENROUTER_KEY || "").trim();
      else if (provider === "gemini") apiKey = String(env.AI_MANAGED_GEMINI_KEY || "").trim();
      else if (provider === "claude") apiKey = String(env.AI_MANAGED_ANTHROPIC_KEY || "").trim();
      else if (provider === "openai") apiKey = String(env.AI_MANAGED_OPENAI_KEY || "").trim();

      if (!apiKey) {
        return jsonResponse(
          {
            error:
              "O provedor gerenciado solicitado não está ativo neste servidor. Configure sua própria chave (BYOK) ou use o Modo Sem Chave.",
          },
          400,
          origin
        );
      }

      const dailyLimit = Math.max(1, Number(env.AI_DAILY_LIMIT || 25));
      todayIso = new Date().toISOString().substring(0, 10);
      const usageRow = await env.DB.prepare(
        "SELECT request_count FROM user_ai_usage WHERE user_id = ?1 AND usage_date = ?2"
      )
        .bind(userId, todayIso)
        .first();
      const usedToday = usageRow ? Number(usageRow.request_count || 0) : 0;

      if (usedToday >= dailyLimit) {
        return jsonResponse(
          {
            error: `Limite diário de ${dailyLimit} consultas gratuitas atingido. Configure sua própria chave de API ou aguarde a renovação diária.`,
          },
          429,
          origin
        );
      }
    } else {
      apiKey = String(request.headers.get("X-OpenMoney-AI-Key") || "").trim();
      if (!apiKey) {
        return jsonResponse(
          { error: "Chave de API não fornecida no cabeçalho X-OpenMoney-AI-Key." },
          401,
          origin
        );
      }
    }

    let replyText = null;
    let modelUsed = null;
    const errors = [];
    const totalDeadlineMs = Date.now() + 24000;
    const nextAttemptTimeoutMs = () => {
      const remaining = totalDeadlineMs - Date.now();
      return remaining < 3500 ? 0 : Math.min(12000, remaining);
    };

    if (provider === "claude") {
      const candidateModels = buildCandidateModels(preferredModel, [
        "claude-sonnet-4-6",
        "claude-3-7-sonnet-latest",
        "claude-3-5-sonnet-latest",
        "claude-3-5-haiku-latest",
      ]);
      const contentBlocks = [];
      if (attachment && attachment.data) {
        const mime = String(attachment.mimeType || "image/jpeg");
        contentBlocks.push({
          type: mime === "application/pdf" ? "document" : "image",
          source: {
            type: "base64",
            media_type: mime,
            data: String(attachment.data),
          },
        });
      }
      contentBlocks.push({ type: "text", text: userPrompt });

      for (const m of candidateModels) {
        const attemptTimeout = nextAttemptTimeoutMs();
        if (!attemptTimeout) break;
        try {
          const upstream = await fetchWithTimeout("https://api.anthropic.com/v1/messages", {
            method: "POST",
            headers: {
              "Content-Type": "application/json; charset=utf-8",
              "x-api-key": apiKey,
              "anthropic-version": "2023-06-01",
            },
            body: JSON.stringify({
              model: m,
              max_tokens: 2048,
              temperature: 0.15,
              system: systemPrompt,
              messages: [{ role: "user", content: contentBlocks }],
            }),
          }, attemptTimeout);
          if (!upstream.ok) {
            const errText = await extractErrorMessage(upstream);
            errors.push({ status: upstream.status, message: `Erro no provedor Claude (${m}): ${errText}` });
            if (isFatalAuthError(upstream.status, errText)) break;
            continue;
          }
          const data = await upstream.json();
          const firstBlock =
            Array.isArray(data.content) &&
            data.content.find((b) => b && b.type === "text" && b.text);
          replyText = firstBlock ? String(firstBlock.text).trim() : null;
          if (replyText) {
            modelUsed = m;
            break;
          }
        } catch (e) {
          errors.push({
            status: 504,
            message: `Falha na requisição Claude (${m}): ${e && e.message ? e.message : String(e)}`,
          });
          continue;
        }
      }
    } else if (provider === "openrouter") {
      const candidateModels = buildCandidateModels(preferredModel, [
        "google/gemini-2.5-flash-lite",
        "google/gemini-2.5-flash",
        "openai/gpt-4o-mini",
        "openrouter/free",
      ]);

      const hasImageAttachment =
        attachment &&
        attachment.data &&
        String(attachment.mimeType || "").startsWith("image/");
      const userContent = hasImageAttachment
        ? [
            { type: "text", text: userPrompt },
            {
              type: "image_url",
              image_url: {
                url: `data:${attachment.mimeType};base64,${attachment.data}`,
              },
            },
          ]
        : userPrompt;

      let skipPaidModels = false;

      for (const m of candidateModels) {
        const isFree = isOpenRouterFreeModel(m);
        if (skipPaidModels && !isFree) {
          continue;
        }
        const attemptTimeout = nextAttemptTimeoutMs();
        if (!attemptTimeout) break;

        const sendOpenRouter = async (includeResponseFormat) => {
          const payload = {
            model: m,
            max_tokens: 2048,
            temperature: 0.15,
            messages: [
              ...(systemPrompt ? [{ role: "system", content: systemPrompt }] : []),
              { role: "user", content: userContent },
            ],
          };
          if (includeResponseFormat) {
            payload.response_format = { type: "json_object" };
          }
          return fetchWithTimeout("https://openrouter.ai/api/v1/chat/completions", {
            method: "POST",
            headers: {
              "Content-Type": "application/json; charset=utf-8",
              "Authorization": `Bearer ${apiKey}`,
              "HTTP-Referer": "https://openmoney.app.br",
              "X-Title": "OpenMoney",
            },
            body: JSON.stringify(payload),
          }, attemptTimeout);
        };

        try {
          let upstream = await sendOpenRouter(!isFree);
          if (!upstream.ok) {
            let errText = await extractErrorMessage(upstream);
            if (
              upstream.status === 400 &&
              !isFree &&
              (errText.toLowerCase().includes("response_format") ||
                errText.toLowerCase().includes("json_object"))
            ) {
              upstream = await sendOpenRouter(false);
              if (!upstream.ok) {
                errText = await extractErrorMessage(upstream);
              }
            }
            if (!upstream.ok) {
              errors.push({
                status: upstream.status,
                message: `Erro no provedor OpenRouter (${m}): ${errText}`,
              });
              if (isFatalAuthError(upstream.status, errText)) break;
              if (upstream.status === 402) {
                skipPaidModels = true;
              }
              continue;
            }
          }
          const data = await upstream.json();
          replyText =
            data &&
            Array.isArray(data.choices) &&
            data.choices[0] &&
            data.choices[0].message &&
            data.choices[0].message.content
              ? String(data.choices[0].message.content).trim()
              : null;
          if (replyText) {
            modelUsed = m;
            break;
          }
        } catch (e) {
          errors.push({
            status: 504,
            message: `Falha na requisição OpenRouter (${m}): ${e && e.message ? e.message : String(e)}`,
          });
          continue;
        }
      }
    } else if (provider === "openai") {
      const candidateModels = buildCandidateModels(preferredModel, [
        "gpt-4o-mini",
        "gpt-4o",
      ]);
      const hasImageAttachment =
        attachment &&
        attachment.data &&
        String(attachment.mimeType || "").startsWith("image/");
      const userContent = hasImageAttachment
        ? [
            { type: "text", text: userPrompt },
            {
              type: "image_url",
              image_url: {
                url: `data:${attachment.mimeType};base64,${attachment.data}`,
              },
            },
          ]
        : userPrompt;

      for (const m of candidateModels) {
        const attemptTimeout = nextAttemptTimeoutMs();
        if (!attemptTimeout) break;
        try {
          const upstream = await fetchWithTimeout("https://api.openai.com/v1/chat/completions", {
            method: "POST",
            headers: {
              "Content-Type": "application/json; charset=utf-8",
              "Authorization": `Bearer ${apiKey}`,
            },
            body: JSON.stringify({
              model: m,
              max_tokens: 2048,
              temperature: 0.15,
              response_format: { type: "json_object" },
              messages: [
                ...(systemPrompt ? [{ role: "system", content: systemPrompt }] : []),
                { role: "user", content: userContent },
              ],
            }),
          }, attemptTimeout);
          if (!upstream.ok) {
            const errText = await extractErrorMessage(upstream);
            errors.push({ status: upstream.status, message: `Erro no provedor OpenAI (${m}): ${errText}` });
            if (isFatalAuthError(upstream.status, errText)) break;
            continue;
          }
          const data = await upstream.json();
          replyText =
            data &&
            Array.isArray(data.choices) &&
            data.choices[0] &&
            data.choices[0].message &&
            data.choices[0].message.content
              ? String(data.choices[0].message.content).trim()
              : null;
          if (replyText) {
            modelUsed = m;
            break;
          }
        } catch (e) {
          errors.push({
            status: 504,
            message: `Falha na requisição OpenAI (${m}): ${e && e.message ? e.message : String(e)}`,
          });
          continue;
        }
      }
    } else {
      const candidateModels = buildCandidateModels(preferredModel, [
        "gemini-2.5-flash-lite",
        "gemini-2.5-flash",
        "gemini-flash-latest",
        "gemini-3.5-flash-lite",
        "gemini-3.8-flash",
      ]);

      const parts = [{ text: userPrompt }];
      if (attachment && attachment.data) {
        parts.push({
          inline_data: {
            mime_type: String(attachment.mimeType || "image/jpeg"),
            data: String(attachment.data),
          },
        });
      }

      const geminiBody = {
        contents: [{ role: "user", parts }],
        generationConfig: {
          temperature: 0.15,
          maxOutputTokens: 2048,
          response_mime_type: "application/json",
        },
      };
      if (systemPrompt) {
        geminiBody.system_instruction = {
          parts: [{ text: systemPrompt }],
        };
      }

      for (const m of candidateModels) {
        const attemptTimeout = nextAttemptTimeoutMs();
        if (!attemptTimeout) break;
        try {
          const upstream = await fetchWithTimeout(
            `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(
              m
            )}:generateContent?key=${encodeURIComponent(apiKey)}`,
            {
              method: "POST",
              headers: { "Content-Type": "application/json; charset=utf-8" },
              body: JSON.stringify(geminiBody),
            },
            attemptTimeout
          );
          if (!upstream.ok) {
            const errText = await extractErrorMessage(upstream);
            errors.push({
              status: upstream.status,
              message: `Erro no provedor Gemini (${m}): ${errText}`,
            });
            if (isFatalAuthError(upstream.status, errText)) break;
            continue;
          }
          const data = await upstream.json();
          replyText =
            data &&
            Array.isArray(data.candidates) &&
            data.candidates[0] &&
            data.candidates[0].content &&
            Array.isArray(data.candidates[0].content.parts) &&
            data.candidates[0].content.parts[0] &&
            data.candidates[0].content.parts[0].text
              ? String(data.candidates[0].content.parts[0].text).trim()
              : null;
          if (replyText) {
            modelUsed = m;
            break;
          }
        } catch (e) {
          errors.push({
            status: 504,
            message: `Falha na requisição Gemini (${m}): ${e && e.message ? e.message : String(e)}`,
          });
          continue;
        }
      }
    }

    if (!replyText) {
      const bestErr = pickBestError(errors);
      if (bestErr) {
        return jsonResponse(
          { error: bestErr.message },
          bestErr.status || 502,
          origin
        );
      }
      return jsonResponse(
        { error: "Resposta vazia do provedor de IA." },
        502,
        origin
      );
    }

    if (useManaged) {
      await env.DB.prepare(
        `INSERT INTO user_ai_usage (user_id, usage_date, request_count)
         VALUES (?1, ?2, 1)
         ON CONFLICT(user_id, usage_date) DO UPDATE SET
           request_count = user_ai_usage.request_count + 1`
      )
        .bind(userId, todayIso)
        .run();
    }

    return jsonResponse(
      {
        ok: true,
        provider,
        model: modelUsed,
        text: replyText,
      },
      200,
      origin
    );
  }


  return null;
}
