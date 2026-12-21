// Auto-extracted from functions/api/[[route]].js
import { corsHeaders, jsonResponse } from "../http.js";

export const TOP_CRYPTO_CATALOG_JS = [
  { symbol: "BTC", name: "Bitcoin" },
  { symbol: "ETH", name: "Ethereum" },
  { symbol: "SOL", name: "Solana" },
  { symbol: "USDC", name: "USD Coin" },
  { symbol: "USDT", name: "Tether" },
  { symbol: "BNB", name: "BNB" },
  { symbol: "XRP", name: "XRP" },
  { symbol: "ADA", name: "Cardano" },
  { symbol: "DOGE", name: "Dogecoin" },
  { symbol: "LTC", name: "Litecoin" },
  { symbol: "LINK", name: "Chainlink" },
  { symbol: "AVAX", name: "Avalanche" },
  { symbol: "DOT", name: "Polkadot" },
  { symbol: "TRX", name: "TRON" },
  { symbol: "SHIB", name: "Shiba Inu" },
  { symbol: "UNI", name: "Uniswap" },
  { symbol: "ARB", name: "Arbitrum" },
  { symbol: "OP", name: "Optimism" },
  { symbol: "NEAR", name: "NEAR Protocol" },
  { symbol: "SUI", name: "Sui" },
  { symbol: "TON", name: "Toncoin" },
  { symbol: "POL", name: "Polygon (POL)" },
  { symbol: "AAVE", name: "Aave" },
  { symbol: "ATOM", name: "Cosmos" },
  { symbol: "XLM", name: "Stellar" },
  { symbol: "BCH", name: "Bitcoin Cash" },
  { symbol: "APT", name: "Aptos" },
  { symbol: "HBAR", name: "Hedera" },
];

function normAccentsMarketJs(s) {
  return String(s || "")
    .toLowerCase()
    .replace(/[áàâãä]/g, "a")
    .replace(/[éèêë]/g, "e")
    .replace(/[íìîï]/g, "i")
    .replace(/[óòôõö]/g, "o")
    .replace(/[úùûü]/g, "u")
    .replace(/ç/g, "c");
}

function tesouroFamilyPriorityJs(family) {
  switch (family) {
    case "selic":
      return 0;
    case "prefixado":
      return 1;
    case "prefixado_juros":
      return 2;
    case "ipca":
      return 3;
    case "ipca_juros":
      return 4;
    case "renda_mais":
      return 5;
    case "educa_mais":
      return 6;
    case "igpm":
      return 7;
    case "igpm_juros":
      return 8;
    default:
      return 9;
  }
}

