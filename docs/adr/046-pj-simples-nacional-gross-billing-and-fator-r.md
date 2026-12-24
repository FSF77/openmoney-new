# ADR 046: Modo Empresa (PJ) com Faturamento Bruto, Simples Nacional (DAS) e Fator R Isolado por Base

- **Status:** Aceito e Implementado
- **Data:** 22/12/2026
- **Módulos Relacionados:** [lib/models/pj_simples_models.dart](../../lib/models/pj_simples_models.dart), [lib/services/simples_nacional_engine.dart](../../lib/services/simples_nacional_engine.dart), [lib/services/pj_invoice_import_service.dart](../../lib/services/pj_invoice_import_service.dart), [lib/store/money_store_pj.dart](../../lib/store/money_store_pj.dart), [lib/ui/views/pj_simples_view.dart](../../lib/ui/views/pj_simples_view.dart), [lib/ui/modals/pj_invoice_import_modal.dart](../../lib/ui/modals/pj_invoice_import_modal.dart), [cloudflare/api/simples.js](../../cloudflare/api/simples.js)

---

## Contexto

Usuários do **OpenMoney** que utilizam uma base dedicada para o controle financeiro de sua empresa (PJ optante pelo **Simples Nacional**) gerenciam o caixa bancário no extrato exatamente como uma conta padrão (regime de caixa). Contudo, a apuração mensal do **DAS (PGDAS-D)** segue o **regime de competência do faturamento bruto** (Notas Fiscais emitidas no mês, independentemente da data em que o cliente realiza o pagamento) e depende de duas janelas móveis dos **12 meses imediatamente anteriores**:

1. **Receita Bruta Acumulada em 12 meses (`RBT12` — variável $A$)**, que define a faixa, a alíquota nominal ($B$) e a parcela a deduzir ($C$) na fórmula oficial:
   $$\text{Alíquota Efetiva} = \frac{(A \times B) - C}{A}, \qquad \text{DAS} = \text{Faturamento do Mês} \times \text{Alíquota Efetiva}$$
2. **Folha de Salários / Pró-labore Acumulada em 12 meses (`FS12`)**, que determina o **Fator R** ($\text{FS12} \div \text{RBT12}$): quando $\ge 28{,}00\%$, receitas de atividades sujeitas ao **Anexo V** são tributadas pelas alíquotas menores do **Anexo III**; caso contrário, permanecem no **Anexo V**.

Além da apuração fiscal, o fluxo operacional diário da empresa exige:
- Controle de **Notas Fiscais** (cadastro manual, cópia recorrente para outros meses, importação em lote XML/ZIP/CSV, vínculo com recebimentos bancários e exclusão segura);
- Automação do **DAS no caixa** (agendado no dia 20 do mês seguinte) e do **Pró-labore** (líquido no dia 01 seguinte + INSS 11% e IRRF no dia 20 seguinte);
- Separação clara da interface entre bases **Pessoa Física (PF)** e **Pessoa Jurídica (PJ)**.

---

## Decisão

Implementar o módulo **Empresa & Simples Nacional (PJ)** com isolamento total por base, automação financeira no caixa e paridade integral no Servidor MCP:

### 1. Isolamento Estrito por Base (`Database.pjProfile` — Schema `v: 7`)
- A flag de habilitação (`pjProfile.enabled`, padrão `false`) e os parâmetros da empresa são persistidos **exclusivamente na própria base** (`openmoney.json` e registro `meta/pjProfile` no Sync v2), nunca no `config.json` global.
- Em bases PF (`pjProfile == null` ou `!enabled`), `Database.toJson()` omite integralmente `pjProfile`, `pjInvoices`, `pjPayrolls` e `pjDasRecords`, e a interface oculta o módulo na barra lateral, no `Cmd/Ctrl + K`, no Dashboard e nos modais de lançamento.
- **Ocultação de `Fiscal & IRPF` no Modo Empresa:** quando `pjProfile.enabled == true`, o módulo exclusivo de Pessoa Física **Fiscal & IRPF** (`NavModule.taxIrpf`) é automaticamente ocultado da barra lateral (recolhida e expandida), da paleta de comandos e do atalho `⌘/Ctrl + Option + 6`. Caso a ativação ocorra enquanto o usuário estiver em `NavModule.taxIrpf`, o app redireciona automaticamente para `NavModule.pjSimples`.
- Compatível com **Abas de Múltiplas Bases no Desktop** ([ADR 044](044-desktop-workspace-tabs.md)), permitindo manter uma base PF e uma base PJ abertas simultaneamente sem interferência mútua.

