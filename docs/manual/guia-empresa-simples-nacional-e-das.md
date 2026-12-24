# Guia do Usuário: Controle de Empresa (PJ), Simples Nacional (DAS) e Fator R

Este guia explica como ativar e utilizar o **Modo Empresa — Simples Nacional (PJ)** em uma base dedicada do **OpenMoney** para controlar **faturamento bruto por competência (Notas Fiscais)**, **Pró-labore / Folha dos últimos 12 meses**, **Fator R (28%)**, **automação de DAS, INSS e IRRF no caixa** e o cálculo mensal do **DAS (Anexo III e Anexo V)** — **sem afetar suas bases de Pessoa Física**.

---

## 1. Passo a Passo de Configuração e Uso

### 1.1. Ativando o Modo Empresa exclusivamente na base da empresa
1. Abra a base de dados da sua empresa (local ou conta Cloud).
2. Acesse **Ajustes & Personalização** (`⌘/Ctrl + ,`) → seção **Geral & Inicialização**.
3. Ative a opção **Modo Empresa — Simples Nacional (Desta Base)**.
4. O módulo **Empresa & Simples (DAS)** aparecerá automaticamente na barra lateral esquerda (atalho `⌘/Ctrl + Option + 7` no Desktop) e no **Command Palette** (`⌘/Ctrl + K`).
5. Como a base é dedicada à empresa, o módulo exclusivo de Pessoa Física (**Fiscal & IRPF**) é **ocultado automaticamente** do menu lateral e dos atalhos enquanto o Modo Empresa estiver ativo.

> [!NOTE]
> Essa configuração é salva **apenas dentro da base atual**. Suas demais bases de Pessoa Física continuam 100% limpas, exibindo normalmente o módulo **Fiscal & IRPF** e sem menus empresariais nem alteração no arquivo `openmoney.json`.

### 1.2. Configurando os dados da empresa, categorias e recebimento padrão
1. No menu lateral, abra **Empresa & Simples (DAS)** e vá na aba **Configuração & Tabelas** → **Editar Dados PJ**.
2. Preencha os parâmetros desejados:
   - **Razão Social**, **CNPJ** e **Data de Abertura** (opcional, com máscara `DD/MM/AAAA` — use apenas se a empresa tiver menos de 12 meses);
   - **Anexo Padrão das Notas Fiscais** (`Anexo III`, `Anexo V com Fator R` ou `Anexo V sem Fator R`);
   - **Conta Bancária Padrão PJ (DAS / Pró-labore)**;
   - **Categorias dedicadas:** *Categoria de Faturamento (Receita NF)*, *Categoria do DAS Simples Nacional*, *Categoria do Pró-labore (Despesa)* e *Categoria do INSS / IRRF*;
   - **Favorecido Padrão do Pró-labore** e **Pró-labore Bruto Padrão Mensal (R$)**;
   - **Dia e Mês do Recebimento Padrão da NF (opcional):** informe, por exemplo, **Dia `25`** e **Mesmo mês da emissão** (ou **Mês posterior (+1 mês)** / **2 meses após**). Sempre que você incluir ou copiar uma NF, a **Previsão de Recebimento** já virá preenchida automaticamente com essa regra, podendo ser alterada manualmente a qualquer momento;
   - **Agendar DAS automaticamente no caixa (dia 20 do mês seguinte):** mantenha ativado para que o sistema crie e atualize o lançamento previsto do DAS no dia 20 seguinte automaticamente ao emitir, editar ou excluir NFs.
3. Se você já faturava antes de começar a usar o OpenMoney, abra **Pró-labore & Folha (12M)** → **Grade Histórico 12M** e preencha os totais fechados de faturamento bruto e pró-labore dos últimos 12 meses para alimentar o `RBT12` (`A`) e o `FS12` imediatamente.

