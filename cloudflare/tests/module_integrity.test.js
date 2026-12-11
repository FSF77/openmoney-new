import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const apiDir = path.resolve(__dirname, "../api");
const routesDir = path.join(apiDir, "routes");

function listJsFiles(dir) {
  return fs
    .readdirSync(dir)
    .filter((f) => f.endsWith(".js"))
    .map((f) => path.join(dir, f));
}

test("All cross-module symbol references in cloudflare/api are explicitly imported", () => {
  const files = [...listJsFiles(apiDir), ...listJsFiles(routesDir)];
  const allSyms = new Map();

  for (const file of files) {
    const txt = fs.readFileSync(file, "utf8");
    for (const m of txt.matchAll(/^(?:export\s+)?(?:async\s+)?function\s+(\w+)/gm)) {
      const s = m[1];
      if (!allSyms.has(s)) allSyms.set(s, []);
      allSyms.get(s).push(path.relative(apiDir, file));
    }
    for (const m of txt.matchAll(/^(?:export\s+)?(?:const|let|var)\s+(\w+)/gm)) {
      const s = m[1];
      if (!allSyms.has(s)) allSyms.set(s, []);
      allSyms.get(s).push(path.relative(apiDir, file));
    }
  }

  const missingReport = [];
  for (const file of files) {
    const txt = fs.readFileSync(file, "utf8");
    const codeOnly = txt.replace(/\/\/.*$/gm, "");
    const localDefs = new Set();
    for (const m of txt.matchAll(/^(?:export\s+)?(?:async\s+)?function\s+(\w+)/gm)) {
      localDefs.add(m[1]);
    }
    for (const m of txt.matchAll(/^(?:export\s+)?(?:const|let|var)\s+(\w+)/gm)) {
      localDefs.add(m[1]);
    }

    const imports = new Set();
    for (const m of txt.matchAll(/import\s+\{([^}]+)\}\s+from/g)) {
      for (const tok of m[1].split(",")) {
        const clean = tok.trim().split(" as ").pop().trim();
        if (clean) imports.add(clean);
      }
    }

    for (const [sym, owners] of allSyms.entries()) {
      if (localDefs.has(sym) || imports.has(sym)) continue;
      if (sym === "encoder" || sym === "decoder") {
        if (new RegExp(`(?<!\\.)\\b${sym}\\b`).test(codeOnly)) {
          missingReport.push(`${path.relative(apiDir, file)} missing ${sym}`);
        }
        continue;
      }
      if (new RegExp(`(?<!\\.)\\b${sym}\\b(?!\\s*:)`).test(codeOnly)) {
        missingReport.push(
          `${path.relative(apiDir, file)} missing ${sym} (from ${owners.join(", ")})`
        );
      }
    }
  }

  assert.deepEqual(missingReport, []);
});