### 2. Gestão de Notas Fiscais, Numeração e Recebimento Padrão
- **Separação Competência vs. Caixa:** `PjInvoiceRecord` registra as NFs emitidas por competência (`competenceYM`) e valor bruto integral (`amountCents`, sem retenções na fonte), com vínculo opcional `linkedTxIds` para conciliar recebimentos no extrato (`txs`) ocorridos no mesmo mês ou em meses posteriores, sem distorcer saldos bancários reais.
- **Enquadramentos:** `Anexo III` (`anexo3`), `Anexo V com Fator R` (`anexo5FatorR`) e `Anexo V sem Fator R` (`anexo5Pure`), permitindo emissão mista no mesmo mês.
- **Parâmetro de Recebimento Padrão (`defaultReceiptDay` / `defaultReceiptMonthOffset`):** permite configurar um dia fixo do mês (`1..31`, ex.: dia `25`) e o deslocamento de meses (`0` = mesmo mês da emissão, `1` = mês posterior, `2` = +2 meses), com clamp seguro para meses mais curtos (ex.: dia `31` → `28/29` em fevereiro). Preenche automaticamente o campo `Previsão de Recebimento` ao incluir ou copiar NFs, mantendo edição manual livre.
- **Máscara de Data Padronizada:** campos de data no módulo PJ (`Data Emissão`, `Previsão de Recebimento`, `Data do Pagamento` do DAS e `Data de Abertura`) utilizam `DateInputFormatter` (`DD/MM/AAAA` com inserção automática de `/`).
- **Numeração Sequencial por Competência Mais Recente (`SimplesNacionalEngine.nextInvoiceNumber`):** identifica a competência mais recente `<= referenceMonthYM` que possui NFs e sugere `maior número dessa competência + 1`. Suporta reinícios de numeração (ex.: mudança de série municipal/Padrão Nacional em `nov/26` voltando para `1`) sem ser contaminado por numerações antigas de meses anteriores (ex.: `142` em `out/26`).
- **Cópia de NF em Lote (`copyPjInvoiceToMonths`):** permite copiar uma NF existente para `1..24` meses consecutivos usando a numeração sequencial sugerida, aplicando a data prevista de recebimento configurada, zerando `linkedTxIds` antigos, criando opcionalmente o lançamento pendente `"A Receber"` e sincronizando o DAS agendado de cada competência.
- **Filtro Inteligente de Vínculo de Pagamentos (`PjInvoiceImportService.filterLinkableCashTransactions`):**
  - Limita candidatos à janela de **`-15 dias` até `+6 meses` após a data de emissão** (evitando trazer lançamentos recorrentes de anos futuros);
  - Exclui transações já vinculadas a outras NFs;
  - Filtra pelo **Cliente / Tomador** (normalização sem acentos e ignorando sufixos societários como `LTDA`, `ME`, `EPP`, `SA`), com opção de desmarcar o filtro por cliente no modal de vínculo dedicado;
  - Ordena cronologicamente crescente e preserva qualquer vínculo já selecionado (`keepTxIds`).
- **Exclusão Segura de NF:** toda exclusão exige diálogo de confirmação; quando houver lançamentos vinculados no caixa, oferece escolha explícita entre **Excluir só a NF** ou **Excluir NF e Lançamento(s)**.
- **Filtro de Ano Futuro:** na aba *Notas Fiscais*, ao selecionar um ano posterior ao ano atual (`_selectedYear > ano atual`), o filtro mensal é ocultado automaticamente, mantendo apenas **Ano \<YYYY\>** e **A Receber**.

