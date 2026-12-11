// Auto-extracted from functions/api/[[route]].js
import { defaultOpenMoneyV7Payload } from "./storage.js";
const encoder = new TextEncoder();
const decoder = new TextDecoder();

export function bytesToBase64(bytes) {
  const u8 = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
  if (typeof u8.toBase64 === "function") {
    return u8.toBase64();
  }
  const CHUNK_SIZE = 0x8000; // 32768
  let binary = "";
  const len = u8.byteLength;
  for (let i = 0; i < len; i += CHUNK_SIZE) {
    const chunk = u8.subarray(i, Math.min(i + CHUNK_SIZE, len));
    binary += String.fromCharCode.apply(null, chunk);
  }
  return btoa(binary);
}

export function base64ToBytes(b64) {
  if (typeof Uint8Array.fromBase64 === "function") {
    return Uint8Array.fromBase64(b64);
  }
  const binary = atob(b64);
  const len = binary.length;
  const bytes = new Uint8Array(len);
  for (let i = 0; i < len; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes;
}

// Compressão Gzip nativa (Web Streams) para manter payloads em <10% do tamanho
export async function compressGzip(text) {
  const cs = new CompressionStream("gzip");
  const writer = cs.writable.getWriter();
  writer.write(encoder.encode(text));
  writer.close();
  const buffer = await new Response(cs.readable).arrayBuffer();
  return new Uint8Array(buffer);
}

// Descompressão Gzip nativa (Web Streams)
export async function decompressGzip(bytes) {
  const ds = new DecompressionStream("gzip");
  const writer = ds.writable.getWriter();
  writer.write(bytes);
  writer.close();
  const buffer = await new Response(ds.readable).arrayBuffer();
  return decoder.decode(buffer);
}

export function base64UrlEncode(strOrBytes) {
  const bytes =
    typeof strOrBytes === "string" ? encoder.encode(strOrBytes) : strOrBytes;
  return bytesToBase64(bytes)
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=+$/, "");
}

export function base64UrlDecodeToBytes(b64url) {
  let b64 = b64url.replace(/-/g, "+").replace(/_/g, "/");
  while (b64.length % 4 !== 0) {
    b64 += "=";
  }
  return base64ToBytes(b64);
}

export function getRpId(request) {
  try {
    const url = new URL(request.url);
    const host = url.hostname.toLowerCase();
    if (host === "localhost" || host === "127.0.0.1") return "localhost";
    if (host.endsWith("openmoney.app.br")) return "openmoney.app.br";
    if (host.endsWith("pages.dev")) return host;
    return host;
  } catch (_) {
    return "openmoney.app.br";
  }
}

export function derToP1363(der) {
  if (der.length === 64) return der;
  try {
    let offset = 2;
    if (der[1] & 0x80) offset += (der[1] & 0x7f);
    offset += 1;
    let rLen = der[offset++];
    let r = der.slice(offset, offset + rLen);
    offset += rLen;
    offset += 1;
    let sLen = der[offset++];
    let s = der.slice(offset, offset + sLen);
    if (r.length === 33 && r[0] === 0) r = r.slice(1);
    if (s.length === 33 && s[0] === 0) s = s.slice(1);
    const out = new Uint8Array(64);
    out.set(r, 32 - r.length);
    out.set(s, 64 - s.length);
    return out;
  } catch (_) {
    return der;
  }
}

export function timingSafeEqual(a, b) {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
}

