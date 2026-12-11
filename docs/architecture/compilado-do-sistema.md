# Compilado de Engenharia, Regras de Negócio e Funcionalidades do OpenMoney

> **Schema da Base:** `v: 7` (Retrocompatível com a antiga stack Swift descontinuada na `v2.5.0` — ver [ADR 029](../adr/029-swift-deprecation-and-flutter-single-stack-unification.md))  
> **Stack Oficial Única:** **OpenMoney Flutter** (macOS, Windows e Web PWA responsivo para desktop e mobile — Flutter/Dart + Cloudflare D1/Durable Objects)  
> **Governança:** Base de código única unificada para todas as plataformas em `/Users/fabiano/Developer/OpenMoneyFlutter`  
> **Licença:** MIT (Código Aberto)

---

## 1. Visão Geral e Filosofia do Sistema

O **OpenMoney** é um sistema financeiro pessoal e patrimonial de alta precisão contábil, inspirado nos conceitos do clássico *Microsoft Money 99*, modernizado com arquitetura multiplataforma reativa, sincronização granular em tempo real e design translúcido.

### Princípios Fundamentais
1. **Operação Híbrida Unificada (Modo Local ↔ Modo Online Cloud Sync v2):**
   - **Modo Local (100% Offline):** opera diretamente sobre um arquivo único `openmoney.json` armazenado no disco local ou em pastas sincronizadas pelo usuário (iCloud Drive, Dropbox, Google Drive, OneDrive), com gravação atômica (`.tmp` + `rename`) e *debounce* de 350ms.
   - **Modo Online (OpenMoney Cloud — Sync v2):** sincronização granular por registro em tempo real via Cloudflare D1 / Durable Objects (`WebSockets`) e `Outbox` offline resiliente, com criptografia `AES-256-GCM` por usuário (`HKDF-SHA256`), autenticação em duas etapas por código de 6 dígitos (Resend), snapshots binários Gzip, backups locais e em nuvem e **Anti-Wipe Guard em 3 camadas**.
2. **Precisão Financeira em Centavos Inteiros (`Int` / `int`) & Suporte Multi-Moeda:**
   - Todos os valores monetários (`amt`, `opening`, `budgets`, `minBalance`) são armazenados estritamente como inteiros na menor unidade da moeda da conta, eliminando erros de arredondamento de ponto flutuante binário (IEEE-754).
   - Suporte nativo a **11 moedas** (`BRL`, `USD`, `EUR`, `CAD`, `AUD`, `GBP`, `PYG`, `ARS`, `UYU`, `CHF`, `CLP`) com invariante canônico de câmbio histórico (`Transaction.rate` sempre normalizada de `moeda da conta → BRL`).
3. **Desempenho Extremo ($O(1)$) com Mais de 30.000 Lançamentos:**
   - Indexação em memória por conta e por competência (`cachedTxsByAccount`, `cachedMonthData`), busca textual diacrítico-insensível e persistência assíncrona não-bloqueante.
4. **Design System Liquid Glass & Personalização Completa:**
   - Superfícies translúcidas (*Liquid Glass* vs. *Flat Clean*), temas Claro/Escuro, **6 paletas de cor de destaque** (`sky`, `emerald`, `indigo`, `orange`, `cyan`, `slate`), barra lateral expansível ou compacta (*Mini Rail*) e extratos em **Lista Diária** ou **Datagrid Contínua**.

---

## 2. Modelagem de Dados e Estrutura dos Arquivos (Schema `v: 7`)

Referência completa no [Dicionário de Dados Completo](dicionario-de-dados.md).

### 2.1 Tipos de Conta Suportados (`ACCOUNT_TYPES` / `kAccountTypes`)
- `"Corrente"`: movimentação rotineira, transferências e pagamentos.
- `"Poupança"`, `"Caixinha"` e `"Cofrinhos"`: reservas de liquidez imediata e aplicações de curto prazo (agrupadas em Investimentos no Dashboard, sem compor caixa livre de corretoras).
- `"Cartão de crédito"` (`CARD_TYPE` / `kCardType`): gestão de limites, ciclo de fechamento/vencimento e faturas.
- `"Investimento"`: ativos financeiros, renda fixa/variável e aportes.
- `"Dinheiro"`: carteira física e pequenos gastos em espécie.

