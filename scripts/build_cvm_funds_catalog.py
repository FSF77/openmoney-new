#!/usr/bin/env python3
"""Gera o catálogo compacto de Fundos de Investimento (FIF ativos) da CVM.

Baixa:
  1. https://dados.cvm.gov.br/dados/FI/CAD/DADOS/registro_fundo_classe.zip
  2. https://dados.cvm.gov.br/dados/FI/DOC/INF_DIARIO/DADOS/inf_diario_fi_YYYYMM.zip
     (com fallback automático para o mês anterior se o mês atual ainda não existir)

Saída JSON compacta:
  {
    "updatedAt": "YYYY-MM-DD",
    "count": N,
    "funds": [
      ["14digits", "DENOMINACAO_SOCIAL", "Classificacao", "taxRegime", quotaFloat, "YYYY-MM-DD"],
      ...
    ]
  }
"""

from __future__ import annotations

import csv
import datetime as dt
import io
import json
import re
import sys
import urllib.error
import urllib.request
import zipfile

CAD_URL = "https://dados.cvm.gov.br/dados/FI/CAD/DADOS/registro_fundo_classe.zip"
INF_URL_TEMPLATE = (
    "https://dados.cvm.gov.br/dados/FI/DOC/INF_DIARIO/DADOS/inf_diario_fi_{ym}.zip"
)


def download_bytes(url: str, timeout: int = 120) -> bytes:
    req = urllib.request.Request(
        url,
        headers={
            "User-Agent": "OpenMoney-CVM-Catalog/1.0",
            "Accept": "application/zip,application/octet-stream,*/*",
        },
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.read()


def normalize_cnpj(raw: str) -> str:
    digits = re.sub(r"\D", "", raw or "")
    if not digits:
        return ""
    return digits.zfill(14)[:14]


def map_tax_regime(classification: str, trib_lp: str) -> str:
    cls_norm = (classification or "").strip().lower()
    if "ações" in cls_norm or "acoes" in cls_norm:
        return "acoes"
    if (trib_lp or "").strip().upper() == "N":
        return "curtoPrazo"
    return "longoPrazo"


def load_active_fif_funds(cad_zip_bytes: bytes) -> dict[str, tuple[str, str, str]]:
    """Retorna {cnpj14: (nome, classificacao, taxRegime)} apenas para FIF em funcionamento normal."""
    funds: dict[str, tuple[str, str, str]] = {}
    with zipfile.ZipFile(io.BytesIO(cad_zip_bytes)) as zf:
        if "registro_classe.csv" not in zf.namelist():
            raise RuntimeError("registro_classe.csv não encontrado no ZIP da CVM")
        with zf.open("registro_classe.csv") as raw_f:
            reader = csv.DictReader(
                io.TextIOWrapper(raw_f, encoding="latin-1", errors="replace"),
                delimiter=";",
            )
            for row in reader:
                situacao = (row.get("Situacao") or "").strip()
                if situacao != "Em Funcionamento Normal":
                    continue
                tipo = (row.get("Tipo_Classe") or "").strip()
                if not tipo.startswith("Classes de Cotas de Fundos FIF"):
                    continue
                cnpj = normalize_cnpj(row.get("CNPJ_Classe") or "")
                if len(cnpj) != 14:
                    continue
                name = re.sub(r"\s+", " ", (row.get("Denominacao_Social") or "").strip())
                if not name:
                    continue
                classification = (row.get("Classificacao") or "").strip() or "Multimercado"
                tax_regime = map_tax_regime(
                    classification,
                    row.get("Tributacao_Longo_Prazo") or "",
                )
                funds[cnpj] = (name, classification, tax_regime)
    return funds


def load_latest_quotas(
    inf_zip_bytes: bytes,
    allowed_cnpjs: set[str],
) -> dict[str, tuple[float, str]]:
    """Retorna {cnpj14: (quota_float, dt_comptc)} com a cota mais recente por CNPJ."""
    quotas: dict[str, tuple[float, str]] = {}
    with zipfile.ZipFile(io.BytesIO(inf_zip_bytes)) as zf:
        csv_names = [n for n in zf.namelist() if n.lower().endswith(".csv")]
        if not csv_names:
            raise RuntimeError("CSV de informe diário não encontrado no ZIP da CVM")
        with zf.open(csv_names[0]) as raw_f:
            reader = csv.DictReader(
                io.TextIOWrapper(raw_f, encoding="latin-1", errors="replace"),
                delimiter=";",
            )
            for row in reader:
                cnpj = normalize_cnpj(row.get("CNPJ_FUNDO_CLASSE") or "")
                if cnpj not in allowed_cnpjs:
                    continue
                dt_str = (row.get("DT_COMPTC") or "").strip()
                if len(dt_str) != 10:
                    continue
                raw_q = (row.get("VL_QUOTA") or "").strip().replace(",", ".")
                try:
                    q_val = float(raw_q)
                except ValueError:
                    continue
                if q_val <= 0:
                    continue
                prev = quotas.get(cnpj)
                if prev is None or dt_str >= prev[1]:
                    quotas[cnpj] = (round(q_val, 8), dt_str)
    return quotas


def prev_month_ym(today: dt.date) -> str:
    first = today.replace(day=1)
    last_prev = first - dt.timedelta(days=1)
    return last_prev.strftime("%Y%m")


def main() -> int:
    out_path = sys.argv[1] if len(sys.argv) > 1 else "funds_cvm.json"
    today = dt.datetime.now(dt.timezone.utc).date()

    print(f"[CVM] Baixando cadastro: {CAD_URL}")
    cad_bytes = download_bytes(CAD_URL)
    funds = load_active_fif_funds(cad_bytes)
    print(f"[CVM] FIF ativos encontrados: {len(funds)}")

    allowed = set(funds.keys())
    quotas: dict[str, tuple[float, str]] = {}
    for ym in (today.strftime("%Y%m"), prev_month_ym(today)):
        url = INF_URL_TEMPLATE.format(ym=ym)
        try:
            print(f"[CVM] Baixando informe diário: {url}")
            inf_bytes = download_bytes(url)
            quotas = load_latest_quotas(inf_bytes, allowed)
            if quotas:
                print(f"[CVM] Cotas carregadas ({ym}): {len(quotas)}")
                break
        except urllib.error.HTTPError as e:
            print(f"[CVM] HTTP {e.code} para {ym}, tentando mês anterior...")
        except Exception as e:
            print(f"[CVM] Erro em {ym}: {e}")

    entries = []
    for cnpj, (name, classification, tax_regime) in funds.items():
        q_info = quotas.get(cnpj)
        q_val = q_info[0] if q_info else 0.0
        q_date = q_info[1] if q_info else ""
        entries.append([cnpj, name, classification, tax_regime, q_val, q_date])

    entries.sort(key=lambda item: item[1])
    payload = {
        "updatedAt": today.isoformat(),
        "count": len(entries),
        "funds": entries,
    }
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(payload, f, ensure_ascii=False, separators=(",", ":"))
    print(f"[CVM] Catálogo salvo em {out_path} ({len(entries)} fundos)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