export function parseTesouroCsvCatalogJs(csvText) {
  const bonds = {};
  const rawEntries = [];
  if (!csvText) return { bonds, catalog: [] };

  const lines = String(csvText).split(/\r?\n/);
  let maxDataBase = "";
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i].trim();
    if (!line || (i === 0 && line.toLowerCase().includes("tipo titulo"))) continue;
    const cols = line.split(";");
    if (cols.length < 7) continue;

    const tipo = cols[0].trim();
    const tipoNorm = normAccentsMarketJs(tipo);
    const hasJuros = tipoNorm.includes("juros") || tipoNorm.includes("semestrais");
    let family = null;
    if (tipoNorm.includes("renda")) family = "renda_mais";
    else if (tipoNorm.includes("educa")) family = "educa_mais";
    else if (tipoNorm.includes("igpm")) family = hasJuros ? "igpm_juros" : "igpm";
    else if (tipoNorm.includes("ipca")) family = hasJuros ? "ipca_juros" : "ipca";
    else if (tipoNorm.includes("selic")) family = "selic";
    else if (tipoNorm.includes("prefixado")) {
      family = hasJuros ? "prefixado_juros" : "prefixado";
    }
    if (!family) continue;

    const vencParts = cols[1].trim().split("/");
    const baseParts = cols[2].trim().split("/");
    if (vencParts.length !== 3 || baseParts.length !== 3) continue;
    const vencYear = Number(vencParts[2]);
    if (!Number.isFinite(vencYear)) continue;
    const maturityDate = `${vencParts[2].padStart(4, "0")}-${vencParts[1].padStart(2, "0")}-${vencParts[0].padStart(2, "0")}`;
    const dataBase = `${baseParts[2].padStart(4, "0")}-${baseParts[1].padStart(2, "0")}-${baseParts[0].padStart(2, "0")}`;

    const rateCompraRaw = Number(cols[3].trim().replace(",", "."));
    const rateVendaRaw = Number(cols[4].trim().replace(",", "."));
    const rateCompra =
      Number.isFinite(rateCompraRaw) && rateCompraRaw > 0 ? rateCompraRaw : null;
    const rateVenda =
      Number.isFinite(rateVendaRaw) && rateVendaRaw > 0 ? rateVendaRaw : null;

    let puVenda = Number(cols[6].trim().replace(",", "."));
    if ((!Number.isFinite(puVenda) || puVenda <= 0) && cols.length >= 8) {
      puVenda = Number(cols[7].trim().replace(",", "."));
    }
    if (!Number.isFinite(puVenda) || puVenda <= 0) continue;

    const key = `${family}:${vencYear}`;
    const putKey = (k) => {
      const prev = bonds[k];
      if (!prev || dataBase > prev.dataBase) {
        bonds[k] = { puVenda, dataBase };
      }
    };
    putKey(key);
    if (family === "renda_mais" && vencYear > 2020) {
      putKey(`renda_mais:${vencYear - 19}`);
    } else if (family === "educa_mais" && vencYear > 2010) {
      putKey(`educa_mais:${vencYear - 4}`);
    }

    if (dataBase > maxDataBase) maxDataBase = dataBase;

    let title;
    if (family === "renda_mais" && vencYear > 2020) {
      title = `Tesouro Renda+ ${vencYear - 19}`;
    } else if (family === "educa_mais" && vencYear > 2010) {
      title = `Tesouro Educa+ ${vencYear - 4}`;
    } else if (tipo.includes(String(vencYear))) {
      title = tipo;
    } else {
      title = `${tipo} ${vencYear}`;
    }

    const indexer =
      family === "selic"
        ? "selic"
        : family === "prefixado" || family === "prefixado_juros"
          ? "prefixado"
          : "ipca";

    rawEntries.push({
      key,
      title,
      tipo,
      family,
      indexer,
      maturityDate,
      dataBase,
      rateCompra,
      rateVenda,
      puVenda,
    });
  }

  const dedup = new Map();
  for (const item of rawEntries) {
    if (item.dataBase !== maxDataBase) continue;
    const dedupKey = `${item.family}:${item.maturityDate}`;
    if (!dedup.has(dedupKey)) {
      dedup.set(dedupKey, item);
    }
  }

  const catalog = Array.from(dedup.values()).sort((a, b) => {
    const pDiff =
      tesouroFamilyPriorityJs(a.family) - tesouroFamilyPriorityJs(b.family);
    if (pDiff !== 0) return pDiff;
    return a.maturityDate.localeCompare(b.maturityDate);
  });

  return { bonds, catalog };
}

export async function fetchTesouroMarketDataJs() {
  const csvUrl =
    "https://www.tesourotransparente.gov.br/ckan/dataset/df56aa42-484a-4a59-8184-7676580c81e3/resource/796d2059-14e9-44e3-80c9-2d9e30b405c1/download/precotaxatesourodireto.csv";
  try {
    const r = await fetch(csvUrl, {
      signal: AbortSignal.timeout(8000),
      headers: {
        "User-Agent": "OpenMoney-Worker/1.0",
        Range: "bytes=0-32767",
        Accept: "text/csv,text/plain,*/*",
      },
    });
    if (r.ok && r.body) {
      const maxBytes = 32768;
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
      return parseTesouroCsvCatalogJs(text);
    }
  } catch (_) {}
  return { bonds: {}, catalog: [] };
}