### 1.3. Lançando Notas Fiscais manualmente e vinculando pagamentos
1. Acesse a aba **Notas Fiscais** e clique em **+ Nova Nota Fiscal**.
2. Os principais campos já vêm preparados para agilizar o preenchimento:
   - **Número da NF:** sugerido automaticamente com base na **maior numeração da competência mais recente** (`+ 1`), respeitando reinícios de série (ex.: se em `nov/26` sua numeração voltou para `1`, o sistema ignora numerações antigas de `out/26` e continua a partir da sequência atual);
   - **Data Emissão** e **Previsão de Recebimento:** aceitam digitação rápida com barra `/` automática (`DD/MM/AAAA`); a previsão é preenchida automaticamente conforme o parâmetro configurado (ex.: dia 25 do mesmo mês ou do mês seguinte);
   - **Enquadramento:** escolha entre `Anexo III`, `Anexo V com Fator R` ou `Anexo V sem Fator R`.
3. **Vincular a pagamento já existente no caixa (opcional):**
   - Se o lançamento do recebimento já estiver no extrato (ex.: lançamento recorrente ou importado), selecione-o diretamente no seletor **Vincular a pagamento já existente no caixa**.
   - A lista filtra automaticamente receitas **não vinculadas** a outras NFs, dentro da janela de **até 6 meses após a emissão** e correspondentes ao **Cliente / Tomador** informado, em ordem cronológica crescente.
   - Se preferir gerar um novo lançamento pendente no extrato, mantenha **Nenhum lançamento vinculado** e marque **Criar lançamento pendente "A Receber" no caixa**.
4. **Exclusão Segura:** ao clicar em excluir uma NF, o sistema sempre solicita confirmação. Se a NF possuir lançamento(s) vinculado(s) no caixa, você escolhe entre **Excluir só a NF** ou **Excluir NF e Lançamento(s)**.

### 1.4. Copiando uma NF para outros meses e filtrando anos futuros
1. Na aba **Notas Fiscais**, clique no ícone **Copiar NF para outro(s) mês(es)** no cartão da NF desejada.
2. Escolha o **Mês inicial**, por quantos meses deseja **Repetir** (`1` a `12`), confira o **Número Inicial da NF** (sugerido automaticamente pela última numeração do período), o **Dia de Emissão** e se deseja criar os lançamentos pendentes `"A Receber"`.
3. Confira a **Prévia das NFs a gerar** (com número, emissão e previsão de recebimento de cada mês) e confirme.
4. Ao trocar o filtro de ano no topo da tela para um **ano posterior ao atual** (ex.: `2027`), a aba **Notas Fiscais** exibe automaticamente os filtros **Ano \<YYYY\>** e **A Receber** (ocultando o filtro do mês atual).

### 1.5. Importando Notas Fiscais em Lote (XML / ZIP / Pasta / CSV)
1. Na aba **Notas Fiscais**, clique em **Importar NFs (XML/ZIP/CSV)**.
2. Selecione um arquivo `.xml` (NFS-e Padrão Nacional, ABRASF ou NF-e), um pacote `.zip`, uma planilha `.csv` (há botão para baixar o modelo) ou uma pasta inteira de XMLs no Desktop.
3. Na tela de conferência:
   - O sistema detecta duplicidades e realiza **conciliação automática em todas as contas correntes**, reconhecendo inclusive o padrão `"NF: X // ..."` na observação do lançamento (sem confundir NF `1` com NF `12`);
   - Para cada NF, exibe a conta sugerida, o favorecido e a observação (`Obs: ...`), permitindo escolher individualmente ou em lote entre **Vincular ao Caixa**, **Não gerar financeiro** ou **Gerar no Caixa**.

### 1.6. Pró-labore, INSS (11%), IRRF e visualização de vínculos no extrato
1. Na aba **Pró-labore & Folha (12M)**, clique em **Registrar Folha do Mês** (ou **Aplicar Padrão** em 1 clique).
2. Ao salvar o Pró-labore bruto de um mês (ex.: `dez/26`, `R$ 1.700,00`) com a geração no caixa ativada, o OpenMoney agenda automaticamente no mês seguinte:
   - **Dia 01 (`01/01/2027`):** **Pró-labore Líquido** (`R$ 1.513,00`) para o sócio/favorecido configurado;
   - **Dia 20 (`20/01/2027`):** **INSS 11%** (`R$ 187,00`, limitado ao teto do INSS) sob o favorecido `Receita Federal — INSS Pró-labore`;
   - **Dia 20 (`20/01/2027`):** **IRRF** sob o favorecido `Receita Federal — IRRF Pró-labore` quando o pró-labore bruto ultrapassar a faixa de isenção (`R$ 5.000,00`).
