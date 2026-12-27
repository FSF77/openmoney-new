# ADR 047: Rateio de Lançamentos em Múltiplas Categorias (Split Transactions)

- **Status:** Aceito e Implementado
- **Data:** 2026-12-27
- **Decisores:** Equipe OpenMoney

---

## 1. Contexto

Diversos lançamentos financeiros do mundo real representam um único débito ou crédito bancário/cartão que precisa ser classificado em múltiplas categorias para análise gerencial e tributária precisa — por exemplo:
- Compra de supermercado dividida entre `Alimentação › Mercado`, `Casa › Limpeza` e `Reembolso`.
- Holerite recebido em conta com valor líquido (`+Salário -INSS -IRRF`).
- Recibo médico com parcela dedutível no IRPF e parcela não dedutível.

Dividir manualmente em múltiplos lançamentos separados quebra a correspondência 1:1 com o extrato bancário, dificulta a conciliação OFX por `(data, valor, fitid)` e gera risco de divergência de saldo.

---

## 2. Decisão Arquitetural

### 2.1. Modelo Único com Lista Embutida `splits` (Schema `v: 7` Retrocompatível)
Cada lançamento rateado permanece como **1 único registro `Transaction`** com o valor líquido integral em `amt`, `cat = "Múltiplas categorias"` (`kSplitCategoryLabel`) e uma lista opcional `splits: List<TransactionSplit>?`, onde cada fatia (`TransactionSplit`) contém:
- `cat` (`String`): caminho canônico da categoria.
- `amt` (`int`): centavos inteiros **com sinal** (suportando inclusive sinais mistos, como holerites).
- `memo` (`String?`): observação opcional da fatia.

**Invariantes garantidas:**
1. Quando `splits == null || splits.isEmpty`, o campo é omitido do JSON (`toJson()`), mantendo 100% de retrocompatibilidade com bases `v: 7` existentes.
2. Quando `splits` está presente (`>= 2` fatias), `sum(splits.amt) == tx.amt`.
3. Transferências (`xfer != null || peer != null`) não aceitam rateio.
4. `RecurrenceRule` também suporta `splits` opcionais, propagados automaticamente por `syncRecs()`.
5. Parcelamentos (`mode == 'installment'`) distribuem cada fatia proporcionalmente entre as parcelas (`splitAmt`), ajustando eventuais restos de 1 centavo na maior fatia para manter `sum(parcelSplits[i].amt) == parcelTotals[i]`.

### 2.2. Helper Canônico `effectiveSplits`
Saldos de contas, faturas de cartão (`ik`), conciliação OFX e Sync v2 atômico continuam operando sobre `tx.amt` e `txs/<id>` sem nenhuma mudança no schema D1.

Todos os motores de classificação e relatórios passam a iterar sobre `tx.effectiveSplits` (que retorna `splits` se rateado, ou `[TransactionSplit(cat: cat, amt: amt, memo: memo)]` se simples):
- **Relatórios Mensais/Anuais (`buildMonthlyReport`):** filtra `isCategoryIncludedInReports(s.cat)` por fatia, respeitando multi-moeda (`tx.rate`).
- **Fluxo de Caixa (`CashFlowEngine`), Gráficos (`AnalyticsEngine`) e Insights (`FinancialInsightsEngine`):** alocam cada fatia na respectiva categoria e coluna.
- **Orçamentos e Previsões (`MoneyStorePlanning`):** `checkBudgetExceeded` avalia todas as categorias afetadas no rateio; `adjustPredictions` abate previsões por fatia.
- **IRPF & PJ Simples (`IrpfAnnualReportEngine`, `TaxOptimizerEngine`, `SimplesNacionalEngine`):** classificam cada fatia pelo seu `IrpfCategoryTag` / categoria PJ.
- **Taxonomia & Drill-down:** renomear/excluir categorias atualiza `tx.splits` e `rec.splits`; `CategoryDrillDownModal` filtra e soma apenas o valor da fatia correspondente.

### 2.3. Importação / Exportação (CSV Multi-linha, QIF e OFX)
- **CSV (`CSVExporter` / `CSVImporter`):** Mantém as 18 colunas originais intactas e adiciona `"ID Rateio"` (19ª) e `"Nota Rateio"` (20ª) ao final. Lançamentos rateados são exportados com **1 linha por fatia** (preservando soma exata da coluna `"Valor"` e compatibilidade nativa com Tabelas Dinâmicas/BI). Na importação, linhas com o mesmo `(conta, data, ID Rateio)` são reagrupadas em 1 único `Transaction` antes da checagem de duplicidade.
- **QIF (`QIFImporter`):** Suporte nativo às tags padrão de split `S` (categoria), `E` (nota) e `$` (valor).
- **OFX (`OFXReconciliationService`):** O matching por `(data, valor, fitid)` funciona nativamente e preserva `cat` e `splits` ao conciliar.

### 2.4. Paridade com Servidor MCP (`cloudflare/api/`)
- `finance.js`: exporta `SPLIT_CATEGORY_LABEL` e `getEffectiveSplitsJs(tx)`.
- `storage.js`: atualiza schemas de `openmoney_create_transaction` e `openmoney_update_transaction` para aceitar `splits`.
- `mcp.js`, `tax.js`, `simples.js`: suportam criação/edição/busca/orçamento/IRPF/PJ com rateio em paridade integral com o app Flutter.

---

## 3. Consequências

- **Positivas:** Conciliação bancária e de cartões permanece 1:1 com o extrato; Sync v2 sincroniza o rateio em 1 único delta atômico sem migração de banco D1; Tabelas Dinâmicas no CSV funcionam nativamente.
- **Cuidados:** Alterações futuras em motores de cálculo ou filtros por categoria devem sempre iterar sobre `tx.effectiveSplits` (ou `getEffectiveSplitsJs(tx)` no backend JS) em vez de ler apenas `tx.cat` e `tx.amt`.