export function normalizeYahooSearchQuotesJs(quotes, assetClass = "") {
  if (!Array.isArray(quotes)) return [];
  const allowedTypes = new Set(["EQUITY", "ETF", "MUTUALFUND"]);
  const preferred = String(assetClass || "").trim().toLowerCase();
  const seen = new Set();
  const items = [];

  for (const q of quotes) {
    if (!q || typeof q !== "object") continue;
    const rawSymbol = String(q.symbol || "").trim().toUpperCase();
    const quoteType = String(q.quoteType || "").trim().toUpperCase();
    if (!rawSymbol || !allowedTypes.has(quoteType)) continue;

    const isB3 = rawSymbol.endsWith(".SA");
    const ticker = isB3 ? rawSymbol.slice(0, -3) : rawSymbol;
    if (!ticker) continue;

    let currency = "USD";
    let exchange = String(q.exchDisp || q.exchange || "").trim();
    if (isB3) {
      currency = "BRL";
      exchange = "B3";
    } else if (/\.(DE|PA|AS|MI|MC)$/i.test(rawSymbol)) {
      currency = "EUR";
      if (!exchange) exchange = "EU";
    } else if (!exchange) {
      exchange = "Intl";
    }

    const dedupKey = `${ticker}:${currency}`;
    if (seen.has(dedupKey)) continue;
    seen.add(dedupKey);

    const name = String(q.longname || q.shortname || ticker).trim();
    const upperName = normAccentsMarketJs(name).toUpperCase();

    let assetClassHint = "stock";
    if (quoteType === "ETF") {
      assetClassHint = "etf";
    } else if (
      isB3 &&
      /^[A-Z]{4}(32|33|34|35|39)$/.test(ticker)
    ) {
      assetClassHint = "bdr";
    } else if (
      isB3 &&
      (/^[A-Z]{4}11$/.test(ticker) ||
        upperName.includes("FII") ||
        upperName.includes("IMOB") ||
        upperName.includes("REAL ESTATE"))
    ) {
      assetClassHint = "fii";
    }

    let score = isB3 ? 20 : 10;
    if (preferred === "fii") {
      if (isB3 && /^[A-Z]{4}11$/.test(ticker)) score += 100;
      if (upperName.includes("FII") || upperName.includes("IMOB")) score += 40;
    } else if (preferred === "etf") {
      if (quoteType === "ETF") score += 100;
    } else if (preferred === "bdr") {
      if (isB3 && /^[A-Z]{4}(32|33|34|35|39)$/.test(ticker)) score += 100;
    } else if (preferred === "stock") {
      if (isB3 && /^[A-Z]{4}[3456]$/.test(ticker)) score += 100;
      else if (!isB3 && quoteType === "EQUITY") score += 60;
    }

    items.push({
      ticker,
      rawSymbol,
      name,
      currency,
      exchange,
      quoteType,
      source: "Yahoo Finance",
      assetClassHint,
      _score: score,
    });
  }

  items.sort((a, b) => b._score - a._score);
  return items.map(({ _score, ...rest }) => rest);
}

export async function searchYahooMarketAssetsJs(
  query,
  assetClass = "",
  limit = 20
) {
  const q = String(query || "").trim();
  if (q.length < 2) return [];
  try {
    const res = await fetch(
      `https://query1.finance.yahoo.com/v1/finance/search?q=${encodeURIComponent(q)}&quotesCount=20&newsCount=0&lang=pt-BR&region=BR`,
      {
        signal: AbortSignal.timeout(7000),
        headers: {
          "User-Agent": "OpenMoney-Worker/1.0",
          Accept: "application/json",
        },
      }
    );
    if (!res.ok) return [];
    const json = await res.json();
    return normalizeYahooSearchQuotesJs(json?.quotes || [], assetClass).slice(
      0,
      limit
    );
  } catch (_) {
    return [];
  }
}