### 2.2 Raiz da Base (`Database`)
- `v: Int` (`7`): versão canônica do schema (Flutter `lib/models/openmoney_models.dart`).
- `accounts`: lista de contas (`Account`).
- `cats`: hierarquia de categorias e subcategorias (`CategoryItem`).
- `txs`: livro-razão de transações (`Transaction`).
- `recs`: regras de recorrência (`RecurrenceRule`).
- `budgets`: mapa `CategoryItem.path → Int` (teto mensal em centavos).
- `comments`: mapa `periodId → String` com anotações da linha *Saldo Final Acumulado* no Fluxo de Caixa (omitido quando vazio).
- `predMode`: `"month"` (padrão) ou `"invoice"` (regime de abatimento de previsões); `predMonths`: janela de meses (`1`, `2`, `3`, `6`, `12`).
- `baseCurrency`: código ISO da moeda padrão de consolidação (`"BRL"` por padrão).
- `rates`: mapa `currencyCode → CurrencyRateInfo` (`rate`, `updatedAt`, `manual`, `source`).
- `tags`: catálogo global de etiquetas personalizadas (`List<String>`, omitido quando vazio).
- `payees`: catálogo global de favorecidos/estabelecimentos (`List<String>`, omitido quando vazio).
- `investAssets`, `investOps`, `investPlans`, `investIndicators`: ativos, operações, planos de aporte mensal e indicadores macroeconômicos (`CDI`/`Selic`/`IPCA`) da Carteira de Investimentos.

### 2.3 Estruturas Principais
- **`Account`:** `id`, `name`, `type`, `opening`, `card` (`CardConfig?`), `invoices` (`Map<String, InvoiceInfo>?`), `inactive`, `favorite`, `business`, `bankCode`, `agency`, `accountNumber`, `comments`, `minBalance`, `logo`, `currency`.
- **`CardConfig` & `InvoiceInfo`:** `closeDay` (`1..31`), `dueDay` (`1..31`), `pay` (ID da conta corrente de débito); `InvoiceInfo` registra overrides manuais (`close`, `due`, `pay`, `manual`).
- **`Transaction`:** `id`, `acc`, `peer`, `date` (`YYYY-MM-DD`), `payee`, `cat`, `memo`, `amt` (centavos inteiros com sinal), `rec`, `xfer`, `auto`, `card`, `ik` (`YYYY-MM`), `inv` (`inv:{cardId}:{ik}`), `plan`, `pn`, `pt`, `recId`, `recFreq`, `recSeq`, `createdAt`, `rate` (`moeda da conta → BRL`), `tags`, `investOpId`.
- **`RecurrenceRule`:** `id`, `acc`, `peer`, `start`, `freq` (`daily`, `weekly`, `biweekly`, `monthly`, `bimonthly`, `quarterly`, `semiannual`, `yearly`), `payee`, `cat`, `memo`, `amt`, `nextSeq`, `end` (nulo = tempo indeterminado).
- **`CategoryItem`:** `name`, `parent`, `type` (`"Despesa"` / `"Receita"`), `includeInReports`, `blocked` (oculta de novos lançamentos preservando histórico; bloqueio do pai propaga para subcategorias), `icon`, `color` (herança visual de ícones e cores). Separador canônico: `SEP = " › "`.

### 2.4 Persistência Local de Sincronização e Cache (`Sync v2`)
- **Flutter Desktop / Mobile:** metadados leves (`seq`, `outbox`) em `sync_kv_store.json`; snapshots por usuário isolados em `cloud_cache/<key>.json` via escrita atômica (`.tmp.<pid>` + `renameSync`); credenciais/preferências em `config.json` (na Web, tudo utiliza `window.localStorage`).

---

## 3. Regras de Negócio e Governança Financeira

### 3.1 Gestão e Integridade de Contas
1. **Bloqueio Físico contra Exclusão de Contas com Lançamentos:** contas com `txCount > 0` **não podem ser excluídas**; o sistema oferece a desativação/arquivamento com 1 clique.
2. **Desativação (Arquivamento):** contas inativas mantêm o histórico integral em relatórios e fluxo de caixa, mas bloqueiam novos lançamentos e transferências.
3. **Exclusão Definitiva:** permitida apenas para contas com **0 lançamentos**, mediante confirmação expressa.
4. **Favoritar e Reordenar Contas:** contas favoritas são fixadas no topo da barra lateral e no card do Dashboard, seguindo a mesma ordem personalizada em todas as telas.