3. A competência (`YYYY-MM`) fica registrada na **Observação** do lançamento (sem poluir o nome do favorecido).
4. Ao abrir para editar qualquer lançamento de **DAS**, **Pró-labore**, **INSS** ou **IRRF** no extrato, um card informativo **Vinculado ao módulo Empresa & Simples Nacional** mostra exatamente a competência e o status vinculados.
5. Caso já exista um lançamento de Pró-labore vinculado no caixa com valor diferente do líquido calculado, o sistema pergunta se você prefere **Manter valor atual** ou **Atualizar lançamento** (inclusive se o lançamento já estiver conciliado).

### 1.7. Apuração do DAS, Quitação e Exportação PDF A4 / CSV
1. Na aba **Apuração DAS & Fator R**, acompanhe:
   - O **Resumo Executivo** e o card do DAS (que exibe o **valor efetivamente pago** assim que a guia é quitada, evitando divergência com o estimado);
   - A **Memória de Cálculo** aberta: `(Faturamento do Mês) × ((A × B) − C) / A`;
   - O **Simulador Preventivo do Fator R**, indicando quanto de Pró-labore lançar no mês atual para atingir `Fator R >= 28%` no próximo ciclo.
2. Clique em **Marcar DAS como Pago** para registrar a quitação real (que atualiza e concilia o lançamento agendado no caixa sem duplicar).
3. Use os botões **CSV** e **PDF** no cabeçalho para exportar o demonstrativo anual completo — nos meses já quitados, a coluna de **Valor DAS** exibe o **valor efetivamente pago**.

### 1.8. Controlando Distribuição e Antecipação de Lucros (`Lucros & Sócios`)
1. Abra a aba **Lucros & Sócios** para registrar retiradas de **Antecipação de Lucros** ou **Lucro Apurado** por sócio.
2. Ao clicar em **+ Nova Distribuição / Antecipação**, informe o **Sócio Beneficiário**, **Data do Pagamento**, **Competência** e **Valor**, podendo **vincular a uma saída já existente** no extrato (filtrada automaticamente para exibir apenas lançamentos do mesmo **Sócio/Favorecido** e da **categoria de Distribuição de Lucros** configurada) ou **criar o lançamento pendente** na conta PJ (com card de vínculo visível ao editar o lançamento).
3. Acompanhe nos cartões do topo:
   - O **radar do teto de R\$ 50.000,00/mês por sócio** (Lei nº 15.270/2025), com alerta automático se o valor pago no mês ultrapassar esse patamar;
   - O **Lucro Operacional Estimado** no ano (`Faturamento + Rendimentos Financeiros − DAS − Folha − Despesas Operacionais`, excluindo transferências e aplicações financeiras) e a margem disponível após as retiradas;
   - A **Referência de Presunção de 32%** (com tooltip explicativo no próprio card, útil para empresas de serviços sem balancete mensal) e o **Consolidado Anual por Sócio** pronto para conferência no IRPF (Rendimentos Isentos — Cód. 09).

---

## 2. Exemplos Práticos do Dia a Dia

- **Recebimento padrão no dia 25 do mesmo mês (ou mês posterior):** Configure `Dia Recebimento NF = 25` e `Mesmo mês da emissão` em *Configuração & Tabelas*. Ao lançar uma NF com emissão `05/01/2027`, a previsão já vem preenchida como `25/01/2027`. Se mudar a emissão para `05/02/2027`, a previsão atualiza para `25/02/2027`.
- **Mudança de série / reinício de numeração da NF:** Se você emitiu até a NF `142` em `out/26` e, por mudança de sistema/prefeitura em `nov/26`, a numeração voltou para `1`, `2`, `3`, ao criar ou copiar uma NF para `dez/26` o OpenMoney olha para `nov/26` e sugere corretamente o número **`4`** (em vez de `143`).
- **NF emitida em Novembro e recebida em Dezembro:** Emita a NF em `28/11` (`Competência 2026-11`) com previsão para `15/12`. O faturamento compõe o **DAS de Novembro** (com vencimento em dezembro), enquanto o saldo bancário em Novembro não é inflado antes da entrada do dinheiro.
- **Uso misto de Anexo III e Anexo V no mesmo mês:** Escolha `Anexo III` ou `Anexo V com Fator R` / `Anexo V sem Fator R` por NF; o OpenMoney aplica o `RBT12` global e soma o DAS devido de cada grupo.
- **Consultando e lançando via Assistente IA ou MCP:** Com a conta conectada ao OpenMoney Cloud, você pode perguntar ao assistente:
  - *"Qual o valor do meu DAS deste mês e como está meu Fator R?"*
  - *"Registre a NF 142 emitida hoje para a Empresa X no valor de R$ 18.500,00 no Anexo V com Fator R."*
  - *"Registre meu pró-labore bruto de R$ 6.200,00 na competência 2026-12."*

