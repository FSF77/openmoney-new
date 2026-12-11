// Auto-extracted from functions/api/[[route]].js
export function isAllowedOrigin(origin) {
  if (!origin) return false;
  if (
    origin === "https://openmoney.app.br" ||
    origin === "https://www.openmoney.app.br"
  ) {
    return true;
  }
  if (
    /^https:\/\/[a-z0-9-]+\.openmoney-new\.pages\.dev$/.test(origin) ||
    /^https:\/\/[a-z0-9-]+\.openmoney\.pages\.dev$/.test(origin) ||
    origin === "https://openmoney-new.pages.dev" ||
    origin === "https://openmoney.pages.dev"
  ) {
    return true;
  }
  if (
    /^http:\/\/localhost(:\d+)?$/.test(origin) ||
    /^http:\/\/127\.0\.0\.1(:\d+)?$/.test(origin)
  ) {
    return true;
  }
  return false;
}

export function corsHeaders(origin, allowAll = false) {
  let allowed = "https://openmoney.app.br";
  if (allowAll) {
    allowed = origin || "*";
  } else if (isAllowedOrigin(origin)) {
    allowed = origin;
  }
  return {
    "Access-Control-Allow-Origin": allowed,
    "Access-Control-Allow-Methods": "GET, POST, PUT, DELETE, OPTIONS",
    "Access-Control-Allow-Headers":
      "Content-Type, Authorization, MCP-Protocol-Version, Mcp-Session-Id, Accept, X-OpenMoney-Compression, X-OpenMoney-Raw-Size, X-OpenMoney-Prefs, X-OpenMoney-Base-Revision, X-OpenMoney-Force, X-OpenMoney-Compact-Seq, X-OpenMoney-Tz-Offset, X-OpenMoney-AI-Key, X-OpenMoney-AI-Provider",
    "Access-Control-Expose-Headers":
      "Content-Type, WWW-Authenticate, MCP-Protocol-Version, Mcp-Session-Id, X-OpenMoney-Compression, X-OpenMoney-Revision, X-OpenMoney-Sync-Seq, X-OpenMoney-Snapshot-Seq, X-OpenMoney-Updated-At, X-OpenMoney-Prefs, X-OpenMoney-Self-Healed",
    "Content-Type": "application/json; charset=utf-8",
    "Cache-Control": "no-store",
    "Vary": "Origin",
  };
}

export function jsonResponse(data, status = 200, origin = "*", allowAll = false) {
  return new Response(JSON.stringify(data), {
    status,
    headers: corsHeaders(origin, allowAll),
  });
}


export function escapeHtml(str) {
  return String(str || "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#039;");
}


export function extractTzOffsetMinutes(request, url) {
  const raw =
    (url && url.searchParams ? url.searchParams.get("tzOffset") : null) ??
    (request && request.headers ? request.headers.get("X-OpenMoney-Tz-Offset") : null);
  if (raw !== null && raw !== undefined && raw !== "") {
    const parsed = parseInt(String(raw), 10);
    if (!Number.isNaN(parsed) && parsed >= -720 && parsed <= 840) {
      return parsed;
    }
  }
  return -180; // Padrão América/São Paulo (UTC-3)
}

export function formatClientLocalTime(nowIso, tzOffsetMinutes = -180) {
  const offsetMin = Number.isFinite(Number(tzOffsetMinutes))
    ? Math.max(-720, Math.min(840, Number(tzOffsetMinutes)))
    : -180;
  const parsedMs = nowIso ? Date.parse(nowIso) : Date.now();
  const utcMs = Number.isFinite(parsedMs) ? parsedMs : Date.now();
  const localDate = new Date(utcMs + offsetMin * 60000);

  const year = String(localDate.getUTCFullYear()).padStart(4, "0");
  const month = String(localDate.getUTCMonth() + 1).padStart(2, "0");
  const day = String(localDate.getUTCDate()).padStart(2, "0");
  const hourNum = localDate.getUTCHours();
  const hour = String(hourNum).padStart(2, "0");
  const minute = String(localDate.getUTCMinutes()).padStart(2, "0");
  const secStr = String(localDate.getUTCSeconds()).padStart(2, "0");

  const dateStr = `${year}-${month}-${day}`;
  const timeStr = `${hour}:${minute}`;
  return {
    utcMs,
    dateStr,
    timeStr,
    secStr,
    label: `${dateStr} ${timeStr}`,
    hour: hourNum,
    period: Math.floor(hourNum / 6),
  };
}

export function parseBackupLocalPeriod(backupRow, tzOffsetMinutes = -180) {
  if (backupRow && backupRow.created_at) {
    const parsed = Date.parse(backupRow.created_at);
    if (Number.isFinite(parsed)) {
      return formatClientLocalTime(backupRow.created_at, tzOffsetMinutes).period;
    }
  }
  const bDate = String((backupRow && backupRow.backup_date) || "");
  const m = bDate.match(/^\d{4}-\d{2}-\d{2}\s+(\d{2}):(\d{2})/);
  if (m) {
    const h = parseInt(m[1], 10);
    if (!Number.isNaN(h)) return Math.floor(h / 6);
  }
  return 0;
}