### 3.2 Cartão de Crédito e Ciclo de Faturas (`Schema v: 7`)
1. **Identificação da Fatura pelo Mês de Vencimento (`invKeyFor`):**
   - Calcula o mês base da fatura a partir do fechamento (`date.day <= closeDay` $\rightarrow$ mês corrente; `date.day > closeDay` $\rightarrow$ mês seguinte).
   - Quando **`dueDay <= closeDay`**, aplica a virada de competência (+1 mês via `addMonthsYM(k, 1)`), garantindo que a chave `ik` corresponda sempre ao **mês de vencimento** da fatura.
2. **Vigência de Faturas (`isVigenteInvoice`):**
   - Uma fatura é vigente se pertencer ao ciclo atualmente em aberto (`invoiceKey == currentOpenKey`) **ou** se estiver fechada dentro da janela regular de pagamento (`closeDate <= today && dueDate >= today`), eliminando falsos atrasos em Contas a Pagar.
3. **Seleção Manual de Fatura (Override) e Direcionamento Inteligente (`defaultInvoiceForAccount`):**
   - O usuário pode sobrescrever manualmente `tx.ik` na inclusão ou edição.
   - Ao inserir um lançamento em cartão, a tela posiciona a visualização na fatura do lançamento (`ik`); ao alternar para uma conta de cartão na barra lateral (`MoneyStore.navigateTo` / `AccountLedgerView`) ou visualizar o resumo no `DashboardOverviewView`, `defaultInvoiceForAccount(acc)` prioriza a fatura fechada recentemente que ainda esteja dentro da janela até o vencimento (`closeDate <= today <= dueDate` com `chargesCents > 0 && !isFullyPaid`) antes de apontar para `invKeyFor(card, today)`.
4. **Pagamento Parcial, Adiantamento e Conciliação Automática (`syncCards`):**
   - Pagamentos manuais parciais ou antecipados geram transferência para o cartão vinculada à competência `ik`.
   - `syncCards` consolida $\text{Charges} = \sum |\text{Despesas}|$ e $\text{Payments} = \sum \text{Pagamentos}$ do ciclo, mantendo de forma idempotente (`inv:{cardId}:{ik}`, `auto: true`, `ik`) uma transação automática no vencimento cobrando **apenas o saldo remanescente** — ou cancelando-a quando liquidada (badge verde **LIQUIDADA**).
5. **Saldo Previsto sem Rolagem Prematura de Fatura Fechada:**
   - Em `rebuildIndexes`, `rebuildPredictedBalances`, `cardInvoiceMonthData` e `totalBalancePredictedYear`, transações automáticas de quitação (`tx.auto == true`) de faturas anteriores (`ik < _month` ou `ik < key`) abatem o saldo previsto daquela fatura enquanto `today <= dueDate`, evitando que uma fatura fechada dentro do prazo seja somada ao período seguinte. A dívida só rola para os ciclos posteriores caso `today > dueDate` sem conciliação (`!tx.rec`).
6. **Isolamento por Fatura, Sobreposição e Barra Lateral (`cardInvoiceBalance` / `cardOverlapInvoices`):**
   - `AccountLedgerView` exibe **`Conciliado (Fatura)`** e **`Previsto (Fatura)`** calculados via `cardInvoiceBalance(cardId, month)`, enquanto `cardInvoiceMonthData` zera a rolagem de `priorReal` e `priorPred` de faturas anteriores ainda dentro da janela de pagamento (`today <= dueDate` com `auto && !rec`).
   - `cardOverlapInvoices(acc)` detecta a coexistência de fatura fechada não paga dentro do vencimento com o próximo ciclo aberto, alimentando os badges de status (`FECHADA`, `ABERTA`, `VENCIDA`, `LIQUIDADA`), o chip de alternância em 1 clique no extrato e o indicador **`Próx: ...`** na barra lateral (`_SidebarAccountTile`).

