# Changelog

Todas as alterações relevantes do **OpenMoney** (novas funcionalidades, melhorias de UI/UX, ajustes de regras e correções de bugs) são documentadas neste arquivo.

O formato segue o padrão [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/) e o versionamento oficial segue **CalVer (`YYYY.M.D+BUILD`)** conforme o [ADR 038](docs/adr/038-calver-date-versioning-and-release-automation.md).

---

## [Não Publicado]

### Adicionado
- *(Nenhum item pendente)*

### Alterado
- *(Nenhum item pendente)*

### Corrigido
- *(Nenhum item pendente)*

---

## [2027.1.1] — 01/01/2027 (Build 245)

### Alterado
- **Agendar Proventos B3 (`showB3DividendsModal` / `syncAndScheduleFiiDividends`):**
- Substituído o horizonte fixo até dezembro do ano seguinte por um campo configurável **Provisionar previsões até** (com seletor de calendário), trazendo preenchido por padrão o dia `31/12` do ano corrente.

---

## [2026.12.30] — 30/12/2026 (Build 244)

### Corrigido
- **Simples Nacional (PJ) — Recálculo Automático de DAS Provisionado ao Alterar Pró-labore / Histórico / NFs:**
- Alterar, excluir ou sincronizar um Pró-labore (ou editar o Histórico 12M ou NFs anteriores) agora recalcula automaticamente in-place o DAS provisionado e o respectivo lançamento pendente no caixa de todas as competências futuras impactadas (`[M + 1 .. M + 13]`, cobrindo tanto `[PA − 12 .. PA − 1]` quanto a regra 2027 `[PA − 13 .. PA − 2]`), sem precisar reabrir e salvar manualmente NFs já provisionadas e preservando guias de DAS já pagas.

---

## [2026.12.30] — 30/12/2026 (Build 243)

### Alterado
- **Configuração da Empresa (PJ) — Categorias de INSS e IRRF Separadas:**
- Adicionado o campo `defaultIrrfCategory` em `PjSimplesProfile` (mantendo fallback automático para `defaultInssCategory` em bases legadas), separando na configuração PJ e nos lançamentos automáticos do Pró-labore (`upsertPjPayroll` / `syncPayrollFromProLaboreTx`) as categorias de **INSS Pró-labore** e **IRRF Pró-labore** (com paridade em `SimplesNacionalEngine` e `cloudflare/api/simples.js`).

---

## [2026.12.29] — 29/12/2026 (Build 242)

### Adicionado
- **Validação Bidirecional de Valor no Pró-labore e na Distribuição de Lucros (PJ ↔ Caixa):**
- **Pró-labore (Caixa → Painel PJ):** ao editar o valor de um lançamento do extrato vinculado a um Pró-labore (`proLaboreTxId`), o sistema pergunta (`showPjProLaboreFromTxMismatchDialog`) se deseja **Manter diferentes** ou **Atualizar Pró-labore**, recalculando automaticamente bruto, INSS (11%) e IRRF (`SimplesNacionalEngine.computeProLaboreFromNet`) e sincronizando eventuais guias de INSS/IRRF não conciliadas (`MoneyStore.syncPayrollFromProLaboreTx`), em paridade com o fluxo inverso já existente no painel PJ (`showPjProLaboreAmountMismatchDialog`).
- **Distribuição de Lucros (PJ ↔ Caixa):** ao salvar uma distribuição com lançamento vinculado de valor diferente no caixa (`showPjProfitAmountMismatchDialog`) ou ao editar o valor do lançamento vinculado no extrato (`showPjProfitFromTxMismatchDialog`), o sistema pergunta se deseja **Manter diferentes** ou atualizar o registro correspondente (`upsertPjProfitDistribution(..., updateLinkedTxAmount: true)` e `syncProfitDistributionFromTx`).

---

## [2026.12.29] — 29/12/2026 (Build 241)

### Corrigido
- **Espelho Anual do IRPF (`IrpfAnnualReportEngine` e MCP `cloudflare/api/tax.js`):** adicionada a apuração de resgates e vencimentos (`sell`) de Renda Fixa, Tesouro Direto, Fundos e Previdência VGBL: rendimentos de títulos/fundos isentos (LCI, LCA, CRI, CRA e Debêntures Incentivadas) agora entram em **Rendimentos Isentos e Não Tributáveis (Código 12)**, e rendimentos líquidos de aplicações tributáveis (CDB, Tesouro, Fundos e VGBL) entram em **Rendimentos Sujeitos à Tributação Exclusiva (Código 06)** com o respectivo IR retido na fonte.

---

## [2026.12.29] — 29/12/2026 (Build 239)

### Adicionado
- **Aba Operações de Investimentos (`InvestmentsView` / `MoneyStoreInvestments`):**
- Adicionada etiqueta visual `CONFIRMADO` para proventos oficiais já anunciados cujo lançamento vinculado na conta ainda esteja pendente (desaparece automaticamente após a conciliação no extrato).
- Adicionada etiqueta visual `SEM EXTRATO` para proventos cujo lançamento vinculado não existe mais no extrato da conta.
- Adicionada barra de limpeza segura na aba **Operações** com confirmação explícita: **Limpar previsões**, **Limpar proventos futuros** (remove previsões e proventos oficiais futuros ainda não conciliados da carteira e da conta) e **Limpar órfãos sem extrato**.

