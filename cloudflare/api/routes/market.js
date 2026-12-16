// Auto-extracted from functions/api/[[route]].js
import { corsHeaders, jsonResponse } from "../http.js";

export async function handleMarketRoutes(ctx) {
  const { request, env, url, path, origin, isPublicOrAi } = ctx;
  // ==========================================================================
  // 0.0 GET /api/market/quotes & /api/market/indicators (Proxy sem CORS)
  // ==========================================================================
  if (path === "/api/market/quotes" && request.method === "GET") {
    const rawSyms = String(url.searchParams.get("symbols") || "").trim();
    const symbols = rawSyms
      .split(",")
      .map((s) => s.trim().toUpperCase())
      .filter((s) => s.length > 0)
      .slice(0, 40);
    const quotes = {};
    const nowIso = new Date().toISOString();
    await Promise.all(
      symbols.map(async (sym) => {
        try {
          // Criptomoedas (ex: BTC-BRL, USDC-BRL, BTC-USD): tenta Binance primeiro
          if (/^[A-Z0-9]+-(BRL|USD)$/.test(sym)) {
            const [base, quote] = sym.split("-");
            if (quote === "USD" && (base === "USDC" || base === "USDT")) {
              quotes[sym] = {
                price: 1.0,
                currency: "USD",
                updatedAt: nowIso,
                source: "USD Paridade",
              };
              return;
            }
            const binanceSym = quote === "USD" ? `${base}USDT` : `${base}BRL`;
            try {
              const bRes = await fetch(
                `https://api.binance.com/api/v3/ticker/price?symbol=${encodeURIComponent(binanceSym)}`,
                { headers: { "User-Agent": "OpenMoney-Worker/1.0" } }
              );
              if (bRes.ok) {
                const bJson = await bRes.json();
                const bPrice = Number(bJson?.price || 0);
                if (bPrice > 0) {
                  quotes[sym] = {
                    price: bPrice,
                    currency: quote,
                    updatedAt: nowIso,
                    source: "Binance",
                  };
                  return;
                }
              }
            } catch (_) {}
            try {
              const cbRes = await fetch(
                `https://api.coinbase.com/v2/prices/${encodeURIComponent(base)}-${encodeURIComponent(quote)}/spot`,
                { headers: { "User-Agent": "OpenMoney-Worker/1.0" } }
              );
              if (cbRes.ok) {
                const cbJson = await cbRes.json();
                const cbPrice = Number(cbJson?.data?.amount || 0);
                if (cbPrice > 0) {
                  quotes[sym] = {
                    price: cbPrice,
                    currency: quote,
                    updatedAt: nowIso,
                    source: "Coinbase",
                  };
                  return;
                }
              }
            } catch (_) {}
          }

          const upstream = await fetch(
            `https://query1.finance.yahoo.com/v8/finance/chart/${encodeURIComponent(sym)}?range=1d&interval=1d`,
            { headers: { "User-Agent": "OpenMoney-Worker/1.0" } }
          );
          if (!upstream.ok) return;
          const json = await upstream.json();
          const meta = json?.chart?.result?.[0]?.meta;
          const price = Number(meta?.regularMarketPrice || meta?.chartPreviousClose || 0);
          if (price > 0) {
            quotes[sym] = {
              price,
              currency: String(meta?.currency || "BRL"),
              updatedAt: nowIso,
              source: "Yahoo Finance",
            };
          }
        } catch (_) {}
      })
    );
    const res = jsonResponse({ quotes, updatedAt: nowIso }, 200, origin);
    res.headers.set("Cache-Control", "public, max-age=300");
    return res;
  }

  if (path === "/api/market/indicators" && request.method === "GET") {
    const fetchSgs = async (serie) => {
      try {
        const r = await fetch(
          `https://api.bcb.gov.br/dados/serie/bcdata.sgs.${serie}/dados/ultimos/1?formato=json`,
          { headers: { "User-Agent": "OpenMoney-Worker/1.0" } }
        );
        if (!r.ok) return null;
        const arr = await r.json();
        const val = Number(String(arr?.[0]?.valor || "").replace(",", "."));
        return Number.isFinite(val) ? val : null;
      } catch (_) {
        return null;
      }
    };
    const now = new Date();
    const minStart = new Date(now.getFullYear() - 9, now.getMonth(), now.getDate());
    let startDate = new Date(now.getFullYear() - 3, now.getMonth(), now.getDate());
    const rawFrom = String(url.searchParams.get("cdiFrom") || "").trim();
    if (/^\d{4}-\d{2}-\d{2}$/.test(rawFrom)) {
      const parsed = new Date(`${rawFrom}T00:00:00Z`);
      if (!Number.isNaN(parsed.getTime())) {
        startDate = parsed < minStart ? minStart : parsed;
      }
    }
    if (startDate > now) startDate = now;
    const fmtBr = (d) =>
      `${String(d.getDate()).padStart(2, "0")}/${String(d.getMonth() + 1).padStart(2, "0")}/${d.getFullYear()}`;
    const fetchCdiDailySeries = async () => {
      try {
        const r = await fetch(
          `https://api.bcb.gov.br/dados/serie/bcdata.sgs.12/dados?formato=json&dataInicial=${fmtBr(startDate)}&dataFinal=${fmtBr(now)}`,
          { headers: { "User-Agent": "OpenMoney-Worker/1.0" } }
        );
        if (!r.ok) return {};
        const arr = await r.json();
        if (!Array.isArray(arr)) return {};
        const out = {};
        for (const item of arr) {
          const parts = String(item?.data || "").trim().split("/");
          if (parts.length !== 3) continue;
          const iso = `${parts[2].padStart(4, "0")}-${parts[1].padStart(2, "0")}-${parts[0].padStart(2, "0")}`;
          const val = Number(String(item?.valor || "").replace(",", "."));
          if (Number.isFinite(val)) out[iso] = val;
        }
        return out;
      } catch (_) {
        return {};
      }
    };
    const [cdi, selic, ipca, cdiDailySeries] = await Promise.all([
      fetchSgs(4389),
      fetchSgs(432),
      fetchSgs(13522),
      fetchCdiDailySeries(),
    ]);
    const res = jsonResponse(
      {
        cdiAnnual: cdi ?? 11.15,
        selicAnnual: selic ?? 11.25,
        ipca12m: ipca ?? 4.5,
        cdiDailySeries,
        updatedAt: now.toISOString(),
      },
      200,
      origin
    );
    res.headers.set("Cache-Control", "public, max-age=3600");
    return res;
  }

  if (path === "/api/market/tesouro" && request.method === "GET") {
    const csvUrl =
      "https://www.tesourotransparente.gov.br/ckan/dataset/df56aa42-484a-4a59-8184-7676580c81e3/resource/796d2059-14e9-44e3-80c9-2d9e30b405c1/download/precotaxatesourodireto.csv";
    const normAccents = (s) =>
      String(s || "")
        .toLowerCase()
        .replace(/[áàâãä]/g, "a")
        .replace(/[éèêë]/g, "e")
        .replace(/[íìîï]/g, "i")
        .replace(/[óòôõö]/g, "o")
        .replace(/[úùûü]/g, "u")
        .replace(/ç/g, "c");
    const bonds = {};
    try {
      const r = await fetch(csvUrl, {
        headers: {
          "User-Agent": "OpenMoney-Worker/1.0",
          Range: "bytes=0-24575",
          Accept: "text/csv,text/plain,*/*",
        },
      });
      if (r.ok && r.body) {
        const maxBytes = 24576;
        const reader = r.body.getReader();
        const chunks = [];
        let total = 0;
        while (total < maxBytes) {
          const { done, value } = await reader.read();
          if (done || !value) break;
          const remain = maxBytes - total;
          if (value.byteLength <= remain) {
            chunks.push(value);
            total += value.byteLength;
          } else {
            chunks.push(value.subarray(0, remain));
            total += remain;
            break;
          }
        }
        try {
          await reader.cancel();
        } catch (_) {}
        const merged = new Uint8Array(total);
        let offset = 0;
        for (const c of chunks) {
          merged.set(c, offset);
          offset += c.byteLength;
        }
        const text = new TextDecoder("utf-8", { fatal: false }).decode(merged);
        const lines = text.split(/\r?\n/);
        for (let i = 0; i < lines.length; i++) {
          const line = lines[i].trim();
          if (!line || (i === 0 && line.toLowerCase().includes("tipo titulo"))) continue;
          const cols = line.split(";");
          if (cols.length < 7) continue;
          const tipoNorm = normAccents(cols[0].trim());
          const hasJuros = tipoNorm.includes("juros") || tipoNorm.includes("semestrais");
          let family = null;
          if (tipoNorm.includes("renda")) family = "renda_mais";
          else if (tipoNorm.includes("educa")) family = "educa_mais";
          else if (tipoNorm.includes("igpm")) family = hasJuros ? "igpm_juros" : "igpm";
          else if (tipoNorm.includes("ipca")) family = hasJuros ? "ipca_juros" : "ipca";
          else if (tipoNorm.includes("selic")) family = "selic";
          else if (tipoNorm.includes("prefixado")) family = hasJuros ? "prefixado_juros" : "prefixado";
          if (!family) continue;
          const vencParts = cols[1].trim().split("/");
          const baseParts = cols[2].trim().split("/");
          if (vencParts.length !== 3 || baseParts.length !== 3) continue;
          const vencYear = Number(vencParts[2]);
          if (!Number.isFinite(vencYear)) continue;
          const dataBase = `${baseParts[2].padStart(4, "0")}-${baseParts[1].padStart(2, "0")}-${baseParts[0].padStart(2, "0")}`;
          let puVenda = Number(cols[6].trim().replace(",", "."));
          if ((!Number.isFinite(puVenda) || puVenda <= 0) && cols.length >= 8) {
            puVenda = Number(cols[7].trim().replace(",", "."));
          }
          if (!Number.isFinite(puVenda) || puVenda <= 0) continue;
          const putKey = (k) => {
            const prev = bonds[k];
            if (!prev || dataBase > prev.dataBase) {
              bonds[k] = { puVenda, dataBase };
            }
          };
          putKey(`${family}:${vencYear}`);
          if (family === "renda_mais" && vencYear > 2020) {
            putKey(`renda_mais:${vencYear - 19}`);
          } else if (family === "educa_mais" && vencYear > 2010) {
            putKey(`educa_mais:${vencYear - 4}`);
          }
        }
      }
    } catch (_) {}
    const res = jsonResponse(
      { bonds, updatedAt: new Date().toISOString() },
      200,
      origin
    );
    res.headers.set("Cache-Control", "public, max-age=1800");
    return res;
  }

  if (path === "/api/market/fii-dividends" && request.method === "GET") {
    const rawTickers = String(url.searchParams.get("tickers") || "").trim();
    const rawStockTickers = String(url.searchParams.get("stockTickers") || "").trim();
    const tickers = rawTickers
      .split(",")
      .map((s) => s.trim().toUpperCase())
      .filter((s) => s.length > 0)
      .slice(0, 30);
    const stockTickers = rawStockTickers
      .split(",")
      .map((s) => s.trim().toUpperCase())
      .filter((s) => s.length > 0)
      .slice(0, 30);
    const dividends = {};
    const unwrapB3Json = (val) => {
      if (typeof val === "string") {
        try {
          return JSON.parse(val);
        } catch (_) {
          return null;
        }
      }
      return val;
    };
    const parseBrToIso = (raw) => {
      const s = String(raw || "").trim();
      const parts = s.split("/");
      if (parts.length !== 3) return null;
      return `${parts[2].padStart(4, "0")}-${parts[1].padStart(2, "0")}-${parts[0].padStart(2, "0")}`;
    };
    const stockIsinMatches = (ticker, isin) => {
      const normIsin = String(isin || "").trim().toUpperCase();
      if (!normIsin) return true;
      const m = ticker.split(".")[0].match(/^[A-Z]{4}(\d{1,2})[A-Z]?$/);
      if (!m) return true;
      const suffix = m[1];
      if (suffix === "3") return normIsin.includes("ACNOR");
      if (suffix === "4") return normIsin.includes("ACNPR");
      if (suffix === "5") return normIsin.includes("ACNPA") || normIsin.includes("ACNPR");
      if (suffix === "6") return normIsin.includes("ACNPB") || normIsin.includes("ACNPR");
      if (suffix === "11") return normIsin.includes("CDAM") || normIsin.includes("UNT");
      return true;
    };
    const extractFirstTbodyRows = (html) => {
      const m = String(html || "").match(/<tbody[^>]*>([\s\S]*?)<\/tbody>/i);
      if (!m) return [];
      const tbody = m[1];
      const rows = [];
      for (const rm of tbody.matchAll(/<tr[^>]*>([\s\S]*?)<\/tr>/gi)) {
        const cells = [];
        for (const cm of rm[1].matchAll(/<td[^>]*>([\s\S]*?)<\/td>/gi)) {
          cells.push(
            cm[1]
              .replace(/<[^>]+>/g, " ")
              .replace(/&nbsp;/gi, " ")
              .replace(/\s+/g, " ")
              .trim()
          );
        }
        if (cells.length > 0) rows.push(cells);
      }
      return rows;
    };
    const parseFundamentusFiiHtml = (ticker, html) => {
      const events = [];
      for (const cells of extractFirstTbodyRows(html)) {
        if (cells.length < 4) continue;
        const comIso = parseBrToIso(cells[0]);
        const payIso = parseBrToIso(cells[2]);
        const rate = Number(String(cells[3] || "").replace(/\./g, "").replace(",", "."));
        if (!comIso || !payIso || !Number.isFinite(rate) || rate <= 0) continue;
        events.push({
          ticker,
          paymentDateIso: payIso,
          lastDatePriorIso: comIso,
          ratePerQuota: rate,
          label: String(cells[1] || "RENDIMENTO").trim().toUpperCase(),
          relatedTo: "",
          isinCode: "",
          source: "Fundamentus",
        });
      }
      events.sort((a, b) => b.paymentDateIso.localeCompare(a.paymentDateIso));
      return events;
    };
    const parseFundamentusStockHtml = (ticker, html) => {
      const events = [];
      for (const cells of extractFirstTbodyRows(html)) {
        if (cells.length < 4) continue;
        const comIso = parseBrToIso(cells[0]);
        const baseRate = Number(String(cells[1] || "").replace(/\./g, "").replace(",", "."));
        const payIso = parseBrToIso(cells[3]);
        const perShares = cells.length >= 5 ? (parseInt(cells[4], 10) || 1) : 1;
        if (!comIso || !payIso || !Number.isFinite(baseRate) || baseRate <= 0) continue;
        const rate = perShares > 0 ? baseRate / perShares : baseRate;
        events.push({
          ticker,
          paymentDateIso: payIso,
          lastDatePriorIso: comIso,
          ratePerQuota: rate,
          label: String(cells[2] || "DIVIDENDO").trim().toUpperCase(),
          relatedTo: "",
          isinCode: "",
          source: "Fundamentus",
        });
      }
      events.sort((a, b) => b.paymentDateIso.localeCompare(a.paymentDateIso));
      return events;
    };
    const browserUa =
      "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36";
    await Promise.all([
      ...tickers.map(async (ticker) => {
        const clean = ticker.split(".")[0];
        const m = clean.match(/^([A-Z]{4})\d{1,2}[A-Z]?$/);
        const code = m ? m[1] : clean.slice(0, 4);
        let events = [];
        if (code) {
          try {
            const b64 = btoa(JSON.stringify({ typeFund: 7, identifierFund: code }));
            const r = await fetch(
              `https://sistemaswebb3-listados.b3.com.br/fundsProxy/fundsCall/GetListedSupplementFunds/${b64}`,
              {
                signal: AbortSignal.timeout(6000),
                headers: {
                  "User-Agent": browserUa,
                  Accept: "application/json",
                  Referer: "https://sistemaswebb3-listados.b3.com.br/",
                },
              }
            );
            if (r.ok) {
              const json = unwrapB3Json(await r.json());
              const list = Array.isArray(json?.cashDividends) ? json.cashDividends : [];
              for (const item of list) {
                const isin = String(item?.isinCode || item?.assetIssued || "").trim().toUpperCase();
                if (isin.length >= 9 && !isin.includes("CTF") && isin.includes("R")) continue;
                const payIso = parseBrToIso(item?.paymentDate);
                const comIso = parseBrToIso(item?.lastDatePrior) || parseBrToIso(item?.approvedOn) || payIso;
                const rate = Number(String(item?.rate || "").replace(/\./g, "").replace(",", "."));
                if (!payIso || !comIso || !Number.isFinite(rate) || rate <= 0) continue;
                events.push({
                  ticker,
                  paymentDateIso: payIso,
                  lastDatePriorIso: comIso,
                  ratePerQuota: rate,
                  label: String(item?.label || "RENDIMENTO").trim(),
                  relatedTo: String(item?.relatedTo || "").trim(),
                  isinCode: isin,
                  source: "B3",
                });
              }
              events.sort((a, b) => b.paymentDateIso.localeCompare(a.paymentDateIso));
            }
          } catch (_) {}
        }
        if (events.length === 0 && clean) {
          try {
            const fr = await fetch(
              `https://www.fundamentus.com.br/fii_proventos.php?papel=${encodeURIComponent(clean)}&tipo=2`,
              {
                signal: AbortSignal.timeout(6000),
                headers: {
                  "User-Agent": browserUa,
                  Accept: "text/html,application/xhtml+xml",
                },
              }
            );
            if (fr.ok) {
              const html = new TextDecoder("iso-8859-1").decode(
                await fr.arrayBuffer()
              );
              events = parseFundamentusFiiHtml(ticker, html);
            }
          } catch (_) {}
        }
        if (events.length > 0) dividends[ticker] = events;
      }),
      ...stockTickers.map(async (ticker) => {
        const clean = ticker.split(".")[0];
        const m = clean.match(/^([A-Z]{4})\d{1,2}[A-Z]?$/);
        const code = m ? m[1] : clean.slice(0, 4);
        let events = [];
        if (code) {
          try {
            const b64 = btoa(JSON.stringify({ issuingCompany: code, language: "pt-br" }));
            const r = await fetch(
              `https://sistemaswebb3-listados.b3.com.br/listedCompaniesProxy/CompanyCall/GetListedSupplementCompany/${b64}`,
              {
                signal: AbortSignal.timeout(6000),
                headers: {
                  "User-Agent": browserUa,
                  Accept: "application/json",
                  Referer: "https://sistemaswebb3-listados.b3.com.br/",
                },
              }
            );
            if (r.ok) {
              const json = unwrapB3Json(await r.json());
              const company = Array.isArray(json) ? json[0] : json;
              const list = Array.isArray(company?.cashDividends) ? company.cashDividends : [];
              for (const item of list) {
                const isin = String(item?.isinCode || item?.assetIssued || "").trim().toUpperCase();
                if (!stockIsinMatches(ticker, isin)) continue;
                const payIso = parseBrToIso(item?.paymentDate);
                const comIso = parseBrToIso(item?.lastDatePrior) || parseBrToIso(item?.approvedOn) || payIso;
                const rate = Number(String(item?.rate || "").replace(/\./g, "").replace(",", "."));
                if (!payIso || !comIso || !Number.isFinite(rate) || rate <= 0) continue;
                events.push({
                  ticker,
                  paymentDateIso: payIso,
                  lastDatePriorIso: comIso,
                  ratePerQuota: rate,
                  label: String(item?.label || "DIVIDENDO").trim(),
                  relatedTo: String(item?.relatedTo || "").trim(),
                  isinCode: isin,
                  source: "B3",
                });
              }
              events.sort((a, b) => b.paymentDateIso.localeCompare(a.paymentDateIso));
            }
          } catch (_) {}
        }
        if (events.length === 0 && clean) {
          try {
            const fr = await fetch(
              `https://www.fundamentus.com.br/proventos.php?papel=${encodeURIComponent(clean)}&tipo=2`,
              {
                signal: AbortSignal.timeout(6000),
                headers: {
                  "User-Agent": browserUa,
                  Accept: "text/html,application/xhtml+xml",
                },
              }
            );
            if (fr.ok) {
              const html = new TextDecoder("iso-8859-1").decode(
                await fr.arrayBuffer()
              );
              events = parseFundamentusStockHtml(ticker, html);
            }
          } catch (_) {}
        }
        if (events.length > 0) dividends[ticker] = events;
      }),
    ]);
    const res = jsonResponse(
      { dividends, updatedAt: new Date().toISOString() },
      200,
      origin
    );
    res.headers.set(
      "Cache-Control",
      Object.keys(dividends).length > 0 ? "public, max-age=3600" : "no-store"
    );
    return res;
  }


  return null;
}