### 3.3 Edição, Cópia, Movimentação entre Contas e Transferências
- **Copiar Lançamento como Novo (`TransactionCopySheet`):** preenche descrição (removendo sufixo de parcela `(x/y)`), categoria/transferência, nota e valor, inicializando a data com **hoje** e permitindo escolher conta, repetição e tags sem alterar o original (desabilitado para transações `auto == true`).
- **Mover Lançamento de Conta:** ajusta automaticamente `ik` ao mover para/de cartão de crédito, propaga para ocorrências futuras não conciliadas no escopo `.forward` e mantém íntegra a contraparte (`peer`) em transferências.
- **Transferências Espelhadas & Multi-Moeda:** débito e crédito vinculados pelo mesmo `xfer`; em contas de moedas distintas, permite edição bidirecional do valor convertido e da taxa efetiva, gravando a taxa histórica na operação.

### 3.4 Confirmações, Seleção Múltipla, Edição e Exclusão em Lote
- **Escopo em Séries (`ScopeChoice`):** *Apenas este*, *Este e todos os futuros não conciliados* ou *Toda a série*. Transações já conciliadas (`rec == true`) nunca são alteradas ou excluídas em edições em série.
- **Edição em Massa (`BatchTransactionEditPayload`):** na tela consolidada **Lançamentos**, seleção múltipla com aplicação seletiva de Nome/Favorecido, Categoria, Tags (`Adicionar`, `Substituir`, `Remover`), Notas, Valor (`Manter sinal`, `Forçar Despesa`, `Forçar Receita`), Data (recalculando `ik`), Conta e Conciliação. Transações `auto == true` são bloqueadas para seleção, e em transferências os campos de categoria, conta e valor são protegidos.
- **Exclusão em Lote:** tanto na seleção múltipla quanto no utilitário por Período/Conta (`BatchDeleteTransactionsSheet`), cria obrigatoriamente um **Backup de Segurança preventivo** antes de remover registros e registra o evento no log de auditoria (`AuditAction.batchEdit` / `AuditAction.batchDelete`).

### 3.5 Gestão Centralizada e Ajuste de Previsões Orçamentárias
- **Módulo Dedicado (`PredictionsManagementView`):** painel sob *Planejamento* com KPIs (Teto Previsto, Total Abatido, Saldo Remanescente, Quantidade), barras de progresso por categoria, drill-down dos lançamentos reais que consumiram o teto e botão **Restaurar Teto**.
- **Modos de Abatimento (`predMode`):**
  - `"month"` (padrão): abate gastos reais cuja data pertence ao mês alvo.
  - `"invoice"`: abate gastos bancários pela data no mês + gastos de cartão pela competência de vencimento da fatura (`ik`), avaliando janela estendida (`[M, M+1, M+2]`).
- **Memorização de Base & Retenção com Saldo Zerado:**
  - A base original é preservada no memo (`[Previsão base: R$ X,XX]`), garantindo idempotência em execuções repetidas de **Ajustar**.
  - Quando $\text{Base} - \text{Gastos} \le 0$, a previsão **não é excluída**: seu valor (`amt`) é atualizado para **`0` (R$ 0,00)** e recebe a tag visual **ESGOTADA**, preservando o histórico contábil (ADR 020).

### 3.6 Projeção Temporal Adaptativa de Recorrências (`syncRecs`)
- **Anual:** 5 anos (60 meses) | **Semestral:** 4 anos (48 meses) | **Trimestral:** 3 anos (36 meses) | **Bimestral/Mensal:** 2 anos (24 meses) | **Diário/Semanal/Quinzenal:** 1 ano (12 meses).
- Materialização sob demanda ao avançar no calendário e suporte integral a **Transferências Recorrentes** espelhadas.

### 3.7 Relatórios Analíticos vs. Fluxo de Caixa
- **Relatórios Mensais/Anuais (`ReportsView`):** excluem estritamente transferências entre contas (`xfer != null || peer != null`), transações automáticas de fatura (`auto == true`) e categorias com `includeInReports == false`. Suportam filtros por contas/negócios, status de conciliação e **Tag** (`#tag`).
- **Fluxo de Caixa Matricial (`CashFlowEngine`):** apura rigorosamente $\text{Saldo Anterior Acumulado} + \text{Rendimento} - \text{Despesas} = \text{Saldo Final Acumulado}$, suprimindo apenas transferências internas *entre as contas incluídas no filtro ativo* (para conciliar corretamente grupos ou contas individuais) e suportando anotações por período (`comments`).