### Corrigido
- **Sincronismo na Exclusão de Lançamentos Vinculados a Investimentos (`deleteTransaction`, `executeBatchDelete` e MCP `openmoney_delete_transaction`):**
- Excluir no extrato da conta (individualmente, em lote ou via MCP) um lançamento vinculado a um provento ou previsão agora remove automaticamente a `InvestOperation` correspondente em `db.investOps` (com aviso claro no modal de confirmação).
- Excluir um lançamento vinculado a operações de custódia (compra, venda, posição inicial, amortização) preserva a operação na carteira para não distorcer quantidade/preço médio e apenas limpa o vínculo `linkedTxId`/`linkedTaxTxId`.

---

## [2026.12.28] — 28/12/2026 (Build 237)

### Alterado
- **Rateio de Lançamentos em Múltiplas Categorias (`TransactionSplitsEditor` e Previsões):**
- **Preenchimento automático do Valor Total:** Ao ativar o rateio com o campo **Valor** principal vazio, o total do lançamento passa a ser preenchido e atualizado automaticamente em tempo real com a soma das fatias (e o botão **Usar soma como total** fica disponível sempre que houver divergência).
- **Expressões matemáticas e Calculadora por fatia:** O campo **Valor** de cada fatia agora avalia contas em tempo real (ex.: `10+10` → `20,00` ao sair do campo ou pressionar Enter) e inclui o ícone da mini-calculadora (`MiniCalculatorDialog`) para cálculos rápidos.
- **Tela de Previsões (`getPredictionsReport` / `PredictionsManagementView`):** O abatimento e a lista *"Ver X lançamentos que abateram este teto"* agora consideram lançamentos rateados, exibindo o valor exato da fatia correspondente à categoria (com nota da fatia e etiqueta `Rateio (de R$ ...)`).

---

## [2026.12.27] — 27/12/2026 (Build 236)

### Adicionado
- **Rateio de Lançamentos em Múltiplas Categorias (Split Transactions — [ADR047] (docs/adr/047-split-transactions-multiple-categories.md)):**

### Corrigido
- **Cloudflare D1 (`user_database_chunks`) — Correção de condição de corrida em bases grandes (>15 MB), verificação pré-commit e autorrecuperação via backup:**
- Adicionada coluna `created_at` em `user_database_chunks` com carência de 10 minutos em `cleanupOrphanedChunksForUser` (e exclusão explícita do `batchSlot` em gravação) para impedir que requisições concorrentes apaguem blocos recém-gravados antes da atualização do ponteiro em `user_databases`.
- Adicionada verificação de integridade (`SELECT COUNT(*)`) antes de atualizar `user_databases` em `saveEncryptedPayloadToD1`.
- Adicionada função `loadEncryptedPayloadWithFallback` em `GET /api/db` e `loadDecryptedUserDatabase` para autorrecuperar automaticamente a partir do backup íntegro mais recente em `user_database_backups` (aplicando os deltas posteriores de `user_sync_records`) caso o ponteiro principal esteja incompleto.

---

## [2026.12.27] — 27/12/2026 (Build 235)

### Adicionado
- **Rateio de Lançamentos em Múltiplas Categorias (Split Transactions — [ADR 047](docs/adr/047-split-transactions-multiple-categories.md)):**
- Suporte completo em lançamentos únicos, parcelamentos (distribuição proporcional exata por parcela) e recorrências (`RecurrenceRule.splits`), com suporte opcional a sinais mistos (`−`/`+`, ex.: holerite).
- Novo editor interativo (`TransactionSplitsEditor`) nos modais de criação, edição e cópia, badge visual `Rateio (N)` com tooltip nas listagens, busca/filtro por categorias das fatias, proteção na edição em lote e drill-down contabilizando o valor exato da fatia.
- Integração integral nos Relatórios, Fluxo de Caixa, Dashboard de Gráficos, Limite de Gastos, Previsões, IRPF, PJ Simples Nacional e PDF.
- Exportação e importação **CSV multi-linha** com colunas finais `ID Rateio` e `Nota Rateio` (round-trip com deduplicação), suporte a splits QIF (`S`/`E`/`$`), preservação na conciliação OFX e paridade no **Servidor MCP Remoto** (`openmoney_create_transaction`, `openmoney_update_transaction`, `openmoney_list_transactions`, orçamentos, IRPF e PJ).

---

## [2026.12.27] — 27/12/2026 (Build 234)

### Corrigido
- **Web Mobile (iOS Safari / Android) — Bloqueio de zoom automático e pinça travado:**
- Atualizado [web/index.html](web/index.html) com `minimum-scale=1.0`, `touch-action: manipulation`, `-webkit-text-size-adjust: 100%` e `overscroll-behavior: none`, `font-size: 16px !important` em `input`/`textarea`/`select`/`.flt-text-editing` (inclusive no `shadowRoot` do `flt-glass-pane` e no evento `focusin` em modo captura), prevenção de eventos `gesturestart`/`gesturechange`/`gestureend` e `touchmove` multi-dedo/escala, além de reset da `<meta name="viewport">` e `window.scrollTo(0, 0)` no `focusout` quando `visualViewport.scale > 1.01`.

---

## [2026.12.24] — 24/12/2026 (Build 232)

