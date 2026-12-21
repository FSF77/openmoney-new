# Guia do Usuário: Inteligência Tributária e IRPF

O módulo **Fiscal & IRPF** transforma os lançamentos e investimentos que você já registra no OpenMoney em apuração mensal de DARF, alertas para economizar imposto em tempo real e um Espelho Anual pronto para copiar e colar no programa da Receita Federal.

---

## 1. Como Acessar e Usar no Dia a Dia

### Passo 1 — Abrir o Módulo
- Na barra lateral em **PLANEJAMENTO**, clique em **Fiscal & IRPF** (ou pressione `⌘ + Option + 6` no macOS / `Ctrl + Alt + 6` no Windows).
- No topo da tela, escolha o **Ano-Calendário** (ex.: `2026`) e use os botões **CSV** ou **PDF** para exportar o espelho completo.

### Passo 2 — Acompanhar o Otimizador Fiscal (Aba *Visão & Otimizador*)
Logo na primeira aba você visualiza:
- **DARF Pendente no Mês:** quanto precisa ser pago até o último dia útil do mês seguinte.
- **Isenção de Ações BR (`R$ 20.000/mês`) e Cripto Nacional (`R$ 35.000/mês`):** barras de progresso mostrando quanto você já vendeu no mês e quanto resta de margem isenta.
- **Economia PGBL (`12%`):** calcula automaticamente o teto de 12% sobre suas receitas tributáveis do ano (Salário/Pró-labore), quanto você já aportou no seu PGBL e quanto pode economizar no IR aportando a diferença até 31/12.
- **Alertas Ativos:** sugestões de *Step-up* isento (realizar lucro dentro dos R\$ 20k para subir preço médio sem pagar IR), *Tax-Loss Harvesting* (vender posição no prejuízo para abater DARF devido no mesmo mês) e avisos de CDB/Tesouro/Fundos/Previdência que estão a menos de **30 dias** de cair para uma alíquota menor de IR. Clique em **Perguntar à IA** em qualquer card para simular cenários no chat.

### Passo 3 — Conferir e Pagar o DARF do Mês (Aba *DARF Mensal*)
- Selecione o mês (`Jan` a `Dez`) para ver o status (`ISENTO`, `PREJUÍZO`, `ACUMULADO < R$ 10`, `DARF A PAGAR` ou `PAGO`) e a data oficial de vencimento (último dia útil bancário do mês seguinte).
- Veja o detalhamento por cesta (**Operações Comuns 15%**, **Day Trade 20%**, **FIIs 20%**, **Cripto BR**, **Exterior Lei 14.754**) e todas as vendas do mês.
- Quando houver DARF a pagar, clique em **Pagar DARF 6015** (ou **4600**): o app registra a quitação e, se você marcar a opção, já cria o lançamento conciliado na sua conta corrente em *Impostos e Taxas*.

### Passo 4 — Preencher a Declaração (Aba *Espelho IRPF*)
- Use os filtros de ficha: **Bens: Bancos**, **Bens: Investimentos**, **Rend. Tributáveis**, **Rend. Isentos**, **Trib. Exclusiva** e **Pagamentos Dedutíveis**.
- Em **Bens e Direitos**, o OpenMoney calcula automaticamente os saldos em **31/12 do ano anterior** e **31/12 do ano-base** usando o **custo histórico de aquisição** (regra oficial da Receita Federal), já com Grupo/Código RFB e texto de discriminação completo.
- Clique no ícone **Copiar** ao lado de qualquer discriminação para colar diretamente no PGD IRPF, ou use **Dossiê PDF** / **CSV** no topo para enviar o pacote completo ao seu contador.

### Passo 5 — Ajustes Iniciais (Aba *Configuração Fiscal*)
- Informe eventuais **prejuízos acumulados** de anos anteriores (Swing Trade, Day Trade, FIIs ou Exterior) clicando em **Editar Perfil**.
- Revise a classificação IRPF das suas categorias (o app já pré-classifica automaticamente *Pró-labore/Salário*, *Distribuição de Lucros*, *Médicos/Plano de Saúde*, *Educação*, etc.).

---

## 2. Exemplos Práticos

- **Operações no mesmo dia (Day Trade):** ao registrar uma compra e uma venda da mesma ação na mesma data e corretora, o motor identifica automaticamente a parcela Day Trade (`20%`, cesta separada) e calcula o excedente como Swing Trade (`15%`). Caso queira forçar manualmente, marque **Day Trade** no modal de venda.
- **Ativos no Exterior (Lei 14.754/2023):** ativos em moeda estrangeira (exceto BDRs) entram automaticamente na ficha anual do Exterior (`15%` na DAA). Para cripto em corretora internacional, marque **Custódia no Exterior (Lei 14.754)** no cadastro do ativo.
- **DARF menor que R\$ 10,00:** o valor não é perdido nem cobrado na hora — ele é transportado automaticamente como acumulado para os meses seguintes até atingir R\$ 10,00.

---

## 3. Segurança, Privacidade e Perguntas Comuns

- **Privacidade Total:** Todos os cálculos fiscais rodam localmente no seu dispositivo. No Modo Online, seu perfil fiscal e registros de DARF são criptografados com `AES-256-GCM` antes de sair do aparelho.
- **Conferência Obrigatória:** O OpenMoney depende dos lançamentos cadastrados por você. Sempre confira os totais com os informes oficiais dos bancos/corretoras antes de transmitir sua declaração.
- **Assistente IA / MCP:** Você também pode perguntar ao Assistente IA ou a clientes MCP (Claude, ChatGPT) sobre seu DARF do mês, margem de isenção ou fichas do IRPF.

---

## 4. Detalhamento Técnico (Desenvolvedores)

- **Motores Dart (`lib/services/`):** `TaxDarfEngine`, `TaxOptimizerEngine` e `IrpfAnnualReportEngine`.
- **Estado & Persistência:** `lib/models/tax_models.dart`, `lib/store/money_store_tax.dart` (`Database.taxProfile` e `Database.taxDarfs` no schema `v: 7` com Sync v2 granular em `meta/taxProfile` e `taxDarfs`).
- **Paridade MCP (`cloudflare/api/`):** `cloudflare/api/tax.js` espelha os cálculos em JavaScript para as ferramentas `openmoney_get_tax_monthly_darf`, `openmoney_get_tax_optimization` e `openmoney_get_irpf_annual_report`.
- **Arquitetura:** Consulte o [ADR 045](../adr/045-tax-intelligence-and-irpf-engine.md) e o [Dicionário de Dados](../architecture/dicionario-de-dados.md).