### 3.8 Verificação Ativa de Limite de Gastos (`checkBudgetExceeded`)
- Ao registrar uma despesa real (`amt < 0`, não-transferência e não-previsão) nos modais de criação/cópia ou barra rápida, o sistema soma os gastos reais do mês na moeda base (incluindo impacto da 1ª parcela em parcelamentos e herdando o teto da categoria pai caso a subcategoria não tenha limite próprio) e exibe alerta detalhado caso o teto em `db.budgets` seja ultrapassado, permitindo **Cancelar** ou **Continuar** (ADR 021).

### 3.9 Multi-Moeda, Câmbio em Transferências e Cotações Históricas
- Atualização diária automática via AwesomeAPI (no máximo 1 vez a cada 24h e apenas se houver conta estrangeira ativa, respeitando taxas marcadas como `manual: true`).
- Prioridade de resolução histórica (`resolveDefaultRateToBrl`) para lançamentos em conta estrangeira:
  1. Taxa efetiva da última transferência de câmbio na conta até a data da compra (`lastTransferRateForAccount`).
  2. Consulta oficial histórica no **Banco Central do Brasil (Olinda PTAX)** com janela de 7 dias anteriores para fins de semana/feriados e fallback **AwesomeAPI diária**.
  3. Cotação corrente de `db.rates`.
- Ferramenta **Corrigir Passados** em *Ajustes & Personalização → Moedas & Cotações* para atualizar em lote transações antigas com cotações históricas da época, e subtotais `≈` históricos nos cards de relatórios filtrados por moeda estrangeira (ADR 018).

### 3.10 Inicialização Segura e Blindagem Anti-Wipe em 3 Camadas (Sync v2 `>10MB`)
1. `store.boot()` executa sincronamente antes do primeiro frame; no Modo Online, enquanto `!hasLoadedRemoteState`, a UI exibe a tela de carregamento Cloud (nunca tela zerada).
2. Caches locais vazios (`txs.isEmpty` e conta `'a1'` zerada) para contas com `revision > 1` são descartados automaticamente no boot, disparando `forceFullPull: true` com até **3 retentativas**.
3. Deltas recebidos antes da carga do snapshot (`applyIncomingDelta`) não promovem estado carregado; `_isSuspiciousEmptyDb` bloqueia gravações/compactações vazias no cliente (`SyncEngine` / `CloudSyncService`); `disconnectLocalDatabase()` para obrigatoriamente o `SyncEngine`; e o backend Cloudflare (`PUT /api/db`) rejeita com `HTTP 409` payloads e `compactSeq` `< 50 KB` sobre bases `chunked:*` sem `force=true`.

---

## 4. Funcionalidades Detalhadas por Módulo

