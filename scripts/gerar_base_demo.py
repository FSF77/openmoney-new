#!/usr/bin/env python3
"""Gera uma base de demonstração (`openmoney.json`, schema v: 7) com dados 100% fictícios.

Uso:  python3 scripts/gerar_base_demo.py [saida.json]
Saída padrão: docs/apresentacao/openmoney-demo.json

Por quê: serve para tirar prints reais da aplicação (apresentação, manuais, lojas)
sem expor dados pessoais. Pagamentos de fatura NÃO são gerados aqui: o `syncCards`
do app os cria automaticamente ao abrir a base.
"""
import json, random, re, sys, calendar
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "docs/apresentacao/openmoney-demo.json"
TODAY = "2026-12-02"
MONTHS = [(2026, m) for m in range(7, 13)]
rnd = random.Random(2026)
R = lambda v: int(round(v * 100))  # reais -> centavos


def d(y, m, day):
    day = min(day, calendar.monthrange(y, m)[1])
    return f"{y:04d}-{m:02d}-{day:02d}"


def add_ym(k, n):
    y, m = map(int, k.split("-"))
    t = y * 12 + (m - 1) + n
    return f"{t // 12:04d}-{t % 12 + 1:02d}"


def inv_key(close, due, date):
    y, m, dd = map(int, date.split("-"))
    k = f"{y:04d}-{m:02d}"
    close_month = add_ym(k, 1) if dd > close else k
    return add_ym(close_month, 1) if due <= close else close_month


# ---------- categorias (padrão do app + "Salário") ----------
src = (ROOT / "lib/models/openmoney_models.dart").read_text(encoding="utf-8")
block = src[src.index("final List<CategoryItem> kDefaultCats"):]
block = block[: block.index("];")]
cats = []
for m in re.finditer(r"CategoryItem\(([^)]*)\)", block):
    body = m.group(1)
    g = lambda k: (re.search(rf"{k}: '([^']*)'", body) or [None, None])[1]
    c = {"name": g("name"), "type": g("type")}
    if g("parent"):
        c["parent"] = g("parent")
    if g("icon"):
        c["icon"] = g("icon")
    if g("color"):
        c["color"] = g("color")
    cats.append(c)
idx = next(i for i, c in enumerate(cats) if c["name"] == "Renda" and "parent" not in c)
cats.insert(idx + 1, {"name": "Salário", "parent": "Renda", "type": "Receita"})

# ---------- contas ----------
CARD_NU = dict(closeDay=23, dueDay=3, pay="nu")
CARD_IT = dict(closeDay=10, dueDay=17, pay="itau")
accounts = [
    {"id": "itau", "name": "Itaú Personnalité", "type": "Corrente", "opening": R(8000), "favorite": True, "logo": "itaupersonnalite"},
    {"id": "nu", "name": "Nubank", "type": "Corrente", "opening": R(3500), "favorite": True, "logo": "nubank"},
    {"id": "cc_nu", "name": "Nubank Ultravioleta", "type": "Cartão de crédito", "opening": 0, "card": CARD_NU, "favorite": True, "logo": "nubank-ultravioleta"},
    {"id": "cc_it", "name": "Itaú Azul Visa", "type": "Cartão de crédito", "opening": 0, "card": CARD_IT, "logo": "visa"},
    {"id": "cx_res", "name": "Caixinha Reserva de Emergência", "type": "Caixinha", "opening": R(15000), "logo": "nubank"},
    {"id": "cx_via", "name": "Caixinha Viagem Portugal", "type": "Caixinha", "opening": R(3000), "logo": "nubank"},
    {"id": "cx_cas", "name": "Cofrinho Casa Nova", "type": "Cofrinhos", "opening": R(5000), "logo": "mercadopago"},
    {"id": "xp", "name": "XP Investimentos", "type": "Investimento", "opening": R(80000), "favorite": True, "logo": "xp"},
]
name_of = {a["id"]: a["name"] for a in accounts}

txs, recs, payees, tags_set = [], [], set(), set()
_seq = [0]
uid_n = [0]


def uid(p="t"):
    uid_n[0] += 1
    return f"{p}{uid_n[0]:04d}"


def tx(acc, date, payee, cat, amt, tags=None, **kw):
    _seq[0] += 1
    t = {"id": uid(), "acc": acc, "date": date, "payee": payee, "cat": cat, "memo": kw.pop("memo", ""),
         "amt": amt, "rec": date <= TODAY, "createdAt": 1780000000.0 + _seq[0]}
    t.update(kw)
    if tags:
        t["tags"] = tags
        tags_set.update(tags)
    if not cat.startswith("Transferência"):
        payees.add(payee)
    txs.append(t)
    return t