### Adicionado
- **Aba Dedicada "Lucros & Sócios" (Distribuição e Antecipação de Lucros PJ):**
- Novo modelo `PjProfitDistributionRecord` (isolado por base e sincronizado via Sync v2 na coleção `pjProfitDistributions`), categoria configurável `defaultProfitDistributionCategory` e paridade no Servidor MCP (`computePjProfitSummaryJs`).
- Cadastro/edição de antecipações e lucros apurados por sócio com vínculo opcional a saídas do extrato (filtradas automaticamente pelo mesmo **Sócio/Favorecido** e pela **categoria de Distribuição de Lucros** configurada via `filterLinkableProfitCashTransactions`) ou criação no caixa (com card informativo ao editar o lançamento), radar do teto mensal de **R\$ 50.000,00/sócio** (Lei nº 15.270/2025), estimativa de lucro operacional disponível, referência de presunção de 32%, consolidado anual por sócio (IRPF Cód. 09) e inclusão no **PDF A4 / CSV**.
- **Validação de Divergência de Valor no Pró-labore (PJ):**
- Ao registrar ou editar o Pró-labore com vínculo no caixa, se o lançamento correspondente já existir com valor diferente do Pró-labore líquido calculado, o sistema exibe diálogo (`showPjProLaboreAmountMismatchDialog`) perguntando se deseja **Manter valor atual** ou **Atualizar lançamento** (suportando inclusive lançamentos já conciliados).

### Alterado
- **Lançamentos Gerais (Cards de Receitas, Despesas e Subtotais):**
  - Os cards de Receitas, Despesas e Resultado (assim como os subtotais mensais/diários de `AllTransactionsView`) passam a respeitar a flag **Incluir no Fluxo de Caixa** da categoria (`isCategoryIncludedInCashFlow`), mantendo os lançamentos visíveis na listagem sem somá-los nos totais quando a flag estiver desabilitada.
- **Lucro Operacional Estimado (PJ — Aba "Lucros & Sócios"):**
- Fórmula refinada em `SimplesNacionalEngine.computeProfitDistributionSummary` e `cloudflare/api/simples.js` para somar receitas financeiras (rendimentos de aplicações) além do faturamento de NFs, evitar dupla contagem de pagamentos históricos de DAS/Pró-labore/INSS/IRRF do ano anterior pagos no caixa atual e padronizar a altura e o alinhamento dos KPIs com tooltip explicativo no card *Ref. Presunção 32% (Serviços)*.

### Corrigido
- **Transferências e Aplicações Financeiras (`Transferência (-)` / `Transferência (+)`):**
- Aplicado `isTransferTransaction` de forma consistente no cálculo do **Lucro Operacional Estimado (PJ)** (`simples_nacional_engine.dart` / `cloudflare/api/simples.js`) e na tela de **Lançamentos Gerais** (`consolidatedTransactions` em `money_store_reports_io.dart` e subtotais mensais/diários em `all_transactions_view.dart`), evitando que compras/resgates de investimentos sem `xfer` inflem os totais de Despesas ou Receitas e garantindo paridade exata com os Relatórios.

---

## [2026.12.24] — 24/12/2026 (Build 231)

### Alterado
- **Simples Nacional (PJ) — Regra 2027 para `RBT12` e Fator R (LC nº 214/2025 · Resolução CGSN nº 190/2026):**
- A partir da competência **`2027-01`**, tanto o `RBT12` quanto a `FS12` (Fator R) passam a utilizar os **12 meses antecedentes ao mês anterior ao período de apuração (`[PA − 13 .. PA − 2]`)**, mantendo `[PA − 12 .. PA − 1]` para competências até `2026-12` (com paridade integral no Servidor MCP `cloudflare/api/simples.js` e `mcp.js`).
- Atualizados o **Simulador Preventivo do Fator R** (projeta a competência efetivamente impactada: `PA + 1` até `2026-11`, `PA + 2` a partir de `2026-12`), a **Grade Rápida de Histórico 12M**, a regra de **Fator R fixo em `28,00%` nos 2 primeiros meses** de empresas em início de atividade em 2027+ e a exibição informativa da janela na tela PJ.

---

## [2026.12.23] — 23/12/2026 (Build 229)

### Corrigido
- **Conexão e fallback dos provedores de IA (Gemini, OpenRouter, Claude, OpenAI e OpenMoney Cloud):**
- Atualizada a lista de modelos candidatos no cliente (`AIAssistantService`, `GeminiReceiptService`) e no proxy Cloudflare (`/api/ai/chat`), substituindo modelos descontinuados (`gemini-2.0-flash`, `gemini-1.5-flash`, `mistralai/mistral-small-24b-instruct-2501:free`, `google/gemini-2.0-flash-exp:free`) por `gemini-2.5-flash-lite`, `gemini-2.5-flash`, `gemini-3.5-flash-lite`, `gemini-3.8-flash` e o roteador oficial `openrouter/free`.
- Corrigida a compatibilidade de payload no OpenRouter/OpenAI (enviando `content` como string simples quando não há imagem, omitindo `response_format` em modelos gratuitos `:free`/`openrouter/free`, fazendo retry sem `response_format` em `HTTP 400` e pulando modelos pagos restantes após `HTTP 402`).
- Adicionado `system_instruction` nativo no Gemini, timeouts por modelo (`AbortSignal.timeout` no worker e timeout reduzido por tentativa), interrupção imediata em erros fatais de autenticação (`401`/`403`/`API_KEY_INVALID`), remoção do fallback silencioso de `Nuvem Cloud` para `BYOK`, e incremento da cota `user_ai_usage` apenas após resposta bem-sucedida.

---

## [2026.12.22] — 22/12/2026 (Build 228)