### 3. Importação em Lote de NFs (`PjInvoiceImportService`)
- Suporte a arquivos **XML** (NFS-e Padrão Nacional, ABRASF e NF-e `<nfeProc>`), pacotes **`.zip`**, **pasta de XMLs** (Desktop) e planilhas **`.csv`**.
- Detecção automática de duplicidades e **auto-matching inteligente multi-conta**: analisa todas as contas correntes, priorizando correspondência exata do número da NF na observação (`"NF: 1 // ..."`, sem confundir NF `1` com NF `12`), valor exato, janela de datas e tokens do cliente.
- Na tela de conferência, exibe **conta bancária**, **observação (`Obs:`)** e permite escolher individualmente ou em lote: *Vincular ao Caixa*, *Não gerar financeiro* ou *Gerar no Caixa*.

### 4. Automação de DAS, Pró-labore / INSS / IRRF e Rastreabilidade no Caixa
- **Categorias Configuráveis:** seletores dedicados na configuração PJ para **Faturamento (Receita NF)**, **DAS Simples Nacional**, **Pró-labore**, **INSS / IRRF** e **Distribuição de Lucros**.
- **Aba Dedicada "Lucros & Sócios" (`PjProfitDistributionRecord`):**
  - Permite registrar antecipações de lucros e lucros apurados por sócio, vinculando a uma saída existente no extrato (filtrada por `filterLinkableProfitCashTransactions` apenas para o mesmo **Sócio/Favorecido** e a **categoria de Distribuição de Lucros** configurada) ou gerando o lançamento pendente no caixa, **sem compor a folha (`FS12` / Fator R)** e sem incidir INSS.
  - Exibe **radar mensal do teto de R\$ 50.000,00 por sócio** (Lei nº 15.270/2025), **Lucro Operacional Estimado** no ano (`Faturamento + Rendimentos Financeiros − DAS Efetivo − Folha − Despesas Operacionais`, usando `isTransferTransaction` para excluir transferências/aplicações financeiras e evitando dupla contagem de DAS/Pró-labore/INSS/IRRF históricos), margem disponível após retiradas, referência de presunção de **32% (serviços − DAS)** com tooltip explicativo e consolidado anual por sócio pronto para conferência com o IRPF (Cód. 09).
- **Agendamento Automático e Valor Efetivo do DAS:**
  - Com `autoScheduleDasInCash = true`, emitir, editar, importar, copiar ou excluir NFs cria/atualiza in-place (sem duplicar) o lançamento previsto do DAS no **dia 20 do mês seguinte** na conta padrão PJ.
  - Ao marcar a guia como paga (`markPjDasAsPaid`), o lançamento agendado é atualizado in-place com o valor efetivamente pago e marcado como conciliado (`rec: true`).
  - Quando a guia está paga, os cards do painel/aba DAS e as exportações **PDF A4 / CSV** exibem o **valor efetivamente pago** (`PjSimplesMonthSummary.effectiveDasCents`), evitando divergência entre o valor estimado e o desembolsado.
- **Desdobramento Automático do Pró-labore (`upsertPjPayroll`):**
  - Ao registrar Pró-labore bruto na competência `YYYY-MM`, gera/atualiza automaticamente no caixa do mês seguinte (`addMonthsYM(monthYM, 1)`):
    1. **Dia 01:** **Pró-labore Líquido** (`Bruto − INSS − IRRF`) para o favorecido configurado (validando divergência de valor via `showPjProLaboreAmountMismatchDialog` quando o lançamento já existir com outro valor, inclusive conciliado);
    2. **Dia 20:** **INSS sobre Pró-labore (11%)** limitado ao teto previdenciário vigente (`R$ 8.475,55`, teto INSS `R$ 932,31`);
    3. **Dia 20:** **IRRF sobre Pró-labore** quando aplicável (isento até `R$ 5.000,00`; tabela progressiva + redutor Lei nº 15.270/2025 acima de `R$ 5.000,00`).