def card_tx(card, date, payee, cat, amt, tags=None, **kw):
    cfg = CARD_NU if card == "cc_nu" else CARD_IT
    return tx(card, date, payee, cat, -R(amt) if amt > 0 else amt, tags,
              ik=inv_key(cfg["closeDay"], cfg["dueDay"], date), **kw)


def xfer(src, dst, date, amt, memo="", rec_info=None):
    xid = uid("x")
    extra = {}
    if rec_info:
        extra = dict(recId=rec_info[0], recFreq="monthly", recSeq=rec_info[1])
    tx(src, date, "Transferência", f"Transferência: {name_of[dst]}", -R(amt), peer=dst, xfer=xid, memo=memo, **extra)
    tx(dst, date, "Transferência", f"Transferência: {name_of[src]}", R(amt), peer=src, xfer=xid, memo=memo, **extra)


def add_rec(rid, acc, day, payee, cat, amt, peer=None, tags=None, memo=""):
    """Cria a regra e materializa as ocorrências de jul/26 a dez/26 (nextSeq = 7)."""
    rule = {"id": rid, "acc": acc, "start": d(2026, 7, day), "freq": "monthly", "payee": payee,
            "cat": cat if not peer else f"Transferência: {name_of[peer]}", "memo": memo,
            "amt": amt if peer is None else -R(amt), "nextSeq": 7}
    if peer:
        rule["peer"] = peer
    recs.append(rule)
    for i, (y, m) in enumerate(MONTHS, 1):
        if peer:
            xfer(acc, peer, d(y, m, day), amt, memo, (rid, i))
        else:
            tx(acc, d(y, m, day), payee, cat, amt, tags, recId=rid, recFreq="monthly", recSeq=i, memo=memo)


# ---------- recorrências (conta corrente) ----------
add_rec("r_salario", "itau", 1, "Acme Tech Ltda", "Renda › Salário", R(14500), tags=["trabalho"])
add_rec("r_aluguel", "itau", 5, "Aluguel Imobiliária Lar", "Casa", -R(2600), tags=["casa", "fixo"])
add_rec("r_condo", "itau", 8, "Condomínio Ed. Aurora", "Casa › Condomínio", -R(650), tags=["casa", "fixo"])
add_rec("r_internet", "itau", 10, "Vivo Fibra", "Casa › Internet", -R(119.90), tags=["casa", "fixo"])
add_rec("r_saude", "itau", 10, "Unimed", "Saúde › Plano de saúde", -R(890), tags=["saude", "fixo"])
add_rec("r_xfer_nu", "itau", 2, "Transferência", "", 5500, peer="nu", memo="Abastece conta do dia a dia")
add_rec("r_xfer_xp", "itau", 6, "Transferência", "", 1500, peer="xp", memo="Aporte mensal")
add_rec("r_ap_res", "nu", 3, "Transferência", "", 1000, peer="cx_res", memo="Reserva de emergência")
add_rec("r_ap_via", "nu", 3, "Transferência", "", 500, peer="cx_via", memo="Viagem Portugal")
add_rec("r_ap_cas", "nu", 3, "Transferência", "", 400, peer="cx_cas", memo="Entrada do apê")

# ---------- variáveis conta corrente ----------
for (y, m), a in zip(MONTHS, [182.40, 205.10, 171.35, 198.60, 223.80, 190.25]):
    tx("itau", d(y, m, 12), "Enel", "Casa › Eletricidade", -R(a), ["casa"])
for (y, m), a in zip(MONTHS, [88.40, 91.20, 94.75, 90.10, 97.30, 92.00]):
    tx("itau", d(y, m, 15), "Sabesp", "Casa › Água, Esgoto", -R(a), ["casa"])
for (y, m, day, a, p) in [(2026, 8, 28, 2200, "Projeto Studio Alfa"), (2026, 10, 20, 1800, "Consultoria Beta"), (2026, 11, 18, 2500, "Projeto Studio Alfa")]:
    tx("itau", d(y, m, day), p, "Outras Rendas › Prestação de Serviços", R(a), ["freela", "trabalho"])