### Adicionado
- **Modo Empresa (PJ — Simples Nacional, Faturamento Bruto por Competência, Anexo III/V, Fator R e DAS**
- **Vínculo de Nota Fiscal com Lançamentos PJ (Observação e Divergência de Valores):**
- Ao vincular uma NF a um lançamento do caixa (na criação/edição da NF, no diálogo *Vincular Recebimentos*, na edição/criação do lançamento no extrato, na cópia de NF ou na importação em lote), o sistema inclui automaticamente `"NF: <número>"` na observação do lançamento (`memo`), sem duplicar caso a referência já exista.
- Quando o valor da NF e o valor do lançamento vinculado forem diferentes, exibe diálogo perguntando se deseja **Manter diferentes** ou **Atualizar lançamento** com o valor da NF.

---

## [2026.12.22] — 22/12/2026 (Build 227)

### Adicionado
- **Modo Empresa (PJ — Simples Nacional, Faturamento Bruto por Competência, Anexo III/V, Fator R e DAS — [ADR 046](docs/adr/046-pj-simples-nacional-gross-billing-and-fator-r.md)):**
- Flag isolada por base em **Ajustes & Personalização** (`Database.pjProfile.enabled`, padrão `false`), garantindo **zero impacto** visual, funcional e de serialização JSON em bases Pessoa Física (inclusive ao usar múltiplas abas no Desktop). Ao ativar o Modo Empresa, o módulo PF **Fiscal & IRPF** é ocultado automaticamente do menu lateral, da paleta de comandos e do atalho `⌘/Ctrl + Option + 6`.
- Novo módulo condicional **Empresa & Simples (DAS)** (`NavModule.pjSimples`, atalho `⌘/Ctrl + Option + 7`) com 4 abas: **Apuração DAS & Fator R**, **Notas Fiscais**, **Pró-labore & Folha (12M)** (com **Grade Rápida de Histórico 12M**) e **Configuração & Tabelas**.
- Motor determinístico `SimplesNacionalEngine` com as 6 faixas oficiais dos Anexos III e V (LC 123/2006), fórmula `((A × B) − C) / A`, transição automática pelo Fator R (`>= 28,00%`), simulador preventivo do Pró-labore para o ciclo seguinte, vencimento oficial no dia 20 postergado pelo calendário útil ANBIMA, vínculo opcional entre NF e lançamentos no caixa, card opcional no Dashboard e exportação **PDF A4 / CSV**.
- **Cópia de NFs em Lote e Recebimento Padrão:** botão **Copiar NF para outro(s) mês(es)** (`copyPjInvoiceToMonths`) com prévia antes de confirmar, numeração sequencial inteligente por competência mais recente (`nextInvoiceNumber`, suportando reinício de série), e parâmetro opcional na configuração PJ para **Dia e Mês Padrão de Recebimento da NF** (`defaultReceiptDay` `1..31` e `defaultReceiptMonthOffset`) que pré-preenche a previsão de recebimento ao incluir/copiar NFs.
- **Importação em Lote de NFs (`PjInvoiceImportService` + `pj_invoice_import_modal.dart`):** leitura de XML (NFS-e Padrão Nacional, ABRASF, NF-e), `.zip`, pasta de XMLs (Desktop) e `.csv`, com detecção de duplicidades, auto-matching inteligente multi-conta (reconhecendo `"NF: X // ..."` na observação sem confundir NF `1` com NF `12`, exibindo conta e `Obs:`) e escolha individual ou em lote entre *Vincular ao Caixa*, *Não gerar financeiro* ou *Gerar no Caixa*.
- **Automação Financeira, Categorias e Rastreabilidade:** categorias configuráveis (**Faturamento**, **DAS Simples**, **Pró-labore** e **INSS / IRRF**), agendamento automático do DAS no **dia 20 do mês seguinte**, desdobramento automático do **Pró-labore Líquido (dia 01 seguinte)**, **INSS 11% (dia 20 seguinte)** e **IRRF > R\$ 5.000,00 (dia 20 seguinte)**, favorecidos padronizados sem poluir o catálogo com `(YYYY-MM)` (mantendo a competência na observação), e card informativo **"Vinculado ao módulo Empresa & Simples Nacional"** ao editar lançamentos de DAS, Pró-labore, INSS ou IRRF no extrato.
- **Valor Efetivo do DAS Pago:** cards do painel e exportações **PDF A4 / CSV** exibem automaticamente o valor efetivamente pago quando a guia DAS já estiver quitada.
- Sincronização granular Sync v2 (`meta/pjProfile`, `pjInvoices`, `pjPayrolls`, `pjDasRecords`) e paridade integral no Servidor MCP (`cloudflare/api/simples.js` + ferramentas `openmoney_get_pj_simples_summary`, `openmoney_upsert_pj_invoice` e `openmoney_upsert_pj_payroll`).

### Alterado
- **Notas Fiscais PJ (Ergonomia, Datas e Filtros):**
- Padronizada a máscara `DD/MM/AAAA` com `/` automática (`DateInputFormatter`) nos campos de data do módulo PJ (`Data Emissão`, `Previsão de Recebimento`, `Data do Pagamento` do DAS e `Data de Abertura`).
- Na tela de **Nova/Editar NF** e de **Vincular Recebimentos**, os lançamentos elegíveis agora são filtrados pela janela de **-15 dias até +6 meses** após a emissão, pelo **Cliente / Tomador** e em ordem cronológica crescente, excluindo lançamentos já vinculados a outras NFs.
- Exigida confirmação explícita antes de excluir qualquer NF (oferecendo manter ou excluir os lançamentos vinculados no caixa).
- Simplificado o rótulo de enquadramento de `Anexo III (Serviços Gerais)` para `Anexo III`, e ocultado o filtro mensal na aba *Notas Fiscais* quando o ano selecionado for posterior ao ano atual.

### Corrigido
- **Dropdown de Vínculo NF / Lançamento:** corrigido crash de asserção do `DropdownButton` quando o lançamento ou a NF vinculada ficava fora da janela inicial truncada de itens, e alinhados pelo topo os campos *Número Inicial da NF* e *Dia Emissão (1-31)* no modal de cópia de NF.

### Documentação
- Atualizados [ADR 046](docs/adr/046-pj-simples-nacional-gross-billing-and-fator-r.md), [Guia do Usuário PJ](docs/manual/guia-empresa-simples-nacional-e-das.md), [FAQ](docs/manual/faq.md), [Dicionário de Dados](docs/architecture/dicionario-de-dados.md) e [README.md](README.md) com todas as regras, fluxos e campos adicionados ao módulo PJ.

---

## [2026.12.20] — 20/12/2026 (Build 226)

### Adicionado
- **Motor de Inteligência Tributária & IRPF ("Pronto para a Receita" — [ADR 045](docs/adr/045-tax-intelligence-and-irpf-engine.md)):**
- Novo módulo **Fiscal & IRPF** (`NavModule.taxIrpf`, atalho `⌘/Ctrl + Option + 6`) com 4 abas: **Visão & Otimizador**, **DARF Mensal**, **Espelho IRPF** e **Configuração Fiscal**.
- **Apuração Mensal de DARF (`TaxDarfEngine`):** cálculo automático por cesta RFB (Operações Comuns 15% com isenção de R\$ 20 mil em Ações BR sem consumir prejuízo acumulado, Day Trade automático/manual 20%, FIIs 20%, Cripto Nacional com isenção R\$ 35 mil e DARF `4600`, Exterior Lei 14.754/2023 anual 15%), acúmulo de DARF < R\$ 10,00, vencimento no último dia útil ANBIMA do mês seguinte e conciliação de pagamento no extrato.
- **Otimizador Fiscal Ativo (`TaxOptimizerEngine`):** radar de isenção restante (20k/35k), sugestões de *Step-up* isento e *Tax-Loss Harvesting*, calculadora de aporte PGBL (teto de 12% sobre receitas tributáveis do ano) e alertas de queda de alíquota regressiva em `<= 30` dias.
- **Espelho Anual do IRPF & PDF A4 (`IrpfAnnualReportEngine`):** saldos em 31/12 pelo custo histórico de aquisição, Grupo/Código RFB, discriminação pronta para copiar em 1 clique, Rendimentos Tributáveis/Isentos/Exclusivos, Pagamentos Dedutíveis (Saúde, Educação, Pensão, INSS, PGBL), ficha separada de **Doações Efetuadas (Cód. 80)** agrupada por favorecido, exportação em **PDF A4 vetorial** (com quebra de linha automática) e **CSV**.
- **Configuração Fiscal:** separação visual entre **Receitas** (no topo) e **Despesas**, etiqueta visual para categorias bloqueadas e persistência explícita de `Nenhuma` (`irpfTag: 'none'`).
- **Sync v2 & Paridade MCP:** sincronização granular de `taxProfile` e `taxDarfs` (`sync_engine.dart` / `cloudflare/api/sync.js`), espelho JS (`cloudflare/api/tax.js`) e 3 novas ferramentas MCP (`openmoney_get_tax_monthly_darf`, `openmoney_get_tax_optimization`, `openmoney_get_irpf_annual_report`).

---

## [2026.12.20] — 20/12/2026 (Build 225)

### Corrigido
- **Carteira de Investimentos (Abatimento de Custo Médio em Vendas Parciais):** corrigido erro de arredondamento de centavos no custo remanescente (`currentCostBasisCents`) após vendas parciais de Ações, FIIs, ETFs, BDRs, Renda Fixa e Cripto, passando a deduzir a fração exata `custoTotal * (qtdVendida / qtdAtual)` em vez de multiplicar pelo preço médio inteiro (`avgBuyPriceCents`), tanto no app quanto no servidor MCP (`cloudflare/api/finance.js`).
- **Modais de Ativo e Operação (Campo Observação):** exibido o campo `Observação (opcional)` no modal de **Novo / Editar Ativo** e reposicionado o campo `Observação` no modal de **Nova / Editar Operação** logo abaixo da conta de custódia com dica de taxa contratada para Renda Fixa / Tesouro Direto.

---

## [2026.12.20] — 20/12/2026 (Build 224)

### Adicionado
- **Fundos de Investimento (`InvestAssetClass.fund` — Catálogo CVM + IOF/IR + Come-cotas):** busca pesquisável por nome ou CNPJ no catálogo oficial CVM FIF (atualizado diariamente via GitHub Actions na branch `funds-data` com CORS e `ETag`, funcionando em Desktop e Web), suporte a 6 casas decimais nas cotas, precisão de até 8 casas em `quotaValue`, cálculo automático de IOF regressivo (< 30 dias) + IR FIFO (`Longo Prazo`, `Curto Prazo`, `Ações 15%`, `Isento`), operação dedicada.
- **Busca e Seleção de Ativos em Todas as Classes (`+ Novo Ativo` e MCP):** além da lista CVM de **Fundos**, o modal de cadastro/edição agora oferece seleção assistida para todas as demais classes (mantendo edição manual e ativos já cadastrados 100% intactos):
- **Tesouro Direto:** lista pesquisável dos títulos vigentes extraída do CSV oficial do Tesouro Transparente, preenchendo automaticamente nome oficial, indexador, **data de vencimento exata** e PU atual (com `manualPrice: false` para manter atualizações automáticas);
- **Ações, FIIs, ETFs e BDRs (B3 e Exterior):** busca em tempo real por nome ou ticker via Yahoo Finance Search (direto no Desktop e via `GET /api/market/search` na Web), preenchendo ticker, nome e moeda (`BRL`/`USD`/`EUR`);
- **Criptomoedas:** lista instantânea das principais moedas + busca estendida via CoinGecko;
- **Previdência Privada:** busca opcional no catálogo CVM priorizando fundos `PREV`/`PGBL`/`VGBL` para preencher nome e CNPJ (mantendo o saldo bruto manual);
- **Renda Fixa Privada:** modelos rápidos de 1 clique (`CDB % CDI`, `LCI/LCA Isentos`, `CDB IPCA+`, `CDB Prefixado`, `Debênture Incentivada`) e lista de bancos emissores comuns;
- **Servidor MCP:** nova ferramenta somente-leitura `openmoney_search_market_assets` para consultar tickers, CNPJs e títulos do Tesouro antes de operar.
- **Consolidação de Ativos e IR Lote a Lote (FIFO) em Tesouro Direto e Renda Fixa:** botão **Consolidar / Mesclar outros ativos neste...** no modal **Editar Ativo** (com pré-seleção automática para títulos do mesmo Tesouro Direto), unificando compras/proventos/planos sem mexer no caixa e preservando a taxa original na observação de cada operação; cálculo da prévia **`Líq.`** e do IR estimado atualizado para soma lote a lote (FIFO) tanto no app quanto no MCP (`cloudflare/api/finance.js`).

---

## [2026.12.20] — 20/12/2026 (Build 223)

### Adicionado
- **Fundos de Investimento (`InvestAssetClass.fund` — Catálogo CVM + IOF/IR + Come-cotas):** busca pesquisável por nome ou CNPJ no catálogo oficial CVM FIF (atualizado diariamente via GitHub Actions na branch `funds-data` com CORS e `ETag`, funcionando em Desktop e Web), suporte a 6 casas decimais nas cotas, precisão de até 8 casas em `quotaValue`, cálculo automático de IOF regressivo (< 30 dias) + IR FIFO (`Longo Prazo`, `Curto Prazo`, `Ações 15%`, `Isento`), operação dedicada **`Come-cotas`** com lembrete automático em Maio/Novembro, integração com **Aportes** e paridade integral no servidor MCP (`cloudflare/api/finance.js`, `mcp.js`, `storage.js`).

### Corrigido
- **Modal de Novo Ativo (Fundos e Previdência):** corrigido overflow horizontal no seletor *Regime Tributário*.

---

## [2026.12.18] — 18/12/2026 (Build 221)

### Adicionado
- **Abas de Múltiplas Bases e Contas no Desktop (macOS e Windows — beta):** nova opção **Abas de bases e contas (beta)** em *Configurações → Geral & Inicialização* (desligada por padrão) que permite manter até **5 bases locais (`.json`) e/ou contas OpenMoney Cloud** abertas simultaneamente em abas com reordenação por arrastar e soltar, atalhos `⌘/Ctrl + T`, `⌘/Ctrl + W` e `⌘/Ctrl + 1..5`, tema visual preservado por conta, deduplicação por caminho canônico/`userId`, restauração preguiçosa e sincronização pausada em segundo plano com *catch-up* automático ao focar a aba ([ADR 044](docs/adr/044-desktop-workspace-tabs.md)).

### Corrigido
- **Sincronização Cloud (`SyncEngine` — proteção contra troca de conta):** adicionados contador de geração (`_generation`) com verificação de `userId` esperado após cada etapa assíncrona e guarda de identidade do `MoneyStore` em `onLocalSave`, impedindo que respostas HTTP/WebSocket atrasadas ou gravações de uma sessão anterior contaminem o estado, `seq`, cache ou outbox após a troca de conta.

---

## [2026.12.18] — 18/12/2026 (Build 220)

### Adicionado
- **Previdência Privada (`PGBL` / `VGBL` e Corporativa) em Investimentos e Servidor MCP:** nova classe `Previdência` (`InvestAssetClass.pension`) com modalidade (`VGBL` sobre lucro / `PGBL` sobre total), regime tributário (`Regressivo` 35% → 10% em 10 anos por lote FIFO ou `Progressivo` 15% na fonte), opção de **Aporte da empresa (não debita minha conta)** para planos corporativos, atualização direta do **Saldo Bruto Atual** (com ajuste automático em novos aportes/resgates) e card de **Aportes PGBL no ano** na aba **Análise & Alocação**, com paridade integral no servidor MCP (`cloudflare/api/finance.js`, `mcp.js`, `storage.js`, incluindo exclusão de proventos `[PREVISÃO]` dos totais realizados).

### Alterado
- **Abas da tela de Investimentos simplificadas (4 abas):** removidas as abas separadas `Renda Fixa` e `Tesouro Direto`, mantendo `Posição Atual`, `Análise & Alocação`, `Aportes` e `Operações` com todos os filtros por classe (incluindo `Renda Fixa`, `Tesouro Direto` e `Previdência`) centralizados em **Posição Atual**.

---

## [2026.12.17] — 17/12/2026 (Build 219)

### Adicionado
- **Previsão Mensal de Proventos até Dezembro do Ano Seguinte (`Proventos B3`):** opção padrão para FIIs (com checkbox opcional para Ações) que provisiona os próximos meses até `Dez/(Ano+1)` com base no último provento oficial, exibindo badge **`PREVISÃO`** em **Operações** e alimentando o **Fluxo de Caixa Previsto** / **Agenda** sem inflar os totais realizados nem o Saldo Conciliado. Quando novos proventos oficiais são divulgados ou há compras, vendas, splits ou exclusões de custódia, o sistema promove automaticamente a previsão para oficial e recalcula (ou remove na venda total) as quantidades futuras.

---

## [2026.12.16] — 16/12/2026 (Build 218)

### Adicionado
- **Biblioteca de Ícones de Categorias Ampliada:** adicionados mais de 80 novos ícones vetoriais `Icons.*_rounded` em `CategoryIconRegistry` (totalizando 160+ opções distribuídas nos 11 grupos, incluindo criptomoedas, câmbio, ótica, lavanderia, escotismo, idiomas, previdência, imóveis, entre outros), além de novas sugestões automáticas em português.

### Corrigido
- **Exportação CSV de Categorias (`CategoryCSVExporter`):** todas as categorias e subcategorias exportadas passam a incluir os campos `Ícone` e `Cor` resolvidos (padrão automático pelo nome ou herança da categoria principal quando não houver personalização explícita), evitando colunas em branco no arquivo `.csv`.

---

## [2026.12.15] — 15/12/2026 (Build 216)

### Corrigido
- **Proventos B3 (Timeouts, Circuit Breaker e Fallback Automático):** corrigido travamento do botão **Buscar na B3 e Agendar** quando a API pública da B3 aceita conexão TCP mas não responde bytes; `_httpGetText`, o modal de proventos e o proxy `/api/market/fii-dividends` agora aplicam timeouts estritos fim a fim, circuit breaker por lote, fallback automático para o **Fundamentus** (FIIs e Ações), exibição das fontes usadas no modal e `Cache-Control: no-store` quando a resposta do Worker vier vazia.

---

## [2026.12.12] — 12/12/2026 (Build 215)

### Alterado
- **Sugestões de Tags (Lançamentos):** as tags sugeridas nas telas de inclusão, edição, cópia, conciliação OFX e edição em lote de lançamentos agora são ordenadas por **uso recente** (data mais recente até hoje e horário de criação), mantendo o catálogo geral de Tags em ordem alfabética.

---

## [2026.12.10] — 10/12/2026 (Build 213)

### Adicionado
- **Pipeline de CI no GitHub Actions** ([.github/workflows/ci.yml](.github/workflows/ci.yml)): validação automática de `flutter analyze --no-fatal-infos`, `flutter test` e testes do backend Cloudflare (`node --test cloudflare/tests/*.test.js`) a cada push/PR na `main`.
- **Suíte de Testes do Backend Cloudflare (`cloudflare/tests/`)**: testes unitários e de rota com `MockD1Database` (zero dependências externas) cobrindo `AES-256-GCM` + Gzip, chunks D1, JWT 90 dias, `POST /api/auth/refresh`, guarda Anti-Wipe `HTTP 409`, deltas Sync v2 e paridade financeira (`invKeyForJs`, IR regressivo e dias úteis ANBIMA).
- **Teste de Regressão de Rebuilds (`test/app_shell_rebuild_test.dart`)**: garante que notificações de status do `SyncEngine` não disparam rebuild da view principal no `OpenMoneyAppShell`.

### Alterado
- **Modularização do Backend Cloudflare ([ADR 043](docs/adr/043-cloudflare-backend-modularization-and-ci-pipeline.md))**: extração do monólito `functions/api/[[route]].js` (8.868 linhas) para módulos de domínio e rotas em `cloudflare/api/` (fora de `functions/` para preservar o roteamento do Cloudflare Pages).
- **Modularização dos 5 Maiores Arquivos de UI**: divisão via `part` / `part of` em `transaction_modal.dart`, `cloud_account_modal.dart`, `app_shell.dart`, `account_ledger_view.dart` e `investments_view.dart`.
- **Otimização de Rebuilds (`AppShell` e `MoneyStore`)**: desacoplamento de `SyncEngine.instance` e `CloudSyncService.instance` do `ListenableBuilder` raiz via `_cloudLoadingGate` (`ValueNotifier<bool>`), adição de `MoneyStore.navNotifier` e incremento de `dataRevision` em `rebuildIndexes()`.

### Corrigido
- **Backend Cloud (`/api/db` e `/api/sync`)**: restaurados imports ausentes entre módulos em `cloudflare/api/` (`base64UrlEncode`, `bytesToBase64`, `compressGzip`, `ensurePeriodicCloudBackupFromCurrentDb`, `extractTzOffsetMinutes`, entre outros) e adicionado teste automático de integridade de imports (`cloudflare/tests/module_integrity.test.js`).
- Ajustes de independência temporal e sintaxe em testes pré-existentes (`test/adjust_predictions_test.dart`, `test/investment_engine_test.dart`, `test/widget_test.dart` Testes 3, 16, 45 e 46) e limpeza de 4 warnings estáticos no `flutter analyze`.

### Documentação
- Criação do [ADR 043](docs/adr/043-cloudflare-backend-modularization-and-ci-pipeline.md) e atualização de `AGENTS.md`, `README.md` e `docs/architecture/compilado-do-sistema.md` alinhando a estratégia oficial de Desktop nativo (macOS/Windows) + Web PWA (`openmoney.app.br`) para mobile e marcando `coletor/` como legado.

---

## [2026.12.9] — 09/12/2026 (Build 211)

### Alterado
- **Sessão Cloud (90 dias + Renovação Silenciosa):** validade do token JWT ampliada de 30 para **90 dias**, com renovação automática em segundo plano (*sliding refresh* via `POST /api/auth/refresh`) ao abrir ou retomar o app quando restarem menos de 60 dias para expiração.

### Corrigido
- **Sincronização Cloud (`HTTP 401` e retorno de suspensão):** sessões expiradas agora são sinalizadas explicitamente como **"Sessão expirada · Reconectar"** com botão direto **Reconectar** no modal Cloud e na tela de carregamento (em vez de permanecer em `"Reconectando ao canal em tempo real..."`), interrompendo o loop de retentativas e preservando integralmente o cache local e a fila offline (`outbox`) sem perda de dados; além disso, o backoff de WebSocket é zerado imediatamente ao retomar o app do segundo plano.

---

## [2026.12.4] — 04/12/2026 (Build 210)

### Alterado
- **Detalhamento de Lançamentos (Categorias, Favorecidos e Tags):** o filtro de status do modal de detalhes (`CategoryDrillDownModal`) agora inicia por padrão em **"Apenas conciliados"**, mantendo a opção de alternar para *"Todos"* ou *"Não conciliados"* (e respeitando o filtro explícito quando aberto a partir de Relatórios ou Fluxo de Caixa).

---

## [2026.12.3] — 03/12/2026 (Build 209)

### Adicionado
- Apresentação interativa de 14 slides para novos usuários (`docs/apresentacao/openmoney-apresentacao.html`).
- Base de demonstração fictícia (`docs/apresentacao/openmoney-demo.json`) e gerador `scripts/gerar_base_demo.py`, com teste de carga.

### Alterado
- **Abatimento de Previsões (`adjustPredictions`)**: previsões de meses anteriores ao mês atual real que ainda possuam saldo em aberto agora são zeradas automaticamente (`R$ 0,00`, preservando a base original na nota), evitando que saldos não utilizados de meses encerrados permaneçam projetados no fluxo de caixa.

---

## [2026.12.2] — 02/12/2026 (Build 208)

### Alterado
- Modularização do `lib/store/money_store.dart` (9.416 linhas) em 9 arquivos `part` + `extension` organizados por domínio (`accounts`, `cloud_backup`, `investments`, `planning`, `preferences`, `reports_io`, `taxonomy`, `transactions`), mantendo um único `ChangeNotifier` e 100% de compatibilidade com a API pública existente.

---

## [2026.12.2] — 02/12/2026 (Build 207)

### Alterado
- Ajustes pontuais de estabilidade e refinamentos gerais na aplicação Desktop, Web e Mobile.

### Documentação
- Revisão integral e limpeza de referências legadas da antiga stack Swift em `README.md`, `docs/architecture/` e `docs/manual/`.
- Resolução de numeração duplicada (`ADR 030` $\rightarrow$ [ADR 042](docs/adr/042-batch-edit-categories-quick-actions-transfer-autofill-and-logo-picker.md)), padronização do slug do [ADR 041](docs/adr/041-payees-catalog-and-searchable-selector.md) e conversão de todos os links absolutos para caminhos relativos compatíveis com o GitHub.
- Adoção oficial do `CHANGELOG.md` e formalização das boas práticas de documentação, testes e commits no [`AGENTS.md`](AGENTS.md).

---

## [2026.12.1] — 01/12/2026 (Build 206)

### Adicionado
- **Catálogo de Favorecidos e Seletor Pesquisável** ([ADR 041](docs/adr/041-payees-catalog-and-searchable-selector.md)): tela dedicada de gerenciamento de favorecidos, limpeza automática de números de parcela nas sugestões e sincronização em `Database.payees` / Sync v2.
- **Ícones Vetoriais e Cores Semânticas nas Categorias** ([ADR 040](docs/adr/040-category-icons-and-visual-taxonomy.md)): personalização visual com herança automática para subcategorias.

### Alterado
- Refinamentos de ergonomia e responsividade mobile em Lançamentos Gerais, Previsões, Contas a Pagar/Receber, Relatórios e Investimentos.

---

## [2026.11.29] — 29/11/2026 (Build 198)

### Adicionado
- Evoluções na **Carteira de Investimentos** ([ADR 039](docs/adr/039-investment-portfolio-management.md)), incluindo planos de aporte mensal (`investPlans`), indicadores macroeconômicos (`CDI`/`Selic`/`IPCA` via BCB) e retenção automática de IR em resgates de Renda Fixa.

---

## [2.5.0] — 19/11/2026

### Alterado
- **Unificação na Stack Única Flutter** ([ADR 029](docs/adr/029-swift-deprecation-and-flutter-single-stack-unification.md)): descontinuação e congelamento da antiga stack Swift (`OpenMoneySwift`) após atingimento de 100% de paridade funcional, consolidando código-fonte, documentação (`docs/`) e releases exclusivamente em `FSF77/openmoney-new`.