- **Favorecidos Padronizados Sem Competência no Nome:** os lançamentos automáticos usam favorecidos limpos (`Receita Federal — DAS Simples Nacional`, `Receita Federal — INSS Pró-labore`, `Receita Federal — IRRF Pró-labore`), mantendo a competência `YYYY-MM` exclusivamente na observação (`memo`) para não poluir o catálogo de favorecidos.
- **Rastreabilidade na Edição de Lançamentos:** ao editar um lançamento de receita, o usuário pode vinculá-lo a uma NF; ao editar um lançamento de **DAS**, **Pró-labore**, **INSS**, **IRRF** ou **Distribuição de Lucros**, o modal exibe um card informativo indicando a obrigação, competência e status vinculados no módulo **Empresa & Simples Nacional** (`linkedPjObligationForTx`).

### 5. Motor Determinístico (`SimplesNacionalEngine`), Regra 2027 (LC 214/2025 · CGSN 190/2026), Sync v2 e MCP
- Implementa todas as **6 faixas oficiais** dos Anexos III e V (LC 123/2006) até R$ 4.800.000,00, grade rápida de histórico inicial (`monthlyHistory`), verificação exata sem erro de ponto flutuante (`fs12 * 100 >= rbt12 * 28`) e vencimento oficial do DAS no **dia 20 do mês seguinte postergado para o próximo dia útil ANBIMA**.
- **Transição automática da janela de 12 meses (`RBT12` e `FS12`):**
  - **Até `2026-12`:** usa os 12 meses imediatamente anteriores (`[PA − 12 .. PA − 1]`).
  - **A partir de `2027-01` (LC nº 214/2025 + Resolução CGSN nº 190/2026):** recua a janela em 1 mês para os **12 meses antecedentes ao mês anterior ao período de apuração (`[PA − 13 .. PA − 2]`)**, deixando o mês imediatamente anterior de fora da apuração corrente (ex.: `jan/2027` usa `dez/2025 a nov/2026`; `dez/2026` só entra em `fev/2027`).
- **Início de atividade em 2027+:** empresas com `openingDate` cujo período de apuração esteja nos **2 primeiros meses de atividade** (`activeMonthsPrior == 0 || 1`) têm o **Fator R fixado em `28,00%`** (`qualifiesFatorR = true`) e proporcionalização ajustada para `activeMonthsPrior - 1` entre o 3º e o 13º mês.
- **Simulador preventivo do Fator R:** aponta automaticamente para a primeira competência futura impactada pelo mês atual (`PA + 1` até `2026-11`; `PA + 2` em `2026-12` e a partir de `2027-01`), somando sempre `[PA − 11 .. PA − 1] + PA`.
- Coleções sincronizadas ponta a ponta (`AES-256-GCM`) em `lib/services/sync_engine.dart` e `cloudflare/api/sync.js`: `meta/pjProfile`, `pjInvoices`, `pjPayrolls`, `pjDasRecords` e `pjProfitDistributions`.
- Paridade no Servidor MCP (`cloudflare/api/simples.js` e `cloudflare/api/mcp.js`): `openmoney_get_pj_simples_summary` (incluindo `usesLag2027Window` e o intervalo exato da janela), `openmoney_upsert_pj_invoice` e `openmoney_upsert_pj_payroll`.

---

## Consequências

- **Zero impacto em bases PF:** usuários pessoais mantêm o aplicativo e o JSON 100% inalterados.
- **Fluxo operacional completo na base PJ:** o caixa bancário permanece exato no extrato enquanto emissão/importação/cópia de NFs, cálculo do DAS, controle do Fator R, lançamentos de Pró-labore/INSS/IRRF e exportação PDF A4 / CSV funcionam de forma integrada e rastreável.