# ---------- Nubank Ultravioleta ----------
mk = ["Pão de Açúcar", "Zona Sul", "Hortifruti Natural", "Pão de Açúcar"]
rs = ["Outback", "Padaria Bella", "iFood", "Sushi Haru"]
for (y, m) in MONTHS:
    for day, p in zip([4, 11, 18, 25], mk):
        card_tx("cc_nu", d(y, m, day), p, "Alimentação › Mercado", round(rnd.uniform(240, 470), 2), ["casa"])
    for day, p in zip([6, 13, 20, 27], rs):
        card_tx("cc_nu", d(y, m, day), p, "Alimentação › Bares e Restaurantes", round(rnd.uniform(48, 125), 2))
    for day in [3, 9, 15, 22, 28]:
        card_tx("cc_nu", d(y, m, day), "Uber", "Transporte › Metro, Ônibus, Taxi", round(rnd.uniform(14, 46), 2))
    for day in [8, 21]:
        card_tx("cc_nu", d(y, m, day), "Posto Shell", "Transporte › Combustível", round(rnd.uniform(180, 250), 2))
    card_tx("cc_nu", d(y, m, 5), "Netflix", "Assinaturas e Serviços › Streaming", 55.90, ["assinatura"])
    card_tx("cc_nu", d(y, m, 12), "Spotify", "Assinaturas e Serviços › Streaming", 23.90, ["assinatura"])
    card_tx("cc_nu", d(y, m, 15), "Apple iCloud", "Assinaturas e Serviços › Apple", 14.90, ["assinatura"])
    card_tx("cc_nu", d(y, m, 20), "ChatGPT Plus", "Assinaturas e Serviços › IA", 104.00, ["assinatura"])

# Notebook 10x (Nubank), a partir de out/26
plan = "plan_notebook"
for i in range(10):
    ym = add_ym("2026-10", i)
    y, m = map(int, ym.split("-"))
    card_tx("cc_nu", d(y, m, 12), "Notebook Dell", "Compras › Eletrônicos e Informática", 450.00, ["trabalho"],
            plan=plan, pn=i + 1, pt=10)

# ---------- Itaú Azul Visa ----------
for (y, m) in MONTHS:
    card_tx("cc_it", d(y, m, 5), "Smart Fit", "Lazer e hobbies › Academia", 129.90, ["saude"])
    card_tx("cc_it", d(y, m, 14), "Drogasil", "Saúde › Medicamentos", round(rnd.uniform(42, 130), 2), ["saude"])
    for day, p in [(9, "Cinemark"), (23, "Bar do Zé")]:
        card_tx("cc_it", d(y, m, day), p, "Lazer e hobbies › Diversão", round(rnd.uniform(75, 150), 2))
card_tx("cc_it", "2026-09-17", "Amazon", "Compras › Eletrônicos e Informática", 189.90)
card_tx("cc_it", "2026-11-17", "Amazon", "Compras › Eletrônicos e Informática", 349.00)
card_tx("cc_it", "2026-11-22", "Ingresso.com Show", "Lazer e hobbies › Diversão", 280.00)
for i in range(12):  # Sofá 12x a partir de ago/26
    ym = add_ym("2026-08", i)
    y, m = map(int, ym.split("-"))
    card_tx("cc_it", d(y, m, 14), "Tok&Stok Sofá", "Compras › Móveis", 289.00, ["casa"], plan="plan_sofa", pn=i + 1, pt=12)

# ---------- rendimentos das caixinhas (último dia útil aproximado = 28) ----------
for cid, rate in [("cx_res", 0.0098), ("cx_via", 0.0098), ("cx_cas", 0.0102)]:
    bal = next(a["opening"] for a in accounts if a["id"] == cid)
    for (y, m) in MONTHS[:-1] + [(2026, 12)]:
        if y == 2026 and m == 12:
            break
        for t in txs:
            if t["acc"] == cid and t["date"].startswith(f"{y:04d}-{m:02d}") and t["date"] <= d(y, m, 28):
                bal += t["amt"]
        r = int(bal * rate)
        tx(cid, d(y, m, 28), "Rendimento 100% CDI", "Rendimentos", r)
        bal += r

# ---------- investimentos ----------
assets, ops = [], []


def asset(aid, ticker, name, cls, price, **kw):
    a = {"id": aid, "ticker": ticker, "name": name, "assetClass": cls, "accountId": "xp",
         "currentPriceCents": R(price), "priceUpdatedAt": "2026-12-02T09:00:00", "priceSource": "B3"}
    a.update(kw)
    assets.append(a)


def op(aid, typ, date, qty, unit, memo=""):
    total = int(round(qty * R(unit)))
    oid = uid("op")
    o = {"id": oid, "assetId": aid, "accountId": "xp", "type": typ, "date": date, "quantity": qty,
         "unitPriceCents": R(unit), "totalCents": total, "memo": memo, "createdAt": 1780100000.0 + len(ops)}
    code = next(a["ticker"] or a["name"] for a in assets if a["id"] == aid)
    if typ == "buy":
        t = tx("xp", date, f"Compra {code}", "Transferência (-)", -total, memo=f"Carteira: Compra de {code}", investOpId=oid)
    else:
        t = tx("xp", date, f"Rendimento {code}", "Rendimentos", total, memo=f"Carteira: Provento de {code}", investOpId=oid)
    o["linkedTxId"] = t["id"]
    ops.append(o)