- **Dashboard Geral (`DashboardOverviewView`):** grid responsivo (1 a 3 colunas alinhadas pelo topo) com reordenação por setas e ativação configurável dos cards: **Patrimônio Consolidado** (privacidade isolada por card), **Contas Bancárias**, **Investimentos & Poupança**, **A Pagar**, **A Receber**, **Faturas de Cartão** (total + conciliado), **Gastos por Categoria** e **Ações Rápidas**.
- **Dashboard de Gráficos (`ChartsDashboardView` — ADR 035):** análises visuais interativas com `fl_chart` (evolução patrimonial, comparativo receita × despesa, pizza/barras por categoria e tendências).
- **Extrato da Conta (`AccountLedgerView`):** barra rápida configurável (com seletor de fatura no cartão — ADR 028; quando oculta, exibe 3 ações rápidas **− Despesa**, **+ Receita** e **⇄ Transferência** — ADR 042), autocompletar preditivo de favorecidos filtrável por tipo e janela configurável (ADR 032, ADR 034), seletor rápido de mês/ano, alternância **Lista Diária vs. Datagrid**, ordenação crescente/decrescente pelo cabeçalho **DIA**, máscara automática de data e mini calculadora nos campos de valor (ADR 033, ADR 034), conciliação em 1 clique e geração de **Fatura PDF** / **Extrato PDF** em A4.
- **Lançamentos Consolidados (`AllTransactionsView`):** visão unificada de todas as contas com filtro temporal **Dia (padrão Hoje) / Mês / Ano**, toggle **Por Data do Lançamento vs. Por Fatura/Pagamento**, filtros combináveis (**Conta**, **Categoria**, **Tag**, **Tipo**, **Conciliação**, **Busca**), seleção múltipla e edição/exclusão em lote (`BatchEditTransactionsModal`), cabeçalho recolhível no mobile, cards de valores com escala automática (`FittedBox`), conta e descrição em linhas separadas no mobile e exportação CSV/PDF.
- **Agenda Financeira (`AgendaView`):** calendário mensal e visão cronológica unificada de contas a pagar, faturas de cartão e receitas previstas (`AgendaEngine`).
- **Carteira de Investimentos (`InvestmentsView` — ADR 039):** gestão multi-corretora de Ações, FIIs, ETFs, BDRs, Renda Fixa, Tesouro Direto e Criptomoedas com Preço Médio, lucro realizado, proventos, tabela regressiva automática de IR, cotações online (`InvestmentQuoteService`), importação B3 (`.xlsx`/`.csv`), planos de aporte mensal (`InvestContributionPlan`) e exportação PDF/CSV.
- **Pesquisa Global (`Cmd + Shift + F`):** busca simultânea em descrição, categoria, observação, tag e valor com navegação direta ao registro e destaque visual.
- **Contas a Pagar & Receber (`DueBillsView`) e Compras Parceladas (`InstallmentsView`):** janela configurável (padrão 3 dias), classificação (`ATRASADO`, `HOJE`, `EM X DIAS`, `PARCELA X/Y`), cards KPI com escala automática e listagem mobile estruturada em 3 linhas.
- **Categorias, Tags & Favorecidos (`CategoriesView`, `TagsView`, `PayeesView`):** árvore de 2 níveis com ícones vetoriais e cores semânticas herdáveis (ADR 040), bloqueio de categorias, prevenção de exclusão em uso com substituição assistida, catálogo de `#tags` (ADR 023), catálogo de favorecidos com seletor pesquisável (ADR 041) e modal de detalhamento unificado (`CategoryDrillDownDialog`) com filtro de conciliação e botão compacto de CSV (ADR 024).
- **Fluxo de Caixa (`CashFlowView`) & Relatórios (`ReportsView`):** escalas diária/mensal/trimestral/semestral/anual, filtro multiconta e por Negócio (`PF`/`PJ`), filtros recolhíveis no mobile em Relatórios (com cabeçalho limpo exibindo apenas a moeda), comentários por período, exportação CSV UTF-8 com BOM e PDF mensal/anual em 1 página A4.
- **Importação, Exportação & Conciliação Bancária (CSV, QIF, OFX, OCR & Coletor Mobile):**
  - Central CSV (lançamentos com saldo inicial e 17 colunas multi-moeda + exportação/importação completa de cadastro de contas — ADR 033) e QIF (Money 99 / CP1252) com pré-criação/inferência automática de contas e controle de duplicidade.
  - **Conciliação Bancária e de Faturas via OFX/QFX (`OfxReconciliationService` — ADR 027):** pareamento automático por valor, data e descrição para extratos bancários e faturas de cartão.
  - Importação em lote de recibos via OCR nativo (`Apple Vision` / `PDFKit` no macOS e `Windows.Media.Ocr` no Windows) + **Google Gemini Flash Multimodal (BYOK)** com conferência em Split View e arquivamento em `processados/`.
  - **OpenMoney Coletor PWA *(legado / uso residual)*** (`https://fsf77.github.io/openmoney-new/coletor/`): entrada offline no celular, OCR local em WebAssembly, resolução de contas em 4 níveis para Atalhos do iOS / Apple Wallet e importação revisada via `openmoney_inbox.json` (`Cmd + Option + M`). O uso mobile principal ocorre hoje diretamente via Web PWA (`openmoney.app.br`).