export async function searchCryptoMarketAssetsJs(query, limit = 25) {
  const qNorm = normAccentsMarketJs(String(query || "").trim());
  const out = [];
  const seen = new Set();

  for (const item of TOP_CRYPTO_CATALOG_JS) {
    const symNorm = item.symbol.toLowerCase();
    const nameNorm = normAccentsMarketJs(item.name);
    if (!qNorm || symNorm.includes(qNorm) || nameNorm.includes(qNorm)) {
      seen.add(item.symbol);
      out.push({
        ticker: item.symbol,
        rawSymbol: `${item.symbol}-BRL`,
        name: item.name,
        currency: "BRL",
        exchange: "Crypto",
        quoteType: "CRYPTOCURRENCY",
        source: "Catálogo Cripto",
        assetClassHint: "crypto",
      });
    }
  }

  if (qNorm.length >= 2 && out.length < limit) {
    try {
      const res = await fetch(
        `https://api.coingecko.com/api/v3/search?query=${encodeURIComponent(query.trim())}`,
        {
          signal: AbortSignal.timeout(6000),
          headers: {
            "User-Agent": "OpenMoney-Worker/1.0",
            Accept: "application/json",
          },
        }
      );
      if (res.ok) {
        const json = await res.json();
        const coins = Array.isArray(json?.coins) ? json.coins : [];
        for (const c of coins) {
          const sym = String(c?.symbol || "").trim().toUpperCase();
          const name = String(c?.name || "").trim();
          if (!sym || !name || seen.has(sym)) continue;
          seen.add(sym);
          out.push({
            ticker: sym,
            rawSymbol: `${sym}-BRL`,
            name,
            currency: "BRL",
            exchange: "CoinGecko",
            quoteType: "CRYPTOCURRENCY",
            source: "CoinGecko",
            assetClassHint: "crypto",
          });
          if (out.length >= limit) break;
        }
      }
    } catch (_) {}
  }

  return out.slice(0, limit);
}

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
    const { bonds, catalog } = await fetchTesouroMarketDataJs();
    const res = jsonResponse(
      { bonds, catalog, updatedAt: new Date().toISOString() },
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


  if (path === "/api/market/search" && request.method === "GET") {
    const q = String(url.searchParams.get("q") || "").trim();
    const type = String(url.searchParams.get("type") || "stock")
      .trim()
      .toLowerCase();
    const rawLimit = Number(url.searchParams.get("limit") || 20);
    const limit =
      Number.isFinite(rawLimit) && rawLimit > 0
        ? Math.min(40, Math.floor(rawLimit))
        : 20;

    let results = [];
    if (type === "tesouro") {
      const { catalog } = await fetchTesouroMarketDataJs();
      const qNorm = normAccentsMarketJs(q);
      results = (
        qNorm
          ? catalog.filter(
              (c) =>
                normAccentsMarketJs(c.title).includes(qNorm) ||
                normAccentsMarketJs(c.tipo).includes(qNorm) ||
                c.maturityDate.includes(qNorm)
            )
          : catalog
      ).slice(0, limit);
    } else if (type === "crypto") {
      results = await searchCryptoMarketAssetsJs(q, limit);
    } else if (q.length >= 2) {
      results = await searchYahooMarketAssetsJs(q, type, limit);
    }

    const res = jsonResponse(
      { results, updatedAt: new Date().toISOString() },
      200,
      origin
    );
    res.headers.set(
      "Cache-Control",
      results.length > 0 || q.length < 2 ? "public, max-age=1800" : "no-store"
    );
    return res;
  }

  if (path === "/api/market/cnpj" && request.method === "GET") {
    const ticker = String(url.searchParams.get("ticker") || "")
      .trim()
      .toUpperCase()
      .replace(/\.SA$/, "");
    const assetClass = String(url.searchParams.get("assetClass") || "stock")
      .trim()
      .toLowerCase();

    const formatCnpj = (raw) => {
      const d = String(raw || "").replace(/\D/g, "");
      if (d.length !== 14) return null;
      return `${d.slice(0, 2)}.${d.slice(2, 5)}.${d.slice(5, 8)}/${d.slice(8, 12)}-${d.slice(12, 14)}`;
    };

    let cnpj = null;
    if (assetClass === "tesouro") {
      cnpj = "00.394.460/0058-87";
    } else if (ticker.length >= 4) {
      const prefix4 = ticker.slice(0, 4);
      try {
        if (assetClass === "fii") {
          const payload = btoa(JSON.stringify({ typeFund: 7, cnpj: "", identifier: prefix4 }));
          const resp = await fetch(
            `https://sistemaswebb3-listados.b3.com.br/fundsProxy/fundsCall/GetDetailFundSIG/${payload}`,
            { headers: { Accept: "application/json" } }
          );
          if (resp.ok) {
            const data = await resp.json();
            cnpj = formatCnpj(data?.detailFund?.cnpj || data?.cnpj);
          }
        } else if (["stock", "etf", "bdr"].includes(assetClass)) {
          const payload = btoa(
            JSON.stringify({ language: "pt-br", pageNumber: 1, pageSize: 10, company: prefix4 })
          );
          const resp = await fetch(
            `https://sistemaswebb3-listados.b3.com.br/listedCompaniesProxy/CompanyCall/GetInitialCompanies/${payload}`,
            { headers: { Accept: "application/json" } }
          );
          if (resp.ok) {
            const data = await resp.json();
            const list = Array.isArray(data?.results) ? data.results : [];
            for (const item of list) {
              const issuing = String(item?.issuingCompany || "").trim().toUpperCase();
              if (issuing === prefix4 || list.length === 1) {
                cnpj = formatCnpj(item?.cnpj);
                if (cnpj) break;
              }
            }
          }
        }
      } catch (_) {}
    }

    const res = jsonResponse({ ticker, assetClass, cnpj }, 200, origin);
    res.headers.set("Cache-Control", cnpj ? "public, max-age=86400" : "no-store");
    return res;
  }

  return null;
}