asset("as_petr4", "PETR4", "Petrobras PN", "stock", 38.12)
asset("as_wege3", "WEGE3", "WEG ON", "stock", 44.20)
asset("as_hglg", "HGLG11", "CSHG Logística FII", "fii", 162.40)
asset("as_mxrf", "MXRF11", "Maxi Renda FII", "fii", 10.62)
asset("as_ivvb", "IVVB11", "iShares S&P 500", "etf", 351.20)
asset("as_tes", "", "Tesouro IPCA+ 2035", "tesouro", 12790.00, indexer="ipca", ratePct=6.2, maturityDate="2035-05-15", manualPrice=True, priceSource="Manual")
asset("as_cdb", "", "CDB Daycoval 120% CDI", "fixedIncome", 15810.00, subType="CDB", indexer="cdi", ratePct=120, maturityDate="2028-03-10", manualPrice=True, priceSource="Manual", liquidity="No vencimento")
asset("as_lci", "", "LCI Safra 95% CDI", "fixedIncome", 10340.00, subType="LCI", indexer="cdi", ratePct=95, maturityDate="2028-09-20", manualPrice=True, priceSource="Manual", taxExempt=True)
asset("as_btc", "BTC", "Bitcoin", "crypto", 541000.00, priceSource="Binance")

op("as_petr4", "buy", "2026-07-08", 200, 36.10)
op("as_petr4", "buy", "2026-10-09", 100, 37.50)
op("as_wege3", "buy", "2026-08-12", 100, 41.90)
op("as_hglg", "buy", "2026-07-10", 40, 158.00)
op("as_hglg", "buy", "2026-11-10", 20, 160.00)
op("as_mxrf", "buy", "2026-08-14", 500, 10.30)
op("as_mxrf", "buy", "2026-10-15", 300, 10.45)
op("as_ivvb", "buy", "2026-09-11", 25, 331.00)
op("as_tes", "buy", "2026-07-15", 1, 12000.00)
op("as_cdb", "buy", "2026-08-18", 1, 15000.00)
op("as_lci", "buy", "2026-09-22", 1, 10000.00)
op("as_btc", "buy", "2026-10-20", 0.02, 520000.00)
for (y, m) in [(2026, 8), (2026, 9), (2026, 10), (2026, 11)]:
    op("as_hglg", "fiiYield", d(y, m, 14), 40 if m < 11 else 60, 1.10)
for (y, m) in [(2026, 9), (2026, 10), (2026, 11)]:
    op("as_mxrf", "fiiYield", d(y, m, 14), 500 if m < 10 else 800, 0.10)
op("as_petr4", "dividend", "2026-08-20", 200, 0.95)
op("as_petr4", "dividend", "2026-11-20", 300, 0.88)

# ---------- limites de gasto ----------
budgets = {
    "Alimentação › Mercado": R(1800),
    "Alimentação › Bares e Restaurantes": R(450),
    "Transporte › Combustível": R(500),
    "Transporte › Metro, Ônibus, Taxi": R(200),
    "Lazer e hobbies › Diversão": R(540),
    "Assinaturas e Serviços › Streaming": R(100),
}

txs.sort(key=lambda t: (t["date"], t["createdAt"]))
db = {
    "v": 7,
    "accounts": accounts,
    "cats": cats,
    "txs": txs,
    "recs": recs,
    "budgets": budgets,
    "tags": sorted(tags_set),
    "payees": sorted(payees),
    "investAssets": assets,
    "investOps": ops,
}
OUT.parent.mkdir(parents=True, exist_ok=True)
OUT.write_text(json.dumps(db, ensure_ascii=False, indent=1), encoding="utf-8")

# ---------- resumo de conferência ----------
bal = {a["id"]: a["opening"] for a in accounts}
for t in txs:
    bal[t["acc"]] += t["amt"]
print(f"Gerado: {OUT}  ({len(txs)} lançamentos)")
for a in accounts:
    print(f"  {a['name']:36s} saldo contábil (todas as datas): R$ {bal[a['id']] / 100:>12,.2f}")
for k, v in budgets.items():
    for mm in ("2026-11", "2026-12"):
        s = -sum(t["amt"] for t in txs if t["cat"] == k and t["date"].startswith(mm))
        print(f"  limite {k:38s} {mm}: {s / v * 100:5.0f}%")