---

## 3. Isolamento PF vs. PJ e Dúvidas Comuns

- **Uso simultâneo no Desktop com Abas ([ADR 044](../adr/044-desktop-workspace-tabs.md)):** Você pode manter sua base **Pessoa Física** aberta na Aba 1 (com *Fiscal & IRPF* visível e zero menus PJ) e a base **Empresa** aberta na Aba 2 (com *Empresa & Simples* ativo e *Fiscal & IRPF* oculto).
- **Por que o vencimento do DAS às vezes cai após o dia 20?** Pela regra da Receita Federal (Resolução CGSN nº 140/2018), quando o dia 20 do mês seguinte cai em sábado, domingo ou feriado nacional, o vencimento do DAS é **postergado para o próximo dia útil bancário**.

---

## 4. Detalhamento Técnico (Desenvolvedores e Contadores)

- **Fórmula Oficial (LC 123/2006):**
  $$\text{Alíquota Efetiva} = \frac{(\text{RBT12} \times B) - C}{\text{RBT12}}$$
  com as 6 faixas vigentes do **Anexo III** (6,00% a 33,00%; incluindo Faixa 2 `11,20% / R$ 9.360,00` e Faixa 3 `13,50% / R$ 17.640,00`) e **Anexo V** (15,50% a 30,50%).
- **Limiar do Fator R:** Verificado em aritmética inteira de centavos (`FS12 * 100 >= RBT12 * 28`), eliminando imprecisões de ponto flutuante.
- **Janela de 12 Meses (`RBT12` e `FS12`) — Regra 2027 (LC nº 214/2025 · Resolução CGSN nº 190/2026):**
  - **Até `dez/2026`:** considera os 12 meses imediatamente anteriores (`[PA − 12 .. PA − 1]`).
  - **A partir de `jan/2027`:** considera os **12 meses antecedentes ao mês anterior ao PA (`[PA − 13 .. PA − 2]`)**, deixando o mês imediatamente anterior fora da apuração corrente (ex.: `jan/2027` usa `dez/2025 a nov/2026`, e `dez/2026` só entra em `fev/2027`).
  - **Simulador preventivo:** a partir de `dez/2026`, o Pró-labore lançado no mês atual impacta o Fator R **2 meses à frente** (`PA + 2`).
  - **Início de atividade em 2027+:** nos 2 primeiros meses de atividade da empresa, o Fator R é fixado automaticamente em **`28,00%`**.
- **Tributos sobre Pró-labore:**
  - **INSS (11%):** calculado como `11%` do pró-labore bruto, limitado ao teto previdenciário (`R$ 8.475,55`, teto de contribuição `R$ 932,31`);
  - **IRRF:** isento até `R$ 5.000,00` brutos; acima desse valor, aplica tabela progressiva após dedução do INSS (ou desconto simplificado) e redutor gradual da Lei nº 15.270/2025 até `R$ 7.350,00`.
- **Schema `v: 7` e Sync v2:** Estruturas `pjProfile` (`meta/pjProfile`), `pjInvoices`, `pjPayrolls`, `pjDasRecords` e `pjProfitDistributions` descritas no [Dicionário de Dados](../architecture/dicionario-de-dados.md) e no [ADR 046](../adr/046-pj-simples-nacional-gross-billing-and-fator-r.md).
- **Paridade MCP:** Implementada em `cloudflare/api/simples.js` com ferramentas `openmoney_get_pj_simples_summary`, `openmoney_upsert_pj_invoice` e `openmoney_upsert_pj_payroll`.