export async function sha256Hex(str) {
  const buf = await crypto.subtle.digest("SHA-256", encoder.encode(str));
  return Array.from(new Uint8Array(buf))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

export async function hashPasswordPBKDF2(password, saltB64) {
  const salt = base64ToBytes(saltB64);
  const keyMaterial = await crypto.subtle.importKey(
    "raw",
    encoder.encode(password),
    { name: "PBKDF2" },
    false,
    ["deriveBits"]
  );
  const derivedBits = await crypto.subtle.deriveBits(
    {
      name: "PBKDF2",
      salt,
      iterations: 100000,
      hash: "SHA-256",
    },
    keyMaterial,
    256
  );
  return bytesToBase64(new Uint8Array(derivedBits));
}

export function getMasterSecret(env) {
  const secret = (env && (env.MASTER_SECRET || env.JWT_SECRET)) || "";
  if (!secret || typeof secret !== "string" || secret.trim().length === 0) {
    throw new Error(
      "Configuração de segurança pendente: variável MASTER_SECRET não configurada no Cloudflare Pages."
    );
  }
  return secret.trim();
}

export async function signJwt(payload, env) {
  const secret = getMasterSecret(env);
  const header = { alg: "HS256", typ: "JWT" };
  const nowSec = Math.floor(Date.now() / 1000);
  const fullPayload = {
    ...payload,
    iat: nowSec,
    exp: nowSec + 60 * 60 * 24 * 90, // 90 dias
  };
  const signingInput = `${base64UrlEncode(
    JSON.stringify(header)
  )}.${base64UrlEncode(JSON.stringify(fullPayload))}`;
  const key = await crypto.subtle.importKey(
    "raw",
    encoder.encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"]
  );
  const sig = await crypto.subtle.sign(
    "HMAC",
    key,
    encoder.encode(signingInput)
  );
  return `${signingInput}.${base64UrlEncode(new Uint8Array(sig))}`;
}

export async function verifyJwt(token, env) {
  try {
    const parts = token.split(".");
    if (parts.length !== 3) return null;
    const [h, p, s] = parts;
    const signingInput = `${h}.${p}`;
    const secret = getMasterSecret(env);
    const key = await crypto.subtle.importKey(
      "raw",
      encoder.encode(secret),
      { name: "HMAC", hash: "SHA-256" },
      false,
      ["verify"]
    );
    const sigBytes = base64UrlDecodeToBytes(s);
    const valid = await crypto.subtle.verify(
      "HMAC",
      key,
      sigBytes,
      encoder.encode(signingInput)
    );
    if (!valid) return null;
    const payload = JSON.parse(decoder.decode(base64UrlDecodeToBytes(p)));
    const nowSec = Math.floor(Date.now() / 1000);
    if (payload.exp && payload.exp < nowSec) return null;
    return payload;
  } catch (_) {
    return null;
  }
}

export function generateSixDigitCode() {
  const array = new Uint32Array(1);
  crypto.getRandomValues(array);
  const code = 100000 + (array[0] % 900000);
  return String(code);
}

export async function hashResetCode(code, email, secret) {
  const data = encoder.encode(`${code}:${email.toLowerCase()}:${secret}`);
  const hashBuf = await crypto.subtle.digest("SHA-256", data);
  return bytesToBase64(new Uint8Array(hashBuf));
}


// Tabela CRC32 pré-calculada para ZIP
const CRC32_TABLE = new Uint32Array(256);
for (let i = 0; i < 256; i++) {
  let c = i;
  for (let j = 0; j < 8; j++) {
    c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
  }
  CRC32_TABLE[i] = c;
}

export function calculateCrc32(bytes) {
  let crc = 0xffffffff;
  for (let i = 0; i < bytes.length; i++) {
    crc = CRC32_TABLE[(crc ^ bytes[i]) & 0xff] ^ (crc >>> 8);
  }
  return (crc ^ 0xffffffff) >>> 0;
}

export function createSingleFileZip(filename, fileBytes) {
  const nameBytes = encoder.encode(filename);
  const crc = calculateCrc32(fileBytes);
  const size = fileBytes.length;

  const now = new Date();
  const dosTime = (now.getHours() << 11) | (now.getMinutes() << 5) | (now.getSeconds() >> 1);
  const dosDate = ((now.getFullYear() - 1980) << 9) | ((now.getMonth() + 1) << 5) | now.getDate();

  const localHeader = new Uint8Array(30 + nameBytes.length);
  const lv = new DataView(localHeader.buffer);
  lv.setUint32(0, 0x04034b50, true);
  lv.setUint16(4, 20, true);
  lv.setUint16(6, 0, true);
  lv.setUint16(8, 0, true);
  lv.setUint16(10, dosTime, true);
  lv.setUint16(12, dosDate, true);
  lv.setUint32(14, crc, true);
  lv.setUint32(18, size, true);
  lv.setUint32(22, size, true);
  lv.setUint16(26, nameBytes.length, true);
  lv.setUint16(28, 0, true);
  localHeader.set(nameBytes, 30);

  const cdHeader = new Uint8Array(46 + nameBytes.length);
  const cv = new DataView(cdHeader.buffer);
  cv.setUint32(0, 0x02014b50, true);
  cv.setUint16(4, 20, true);
  cv.setUint16(6, 20, true);
  cv.setUint16(8, 0, true);
  cv.setUint16(10, 0, true);
  cv.setUint16(12, dosTime, true);
  cv.setUint16(14, dosDate, true);
  cv.setUint32(16, crc, true);
  cv.setUint32(20, size, true);
  cv.setUint32(24, size, true);
  cv.setUint16(28, nameBytes.length, true);
  cv.setUint16(30, 0, true);
  cv.setUint16(32, 0, true);
  cv.setUint16(34, 0, true);
  cv.setUint16(36, 0, true);
  cv.setUint32(38, 0, true);
  cv.setUint32(42, 0, true);
  cdHeader.set(nameBytes, 46);

  const eocd = new Uint8Array(22);
  const ev = new DataView(eocd.buffer);
  ev.setUint32(0, 0x06054b50, true);
  ev.setUint16(4, 0, true);
  ev.setUint16(6, 0, true);
  ev.setUint16(8, 1, true);
  ev.setUint16(10, 1, true);
  ev.setUint32(12, cdHeader.length, true);
  ev.setUint32(16, localHeader.length + size, true);
  ev.setUint16(20, 0, true);

  const totalZipLen = localHeader.length + size + cdHeader.length + eocd.length;
  const zip = new Uint8Array(totalZipLen);
  let offset = 0;
  zip.set(localHeader, offset); offset += localHeader.length;
  zip.set(fileBytes, offset); offset += size;
  zip.set(cdHeader, offset); offset += cdHeader.length;
  zip.set(eocd, offset);
  return zip;
}


export async function deriveUserAesKey(userId, env) {
  const master = getMasterSecret(env);
  const baseKey = await crypto.subtle.importKey(
    "raw",
    encoder.encode(master),
    "HKDF",
    false,
    ["deriveKey"]
  );
  return crypto.subtle.deriveKey(
    {
      name: "HKDF",
      hash: "SHA-256",
      salt: encoder.encode(`openmoney-salt-${userId}`),
      info: encoder.encode("openmoney-user-db-aes256gcm-v1"),
    },
    baseKey,
    { name: "AES-GCM", length: 256 },
    false,
    ["encrypt", "decrypt"]
  );
}

export async function encryptCompressedBytes(compressedBytes, userId, env) {
  const key = await deriveUserAesKey(userId, env);
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const cipherBuffer = await crypto.subtle.encrypt(
    { name: "AES-GCM", iv },
    key,
    compressedBytes
  );
  return `enc:v2:${bytesToBase64(iv)}:${bytesToBase64(
    new Uint8Array(cipherBuffer)
  )}`;
}

export async function encryptUserPayload(plainText, userId, env) {
  const compressedBytes = await compressGzip(plainText);
  return encryptCompressedBytes(compressedBytes, userId, env);
}

// Descriptografa e retorna diretamente os bytes Gzip (0ms de CPU de descompressão/JSON no Worker)
export async function decryptUserPayloadToGzipBytes(storedText, userId, env) {
  if (!storedText) {
    return compressGzip(JSON.stringify(defaultOpenMoneyV7Payload()));
  }
  if (storedText.startsWith("enc:v2:")) {
    const parts = storedText.split(":");
    if (parts.length !== 4) {
      throw new Error("Invalid encrypted payload format v2");
    }
    const iv = base64ToBytes(parts[2]);
    const cipherBytes = base64ToBytes(parts[3]);
    const key = await deriveUserAesKey(userId, env);
    const plainBuffer = await crypto.subtle.decrypt(
      { name: "AES-GCM", iv },
      key,
      cipherBytes
    );
    return new Uint8Array(plainBuffer);
  }
  const plainStr = await decryptUserPayload(storedText, userId, env);
  return compressGzip(plainStr);
}

export async function decryptUserPayload(storedText, userId, env) {
  if (!storedText) {
    return storedText;
  }

  // Formato v2: AES-256-GCM com compressão Gzip
  if (storedText.startsWith("enc:v2:")) {
    const parts = storedText.split(":");
    if (parts.length !== 4) {
      throw new Error("Invalid encrypted payload format v2");
    }
    const iv = base64ToBytes(parts[2]);
    const cipherBytes = base64ToBytes(parts[3]);
    const key = await deriveUserAesKey(userId, env);
    const plainBuffer = await crypto.subtle.decrypt(
      { name: "AES-GCM", iv },
      key,
      cipherBytes
    );
    return await decompressGzip(new Uint8Array(plainBuffer));
  }

  // Formato v1 legado (sem gzip)
  if (storedText.startsWith("enc:v1:")) {
    const parts = storedText.split(":");
    if (parts.length !== 4) {
      throw new Error("Invalid encrypted payload format v1");
    }
    const iv = base64ToBytes(parts[2]);
    const cipherBytes = base64ToBytes(parts[3]);
    const key = await deriveUserAesKey(userId, env);
    const plainBuffer = await crypto.subtle.decrypt(
      { name: "AES-GCM", iv },
      key,
      cipherBytes
    );
    return decoder.decode(plainBuffer);
  }

  return storedText;
}


export async function encryptRecordWithKey(plainJsonStr, aesKey) {
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const cipherBuf = await crypto.subtle.encrypt(
    { name: "AES-GCM", iv },
    aesKey,
    encoder.encode(plainJsonStr)
  );
  return `rec:v1:${bytesToBase64(iv)}:${bytesToBase64(
    new Uint8Array(cipherBuf)
  )}`;
}

export async function decryptRecordWithKey(storedStr, aesKey) {
  if (!storedStr) return null;
  if (storedStr.startsWith("rec:v1:")) {
    const parts = storedStr.split(":");
    if (parts.length !== 4) return null;
    const iv = base64ToBytes(parts[2]);
    const cipherBytes = base64ToBytes(parts[3]);
    const plainBuf = await crypto.subtle.decrypt(
      { name: "AES-GCM", iv },
      aesKey,
      cipherBytes
    );
    return JSON.parse(decoder.decode(plainBuf));
  }
  return JSON.parse(storedStr);
}