- **Assistente Financeira com IA (`AIAssistantService` — ADR 030) & Servidor MCP Remoto (ADR 036):**
  - Painel Copilot (`Cmd/Ctrl + J`) com motor determinístico local (`FinancialInsightsEngine`) + provedores Gemini, OpenRouter, Claude, ChatGPT, Apple Intelligence (`FoundationModels`) e Siri (`AppIntents`).
  - Servidor MCP remoto sobre Streamable HTTP (`/api/mcp`) com autodescoberta OAuth 2.1 + PKCE `S256` e tokens Bearer (`opm_live_...`) com hash `SHA-256` para ChatGPT, Claude, Gemini, Cursor e LM Studio.
- **Segurança, Passkeys, Biometria & Testes (`ADR 031`, `ADR 037`):**
  - Login sem senha com Chaves-senha (Passkeys / WebAuthn / FIDO2), ponte Desktop ↔ Navegador e bloqueio biométrico opcional (Touch ID, Face ID, Windows Hello, Biometria Android).
  - Isolamento estrito de armazenamento em testes (`Zero-Impact Guard` via `FLUTTER_TEST`).
- **Central de Ajustes & Personalização (`SettingsView`):** tela inicial, widgets e filtros do dashboard, ordenação padrão, exibição da barra inline, aparência/paletas, seletor de logos com busca persistente (ADR 042), zoom, densidade, *Moedas & Cotações* (incluindo *Corrigir Passados*) e configurações de IA/MCP/Biometria.
- **Backups (`BackupManager`), Logs (`AuditLogManager`) e Auto-Update (`UpdateService`):** backups diários `.zip` locais (até 4/dia, retenção 7+ dias) + snapshots na nuvem, logs sincronizados em `user_audit_logs` (30 dias) e atualização automática com verificação `SHA-256` no Desktop.

---

## 5. Atalhos de Teclado Principais (Desktop)

| Atalho | Ação |
|---|---|
| `Cmd + K` / `Ctrl + K` | Command Palette (busca e navegação rápida no Flutter) |
| `Cmd + ,` / `Ctrl + ,` | Abrir Ajustes & Personalização |
| `Cmd + Shift + F` | Pesquisa Global em toda a base de dados |
| `Cmd + Option + 1..5` | Fluxo de Caixa (`1`), Relatórios (`2`), Limite de Gastos (`3`), Categorias (`4`), Vencimentos (`5`) |
| `Cmd + Option + I` | Central de Importação / Exportação CSV |
| `Cmd + Option + M` | Importar lançamentos do celular (`openmoney_inbox.json`) |
| `Cmd + Shift + B` | Histórico de Backups de Segurança |
| `Cmd + Shift + Q` | Importar arquivo QIF (Microsoft Money 99) |
| `Cmd + Shift + E` | Exportar backup completo (`.zip` / `.json`) |
| `Cmd + N` / `Cmd + O` / `Cmd + Shift + M` | Nova base local / Abrir base / Mover base |
| `Cmd + P` / `Cmd + ?` | Imprimir / Exportar PDF e Ajuda integrada (`README.md`) |

---

## 6. Procedimentos de Build, Versionamento (CalVer) e Publicação (OpenMoney Flutter)

### OpenMoney Flutter (`/Users/fabiano/Developer/OpenMoneyFlutter`)
- **Padrão de Versionamento CalVer (`YYYY.M.D+BUILD` — ADR 038):** a versão segue a data da compilação sem zeros à esquerda nos segmentos de mês e dia (ex.: `2026.11.24+170`), combinada ao contador sequencial de build (`+BUILD`). Veja o [Guia de Atualizações e Versionamento](../manual/guia-atualizacao-e-versionamento.md).
- **Testes e análise estática:** `flutter analyze` e `flutter test`.
- **macOS e Web (publicar release):** `./scripts/publish_release_macos.sh ["Notas da Versão"]` (assume automaticamente a data do dia `YYYY.M.D`, incrementa `+1` no build do `pubspec.yaml`, compila macOS release e `web-dist/`, sincroniza `version.json` e `README.md`, e envia para `FSF77/openmoney-new`).
- **Windows (encadeado após o macOS):** `scripts\publish_release_windows.bat` (puxa versão/build/notas do macOS via `git pull origin main`, compila binário Windows, atualiza `version.json` e `README.md`, e faz push da tag `v${VERSION}-windows`).
