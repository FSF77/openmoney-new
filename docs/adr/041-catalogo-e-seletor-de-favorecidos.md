# ADR 041: Catálogo de Favorecidos, Seletor Pesquisável e Limpeza de Parcelas

- **Status:** Aceita
- **Data:** 2026-11-30
- **Contexto:** O campo **Favorecido / Descrição** era um campo de texto livre sujeito a variações de grafia (ex.: `"Amazon"`, `"AMAZON"`, `"Amazon (1/3)"`), dificultando análises por estabelecimento e padronização. Além disso, o número da parcela `(X/Y)` era concatenado ao texto do favorecido mesmo já existindo campos estruturados `pn` e `pt` em `Transaction`.

## Decisão

1. **Catálogo Global `Database.payees` (Retrocompatível `v: 7`):**
   - Adicionada a lista opcional `payees: List<String>` em `Database` (`openmoney.json`), omitida do JSON quando vazia e sincronizada granularmente via coleção `"payees"` no Cloud Sync v2 (`SyncEngine` e `functions/api/[[route]].js`).
   - `MoneyStore.allPayees` combina de forma deduplicada (case-insensitive) os favorecidos do catálogo explícito com os presentes em transações (`auto != true`, `xfer == null`, não previsão) e recorrências.
2. **Limpeza de Parcelas no `payee` (Opção 1):**
   - Lançamentos parcelados mantêm `Transaction.payee` limpo (sem sufixo `(X/Y)`), utilizando exclusivamente os campos `pn` e `pt`.
   - Uma migração idempotente em `MoneyStore.migrate()` limpa o sufixo de parcela de lançamentos existentes e extrai `(pn, pt)` quando ausentes (ex.: importações legadas).
   - A UI exibe o badge visual compacto `X/Y` nas listagens (`datagrid_transaction_table`, `category_drill_down_modal`, `all_transactions_view`, `account_ledger_view`, `global_search_view`) e preserva ` (X/Y)` na geração de PDF.
3. **Seletor Pesquisável com Criação Rápida (`PayeeSelectFormField`):**
   - Substitui o campo de texto livre nos modais de criação/edição/cópia de lançamentos, barra rápida do extrato e edição em lote.
   - Oferece busca acento-insensível ordenada por frequência de uso e criação inline em 1 clique (`+ Adicionar novo favorecido: "<nome>"`) ou `Enter`, preservando o preenchimento automático de categoria/tipo/conta.
4. **Tela de Gestão (`PayeesView`) e Exclusão Segura:**
   - Lista todos os favorecidos com busca, ordenação (`A–Z` / `Mais usados`), contagem de lançamentos e abertura de lançamentos via `showCategoryDrillDownModal(..., payeeFilter: ...)`.
   - Permite criar, renomear (atualizando `db.payees`, `db.txs` e `db.recs`) e excluir com confirmação — exigindo a seleção ou criação de um favorecido substituto para migrar os registros sempre que houver lançamentos ou recorrências vinculados.

## Consequências

- **Positivas:** Padronização de estabelecimentos, criação rápida sem sair do formulário, histórico de parcelas mais limpo e proteção contra perda de referência ao excluir favorecidos.
- **Atenção:** Na primeira abertura após a atualização, `MoneyStore.migrate()` normaliza o `payee` de parcelamentos antigos em memória; no modo Cloud Sync v2, esses registros atualizados são sincronizados uma única vez.
