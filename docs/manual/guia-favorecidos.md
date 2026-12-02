# Guia do Usuário: Favorecidos

O módulo de **Favorecidos** transforma o antigo campo de texto livre **Favorecido / Descrição** em um catálogo organizado, permitindo selecionar estabelecimentos com busca rápida, criar novos nomes em 1 clique e gerenciar todo o histórico em um só lugar.

---

## 1. Como usar no dia a dia (Passo a Passo)

### Selecionar ou criar um favorecido ao lançar
1. Ao abrir **Novo Lançamento**, **Editar Lançamento**, **Copiar Lançamento** ou usar a **barra rápida do extrato**, clique no campo **Favorecido / Descrição**.
2. A lista já filtra automaticamente pelo tipo do lançamento (**Despesa** mostra apenas favorecidos usados em despesas ou recém-criados; **Receita** mostra apenas os de receitas) e exibe primeiro os favorecidos com **mais de 5 lançamentos** em ordem alfabética **A–Z**, seguidos dos demais em ordem **A–Z**.
3. Digite parte do nome para filtrar (a busca ignora acentos e maiúsculas/minúsculas).
4. Para escolher um existente: clique no item desejado na lista (ou pressione `Enter` para selecionar o primeiro resultado). O app continua preenchendo automaticamente a categoria/conta sugerida pelo seu histórico exato.
5. Para criar um novo na hora: digite o nome completo e clique em **`+ Adicionar novo favorecido: "<nome>"`** (ou pressione `Enter` quando não houver correspondência). Ele já é salvo no catálogo e selecionado no lançamento.

### Visualizar e gerenciar todos os Favorecidos
1. No menu lateral, clique em **Favorecidos** (ou pressione `Cmd+K` / `Ctrl+K` e busque por `Favorecidos`).
2. Use a barra de busca para filtrar ou alterne entre **A–Z** e **Mais usados**.
3. Clique em qualquer favorecido (ou no botão **Lançamentos**) para abrir a janela com todos os lançamentos vinculados, podendo filtrar por período, buscar, exportar CSV ou clicar em um item para editar.

---

## 2. Exemplos Práticos

- **Padronizar variações antigas:** se você tinha `"Mercado Livre"` e `"ML"`, clique em **Editar** em `"ML"` ou clique em **Excluir** e escolha `"Mercado Livre"` como substituto para unificar todos os lançamentos em um só nome.
- **Compras parceladas mais limpas:** compras em 3x na `"Amazon"` agora aparecem com o favorecido limpo `"Amazon"` e o selo compacto **`1/3`**, **`2/3`**, **`3/3`** ao lado, mantendo o campo **Notas** livre para suas observações.

---

## 3. Segurança na Exclusão e Perguntas Frequentes

- **Posso perder lançamentos ao excluir um favorecido?**
  Não. Se o favorecido tiver **0 lançamentos**, o app pede apenas uma confirmação simples. Se tiver **1 ou mais lançamentos** (ou recorrências), o app exige que você escolha um favorecido existente (ou crie um novo ali mesmo) na janela **"Mover Lançamentos antes de Excluir"** antes de confirmar. **Apenas o nome do favorecido é alterado** nos registros migrados — categoria, valor, data, conta, notas, tags e parcelas permanecem intactos.
- **Meus lançamentos antigos já aparecem na tela de Favorecidos?**
  Sim. O catálogo exibe automaticamente todos os favorecidos do seu histórico (excluindo transferências internas e previsões orçamentárias).
- **Transferências exigem favorecido?**
  Não. Em transferências o campo permanece opcional e exibe o botão `×` para limpar quando desejar.

---

## 4. Detalhes Técnicos (Referência para Desenvolvedores)

- **Modelo e Persistência (`v: 7`):** Lista opcional `Database.payees` no `openmoney.json` (omitida quando vazia) e coleção `"payees"` no Cloud Sync v2 (`SyncEngine` e `functions/api/[[route]].js`).
- **Performance e Filtros:** `MoneyStore.rebuildIndexes()` pré-calcula em $O(1)$ o catálogo `allPayees`, nomes normalizados e contagens por tipo (`payeesForType(isExpense: ...)`). O seletor usa `exactPayeeLastCategory()` (match exato, sem *fuzzy match*) e ordena de **A–Z** priorizando `> 5` lançamentos.
- **Parcelas:** `MoneyStore.migrate()` limpa sufixos `(X/Y)` de `Transaction.payee` mantendo/extraindo `pn` e `pt` estruturados (`extractInstallmentFromPayee`, protegido contra datas no meio da descrição).
- **Auditoria:** Operações registradas com `AuditEntity.payee` (`create`, `update`, `delete`).
- **Referências:** [ADR 041](../adr/041-payees-catalog-and-searchable-selector.md) • [Dicionário de Dados](../architecture/dicionario-de-dados.md).
