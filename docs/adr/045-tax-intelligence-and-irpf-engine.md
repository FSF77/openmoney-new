# ADR 045: Motor de Inteligência Tributária, Apuração de DARF e Espelho Anual do IRPF

- **Status:** Aceito e Implementado
- **Data:** 20/12/2026
- **Módulos Relacionados:** [lib/models/tax_models.dart](../../lib/models/tax_models.dart), [lib/services/tax_darf_engine.dart](../../lib/services/tax_darf_engine.dart), [lib/services/tax_optimizer_engine.dart](../../lib/services/tax_optimizer_engine.dart), [lib/services/irpf_annual_report_engine.dart](../../lib/services/irpf_annual_report_engine.dart), [lib/store/money_store_tax.dart](../../lib/store/money_store_tax.dart), [lib/ui/views/tax_irpf_view.dart](../../lib/ui/views/tax_irpf_view.dart), [cloudflare/api/tax.js](../../cloudflare/api/tax.js)

---

## Contexto

O OpenMoney já mantinha com precisão contábil o histórico completo de contas bancárias, categorias de despesas/receitas, operações de investimentos (preço médio exato, lotes FIFO, proventos, PGBL/VGBL, Fundos CVM, Tesouro Direto e Cripto) e calendário ANBIMA. Contudo, faltava consolidar esses dados sob a ótica tributária brasileira para responder às perguntas mensais e anuais do investidor/contribuinte: quanto devo de DARF neste mês, quanto ainda tenho de isenção, quanto posso economizar com PGBL e o que declarar em cada ficha do IRPF.

## Decisão

Implementar um **Motor de Inteligência Tributária & IRPF** 100% determinístico e offline no cliente Flutter (com paridade integral no Servidor MCP em `cloudflare/api/tax.js`), composto por:

1. **Extensão retrocompatível do schema `v: 7` (`openmoney.json` e Sync v2):**
   - `Database.taxProfile` (`TaxProfile`, sincronizado em `meta/taxProfile`): saldos iniciais de prejuízos acumulados por cesta, nome do contribuinte, override opcional de renda bruta tributável, alíquota marginal (padrão `27,5%`) e escopo (`'PF'` padrão ou `'ALL'`).
   - `Database.taxDarfs` (`List<TaxDarfRecord>`, sincronizado na coleção granular `taxDarfs`): registro de DARFs pagos (`6015` e `4600`) com vínculo opcional a lançamento de despesa (`linkedTxId`).
   - `CategoryItem.irpfTag` (com inferência automática para categorias padrão de Salário/Pró-labore, Distribuição de Lucros, Saúde, Educação, Pensão Alimentícia e INSS).
   - `Account.isForeignCustody` e `InvestAsset.isForeignCustody` (com inferência automática para ativos em moeda estrangeira, exceto BDRs) + `InvestOperation.isDayTrade` e `InvestOperation.irrfCents`.

2. **Apuração Mensal de DARF (`TaxDarfEngine`):**
   - Replay cronológico completo desde a primeira operação mantendo o mesmo custo médio exato de `InvestmentEngine`.
   - Detecção automática de Day Trade para compras e vendas do mesmo ativo/conta no mesmo pregão (`20%` em cesta isolada).
   - Separação estrita das cestas oficiais RFB: Operações Comuns (`15%`, isenção `<= R$ 20.000/mês` em Ações BR sem consumir prejuízo acumulado), Day Trade (`20%`), FIIs/FIAGROs (`20%`), Cripto Nacional (`DARF 4600`, isenção `<= R$ 35.000/mês`, GCAP progressivo acima) e Exterior (`Lei 14.754/2023`, apuração anual a `15%`).
   - Regra de acúmulo para DARF `< R$ 10,00` e cálculo automático do vencimento no último dia útil ANBIMA do mês seguinte.

3. **Otimizador Fiscal Ativo (`TaxOptimizerEngine`):**
   - Radar mensal de isenção restante (`R$ 20k` Ações BR / `R$ 35k` Cripto), sugestões de *Step-up* isento de preço médio e *Tax-Loss Harvesting*, calculadora do teto dedutível de `12%` em PGBL e radar de queda de alíquota regressiva (`<= 30 dias`) em Renda Fixa, Fundos e Previdência.

4. **Espelho Anual do IRPF & Dossiê PDF A4 (`IrpfAnnualReportEngine`):**
   - Posições de Bens e Direitos em `31/12/(Ano-1)` e `31/12/Ano` pelo **custo histórico de aquisição** (nunca valor de mercado), com Grupo/Código RFB e discriminação pronta para copiar em 1 clique, além de Rendimentos Tributáveis, Isentos, Tributação Exclusiva e Pagamentos Efetuados.
   - Exportação em **PDF A4 vetorial** (`PdfReportGenerator.exportIrpfAnnualDossierPdf`) e **CSV** (`exportIrpfAnnualCsv`).

## Consequências

- **Zero custo de servidor / privacidade:** Todo cálculo ocorre localmente no dispositivo e, no Modo Online, os dados permanecem criptografados ponta a ponta (`AES-256-GCM`).
- **Paridade MCP garantida:** Três novas ferramentas somente-leitura (`openmoney_get_tax_monthly_darf`, `openmoney_get_tax_optimization`, `openmoney_get_irpf_annual_report`) expõem o mesmo motor ao Assistente IA e clientes MCP externos.
- **Escopo PF por padrão:** Contas PJ (`account.business` preenchido) são filtradas por padrão para não contaminar o IRPF da pessoa física, podendo ser incluídas pelo seletor da tela.
