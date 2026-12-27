# OpenMoney

<p align="center">
  <strong>Aplicativo financeiro moderno, nativo e open source para macOS, Windows e Web.</strong>
</p>

<p align="center">
  <img src="logo/openmoney_app_icon.png" alt="OpenMoney Icon" width="128" height="128" />
</p>

---

<!-- LATEST_DOWNLOADS_START -->
## 📥 Downloads da Versão Oficial

| Plataforma | Versão | Pacote / Instalador | Tamanho | Data |
| :--- | :--- | :--- | :--- | :--- |
| 🍏 **macOS** | **v2026.12.27** (Build 235) | [⬇️ Baixar OpenMoney-macOS-2026.12.27.zip](https://github.com/FSF77/openmoney-new/raw/main/downloads/macos/OpenMoney-macOS-2026.12.27.zip) | ~13 MB | 27/12/2026 |
| 🪟 **Windows** | **v2026.12.27** (Build 234) | [⬇️ Baixar OpenMoney-Windows-2026.12.27.zip](https://github.com/FSF77/openmoney-new/raw/main/downloads/windows/OpenMoney-Windows-2026.12.27.zip) | ~15 MB | 27/12/2026 |
| 🌐 **Web** | **v2026.12.27** | [🚀 Acessar App Web (openmoney.app.br)](https://openmoney.app.br) | — | 27/12/2026 |

### ⚡ Instalação Rápida via Terminal / PowerShell

- **macOS** (Terminal):
  ```bash
  curl -fsSL https://raw.githubusercontent.com/FSF77/openmoney-new/main/install.sh | bash
  ```

- **Windows** (PowerShell):
  ```powershell
  irm https://raw.githubusercontent.com/FSF77/openmoney-new/main/install.ps1 | iex
  ```

- **Windows** (Prompt / CMD):
  ```cmd
  curl -fsSL https://raw.githubusercontent.com/FSF77/openmoney-new/main/install.bat -o install.bat && install.bat
  ```

---
<!-- LATEST_DOWNLOADS_END -->

## 🌟 Visão Geral

O **OpenMoney** combina o poder de controle financeiro e o rigor contábil do clássico Microsoft Money 99 com uma arquitetura multiplataforma moderna em **Flutter / Dart** e backend serverless **Cloudflare (Pages Functions, D1 e Durable Objects)**. Seus dados pertencem exclusivamente a você: a base de dados é armazenada em um arquivo `openmoney.json` limpo e legível, sem dependência obrigatória de servidores proprietários, cadastros externos ou telemetria.

### ✨ Principais Características

- **💎 Design System Liquid Glass & Flat Clean**: Interface moderna com efeito de vidro fosco translúcido (*glassmorphism*), iluminação ambiente, temas Claro/Escuro, **6 paletas de cor de destaque**, modo **Lista Diária** ou **Datagrid Contínua** e cartões flutuantes para saldos e métricas.
- **⚡ Multiplataforma Nativo em Código Único (Flutter / Dart)**: Base única compilada nativamente para **macOS (`arm64`/`x64`)**, **Windows (`x64`)** e **Web PWA (`openmoney.app.br`)** (com interface responsiva para iOS/iPadOS e Android via navegador/PWA; sem apps mobile nativos no momento), iniciando instantaneamente com mínimo uso de memória.
- **🔄 Modo Híbrido & Sync v2 em Tempo Real**: Alterne com 1 clique entre o **Modo Local** (arquivo `openmoney.json` no disco ou iCloud Drive) e o **Modo Online** (OpenMoney Cloud via Cloudflare Pages Functions, D1 e Durable Objects/WebSockets com sincronização granular por registro, criptografia `AES-256-GCM`, resolução automática e suporte a múltiplas contas salvas).
- **🛡️ Soberania dos Dados & Backups Locais**: Mesmo no Modo Online, o app gera backups de segurança automáticos em `.zip` diretamente no disco rígido (até 4 snapshots diários com retenção mínima de 7+ dias), além de manter backups diários automáticos na nuvem e travas invioláveis de *Anti-Wipe* em 3 camadas.
- **☁️ Sincronização Livre via Nuvem**: Escolha armazenar sua base local no **iCloud Drive**, **Dropbox**, **Google Drive**, **OneDrive** ou sincronizar em tempo real pelo OpenMoney Cloud.
- **🔔 Central de Contas a Pagar & Receber**: Monitoramento ativo de lançamentos pendentes de conciliação com lembretes automáticos por janela temporal de vencimento (padrão 3 dias), badges no Dock/ícone e notificações nativas do sistema.
- **📄 Impressão e Exportação em PDF A4 de Alta Fidelidade**: Emissão de Faturas de Cartão de Crédito e Extratos Mensais de Contas com layout otimizado, sem truncamento de textos, ícone de conciliação antes da data, notas em segunda linha, saldo acumulado por quebra de dia e valores em linha única.
- **📲 OpenMoney Coletor Mobile *(Legado / Uso Residual)***: Web App progressivo offline para captura rápida de recibos por câmera (OCR local em WebAssembly) e exportação em lote (`openmoney_inbox.json`), mantido no repositório para retrocompatibilidade — o fluxo principal em dispositivos móveis hoje é feito diretamente pelo **Web PWA (`openmoney.app.br`)**.
- **🧾 Importação Inteligente de Comprovantes via OCR & IA Multimodal (macOS & Windows)**: Varredura de pastas de recibos, faturas e cupons fiscais (PDF e imagens). Utiliza OCR nativo (Apple Vision no macOS / Windows.Media.Ocr no Windows) e Inteligência Artificial multimodal (Google Gemini Flash com modelo BYOK) com tela de conferência em Split View e arquivamento automático para subpasta `processados/`.
- **📊 Controle Financeiro Rigoroso**: Saldo Real vs. Previsto, conciliação de lançamentos, gestão de faturas de cartão de crédito com pagamento parcial/adiantamento, lançamentos recorrentes, parcelamentos inteligentes, limites de gastos e relatórios analíticos detalhados.
- **📈 Carteira de Investimentos Completa (Ações, FIIs, ETFs, BDRs, Renda Fixa, Tesouro Direto, Fundos CVM, Previdência PGBL/VGBL e Cripto)**: Controle multi-corretora com Preço Médio de compra e venda, lucro realizado, **busca e seleção assistida de ativos em todas as classes** (catálogo oficial CVM FIF com 25 mil+ fundos, títulos vigentes do Tesouro Direto com vencimento exato, busca por nome/ticker na B3/Exterior, CoinGecko e modelos rápidos de Renda Fixa), proventos B3/Fundamentus com provisionamento mensal até Dezembro do ano seguinte, planos de aportes mensais, IOF/IR regressivo automático (incluindo *Come-cotas* e tabela PGBL/VGBL), cotações/indicadores online (Yahoo, BCB CDI/Selic/IPCA, Binance/Coinbase/Mercado Bitcoin e CVM), importação de planilhas B3 (`.xlsx`/`.csv`), saldo atualizado (`Caixa Livre + Carteira`) no Dashboard e exportação PDF A4/CSV.
- **🏢 Modo Empresa — Simples Nacional (Opcional e Isolado por Base — ADR 046)**: Para bases dedicadas a empresas no **Simples Nacional**, permite ativar exclusivamente naquela base (ocultando *Fiscal & IRPF* apenas nessa base) o controle de **Faturamento Bruto por Competência (Notas Fiscais)** desacoplado do caixa, **importação em lote (XML, ZIP, pasta e CSV)** com conciliação multi-conta, **cópia de NFs para múltiplos meses**, **previsão padrão de recebimento** e numeração sequencial inteligente por competência, **Pró-labore / Folha 12M (`FS12`)**, **Fator R (`>= 28%`)**, cálculo automático do **DAS** nas 6 faixas dos **Anexos III e V** (`((A × B) − C) / A`), agendamento automático de **DAS (dia 20), Pró-labore líquido (dia 01), INSS 11% e IRRF (dia 20)** no caixa com rastreabilidade nos lançamentos, simulador preventivo de Pró-labore, exportação PDF A4/CSV (refletindo o valor pago do DAS) e paridade no Servidor MCP — sem qualquer impacto em bases Pessoa Física.

---

## 📐 Regras de Negócio e Governança Financeira

Esta seção consolida as regras fundamentais que regem o cálculo, a integridade e a operação do OpenMoney:

### 1. Contas e Integridade Histórica
- **Impossibilidade de Exclusão de Contas com Lançamentos**: Para proteger a rastreabilidade patrimonial e os relatórios fiscais/contábeis, o OpenMoney **não permite a exclusão física** de contas que possuam lançamentos vinculados. Caso o usuário tente excluir uma conta com movimentações, o sistema bloqueia a operação, informa o total de lançamentos e sugere a desativação da conta com 1 clique.
- **Desativação (Arquivamento) de Contas**: Contas inativas mantêm todo o seu histórico intacto em relatórios, fluxos de caixa e evolução patrimonial, mas deixam de aceitar novos lançamentos ou transferências. Podem ser reativadas a qualquer momento.
- **Exclusão de Contas Sem Uso**: Somente contas com **0 lançamentos** podem ser excluídas definitivamente, mediante confirmação expressa do usuário.

### 2. Cartão de Crédito e Faturas
- **Ciclo de Fechamento e Vencimento**: Cada cartão de crédito possui configuração do dia de fechamento (`closeDay`), dia de vencimento (`dueDay`) e conta de débito padrão (`pay`).
- **Identificação da Fatura pelo Vencimento (Padrão de Mercado)**:
  - Faturas de cartão de crédito são nomeadas e identificadas pela competência da sua **data de vencimento** (`dueDay`).
  - *Exemplo*: Um cartão com fechamento no dia 23 e vencimento no dia 03 do mês seguinte tem as compras realizadas de 24/09 a 23/10 vinculadas à **Fatura de Novembro** (vencimento em 03/11). Compras a partir de 24/10 integram a **Fatura de Dezembro** (vencimento em 03/12).
- **Navegação no Seletor de Mês e Tela de Lançamentos**:
  - No seletor de mês superior da tela de lançamentos de uma conta de cartão de crédito, ao selecionar **Novembro**, o sistema exibe os lançamentos da **Fatura de Novembro** (vencimento em Novembro), independentemente de terem ocorrido no final de setembro ou em outubro.
  - O cabeçalho exibe o detalhamento completo do ciclo: `Fatura Novembro de 2026 · Fecha dia 23 (23/10/2026) · Vence dia 3 (03/11/2026) · Débito em ...`.
  - **Direcionamento Automático para Fatura Fechada em Aberto (`defaultInvoiceForAccount`)**: Ao alternar para uma conta de cartão de crédito ou visualizar o card de faturas no Dashboard, caso a fatura anterior tenha fechado recentemente e ainda esteja dentro da janela de pagamento (`closeDate <= hoje <= dueDate`) com saldo a pagar, o app direciona diretamente para essa fatura pendente antes de avançar para o próximo ciclo.
- **Saldo Previsto por Competência de Vencimento**:
  - O **saldo previsto** de contas do tipo cartão de crédito (exibido na barra lateral e nos resumos da conta) considera rigorosamente a data de vencimento da fatura.
  - Ao selecionar Novembro, o valor previsto totaliza as compras da fatura que vence em Novembro, garantindo que compras já pertencentes à fatura seguinte (Dezembro) não antecipem ou onerem indevidamente a previsão financeira de Novembro.
  - **Prevenção de Rolagem Prematura**: Faturas anteriores fechadas que ainda estejam dentro do prazo de vencimento (`hoje <= dueDate`) têm seu pagamento automático programado considerado no cálculo de previsão dos períodos seguintes, evitando que o saldo da fatura fechada seja somado ao próximo ciclo. O saldo devedor só rola para o período seguinte caso ultrapasse o vencimento (`hoje > dueDate`) sem quitação.
- **Conciliação e Visualização Isolada por Fatura (`Conciliado (Fatura)` e Sobreposição)**:
  - No extrato do cartão, os saldos **`Conciliado (Fatura)`** e **`Previsto (Fatura)`** isolam os lançamentos por competência (`ik`), evitando que compras já conciliadas da próxima fatura (ex.: **jan/27**) somem no saldo da fatura fechada em aberto (ex.: **dez/26**).
  - Durante a janela de sobreposição (fatura fechada aguardando pagamento até o vencimento + próximo ciclo aberto), o cabeçalho exibe selos de status (**`FECHADA`**, **`ABERTA`**, **`VENCIDA`**, **`LIQUIDADA`**) com atalho em 1 clique entre as duas faturas, e a barra lateral exibe o saldo da fatura fechada acompanhado de **`Próx: ...`** com o valor já **conciliado** da fatura seguinte.
- **Seleção Manual de Fatura (Override)**: Embora o sistema calcule a fatura padrão com base no ciclo de fechamento/vencimento, o usuário pode **escolher manualmente outra fatura** para qualquer lançamento (ex.: postergar ou antecipar uma compra de fechamento tardio). Essa opção está disponível em todas as plataformas (Desktop, Web e Mobile), na barra rápida de inserção e no modal de edição do lançamento.
- **Pagamento Parcial e Adiantamento de Fatura**:
  - O usuário pode registrar pagamentos totais ou parciais em qualquer data antes ou depois do vencimento (ex.: fatura de R$ 1.000 em Novembro com vencimento em 03/11; pagamento de R$ 500 no dia 15/10).
  - **Abatimento Automático no Vencimento**: A rotina automática de conciliação de faturas (`syncCards`) monitora todos os pagamentos parciais e despesas vinculadas à chave da fatura (`ik`). No vencimento, o sistema gera o agendamento de cobrança cobrando **apenas o saldo remanescente**.
  - **Fatura Liquidada**: Se os pagamentos cobrirem 100% da fatura (saldo restante $\le 0$), a cobrança automática no vencimento é cancelada e a fatura recebe o status **LIQUIDADA**.
- **Migração Automática e Transparente da Base (v7)**:
  - Bases legadas criadas em versões anteriores com chave de fatura baseada no mês de fechamento são automaticamente migradas para a competência de vencimento na abertura do app (`db.v = 7`), mantendo histórico, tags, memos e vínculos de pagamentos intactos.
- **Exportação e Importação CSV**:
  - A coluna **Fatura** exporta a competência oficial de vencimento no formato amigável `MM/AAAA` (ex.: `11/2026`) e reconhece esse formato durante a importação.

### 3. Edição, Cópia e Migração de Lançamentos entre Contas
- **Copiar Lançamento como Novo**:
  - **Ícone e Acesso**: Botão dedicado de cópia posicionado ao lado dos botões de Editar e Excluir em cada linha de lançamento no Desktop/Web, nas ações de deslizar a linha e no menu de contexto no Mobile.
  - **Dados Pré-preenchidos**: Traz preenchidos automaticamente a descrição (com remoção inteligente de sufixos de parcelas anteriores `(x/y)`), a categoria ou transferência correspondente, a nota/observação e o valor original.
  - **Data Atual Automática**: O campo de data é inicializado por padrão com a **data atual (hoje)**, permitindo alteração rápida via seletor de data caso desejado.
  - **Flexibilidade Total de Conta e Fatura**: Permite selecionar qualquer conta ativa do sistema. Ao selecionar uma conta de cartão de crédito, o sistema calcula e associa automaticamente a fatura correspondente ao período da data selecionada.
  - **Definição de Repetição (Novo Lançamento Completo)**: Permite escolher livremente se a nova movimentação será um lançamento **Único**, **Recorrente** (com periodicidade diária, semanal, mensal ou anual, com ou sem data de término) ou **Parcelado** (de 2x a 120x).
  - **Integridade do Registro Original**: Executa `store.addTransaction(...)`, gerando identificadores e séries 100% novas, sem alterar em nada o lançamento de origem.
  - **Regra de Exceção para Faturas Automáticas**: Lançamentos automáticos gerados pelo sistema para fechamento/pagamento de faturas de cartão (`tx.auto == true`) não exibem a opção de copiar.
- **Mover Lançamento de Conta**: Na tela de edição de lançamentos (`TransactionModal`), é possível alterar a conta do lançamento.
- **Adequação Automática de Cartão de Crédito**:
  - Ao mover uma compra para um cartão de crédito, o sistema calcula e associa a chave da fatura correspondente (`ik`), permitindo ajuste manual.
  - Ao mover de um cartão para uma conta corrente ou dinheiro, a associação de fatura é removida (`ik = nil`).
- **Séries Recorrentes e Parceladas**: Caso o lançamento faça parte de um parcelamento ou recorrência e a edição seja aplicada para lançamentos futuros (`forward`), todas as parcelas futuras não conciliadas são transferidas para a nova conta de destino.
- **Transferências**: Ao mover uma perna de uma transferência para outra conta, a contraparte par da transferência tem sua referência (`peer`) e sua descrição atualizadas de forma atômica e consistente.

### 4. Confirmações de Exclusão (Prevenção de Perda Acidental)
- **Lançamentos Avulsos**: Ao clicar na lixeira (Desktop/Web) ou deslizar/tocar para excluir (Mobile), o sistema exige confirmação com os dados do lançamento (beneficiário, valor e data).
- **Lançamentos em Série (Parcelados / Recorrentes)**: Abre o diálogo de escopo para escolha entre excluir apenas o lançamento selecionado ou todos os futuros da série (lançamentos já conciliados nunca são excluídos).
- **Exclusão de Lançamentos em Lote (Por Período e/ou Conta)**:
  - Rotina acessível diretamente na barra lateral em **Módulos › Excluir Lançamentos** (e na seleção múltipla em **Lançamentos Gerais**).
  - **Escopo Flexível de Contas**: Permite executar a limpeza em uma conta individual ou em todas as contas da base de dados simultaneamente.
  - **Escopo Flexível de Período**: Suporta remoção de "Todo o Histórico" ou de um "Período Específico" delimitado por Data Inicial e Data Final (com botões de atalho: Ano Atual, Ano Anterior, Mês Atual, Últimos 12M e Até Hoje).
  - **Preservação Estrita de Contas e Categorias**: Contas cadastradas, seus tipos, saldos iniciais de abertura (`opening`), categorias, subcategorias, regras de recorrência e limites de gastos planejados são **100% preservados**. Apenas as movimentações de lançamentos selecionadas são excluídas.
  - **Tratamento de Transferências Vinculadas**: Opção configurável para excluir automaticamente a contrapartida de transferências em outras contas (evitando lançamentos órfãos) ou desvincular a contrapartida mantendo-a avulsa.
  - **Aviso Obrigatório de Risco e Confirmação**: Apresenta painel visual de alerta de ação definitiva, com resumo estatístico ao vivo (*live preview* de quantidade de lançamentos, receitas, despesas, saldo líquido e contas impactadas). Exige confirmação explícita antes de liberar o botão de exclusão.
  - **Geração Compulsória de Arquivo de Backup**: Antes de efetivar qualquer remoção, o sistema gera automaticamente um backup de segurança em `.zip` (via `BackupManager` / seletor nativo de arquivos `NativeFilePicker`). Caso o usuário cancele o salvamento quando solicitado, **a exclusão é abortada imediatamente**.
  - **Recálculo Atômico dos Módulos**: Após a exclusão, as faturas de cartão de crédito (`syncCards`), índices em memória ($O(1)$) e relatórios são recalculados instantaneamente.
- **Categorias Sem Uso**: Categorias sem lançamentos vinculados exigem confirmação explícita antes de serem removidas.
- **Categorias Em Uso**: Categorias que possuam lançamentos vinculados não podem ser excluídas diretamente; o sistema exige a indicação de uma categoria de substituição para reclassificar os registros.

### 5. Hierarquia de Planejamento e Responsividade
- **Ordem Unificada do Módulo Planejamento**: Em todas as plataformas (Desktop, Web e Mobile), a barra lateral e navegação organizam os módulos em:
  1. **Lançamentos** (Consolidado)
  2. **Agenda Financeira**
  3. **Contas a Pagar & Receber**
  4. **Compras Parceladas**
  5. **Fluxo de Caixa**
  6. **Relatórios**
  7. **Gráficos**
  8. **Previsões**
  9. **Limite de Gastos**
  10. **Pesquisa Global**
- **Atalhos de Teclado no Desktop**: Acesso rápido via `Cmd/Ctrl + Option + 1` (Fluxo de Caixa), `2` (Relatórios), `3` (Limite de Gastos), `4` (Categorias), `5` (Contas a Pagar e Receber) e `Cmd/Ctrl + Shift + F` (Pesquisa Global).
- **Escala Visual Responsiva**: Telas com grandes matrizes de dados (como Fluxo de Caixa e Limite de Gastos Anual) são calibradas para exibição nítida a 100% em resoluções Full HD (1920x1080) e, em telas ou janelas menores, adaptam sua escala visual proporcionalmente para exibir todos os 12 meses sem cortes horizontais.

### 6. Relatórios vs. Fluxo de Caixa (Tratamento de Transferências e Categorias)
- **Filtro Estrito nos Relatórios Mensais/Anuais de Receitas/Despesas**:
  - Transferências entre contas (`xfer != null` ou `peer != null`) e lançamentos de categorias com a opção "Considerar nos Relatórios" desmarcada (incluindo categorias padrão de transferência como `"Transferencias (C)"` e `"Transferencias (D)"`) **não aparecem nem são somados** nos totais de receitas e despesas da tela de Relatórios (`ReportsView`).
  - Cada categoria possui no seu cadastro/edição a opção configurável **"Considerar nos relatórios"** (`includeInReports`). Categorias fora dos relatórios recebem o badge visual `"OCULTA DE RELATÓRIOS"`.
  - **Filtro de Contas e Negócios nos Relatórios**: A tela de Relatórios conta com o mesmo seletor de contas, permitindo escolher "Todas as Contas" (padrão), selecionar múltiplas contas por checkbox ou filtrar por Negócio (ex.: **PF** ou **PJ**), mantendo a integridade na impressão e exportação em PDF.
  - **Filtro de Status de Conciliação (Auditoria vs. Previsão)**: Alternância entre "Todos os Lançamentos", "Apenas Conciliados" (para auditoria estrita de contas efetivadas) e "Apenas Pendentes" (para projeções). O filtro replica rigorosamente na visualização na tela, no drill-down e no PDF/Impressão.
  - **Visão Anual Consolidada**: Suporte a relatórios consolidados do ano civil selecionado, com totalização de cada categoria e cálculo anual da taxa de poupança (*Savings Rate* %).
- **Preservação Integral do Fluxo de Caixa**:
  - Essa exclusão de relatórios **NÃO se aplica ao Fluxo de Caixa**. O motor do Fluxo de Caixa (`CashFlowEngine`) processa rigorosamente todas as contas, transferências e categorias para assegurar a exatidão matemática do saldo anterior, do resultado financeiro e do saldo final em caixa/bancos.

### 7. Performance com Grandes Volumes de Dados
- **Indexação em Memória $O(1)$**: Caches estruturados por conta e por mês (`cachedTxsByAccount`, `cachedMonthData`).
- **Gravação Assíncrona Não-Bloqueante**: O salvamento da base JSON é executado em thread secundária com *debounce*, garantindo resposta instantânea mesmo em bases com mais de 30.000 lançamentos e arquivos de 5 MB+.

### 8. Importação Segura: Pré-Verificação e Criação Automática de Contas
- **Verificação Prévia de Contas (Prevenção de Importação Incorreta)**: Antes de processar e inserir qualquer transação na base a partir de arquivos CSV ou QIF, a rotina de importação escaneia e valida previamente todas as contas mencionadas no arquivo.
- **Resolução Automática da Coluna "Conta" no CSV**:
  - Na Central de Importação CSV, ao selecionar *"Automático (usar coluna 'Conta' do CSV)"*, o sistema analisa a coluna correspondente de cada linha e vincula o lançamento diretamente à respectiva conta (ex: *Nubank*, *Banco Inter*, *Itaú*).
  - **Filtro Estrito contra Cabeçalhos**: O sistema ignora automaticamente textos que correspondam ao cabeçalho da coluna (como `"Conta"`, `"Account"`, `"Nome da Conta"`, etc.), garantindo que o nome da coluna do arquivo nunca seja criado ou associado como uma conta real.
  - **Registro Efetivo no Banco de Dados**: Novas contas encontradas no CSV são adicionadas formalmente à base de dados (`db.accounts`), aparecendo de imediato na barra lateral e eliminando contas órfãs.
- **Criação Antecipada de Contas Inexistentes**: Caso uma ou mais contas citadas no arquivo não estejam previamente cadastradas no banco de dados, o sistema cria automaticamente as contas antes de vincular os lançamentos, evitando categoricamente que transações sejam alocadas na conta errada ou fiquem órfãs com identificadores inválidos.
- **Inferência Inteligente do Tipo de Conta**: O tipo da nova conta criada é inferido dinamicamente pelo nome contido no arquivo:
  - Nomes contendo termos como *"Cartão"*, *"Card"* ou *"Crédito"* recebem o tipo `Cartão de crédito`.
  - Termos como *"Poupança"* ou *"Savings"* recebem o tipo `Poupança`.
  - Termos como *"Investimento"* ou *"Invest"* recebem o tipo `Investimento`.
  - Termos como *"Dinheiro"* ou *"Cash"* recebem o tipo `Dinheiro`.
  - Demais contas recebem o tipo padrão `Corrente`.
- **Garantia de Integridade em Bases Limpas**: Ao importar um arquivo sem coluna de contas em uma base de dados que ainda não possua nenhuma conta cadastrada, o sistema cria antecipadamente uma conta padrão (*"Conta Corrente"*), garantindo que todos os lançamentos tenham uma conta válida associada.
- **Vínculo Correto de Transferências no QIF**: Em arquivos QIF com marcação de transferência entre contas (`[NomeDaConta]`), o sistema pré-cadastra a conta de contraparte se ela ainda não existir, preservando o relacionamento bidirecional da transferência em vez de convertê-la incorretamente em categoria avulsa.

### 9. Gestão Centralizada e Ajuste Automático de Previsões Orçamentárias
- **Módulo Dedicado de Previsões**: Tela no menu principal (*PLANEJAMENTO*) para controle panorâmico dos tetos de gastos no Desktop, Web e Mobile, com seletor de competência, quarteto realista de KPIs (**Teto Previsto**, **Gasto Real**, **Estouro** e **Saldo** líquido global com referência ao saldo restante nos tetos individuais), barras de progresso visual por categoria, drill-down expansível com os lançamentos reais (`dd/mm/aaaa`, favorecido, observação e valor) e guia detalhado em [guia-gestao-de-previsoes.md](docs/manual/guia-gestao-de-previsoes.md).
- **Conceito de Previsão**: Lançamentos iniciados com o prefixo `Previsão` (ex.: *Previsão Posto*, *Previsão Mercado*, *Previsão Farmácia*) funcionam como reservas prévias de teto de gastos no mês, impactando ativamente o saldo projetado.
- **Abrangência Global Multiconta**: Ao acionar o botão **"Ajustar"**, o sistema avalia as previsões do mês selecionado em todas as contas cadastradas.
- **Apuração por Categoria em Todas as Contas**: Para cada categoria com previsão, o sistema consolida todos os gastos já realizados no mês em **todas as contas** ativas (excluindo outras previsões e transferências).
- **Abatimento Determinístico sem Dedução Duplicada**: O valor gasto é subtraído do teto da previsão. A base original é memorizada de forma transparente na nota (`[Previsão base: R$ X,XX]`), permitindo acionar o botão quantas vezes for necessário ao longo do mês à medida que novas compras entrarem, recalculando sempre a partir do teto inicial sem duplicar reduções.
- **Retenção de Previsão Esgotada (Valor Zerado sem Exclusão)**: Se as despesas da categoria atingirem ou superarem o teto previsto (saldo remanescente $\le 0$), a previsão **não é excluída**: seu valor passa a **R$ 0,00**, recebendo a tag **ESGOTADA** para preservar o histórico contábil e permitir restauração de teto a qualquer momento.
- **Painel Resumo Visual (`PredictionsAdjustSummaryDialog`)**: Apresenta modal com cards de resumo (total economizado/abatido, quantidade de previsões ajustadas, mantidas e esgotadas), data da previsão (`dd/mm/aaaa`), decomposição visual da conta (`Base − Gastos = Saldo`) e badges de status semânticos (verde para ajustadas, vermelho para esgotadas e cinza para mantidas).

### 10. Governança, Integridade e Política de Retenção de Backups
- **Eliminação Definitiva do `.bak` Não-Versionado**: O antigo arquivo `openmoney.json.bak` mantido solto na pasta da base foi descontinuado. Por ser sobrescrito cegamente a cada *debounce* de 350ms, ele oferecia falsa sensação de segurança, não guardava histórico temporal e poluía pastas sincronizadas (iCloud Drive, Dropbox, Google Drive, OneDrive).
- **Snapshot Diário Automático em `.zip`**: Ao abrir o aplicativo ou no primeiro salvamento do dia, o motor `BackupManager` gera uma cópia completa dos dados compactada em formato `.zip` universal (`openmoney-backup-YYYY-MM-DD.zip`), gerando uma redução de ~85% a 90% no tamanho em disco.
- **Janela de Retenção Mínima de 7 Dias**: O sistema mantém o histórico diário de pelo menos 7 dias corridos. Cópias mais antigas que 7 dias são expurgadas automaticamente (`pruneBackups`).
- **Salvaguarda de Quantidade Mínima de Snapshots**: Para proteger usuários que utilizam o app em intervalos esporádicos (ex.: uma vez por semana ou a cada quinzena), a rotina de limpeza **nunca apaga backups se houver 7 ou menos arquivos na pasta**, assegurando a existência permanente de no mínimo 7 pontos de restauração no tempo.
- **Isolamento de Diretório**: Todos os backups automáticos e programados residem na pasta dedicada do aplicativo (`~/Library/Application Support/OpenMoneyNew/Backups/` no macOS ou `%APPDATA%\OpenMoneyNew\Backups\` no Windows), mantendo a pasta da base de trabalho limpa e livre de ruídos.
- **Restauração Universal Transparente**: O sistema aceita indistintamente tanto arquivos `.zip` quanto `.json` antigos. Ao restaurar um `.zip`, o arquivo é descompactado e validado em memória antes de substituir a base ativa.

### 11. Ordenação Cronológica Intra-Dia Estável
- **Preservação da Ordem de Inserção no Mesmo Dia**: Lançamentos ocorridos no mesmo dia possuem carimbo temporal de criação (`createdAt`).
- **Novo Lançamento na Linha Abaixo**: Ao inserir uma nova movimentação para uma data onde já existem lançamentos, ela é posicionada na linha imediatamente inferior, eliminando saltos aleatórios de posição provocados por hashes de identificador.
- **Retrocompatibilidade com Bases Legadas**: Lançamentos legados sem `createdAt` recebem automaticamente carimbo sequencial estável na rotina de migração.

### 12. Inicialização Segura contra Perda de Base (Arquivo Não Localizado)
- **Eliminação de Abertura Silenciosa ou Equivalente Arbitrária**: Caso o arquivo configurado não seja localizado no caminho registrado ao abrir o app (ex.: pendrive desconectado, volume de rede indisponível ou arquivo renomeado), o aplicativo **não cria um banco vazio silenciosamente nem procura por arquivos equivalentes arbitrários**.
- **Painel de Resgate e Escolha Explícita**: Apresenta tela informativa com o caminho anterior e oferece botões rápidos para abrir outra base existente, escolher dos arquivos recentes ou criar nova base local / conectar ao OpenMoney Cloud.

### 13. Histórico de Bases Locais Recentes
- **Histórico de Bases Recentes**: O modal de **Base de Dados Local** mantém registro dos últimos arquivos `.json` abertos com indicação da base atualmente ativa e botões para abrir ou remover itens do histórico.

### 14. Lembretes de Vencimento e Conciliação (Contas a Pagar & Receber)
- **Central Executiva de Vencimentos (`DueBillsView`)**:
  - Tela dedicada acessível diretamente pelo menu lateral (com badge de pendências dinâmico), pelo atalho `Cmd/Ctrl + Option + 5`, pela **Agenda Financeira** ou através do banner inteligente de lembrete dentro dos extratos.
  - **Parâmetro Configurável de Antecedência (Padrão: 3 dias)**:
    - O usuário pode configurar a janela temporal de alerta (de 1 a 60 dias, padrão oficial **3 dias**) em **Ajustes & Personalização**.
    - O valor é persistido nas preferências (`config.json` / `localStorage`), aplicando-se imediatamente aos filtros, contadores da barra lateral e card do Dashboard.
  - **Classificação Temporal por Urgência**:
    - **Atrasadas / Vencidas** ($\Delta d < 0$ e `rec == false`): badge vermelho de alta prioridade `ATRASADO` informando a quantidade de dias decorridos.
    - **Vencendo Hoje** ($\Delta d == 0$ e `rec == false`): badge laranja de ação prioritária `HOJE`.
    - **A Vencer em até N dias** ($1 \le \Delta d \le N$ e `rec == false`): badge azul `EM X DIAS` para provisionamento de saldo.
  - **Segregação Executiva entre Débitos e Créditos**:
    - **Contas a Pagar** ($amt < 0$): Total consolidado em centavos e contagem exata de compromissos a liquidar.
    - **Contas a Receber** ($amt > 0$): Total consolidado em centavos e contagem de créditos pendentes de compensação.
    - **Saldo Projetado Líquido**: Resultado líquido previsto ($\sum Receitas - \sum Despesas$) na janela temporal ativa.
  - **Barra de Controles & Filtros Otimizada**:
    - Filtros combináveis por janela/urgência (*Todas as Pendências*, *Atrasadas*, *Vencendo Hoje* e *Janela Ativa*), tipo (*Pagar* / *Receber*) e seleção múltipla de contas.
  - **Conciliação em 1 Clique e Auditoria em Lote**:
    - Botão circular de conciliação integrado em cada linha. Clicar alterna o status de conciliação bancária (`rec = true`), sincronizando a perna espelhada se for transferência e removendo o item da lista de pendências.
    - Botão *"Conciliar Todas da Janela"* com confirmação de segurança para conciliação em lote.
  - **Navegação com Foco no Registro**:
    - Botão *"Ver"* em cada linha que direciona diretamente para o extrato da conta, ajusta o mês correspondente, rola até o lançamento e aplica o realce visual temporário.
- **Banner Inteligente de Lembrete no Extrato da Conta**:
  - Ao entrar em qualquer conta corrente ou cartão com compromissos pendentes de conciliação vencendo na janela ativa, um banner translúcido surge logo acima da tabela com resumo financeiro e atalho direto *"Ver e Conciliar"*.

### 15. Exportação e Importação CSV com Rastreabilidade de Fatura de Cartão e Status de Contas
- **Colunas no CSV**: A exportação padrão inclui `"Data";"Conta";"Descrição";"Categoria";"Nota";"Valor";"Conciliado";"Fatura";"Conta Favorita";"Conta Ativa"`.
- **Formatação de Fatura**: Para cartões de crédito, exporta a competência no formato amigável `MM/AAAA` (ex.: `10/2026`).
- **Status da Conta na Exportação e Importação**: Exporta `"Conta Favorita"` (`Sim`/`Não`) e `"Conta Ativa"` (`Sim`/`Não`), e mapeia de forma resiliente ao importar arquivos CSV, atualizando ou criando contas com seus respectivos status e preferências de favoritos.
- **Normalização de Categorias de Transferência**: Exporta e importa transferências no padrão padronizado `"Transferência: Nome da Conta"`, convertendo variações como `"Transferência › Nome da Conta"` ou `"Transferência ›  Nome da Conta"`.
- **Mapeamento Flexível na Importação**: Reconhece automaticamente cabeçalhos de fatura (`fatura`, `invoice`, `competencia`, `ciclo`) e vincula os lançamentos à chave correta (`tx.ik`), preservando o histórico de compras de cartão com total compatibilidade retroativa para arquivos antigos.

### 16. Impressão e Exportação em PDF A4 de Fatura de Cartão de Crédito e Extrato Mensal da Conta
- **Fatura de Cartão de Crédito e Extrato Mensal em PDF (`pdf_report_generator.dart`)**:
  - **Finalidade e Ergonomia**: Criado para facilitar a conferência minuciosa e a conciliação linha a linha entre os lançamentos registrados no OpenMoney e o extrato ou fatura emitida pelo banco.
  - **Acesso no Cabeçalho e Telas**: Disponível no cabeçalho dos lançamentos (botão de PDF) e na barra de ações de cada conta ou de **Lançamentos Gerais**.
  - **Abrangência por Fatura**: Filtra e consolida todos os lançamentos pertencentes ao ciclo da fatura selecionada (`ik`), independentemente da data de calendário da compra.
  - **Cabeçalho Executivo e KPIs**: Nome da conta/cartão, competência, datas de fechamento/vencimento, conta de débito vinculada, carimbo de emissão, numeração de páginas, totais de compras/créditos, saldo a pagar e status (*LIQUIDADA*, *PAGO PARCIAL* ou *EM ABERTO*).
  - **Extrato Mensal com Governança de Saldos e Quebra Diária**: Exibe Saldo Inicial (Real/Previsto), Entradas, Saídas, Saldo Final e barra horizontal de fechamento diário ao final de cada dia com movimentações.
  - **Paginação Vetorial Multi-Páginas**: Geração vetorial limpa em folha A4 (`595 x 842 pt`) com suporte a salvamento direto via `NativeFilePicker` no Desktop e compartilhamento/download no Web e Mobile.

### 17. OpenMoney Coletor Mobile (PWA), Reconhecimento Ótico (OCR) e Importação Segura
- **Arquitetura Desacoplada de Entrada Rápida ("Append-Only Inbox")**:
  - Para eliminar riscos de sobrescrita acidental ou arquivos duplicados com sufixo ` 2.json` no iCloud Drive pelo Safari mobile, o OpenMoney adota uma arquitetura em duas pontas:
    1. **No Celular (Coletor PWA)**: Opera offline e focado exclusivamente na coleta ágil de novos gastos e compras do dia a dia.
    2. **No Desktop (macOS)**: Centraliza a base de dados definitiva (`openmoney.json`), importando os novos registros de forma cumulativa e atômica.
- **Extração Leve de Estrutura Inicial (One-Time Setup)**:
  - Ao vincular o arquivo `openmoney.json` no celular, o Coletor extrai apenas a estrutura essencial (~20 KB): nomes e tipos de contas ativas, saldos de referência conciliados, categorias/subcategorias e até 1.000 favorecidos mais frequentes com suas respectivas categorias históricas.
- **Cálculo Rigoroso de Saldo Real Conciliado**:
  - Os saldos exibidos no carrossel de contas do Coletor consideram estritamente transações marcadas como conciliadas (`rec == true`), eliminando distorções de lançamentos futuros ou agendamentos não compensados.
- **Autocompletar Inteligente de Favorecidos com Classificação Automática**:
  - Ao digitar as primeiras 2 letras no campo Favorecido, o sistema consulta a base em memória com normalização semântica (insensível a acentos e maiúsculas/minúsculas).
  - Cada sugestão exibe uma pílula com a última categoria associada.
  - Ao selecionar a sugestão, o formulário é preenchido de imediato, selecionando automaticamente o tipo (**Despesa** ou **Receita**) e a respectiva **Categoria**, exatamente como no macOS e iOS.
- **Hierarquia Completa de Categorias (Seleção de Categorias Principais)**:
  - O seletor de categorias permite a escolha de categorias principais (`📁 Alimentação (Principal)`) mesmo quando elas possuem subcategorias filhas cadastradas (`↳ Supermercado`, `↳ Restaurante`), assegurando flexibilidade máxima de classificação.
- **Reconhecimento Ótico de Caracteres por Câmera (OCR Local Privativo)**:
  - Permite fotografar ou carregar uma imagem de comprovante/cupom fiscal da galeria.
  - O processamento de imagem e o reconhecimento ótico (OCR) rodam 100% no navegador via WebAssembly (Tesseract.js), sem envio de dados ou fotos para nenhum servidor de terceiros.
  - Extrai automaticamente: **Estabelecimento/Favorecido**, **Data** da compra e **Valor Total**.
  - Abre o formulário pré-preenchido para conferência rápida pelo usuário.
- **Exportação Limpa em Arquivo Único (`openmoney_inbox.json`)**:
  - Exporta apenas os novos lançamentos pendentes em formato JSON compacto (~1 a 2 KB).
  - Imagens capturadas via câmera são descartadas do arquivo exportado para garantir tráfego leve e rapidez instantânea.
  - Compatível com a API de compartilhamento do iOS (Web Share API com arquivo único, prevenindo arquivos residuais como `texto.txt`).
- **Automação via Atalhos do iOS (Apple Shortcuts & Apple Wallet - ADR 008)**:
  - Disparado automaticamente ao aproximar o iPhone de uma maquininha (Apple Pay) ou ao receber notificações de compras bancárias.
  - O atalho lê a notificação e abre o Coletor com a URL parametrizada:
    ```text
    https://fsf77.github.io/openmoney-new/coletor/?recibo=Data:03/11/2026;Conta:Nubank Mastercard Ultravioleta;Favorecido:Drogasil;Valor:30,99;
    ```
  - Atalho oficial disponível no iCloud com 1 clique nas Configurações (⚙️) do Coletor: [Baixar Atalho iOS](https://www.icloud.com/shortcuts/47a65df3d9c94513bba1af90b1a3ed4e).
- **Hierarquia de Resolução de Contas em 4 Níveis (4-Tier Smart Account Resolution)**:
  1. *Nível 1 (De-Para / Apelidos)*: Mapeamento direto de nomes do Apple Pay para as contas do usuário configurável em ⚙️.
  2. *Nível 2 (Sinônimos Bancários & Token Scorer)*: Algoritmo heurístico que remove ruídos (`Mastercard`, `Visa`, `Cartão`, `Crédito`) e reconhece sinônimos (`UV` $\leftrightarrow$ `Ultravioleta`, `Amex` $\leftrightarrow$ `American Express`, `Carbon` $\leftrightarrow$ `C6 Crédito`), com desempate de categorias (evita associar cartões Platinum a UV).
  3. *Nível 3 (Memória Habitual do Estabelecimento — `lastAcc`)*: Grava e reutiliza a última conta utilizada para aquele mesmo favorecido.
  4. *Nível 4 (Fallback)*: Conta favorita ativa (★) ou primeira conta ativa.
- **Importação no Desktop com Janela de Revisão Visual (`Cmd/Ctrl + Option + M`)**:
  - Disponível em **Módulos › Importação / Exportação** com o atalho oficial **`Cmd/Ctrl + Option + M`**.
  - **Prevenção Rigorosa de Duplicidades**: Transações já existentes na base são detectadas por assinatura única (conta, data, favorecido, valor e categoria) e identificador, sendo ignoradas automaticamente para evitar lançamentos repetidos.
  - **Associação Automática de Cartão de Crédito**: Para contas do tipo cartão de crédito, o sistema calcula dinamicamente a competência da fatura (`ik`) com base na data do lançamento e no fechamento do cartão.
  - **Auto-Cadastro de Categorias Inéditas**: Novas categorias utilizadas no celular são registradas automaticamente na árvore de categorias da base.
  - **Janela Modal de Revisão**: Exibe painel detalhado com contagem de importações, total de despesas, total de receitas, duplicados ignorados e a lista linha a linha de cada item adicionado com data, conta, favorecido, categoria e valor formatado.

### 18. Importação Inteligente de Comprovantes via OCR Nativo e IA Multimodal (ADR 007)
- **Varredura em Lote de Documentos Fiscais**: Seleção de pasta com recibos em PDF, PNG, JPG, JPEG e HEIC.
- **OCR Nativo Local**: `Apple Vision Framework` (`VNRecognizeTextRequest`) para imagens e `PDFKit` para extração vetorial instantânea.
- **Reconhecimento Multimodal via IA Google Gemini (BYOK)**: Extração precisa de Favorecido e Valor Líquido Total Pago com prompt contábil estrito que descarta maquininhas e tributos.
- **Conferência em Split View**: Visualização lado a lado do comprovante original e dos campos auditáveis, com sugestão de categoria e movimentação física dos arquivos para a pasta `processados/`.

### 19. Sistema de Tags, Filtros Avançados e Edição em Massa (ADR 023)
- **Compatibilidade Schema `v: 7` & Sync v2**: `Transaction.tags` e `Database.tags` são omitidos do `openmoney.json` quando vazios/nulos, mantendo retrocompatibilidade total, e sincronizados granularmente na coleção `"tags"` do Sync v2.
- **Proteção Contábil em Operações em Lote**: Lançamentos automáticos de pagamento de fatura (`auto == true`) não podem ser selecionados para edição/exclusão em lote; em transferências entre contas, edição em lote de categoria, conta e valor é bloqueada para preservar o pareamento.
- **Backup Preventivo Obrigatório**: Toda exclusão em lote via seleção múltipla gera automaticamente um backup de segurança antes da remoção e registra auditoria (`AuditAction.batchEdit` / `AuditAction.batchDelete`).

---

## 🚀 Como Rodar e Compilar

### 1. Execução em Modo de Desenvolvimento (Flutter)

Com o SDK do Flutter instalado:

```bash
# 1. Baixe as dependências do projeto
flutter pub get

# 2. Rode os testes e a análise estática
flutter analyze
flutter test

# 3. Execute na plataforma desejada
flutter run -d macos
flutter run -d windows
flutter run -d chrome
```

### 2. Compilação e Publicação Oficial para macOS & Web

```bash
./scripts/publish_release_macos.sh [VERSÃO] ["Notas da Versão"]
```

O script `./scripts/publish_release_macos.sh`:
- Incrementa automaticamente o *build number* no `pubspec.yaml` e sincroniza `lib/services/update_service.dart`.
- Compila o aplicativo nativo macOS em modo Release (`flutter build macos --release`) e a versão Web (`flutter build web --release --no-tree-shake-icons`) em `web-dist/` para deploy contínuo no Cloudflare Pages (`openmoney.app.br`).
- Empacota `downloads/macos/OpenMoney-macOS-<versão>.zip`, calcula `SHA-256`, atualiza `version.json`, `install.sh` e a tabela de downloads do `README.md`.
- Realiza commit, cria a tag `v<versão>` e envia para `origin main` no repositório `FSF77/openmoney-new`.

### 3. Compilação e Publicação Encadeada para Windows

Após publicar o release no macOS (que define versão, notas e build):

```cmd
scripts\publish_release_windows.bat
```

O script executa `git pull origin main`, compila `flutter build windows --release`, gera `downloads/windows/OpenMoney-Windows-<versão>.zip` com `SHA-256`, atualiza a chave `"windows"` no `version.json`, atualiza o `README.md` e envia o commit com a tag `v<versão>-windows`.

---

## 📋 Funcionalidades Implementadas

### 1. Gestão Completa de Contas e Patrimônio Global
- **Múltiplos Tipos de Conta Suportados**:
  - **Corrente**: Movimentação bancária diária, transferências e pagamentos.
  - **Poupança / Caixinha / Cofrinhos**: Contas de reserva com liquidez imediata e rendimento básico.
  - **Investimento**: Aplicações de renda fixa/variável e patrimônio investido.
  - **Dinheiro**: Controle de carteira, pequenos gastos em espécie e caixinha.
  - **Cartão de Crédito**: Gestão de limite, fechamento, vencimento e faturas.
- **Saldos em Tempo Real (Real vs. Previsto)**:
  - **Saldo Real**: Apuração estrita das transações já conciliadas no extrato.
  - **Saldo Previsto**: Projeção com lançamentos pendentes e parcelas futuras do mês selecionado.
  - **Patrimônio Consolidado no Rodapé**: Indicador permanente na barra lateral do patrimônio real e projetado de todas as contas ativas.
- **Arquivamento e Desativação Segura de Contas**:
  - Desativação de contas inativas com 1 clique (mantendo o histórico completo em relatórios e auditorias).
  - Bloqueio rígido de novos lançamentos em contas inativas, com banner informativo e botão de reativação imediata.
  - Separação visual com seções dedicadas: **Contas Ativas** e **Contas Inativas** (com contadores e badge `INATIVA`).
  - **Contas Favoritas**: toggle "Favoritar conta" no cadastro; as favoritas aparecem em um grupo próprio **Favoritas** no topo da barra lateral, seguido de **Contas Ativas** e **Contas Inativas**.
  - **Grupos recolhíveis**: clique no título de cada grupo para recolher/expandir (útil com muitas contas inativas). O estado é gravado e restaurado ao reabrir o app.
  - O botão **+ Nova conta** fica no final da lista, abaixo das contas inativas.
- **Proteção Contra Exclusão Acidental**:
  - Bloqueio total de exclusão para contas que contenham lançamentos, sugerindo a desativação da conta.
  - Exclusão permitida apenas para contas sem lançamentos (0 registros), com alerta de confirmação definitiva.
- **Reordenação Personalizada**:
  - **macOS**: Arraste e solte (*drag & drop*) ou menu de contexto com atalhos "Mover para cima" / "Mover para baixo".
  - **iOS**: Ações contextuais táteis de reordenação. A sequência é salva de forma persistente no arquivo JSON.

### 2. Gestão Avançada de Cartões de Crédito e Faturas
- **Ciclo Completo de Fechamento e Vencimento**: Configuração individual de dia de fechamento (`closeDay`), dia de vencimento (`dueDay`) e conta para débito automático (`pay`).
- **Painel de Status da Fatura do Mês**:
  - Exibição destacada em Liquid Glass no cabeçalho da conta com:
    - **Total da Fatura** (soma de despesas alocadas).
    - **Já Pago** (adiantamentos e pagamentos parciais realizados).
    - **Saldo a Pagar** / Status **LIQUIDADA** (verde esmeralda).
    - Datas exatas de fechamento, vencimento e conta de débito vinculada.
- **Botão "Pagar / Adiantar..."**:
  - Interface dedicada para efetuar pagamentos integrais ou adiantamentos parciais em qualquer data.
  - Atalho instantâneo **"Preencher Saldo Restante"**.
  - Seleção da conta de débito e data do pagamento.
- **Abatimento Automático no Vencimento**:
  - Caso o usuário efetue um pagamento parcial antecipado, a transação automática gerada no vencimento cobra **estritamente o saldo remanescente**.
  - Caso a fatura seja quitada integralmente com antecedência, o lançamento automático no vencimento é cancelado e removido.
- **Seleção Manual de Fatura (Override)**:
  - Seletor de fatura presente tanto na barra rápida de inserção quanto na edição do lançamento.
  - Permite alocar compras para faturas anteriores ou futuras (com indicação da fatura padrão calculada pelo fechamento).
- **Identificação Visual**: Tag destacada com o mês da fatura (`Fatura Mês/Ano`) em cada linha de lançamento de cartão.

### 3. Livro-Caixa e Tabela de Lançamentos Inteligente
- **Autocompletar Preditivo de Beneficiário com Classificação Automática**:
  - Ao digitar os primeiros caracteres do beneficiário, o OpenMoney busca no histórico e exibe sugestões contextuais.
  - **Classificação Imediata**: Ao selecionar a sugestão (via clique, toque ou tecla `Enter`), o sistema preenche automaticamente a **última categoria** e o **tipo** (Despesa/Receita) utilizados para aquele beneficiário.
- **Mover Lançamento de Conta**:
  - Na tela de edição de lançamentos (`TransactionModal`), é possível selecionar uma nova conta de destino.
  - Conversão inteligente de faturas de cartão e propagação atômica para séries recorrentes, parcelamentos futuros e transferências.
- **Agrupamento Cronológico Dia a Dia**:
  - Extrato agrupado por data com indicação do dia da semana (ex: `15/10/2026 · Qui`).
  - Fechamento diário com indicação do saldo real e previsto acumulado ao final de cada dia.
- **Modo Lista Diária e Modo Datagrid**: Alternância entre agrupamento por dia e tabela contínua com logotipo da conta, tags sutis de metadados e ações ao passar o mouse.
- **Conciliação Bancária Interativa**: Botão circular de conciliação para alternar entre pendente e conciliado com 1 clique/toque.
- **Ações Rápidas em Cada Linha (Editar, Copiar e Excluir)**:
  - Botão de **Editar**: abre o modal de alteração do registro e escopo de séries.
  - Botão de **Copiar**: duplica o lançamento abrindo a tela de cópia com data atual, campos pré-preenchidos e liberdade para trocar conta, valor e modo (recorrente/parcelado).
  - Botão de **Excluir**: remove o lançamento mediante confirmação de segurança.
- **Confirmação Nativa de Exclusão**: Diálogo de segurança exibindo descrição, valor e data antes de excluir lançamentos avulsos.
- **Busca e Filtro em Tempo Real**: Barra de busca instantânea filtrando por beneficiário, categoria, tag ou anotações na velocidade da digitação no mês corrente.
- **Navegação Rápida entre Meses e Seletor Direto de Ano/Mês**:
  - Além da navegação sequencial com setas (`‹` e `›`), o cabeçalho do mês é interativo.
  - Permite abrir popover com controle de anos, grade com os 12 meses (Jan a Dez) e botão de retorno rápido para o mês atual (*Hoje*).
- **Rodapé Mensal Flutuante**: Indicadores de total de receitas, despesas e saldo líquido do mês selecionado.
- **Rotina de Exclusão de Lançamentos em Lote**:
  - Acessível em **Módulos › Excluir Lançamentos** (ou pela seleção múltipla na tela **Lançamentos**).
  - Permite expurgar movimentações de uma conta específica ou de todas as contas simultaneamente.
  - Suporta seleção entre "Todo o Histórico" ou intervalo personalizado com data inicial e final (com atalhos: Ano Atual, Ano Anterior, Mês Atual, Últimos 12M e Até Hoje).
  - Preserva estritamente as contas, seus saldos de abertura e todas as categorias e subcategorias cadastradas.
  - Alerta de risco em tempo real com estatísticas de impacto financeiro (*live preview*) e confirmação obrigatória.
  - **Backup Prévio Obrigatório**: Geração compulsória de cópia de segurança em `.zip` antes de efetuar a exclusão (se cancelado o backup, a exclusão é abortada).
  - Recálculo dinâmico automático de conciliações e faturas de cartão de crédito (`syncCards`).
- **Ajuste Inteligente de Previsões Orçamentárias ("Ajustar Previsões")**:
  - **Botão na Barra do Mês e Tela de Previsões**: Localizado estrategicamente ao lado do filtro e da busca rápida no cabeçalho do extrato e na tela dedicada de Previsões.
  - **Vinculação Estrita por Data de Lançamento**: A previsão orçamentária pertence ao mês estritamente pela sua **data de lançamento** (`tx.date`), inclusive para previsões alocadas em cartões de crédito (desconsidera-se a fatura da previsão para evitar deslocamentos indevidos de planejamento).
  - **Dois Regimes Contábeis de Abatimento (`predMode`)**:
    - **Por Mês (`month` — Padrão)**: Abate despesas reais cuja data de lançamento pertence ao mês civil.
    - **Por Fatura (`invoice`)**: Considera a data do lançamento para contas bancárias/dinheiro e a **competência de vencimento da fatura** para compras de cartão de crédito (regime de desembolso de caixa).
  - **Horizonte de Meses Configurável (`predMonths`) e Mês Atual Real**: Na tela de **Ajustes & Personalização**, o usuário define quantos meses consecutivos são avaliados na execução (**1 mês**, **2 meses**, **3 meses (Padrão)**, **6 meses** ou **12 meses**), aplicável a ambos os regimes e com tooltip dinâmico no extrato. O abatimento sempre considera por padrão o **mês atual real do calendário** (e não o mês selecionado na navegação), e caso o mês selecionado seja maior que o horizonte configurável (`predMonths`), pergunta se deseja iniciar a partir do mês atual ou do mês selecionado.
  - **Identificação Automática**: Localiza instantaneamente todos os lançamentos do mês cuja descrição comece com `Previsão` (ex: `Previsão Posto`, `Previsão Mercado`), sem distinção de maiúsculas/minúsculas e acentos.
  - **Apuração Global de Gastos da Categoria**: Varre todas as contas ativas no período e calcula o total dos gastos efetivamente realizados na mesma categoria (desconsiderando transferências e outras previsões).
  - **Abatimento Proporcional Inteligente**: Reduz o valor da previsão com base nos gastos reais da categoria. A base original é gravada de forma transparente na nota (`[Previsão base: R$ X,XX]`), garantindo que execuções sucessivas não causem deduções repetidas.
  - **Retenção de Previsão Esgotada e Proteção de Previsão Zerada (`R$ 0,00`)**: Caso as despesas da categoria alcancem ou superem o valor previsto (saldo restante $\le 0$), a previsão **não é excluída**: seu valor passa a **R$ 0,00**, recebendo a tag **ESGOTADA** para preservar o histórico contábil. Previsões que já estejam com valor **R$ 0,00** (zeradas pela rotina ou manualmente pelo usuário) **não sofrem nenhum ajuste ou recálculo** nas execuções seguintes, nunca voltando o saldo automaticamente (podendo ser restauradas apenas manualmente via botão *Restaurar teto original*).
  - **Relatório de Ajuste Instantâneo**: Exibe modal com a data de cada previsão (`dd/mm/aaaa`), resumo categorizado das previsões ajustadas, previsões esgotadas (`R$ 0,00`) e previsões que permaneceram em dia.

### 4. Pesquisa em Toda a Base de Dados (Busca Global)
- **Consulta Global Unificada em Todas as Contas e Períodos**:
  - Acessível pela barra lateral (*Pesquisa Global*), pelo atalho de teclado `Cmd + Shift + F`, pelo menu *Lançamentos*, pelo botão na barra de navegação de lançamentos no macOS ou pela aba dedicada **Buscar** no iOS.
  - **Busca Multicritério com Suporte a 4 Campos Principais**:
    - **Descrição / Favorecido**: Busca flexível por nome ou partes do beneficiário.
    - **Categoria**: Busca por termos da categoria principal ou subcategoria hierárquica.
    - **Nota / Observação**: Busca por anotações e memorandos (ex.: `IPVA 2024`, `Reembolso`, `Nota Fiscal`).
    - **Valor**: Reconhecimento inteligente de valores com ou sem centavos, decimais com vírgula ou ponto (ex.: `150`, `150,00`, `150.00`, `1.500,00`, `R$ 89,90`).
  - **Exibição Estruturada em Linhas**: Tabela completa exibindo **Data**, **Conta**, **Descrição / Favorecido** (com badges de recorrência `⟳` e parcelamento `x/y`), **Categoria**, **Nota / Observação** e **Valor** formatado com cor correspondente.
  - **Filtros Rápidos Complementares**: Filtro por conta (Todas ou conta específica) e por tipo de lançamento (Todos, Receitas `+`, Despesas `−`).
  - **Navegação Direta ao Registro com Destaque Visual**:
    - Ao clicar em qualquer linha da busca, o sistema abre a conta de destino, define o mês correspondente da data do lançamento, rola a tela até a posição exata da movimentação e a destaca com iluminação e borda de ênfase visual.

### 5. Lançamentos Recorrentes e Parcelados Inteligentes
- **Recorrência Flexível (Tempo Indeterminado ou Data de Término)**:
  - Frequências: **Diário**, **Semanal**, **Quinzenal**, **Mensal**, **Bimestral**, **Trimestral**, **Semestral** e **Anual**.
  - **Tempo Indeterminado (sem fim)**: O lançamento se renova continuamente sem interrupção.
  - **Data de Término Programada**: Opção de definir uma data final limite (`end`), cessando automaticamente a geração de novos lançamentos a partir daquela data.
  - **Horizonte Adaptativo de Projeção**:
    - **Anual**: Projeção antecipada de **5 anos (60 meses)**, viabilizando planejamento plurianual de seguros, IPVA, IPTU e anuidades.
    - **Semestral**: Projeção antecipada de **4 anos (48 meses)**.
    - **Trimestral**: Projeção antecipada de **3 anos (36 meses)**.
    - **Bimestral e Mensal**: Projeção antecipada de **2 anos (24 meses)**.
    - **Diário, Semanal e Quinzenal**: Projeção de **1 ano (12 meses)** com consumo otimizado de armazenamento.
  - **Sincronização Reativa ao Navegar no Calendário**: Ao avançar no tempo para qualquer ano ou mês futuro no extrato, as transações futuras de regras contínuas são materializadas sob demanda.
- **Parcelamento Inteligente**:
  - Divisão automática em até **120 parcelas** com cálculo exato de centavos (`splitAmt`).
  - Sufixo automático com numeração da parcela no beneficiário (ex.: `Notebook (1/10)`).
  - Ajuste de dias para meses com 28, 30 e 31 dias mantendo a consistência do vencimento.
- **Diálogo de Escopo de Alteração e Exclusão (`ScopeChoice`)**:
  - *Apenas este lançamento*.
  - *O selecionado e todos os futuros não conciliados*.
  - *Todos os lançamentos da série*.
  - **Proteção Absoluta**: Lançamentos que já foram conciliados no banco nunca são alterados ou excluídos em edições de série.

### 6. Transferências Entre Contas
- **Lançamento Duplo Espelhado Atômico**: Geração simultânea do débito na conta de origem e do crédito na conta de destino vinculados por UID compartilhado (`xfer`).
- **Transferências Recorrentes Automáticas**:
  - Suporte completo ao modo **Recorrente** em transferências entre contas (Diário, Semanal, Quinzenal, Mensal, Bimestral, Trimestral, Semestral ou Anual).
  - Permite automatizar movimentações periódicas (ex.: aportes mensais para poupança/investimentos, mesadas, transferências de custódia).
  - Suporte a **Tempo Indeterminado (sem fim)** ou com **Data de Término Programada**.
  - O motor de projeção sincroniza automaticamente o débito na conta de origem e o crédito correspondente na conta de destino para todas as ocorrências da série.
  - Gestão de escopo atômica: editar ou excluir ocorrências (apenas esta, esta e futuras ou todas) mantém o espelhamento de ambas as pontas sempre íntegro.
- **Atualização Sincronizada**: Alterar data, valor ou descrição em uma das pontas sincroniza a contraparte automaticamente. Excluir uma ponta remove o espelho correspondente.
- **Neutralidade Patrimonial**: No Fluxo de Caixa Global, transferências internas não distorcem as receitas ou despesas globais. Na visualização de conta individual, a transferência é computada com o detalhamento da conta de contrapartida.

### 7. Categorias e Subcategorias com Proteção de Dados
- **Hierarquia Estruturada em Dois Níveis**: Categorias Principais e Subcategorias organizadas rigorosamente em **Despesas** e **Receitas**.
- **Controle de Inclusão em Relatórios (`includeInReports`)**:
  - Opção no cadastro e edição para habilitar/desabilitar se a categoria é computada nos relatórios mensais de receitas e despesas.
  - Indicador visual com badge `"OCULTA DE RELATÓRIOS"` para categorias configuradas para não pontuar nos relatórios analíticos.
- **Prevenção de Lançamentos Órfãos**:
  - Categorias sem lançamentos exigem confirmação explícita antes de serem excluídas.
  - Categorias em uso não podem ser excluídas diretamente; o sistema abre o modal de substituição para reclassificar todos os lançamentos para outra categoria.
- **Importação e Exportação Estruturada em CSV**:
  - **Exportação com Padrão Hierárquico**: Gera arquivo CSV contendo `"Tipo"`, `"Categoria Principal"`, `"Subcategoria"` e a coluna combinada `"Categoria Completa"` formatada com o símbolo `"›"` (ex.: `"Alimentação › Bares e Restaurantes"`, `"Transportes › Combustível"`).
  - **Importação Resiliente**: Detecção automática de delimitadores (`;`, `,`, tab), suporte a formatos combinados com separadores (`›`, `>`, `/`), criação automática da categoria-pai e prevenção contra duplicatas.
- **Destaque Visual ao Passar o Mouse (*Hover Highlight*)**:
  - Feedback visual ergonômico idêntico ao extrato do livro-caixa: ao passar o mouse sobre qualquer linha de categoria ou subcategoria, a linha inteira recebe um fundo translúcido sutil com cantos arredondados e transição fluida.
- **Grid de Detalhamento dos Lançamentos por Categoria (`CategoryDrillDownDialog`)**:
  - Botão dedicado **"Lançamentos"** e pílula interativa de contagem em cada linha de categoria e subcategoria.
  - Modal com grid completo e estruturado contendo: **Conta** (com logotipo oficial), **Data** (formatada `DD/MM/AAAA` monoespaçada), **Descrição/Favorecido** (com tags de recorrência e fatura), **Categoria Completa**, **Nota/Observação** e **Valor** (colorido em verde para receitas e vermelho para despesas).
  - **Filtro de busca em tempo real**, filtro rápido de conciliação, ordenação por data, valor e descrição, atalho para editar o lançamento diretamente e **exportação em CSV** da relação exibida.

### 8. Planejamento Financeiro: Limite de Gastos Mensal e Alerta Preventivo de Orçamento
- **Metas e Tetos de Gastos por Categoria**: Definição de limites mensais por categoria de despesa em moeda base.
- **Soma Acumulada de Subcategorias**: Categorias principais que possuem subcategorias calculam e exibem automaticamente a soma acumulada das metas e dos gastos realizados.
- **Validação Preventiva de Orçamento no Cadastro de Despesas**:
  - Ao inserir, duplicar ou lançar uma despesa rápida, o sistema verifica automaticamente se a categoria possui limite mensal definido (> 0).
  - Soma todas as despesas reais acumuladas no mês da data do lançamento (lançamentos de planejamento com favorecido iniciando por "Previsão" são estritamente desconsiderados da soma) e compara com o teto planejado.
  - Se o novo lançamento ultrapassar o saldo disponível da categoria, exibe aviso detalhado (*Limite de Gastos Excedido*) com limite definido, gasto atual no mês, saldo disponível, valor do lançamento e valor excedente projetado, permitindo Cancelar ou Continuar.
  - Subcategorias sem teto individual herdam e validam contra o teto da categoria pai somando todos os gastos da família de categorias.
  - Lançamentos parcelados avaliam proporcionalmente o impacto da primeira parcela no orçamento do mês.
- **Barras de Progresso Liquid Glass**: Gradientes luminosos indicando o percentual consumido, alertas visuais para limites estourados (vermelho) e indicação do saldo disponível restante.
- **Totalizador Geral**: Resumo no rodapé com o total planejado vs. total realizado no mês.

### 9. Relatório Analítico de Fluxo de Caixa (Mensal, Trimestral, Semestral e Anual)
- **Matriz Financeira Multidimensional Completa**:
  - Visão analítica matricial consolidada de todas as receitas e despesas organizadas por categoria e subcategoria.
- **Períodos Flexíveis de Análise**:
  - **Mensal**: 12 meses do ano (`01/AAAA` a `12/AAAA`) + Total acumulado do ano.
  - **Trimestral**: 4 trimestres consolidados + Total.
  - **Semestral**: 2 semestres consolidados + Total.
  - **Anual**: Comparativo plurianual de todos os anos da base + Total histórico.
- **Linhas Analíticas de Fechamento Contábil**:
  - Subtotais automáticos por categoria principal (`Total [Categoria]`) e lançamentos diretos sem subcategoria (`[Categoria] - Não-atribuído`).
  - Linhas destacadas de `Total Rendimento` e `Total Despesas`.
  - **Rendimento menos Despesas**: Resultado operacional líquido do período (superávit em verde, déficit em vermelho).
  - **Saldo Anterior Acumulado**: Apuração matemática exata do saldo real transitado de períodos anteriores (saldos iniciais + movimentações passadas).
  - **Saldo Final Acumulado**: Consolidação do saldo em caixa/bancos ao final de cada período (`Saldo Anterior + Rendimento - Despesas`).
- **Detalhamento Interativo dos Lançamentos (Drill-Down Completo)**:
  - Ao clicar em qualquer célula de valor numérico na matriz (seja em um determinado mês, na linha de uma categoria/subcategoria ou no total geral acumulado), o OpenMoney abre instantaneamente a janela de **Detalhamento de Lançamentos** com visão estruturada dos lançamentos correspondentes.
  - Oferece **busca textual em tempo real**, filtros de **status de conciliação** (Todos, Conciliados ou Pendentes), visualização de contas/datas/favorecidos/valores, exportação em CSV e **edição direta** de qualquer lançamento com 1 clique.
- **Botão Recolher / Expandir Categorias com Persistência**:
  - Controle no cabeçalho permitindo recolher todas as subcategorias para visualização executiva ou expandir todos os detalhes analíticos com 1 clique. A preferência é memorizada para as próximas aberturas.
- **Filtros e Controles Avançados**:
  - **Filtro Multiconta por Checkbox e Agrupador por Negócio**: Permite filtrar "Todas as Contas", contas avulsas via seleção múltipla com checkboxes ou conjuntos predefinidos por Negócio (ex.: **PF**, **PJ**).
  - **Conciliação Inteligente de Transferências Multiconta**:
    - Ao selecionar múltiplas contas (ou um Negócio), transferências **entre as contas selecionadas** são automaticamente ignoradas (pois não alteram o saldo consolidado do grupo).
    - Transferências **entre contas selecionadas e contas não selecionadas** continuam sendo exibidas e computadas sob a categoria `Transferência` para conciliar rigorosamente o saldo do conjunto.
  - **Filtro de Status**: *Todos os Status*, *Apenas Conciliados* (auditoria fiscal/realizado) ou *Apenas Previstos/Futuros* (projeção orçamentária).
  - **Filtro de Regime de Data**: *Data do Lançamento* (regime de competência) vs. *Data de Pagamento da Fatura* (regime de caixa de cartões).
  - Navegador de anos (`‹ AAAA ›`), busca em tempo real e botões de **Recolher/Expandir Tudo**.
- **Layout Responsivo Calibrado**:
  - Exibição nítida a 100% nativo em resoluções Full HD (1920x1080).
  - Redimensionamento proporcional automático (escala adaptativa até 60%) em janelas ou monitores menores para manter todos os 12 meses visíveis sem cortes.
- **Exportação CSV Compatível com Excel e Planilhas**:
  - Delimitador `;`, decimais com vírgula BRL, metadados dos filtros ativos e codificação **UTF-8 com BOM** (abre perfeitamente no Excel, Numbers e Google Planilhas sem distorcer acentuação).

### 10. Relatórios e Análise Mensal
- **Exclusão de Transferências e Categorias Neutras**: Não exibe e não soma nos totais de receitas e despesas transferências entre contas e categorias marcadas como fora dos relatórios (ex.: "Transferencias (C)", "Transferencias (D)").
- **Navegação de Mês com Seletor Rápido**:
  - Cabeçalho interativo com ícone de calendário ao lado dos botões sequenciais de anterior (`‹`) e próximo (`›`), além do atalho "Hoje".
  - Popover de salto temporal em 2 cliques: seletor de anos, grade 4x3 dos 12 meses e botão "Mês Atual (Hoje)".
  - Disponível em todas as plataformas (Desktop, Web e Mobile) em `ReportsView`.
- **Cards de Métricas**: Receitas, Despesas, Saldo Líquido do Mês e **Taxa de Poupança** (*Savings Rate* percentual).
- **Distribuição Gráfica por Categoria**: Gráfico de barras proporcional com ranking e percentual de participação de cada categoria e subcategoria no total do mês.
- **Drill-down Interativo por Categoria e Subcategoria**:
  - **Clique Direto para Detalhar**: Ao clicar na linha de qualquer categoria principal ou subcategoria nas listas de Receitas ou Despesas, o sistema abre instantaneamente a janela modal com todos os lançamentos que compõem aquele valor.
  - **Filtro Contextual do Mês**: Abre automaticamente pré-filtrado para o mês ativo analisado no relatório (assegurando que o total bata no centavo com a barra de progresso), incluindo seletor rápido no cabeçalho para alternar entre o mês em questão e o histórico completo (*Todos os períodos*).
  - **Granularidade Precisa**: Clicar na categoria principal detalha todos os lançamentos dela e de suas subcategorias; clicar na subcategoria foca estritamente nos lançamentos específicos daquela subcategoria.
  - **Auditoria e Ações Rápidas**: Visualização de Conta, Data, Descrição, Categoria, Nota e Valor, com busca instantânea, filtro de conciliação, ordenação, edição direta e botão de exportação em CSV.
- **Impressão e Exportação em PDF Adaptada em 1 Página (`pdf_report_generator.dart`)**:
  - **Acesso Rápido**: Botão compacto de PDF na barra superior do relatório com suporte a salvamento direto via `NativeFilePicker` (Desktop) ou compartilhamento/download (Web e Mobile).
  - **Design Calibrado para 1 Página A4**: Layout executivo profissional (595 x 842 pt) com cabeçalho oficial OpenMoney com data/hora de emissão, cards KPI de resumo financeiro, distribuição lado a lado em 2 colunas (Receitas à esquerda, Despesas à direita) com barras de participação percentual, barra de saldo líquido final e rodapé de autenticação.

### 11. Central de Importação e Exportação (CSV, OFX e QIF — Microsoft Money 99)
- **Central Unificada (`ImportExportView`)**:
  - Acessível em **Módulos › Importação / Exportação** (atalho `Cmd/Ctrl + Option + I` no Desktop).
  - Permite escolher a conta de destino (automática pela coluna do CSV ou conta fixa selecionada).
  - **Pré-Verificação e Auto-Criação de Contas**: Examina a coluna de contas antes de importar e cria automaticamente as contas ausentes no cadastro antes de associar os lançamentos, evitando que transações de contas distintas sejam misturadas na mesma conta.
  - **Flag de Controle de Duplicidade** (*Permitir importação de lançamentos duplicados*):
    - **Desativado (Padrão de Segurança)**: Verificação instantânea $O(1)$ por chave única (`conta|data|valor|favorecido`). Ignora transações idênticas já cadastradas e informa no resumo final a quantidade de lançamentos duplicados ignorados.
    - **Ativado**: Permite importar transações idênticas caso o usuário opte por carregar deliberadamente lançamentos com mesma conta, data, valor e favorecido.
- **Exportação CSV Universal**: Por conta individual ou de todas as contas consolidadas com filtros de período (todo o período, mês específico ou intervalo personalizado início/fim), cabeçalho padrão (17 colunas multi-moeda + tags + saldo inicial), valores BRL e UTF-8 com BOM (compatível com Excel, Numbers e Google Planilhas).
- **Importação QIF do Microsoft Money 99 e Quicken**:
  - Suporte completo ao formato `.qif` clássico.
  - Decodificação resiliente com fallback para **Windows CP1252 / Latin-1**, preservando acentos e caracteres especiais originais do Money 99.
  - Reconhecimento automático de contas bancárias, cartões de crédito, dinheiro e investimentos.
  - Identificação e pré-criação automática de contrapartes em transferências entre contas no padrão `[NomeDaConta]`.
  - Relatório pós-importação detalhado com total de transações importadas, duplicatas ignoradas, novas categorias cadastradas e novas contas criadas.

### 12. Gestão da Base de Dados Local e Nuvem
- **Exibição do Nome da Base e Status Cloud**:
  - A barra superior e o rodapé da barra lateral exibem dinamicamente o modo ativo (**Local** com nome do arquivo `.json` ou **Online** com e-mail conectado no OpenMoney Cloud).
- **Gestão Completa na Interface**:
  - Alternância em 1 clique entre **Modo Local** e **Modo Online (Sync v2)** no rodapé da barra lateral (Desktop).
  - Criação de nova base local (`openmoney.json`), abertura de base existente via `NativeFilePicker`, histórico de arquivos recentes e gestão de múltiplas contas salvas no OpenMoney Cloud.
- **Sincronização Livre na Nuvem**: Suporte nativo para armazenar a base `openmoney.json` no iCloud Drive, Dropbox, Google Drive, OneDrive ou sincronizar em tempo real via OpenMoney Cloud.
- **Gravação Atômica e Limpeza de Resíduos**:
  - Gravação estritamente atômica utilizando arquivos temporários (`.tmp.<pid>`) e substituição segura (`renameSync`), imune a falhas de energia ou encerramento inesperado.
  - Descontinuação do antigo arquivo `openmoney.json.bak` solto.
- **Arquitetura de Alta Performance ($O(1)$)**:
  - Cache estruturado em memória de lançamentos por conta e por mês.
  - Transição instantânea entre contas e meses, mesmo em bases com mais de **30.000 lançamentos** e arquivos JSON de mais de 5 MB.
  - Gravação assíncrona com *debounce* de 350ms, eliminando qualquer travamento na interface do usuário.

### 13. Rotina Inteligente de Backups em ZIP com Retenção de 7+ Dias (`BackupManager`)
- **Fim da Sobrescrita do `.bak`**: O histórico é isolado em snapshots versionados e imutáveis.
- **Compressão Máxima em `.zip` (Economia de ~85% a 90%)**:
  - O JSON da base de dados é compactado nativamente em ZIP, reduzindo uma base de vários megabytes para poucas centenas de kilobytes, compatível com qualquer sistema operacional.
- **Pasta Isolada e Protegida**:
  - Localização padrão: `~/Library/Application Support/OpenMoneyNew/Backups/` (macOS) ou `%APPDATA%\OpenMoneyNew\Backups\` (Windows).
  - A pasta de trabalho da base ativa (seja no iCloud Drive, Documentos ou Dropbox) permanece 100% limpa.
- **Geração Automática de Snapshot Diário (até 4 por dia)**:
  - Ao inicializar o app ou após alterações relevantes, o sistema gera cópias de segurança compactadas (`openmoney-backup-YYYY-MM-DD.zip` ou `openmoney-cloud-[email]-backup-[YYYY-MM-DD].zip`) em segundo plano sem impactar a fluidez da interface.
- **Política de Retenção de 7+ Dias com Salvaguarda de Quantidade**:
  - Rotina automática de expurgo (`pruneBackups`): analisa os arquivos compactados e remove apenas backups antigos além da janela mínima, preservando sempre o mínimo de pontos de restauração mesmo em uso esporádico.
- **Backups Pontuais com Timestamp**:
  - Snapshots com carimbo de segundo (`YYYY-MM-DD_HHmmss`) gerados automaticamente antes de operações sensíveis (como exclusão de lançamentos em lote) e sob demanda manual pelo usuário.
- **Modal de Histórico de Backups (`Cmd/Ctrl + Shift + B`)**:
  - Acessível pelo atalho ou em **Módulos › Backups de Segurança**.
  - Exibe a lista cronológica decrescente dos arquivos `.zip` com nome do arquivo, data/hora e tamanho compactado, além dos botões **Restaurar**, **Criar Backup Agora** e **Abrir Pasta de Backups**.
- **Restauração Universal (ZIP e JSON)**:
  - O painel de restauração suporta arquivos `.zip` e `.json`. Ao restaurar no Modo Online, a base restaurada é validada e sincronizada para a nuvem com atualização imediata dos demais dispositivos.

### 14. Experiência Multiplataforma e Usabilidade
- **Menu Planejamento na Barra Superior do macOS**:
  - `Contas a Pagar e Receber` (`Cmd + Option + 5`)
  - `Fluxo de Caixa` (`Cmd + Option + 1`)
  - `Relatórios` (`Cmd + Option + 2`)
  - `Limite de Gastos` (`Cmd + Option + 3`)
  - `Categorias e Subcategorias` (`Cmd + Option + 4`)
- **Atalhos Globais no macOS**:
  - `Cmd + ?`: Abrir Ajuda e Manual do OpenMoney.
  - `Cmd + N`: Criar nova base de dados.
  - `Cmd + O`: Abrir base de dados existente.
  - `Cmd + Shift + M`: Mover/trocar localização da base.
  - `Cmd + Shift + F`: Pesquisa em toda a base de dados (Busca Global).
  - `Cmd + Shift + B`: Histórico de backups automáticos (restauração e gerenciamento de snapshots).
  - `Cmd + Option + 5`: Abrir Central de Contas a Pagar e Receber (Lembretes & Conciliação).
  - `Cmd + I`: Importar lançamentos CSV.
  - `Cmd + Option + I`: Central de importação/exportação CSV.
  - `Cmd + Shift + Q`: Importar arquivo QIF do Microsoft Money 99.
  - `Cmd + Shift + E`: Exportar backup completo (ZIP / JSON).
- **Navegação Nativa no iOS / iPadOS**: Abas dedicadas (**Contas**, **Vencimentos** com badge de pendências dinâmico, **Buscar**, **Fluxo de Caixa**, **Relatórios**, **Limite de Gastos**, **Categorias**, **Base**), suporte completo a gestos de deslizar (*swipe*), menus de contexto e integração com o seletor de arquivos nativo da Apple.

### 15. Sistema de Ajuda e Manual Integrado (Sincronizado Sempre com o README.md)
- **Menu "Ajuda" Nativo no macOS**:
  - Acesso direto pelo menu do sistema **Ajuda** ou pelo atalho `Cmd + ?` (`⌘?`).
  - Opções para abrir a janela de ajuda interativa, abrir o `README.md` no editor de texto externo e recarregar os dados do disco.
- **Sincronização Dinâmica em Tempo Real**:
  - O motor de ajuda (`HelpManager` em `lib/services/help_manager.dart`) lê o arquivo `README.md` dinamicamente do disco em tempo de execução no Desktop, fazendo fallback para o asset empacotado no bundle Flutter (`pubspec.yaml`) e para o resumo embutido (`_fallbackReadme`).
  - Qualquer alteração realizada no `README.md` reflete imediatamente na tela de ajuda através do botão "Recarregar", sem necessidade de reiniciar o aplicativo.
- **Visualizador Estruturado com Busca e Blocos Ricos**:
  - Navegação lateral por tópicos indexados (Visão Geral, Regras de Negócio, Funcionalidades, Como Compilar e Manual Completo).
  - Campo de busca instantânea filtrando tópicos e regras.
  - Renderização rica em Liquid Glass com suporte a cabeçalhos, marcadores, listas numeradas, citações e blocos de código com botão de cópia com 1 clique.
  - Acessível também pelo botão `?` no cabeçalho da barra lateral no macOS e pela aba **Base** no iOS/iPadOS.

### 16. Atualização Automática e Instalação (macOS & Windows)
- **Verificação ao Abrir e Sob Demanda**:
  - Ao iniciar, o app consulta silenciosamente se há uma versão mais nova; se não houver, nada é exibido.
  - Manualmente, use o menu **OpenMoney > Buscar Atualizações...** ou **Ajuda > Buscar Atualizações...**.
- **Janela de Atualização Disponível**:
  - Mostra versão atual, nova versão, data e as notas da versão, com os botões **Instalar e Reiniciar**, **Lembrar Mais Tarde** e **Ver no GitHub**.
  - O download exibe barra de progresso; ao concluir, o app descompacta o pacote, substitui o executável, fecha e reabre sozinho já atualizado.
- **Distribuição**:
  - Os pacotes oficiais e feeds ficam no repositório público oficial [`FSF77/openmoney-new`](https://github.com/FSF77/openmoney-new), nas pastas `downloads/macos/` e `downloads/windows/`, junto com o feed `version.json` e a seção de downloads no `README.md`.
  - A consulta ignora o cache de CDN, detectando novas versões imediatamente após a publicação.
- **Instalação Inicial ou Manual**:
  - **macOS** (Terminal):
    ```bash
    curl -fsSL https://raw.githubusercontent.com/FSF77/openmoney-new/main/install.sh | bash
    ```
  - **Windows** (PowerShell):
    ```powershell
    irm https://raw.githubusercontent.com/FSF77/openmoney-new/main/install.ps1 | iex
    ```
  - Se o macOS exibir *"OpenMoney está danificado e não pode ser aberto"* após baixar o `.zip` pelo navegador (o app não é notarizado pela Apple), execute uma única vez: `xattr -cr /Applications/OpenMoney.app`. As atualizações feitas pelo próprio app não exibem esse aviso.
- **Publicar uma Nova Versão (Fluxo Automatizado)**:
  - **Passo 1 (macOS & Web)**:
    ```bash
    ./scripts/publish_release_macos.sh [VERSÃO] ["Notas da Versão"]
    ```
    O script incrementa o build no `pubspec.yaml`, compila o app macOS e Web, gera o `.zip`, atualiza `version.json`, `install.sh` e atualiza automaticamente os links de download no `README.md` do GitHub.
  - **Passo 2 (Windows)**:
    ```cmd
    scripts\publish_release_windows.bat
    ```
    O script sincroniza com `git pull origin main`, compila o binário Windows, gera o `.zip`, atualiza a chave `"windows"` no `version.json`, atualiza automaticamente os links de download no `README.md` e faz push com tag `v${VERSION}-windows`.

### 17. OpenMoney Coletor Mobile (PWA) e Rotina de Entrada Rápida na Rua
- **Acesso pelo Navegador do Smartphone**:
  - **OpenMoney Coletor (Entrada Rápida + Scanner OCR)**: [https://fsf77.github.io/openmoney-new/coletor/](https://fsf77.github.io/openmoney-new/coletor/)
- **Instalação como PWA no iOS**:
  - No Safari do iPhone, abra o endereço do Coletor, toque no botão de **Compartilhar** e selecione **"Adicionar à Tela de Início"**. O app funciona em tela cheia como aplicativo nativo, com suporte offline via Service Worker.
- **Fluxo do Dia a Dia**:
  1. No primeiro acesso, toque em **Trocar** e selecione o seu `openmoney.json` uma única vez.
  2. Ao fazer uma compra na rua, toque em **📷 Escanear Recibo** ou **✍️ Novo Lançamento**.
  3. No final do dia ou da semana, toque em **Exportar para o Mac** e salve o `openmoney_inbox.json` no iCloud Drive, AirDrop ou pasta compartilhada.
  4. No Mac, acione **`Cmd + Option + M`** para revisar e incorporar todos os novos lançamentos à sua base com 1 clique.

### 18. Dashboard Geral e Cockpit Executivo (`DashboardOverviewView`)
- **Cockpit Central de Saúde Financeira**:
  - Grid responsivo de 1 a 3 colunas alinhadas pelo topo.
  - Reordenação interativa dos cards com botões de navegação lateral (`←` e `→`).
  - Saudação temporal adaptativa no cabeçalho e data extensa.
- **Cards Integrados (Desktop, Web e Mobile)**:
  1. **Patrimônio Consolidado**: 3 blocos proporcionais (Saldo Real, Previsto no Mês e Previsto no Ano), com modo de privacidade estritamente isolado (botão de olho).
  2. **Contas**: Saldos bancários ativos (excluindo cartões e investimentos/poupança) com detalhamento de **Saldo Real** e **Previsto do Mês**, seguindo estritamente a hierarquia da barra lateral e com filtro de saldo zero.
  3. **Investimentos & Poupança**: Consolida contas de Investimento, Poupança, Caixinha e Cofrinhos (com valor atualizado de carteira + caixa livre).
  4. **Faturas de Cartão de Crédito**: Exibição individual dos cartões com indicação do **Valor da Fatura** e do **Conciliado**, além das datas de fechamento e vencimento.
  5. **A Pagar & A Receber (Radar de Vencimentos)**: Lançamentos próximos com quitação rápida em 1 clique e atalho para o extrato.
  6. **Gastos por Categoria**: Top 5 categorias do mês atual (`nov/26`), com exclusão rigorosa de transferências e total real de despesas.
  7. **Ações Rápidas**: Grade de chips direcionando para os módulos do sistema.

### 19. Central de Ajustes & Personalização (`SettingsView`)
- **Painel Centralizado de Parâmetros**:
  - **Inicialização**: Abertura padrão no Dashboard Geral, na Última Conta ou em uma Conta Específica (`startupView`).
  - **Dashboard**: Ativação/desativação de cada widget, filtro de contas ativas, ocultação de contas com saldo R$ 0,00 e antecedência em dias do radar.
  - **Lançamentos & Extratos**: Direção padrão da ordenação cronológica por data (Crescente ou Decrescente) e exibição da barra rápida inline.
  - **Aparência e Tipografia**: Tema Claro/Escuro, 6 paletas de destaque, *Liquid Glass* vs. *Flat Clean*, modo *Mini Rail* e escala tipográfica.
  - **IA, MCP & Segurança**: Configuração de provedores de IA (BYOK/Cloud/Prompt Bridge), Servidor MCP / tokens OAuth, Passkeys e bloqueio biométrico.
  - **Integridade da Base**: Informações de versão CalVer, build e schema `v: 7`.

### 20. Reorganização dos Módulos e Ordenação por Data com 1 Clique
- **Barra Lateral Otimizada**:
  - Dashboard Geral posicionado no topo, logo acima de "+ Novo Lançamento".
  - Botão "+ Novo Lançamento" com texto alinhado à esquerda.
  - Seções colapsáveis **PLANEJAMENTO** e **MÓDULOS** (Categorias, Tags, Favorecidos, Ajustes & Personalização, Gestão de Contas, Backups de Segurança, Logs de Alterações, Importação / Exportação, Cloud & Sincronização, Excluir Lançamentos).
- **Ordenação por Data nos Extratos**:
  - No extrato da conta, clique no cabeçalho **"DIA"** para alternar a ordem entre crescente e decrescente, com indicação visual por seta (`↑` / `↓`).
  - No Extrato Geral Consolidado, botão dedicado de ordenação na barra superior.
  - Matemática dos saldos diários e fechamentos rigorosamente preservada.
- **Navegação Mobile / Telas Compactas**:
  - Abertura direta no Dashboard Geral em telas estreitas, botão Dashboard na barra superior e botão circular compacto com `+` no cabeçalho.

### 21. Sistema de Tags (`#tags`), Filtros Combináveis e Edição em Massa
- **Tela Dedicada de Tags**: Acessível no menu lateral abaixo de Categorias (e em `Mais > Tags` no iOS), com botão `+` / `Nova Tag`, busca, contagem de lançamentos, renomeação em massa, exclusão e **drill-down ao clicar na linha** reutilizando a tela de detalhamento de lançamentos das Categorias.
- **Criação Inline no Lançamento**: Campo de Tags nas telas de criação, edição e cópia de lançamentos que converte texto em chips `#tag` ao digitar vírgula (`,`) ou pressionar `Enter`, com sugestões clicáveis das tags existentes.
- **Exibição e Relatórios**: Chips `#tag` exibidos nas linhas de **Lançamentos Gerais** e **Extrato de Conta/Cartão**, filtro de **Tags** na tela de **Relatórios** (mensal e anual) e coluna `Tags` na exportação CSV.
- **Filtros Avançados e Edição em Lote (Lançamentos Gerais)**: Filtros combináveis de **Categoria**, **Tag**, **Tipo** e **Conciliação**, modo de seleção múltipla com barra contextual (contagem, soma líquida, selecionar todos, conciliar/pendente rápido, excluir em lote) e modal de **Edição em Lote** com seleção individual de campos. Veja os guias: [Guia de Tags](docs/manual/guia-tags.md) e [Guia de Edição em Massa](docs/manual/guia-edicao-em-massa.md).
- **Otimização do Cabeçalho Mobile em Lançamentos Gerais**: Botão de alternância (`Icons.tune` / `Icons.expand_less`) ao lado do botão `+` no cabeçalho mobile (idêntico à tela de extrato), permitindo recolher todos os filtros e ferramentas secundárias e manter visíveis apenas o resumo de KPIs e o seletor temporal (Dia/Mês/Ano), liberando espaço total para a listagem dos lançamentos, com indicador compacto de filtros ativos e atalho "Limpar".

### 22. Blindagem de Cache Cloud, Inicialização Segura e Proteção Anti-Wipe (>10MB)
- **Isolamento Atômico de Cache por Conta**: No Desktop e Mobile, os snapshots offline da nuvem são gravados em arquivos individuais por usuário (`cloud_cache/`), separados do registro leve de metadados (`sync_kv_store.json`), utilizando gravação atômica por arquivo temporário (`.tmp` + `rename`) para impedir qualquer corrupção durante atualizações do aplicativo.
- **Inicialização Síncrona & Tela de Carregamento Cloud**: O aplicativo inicializa sessão e cache sincronamente antes do primeiro frame e exibe obrigatoriamente a tela de sincronização Cloud enquanto o snapshot remoto não for carregado e validado (`!hasLoadedRemoteState`), eliminando exibições zeradas transitórias em bases extensas (`>10MB`).
- **Descarte Automático de Cache Envenenado e Guarda Anti-Wipe em 3 Camadas**:
  - Caches locais vazios (`txs.isEmpty` e conta padrão `'a1'` zerada) para contas com `revision > 1` são rejeitados e limpos no `boot()`, forçando download completo com até **3 retentativas**.
  - Deltas recebidos antes do carregamento do snapshot base nunca marcam a base como carregada e disparam `forceFullPull: true`.
  - O motor de sincronização (`SyncEngine`), o cliente REST (`CloudSyncService`) e o servidor Cloudflare (`PUT /api/db`) bloqueiam qualquer compactação ou envio vazio não forçado sobre bases populadas (incluindo barreira mínima de **50 KB** para bases `chunked:*` no D1).
  - Ao desconectar a base local (`disconnectLocalDatabase`), o motor de sincronização é imediatamente encerrado (`stop()`).

### 23. Autopreenchimento Inteligente, Sugestões Preditivas e Ações Rápidas de Extrato
- **Botões Rápidos no Cabeçalho do Extrato**: Quando a barra rápida de inserção estiver oculta, três botões de ação rápida (**− Despesa**, **+ Receita** e **⇄ Transferência**) são exibidos no cabeçalho ao lado do ícone de edição da conta, abrindo o modal com o tipo correto já pré-selecionado.
- **Autopreenchimento Imediato em Transferências**: Ao selecionar a opção de transferência, o campo de favorecido recebe automaticamente a descrição `"Transferência"`, suprimindo o histórico de compras e autocompletar irrelevante.
- **Sugestões Preditivas Filtradas por Tipo, Sem Previsões e Sem Números de Parcela**: Ao digitar a descrição, despesas buscam e sugerem exclusivamente lançamentos de despesas anteriores, enquanto receitas buscam exclusivamente lançamentos de receitas anteriores. Lançamentos de previsões orçamentárias (`"Previsão..."`) são estritamente excluídos, e numerações de parcelas em históricos antigos (ex.: `"Amazon 1/3"`, `"Logitech Mouse Bluetooth 8/12"`, `"Mercado Livre 7/24"`, `"(1/12)"`) são removidas automaticamente para sugerir apenas o nome limpo.
- **Parâmetros Configuráveis em Ajustes (`SettingsView`)**:
  - **Janela de Histórico**: Definição do intervalo de busca de sugestões (*Últimos 30 dias*, *60 dias*, *90 dias (padrão)*, *3 meses*, *6 meses*, *1 ano* ou *Todo o histórico*).
  - **Escopo de Sugestão**: Opção de preencher apenas *Favorecido e Categoria (padrão)* ou preencher *Favorecido, Categoria e Conta*.
- **Hierarquia Visual na Edição em Lote**: No seletor de categorias do modal de edição em massa, as subcategorias são apresentadas com recuo visual e prefixo `↳` para máxima clareza.
- **Busca Resiliente de Logos Bancários**: Campo de pesquisa com controlador persistente, garantindo que o filtro de busca de bancos permaneça ativo durante a digitação.

### 24. Saldo Inicial no CSV, Exportação/Importação de Contas, Máscara Automática de Data e Calculadora Integrada
- **Saldo Inicial no CSV de Lançamentos**: A exportação de extrato em CSV inclui automaticamente um lançamento de abertura com descrição `"SALDO INICIAL"`, categoria vazia `""` e conciliação `"Sim"` para contas com saldo inicial diferente de zero (positivo ou negativo), garantindo que a soma em planilhas externas reflita o saldo real bancário.
- **Central de Exportação e Importação de Contas em CSV**: Exporta e importa o cadastro completo de contas bancárias e cartões com todos os atributos: ID, Nome, Tipo, Saldo Inicial, Moeda, Favorita, Inativa, Entidade/Negócio, Código Banco, Agência, Conta Corrente, Observações, Saldo Mínimo, Logo, Dia Fechamento, Dia Vencimento, Conta Pagamento Fatura e Atalhos Apple Wallet.
- **Máscara Automática de Data (`DateInputFormatter`)**: Inserção dinâmica da barra (`/`) após 2 dígitos e após 4 dígitos em todos os campos de data do aplicativo, suportando apagamento fluido por backspace e formatação instantânea de colagens de 8 dígitos.
- **Calculadora e Avaliação Matemática em Campos de Valor**:
  - **Avaliação Automática**: Permite digitar operações matemáticas diretamente no campo de valor (ex.: `10 + 10`, `150 / 3`, `80,50 * 2`). Ao pressionar `Enter` ou mudar de campo, o resultado é calculado e formatado automaticamente.
  - **Mini Calculadora Integrada**: Ícone de calculadora (`Icons.calculate_outlined`) no campo de valor que abre um modal com teclado numérico, operadores aritméticos, parênteses, preview dinâmico do resultado e botão para aplicar.
- **Limpeza Visual e Compactação no Dashboard**: Remoção dos cabeçalhos textuais redundantes no card de Contas (mantendo a ordenação por favoritas primeiro) e compactação das datas de faturas de cartão de crédito no formato `dd/mm/aa`.

### 25. Proteção de Dados e Isolamento em Testes Automatizados (Zero-Impact Guard)
- Redirecionamento transparente do diretório de armazenamento e do arquivo `config.json` para sandboxes temporárias durante a execução de testes automatizados (`Platform.environment['FLUTTER_TEST']`), blindando permanentemente a máquina de desenvolvimento e bases locais/nuvem contra perdas ou corrupções acidentais.

### 26. Otimização de Visibilidade e Ergonomia Mobile & Desktop
- **Cards de Valores com Escala Automática (`FittedBox`)**: Os cards de resumo financeiro em **Lançamentos Gerais**, **Previsões**, **Contas a Pagar e Receber**, **Compras Parceladas** e **Relatório** redimensionam a fonte proporcionalmente em telas pequenas, eliminando o corte de números com `...`.
- **Lançamentos Gerais e Previsões em Linhas Distintas**:
  - Na lista de **Lançamentos Gerais** no mobile, o ícone e o nome da conta ficam na primeira linha e a descrição do lançamento fica em sua própria linha abaixo, garantindo leitura completa.
  - Na tela de **Previsões**, a descrição da previsão e o nome da conta (junto à tag `ESGOTADA`) ficam em linhas separadas, impedindo qualquer sobreposição com os valores e botões de ação.
- **Cloud & Sincronização Compacta**:
  - O cabeçalho do modal exibe apenas o título principal quando conectado, concentrando os dados da sessão ativa exclusivamente no card da conta.
  - No card da **Conta Ativa**, os dados da conta e o botão **Desconectar Conta (Logout)** ficam em linhas separadas.
  - No card **Alternar entre Contas e Bases**, o nome e o e-mail de cada conta ficam em linhas distintas e os botões de ação no cabeçalho (**Ordenar A-Z**, **Desconectar Todas**, **Conectar Outra Conta** e **+ Criar Nova Conta/Base**) exibem apenas ícones com `tooltip` de ajuda.
- **Tela Sobre Enxuta**: Layout responsivo sem estouro lateral de textos e sem exibição da linha técnica de Base de Dados.
- **Contas a Pagar/Receber e Compras Parceladas Organizadas**: Cabeçalhos sem corte de texto (com botão de detecção de recorrências IA compacto em ícone com tooltip e filtros padronizados com rótulo flutuante `Antecedência` e `Contas`) e relação de itens no mobile estruturada em 3 linhas limpas (1. Badge de status/parcela + Conta; 2. Descrição completa; 3. Vencimento e Categoria).
- **Investimentos e Detalhe de Ativos no Mobile**: Ao abrir um ativo na carteira, o título e nome do ativo ocupam toda a largura superior com os botões **Ativo** e **+ Operação** posicionados logo abaixo; a lista de movimentações e operações exibe Tipo/Data e Valor na primeira linha, Corretora na segunda e Quantidade/Unitário/Observação ao lado dos ícones compactos de ação na linha inferior.
- **Tela Relatório Otimizada**: Cabeçalho limpo (exibindo apenas a moeda) e filtros de Conta, Tag e Status de Conciliação recolhíveis sob o botão de filtro (`Icons.tune`) no mobile, liberando espaço vertical imediato para os indicadores e categorias.

### 27. Validação Estrita de Datas, Alertas de Janela Temporal e Teclado Numérico Mobile (ADR 034)
- **Bloqueio de Datas Inválidas**: O formatador automático (`DateInputFormatter`) impede a digitação de dias superiores a `31`, meses superiores a `12` e dias inválidos de fevereiro durante a digitação, enquanto o validador de calendário (`validateTransactionDate`) bloqueia o salvamento de qualquer data inexistente (ex.: `31/02/2026`, `31/04/2026`, `29/02/2025`).
- **Alerta Preventivo de Janela Temporal**: Caso a data informada seja **anterior a mais de 30 dias** ou **posterior a mais de 12 meses** da data atual, o aplicativo exibe um aviso visual abaixo do campo e abre um diálogo de confirmação (*"Corrigir Data"* / *"Salvar Mesmo Assim"*) antes de persistir o lançamento, evitando inclusões acidentais em datas erradas.
- **Teclado Numérico Direto em Dispositivos Móveis**: Em smartphones, iPads e tablets (nativo e Web PWA), tocar nos campos de **Data** (`TextInputType.number`) ou **Valor** (`TextInputType.numberWithOptions(decimal: true)`) abre diretamente o teclado numérico do sistema em vez do teclado alfanumérico.

### 28. Servidor MCP Remoto, OAuth 2.1 e Integração com Agentes de IA Externos (ADR 036)
- **Model Context Protocol (MCP) sobre Streamable HTTP**: Conexão padronizada para assistentes externos modernos (**ChatGPT**, **Claude Desktop**, **Claude Web**, **Google Gemini**, **Cursor**, **LM Studio**, **Claude Code** e agentes autônomos) hospedada na borda do Cloudflare Pages Functions (`/api/mcp`).
- **Autodescoberta OAuth 2.1 (Conexão 1-Clique)**: Implementação das especificações RFC 9728 (`/.well-known/oauth-protected-resource`), RFC 8414 (`/.well-known/oauth-authorization-server`), RFC 7591 (Dynamic Client Registration) e PKCE `S256` com parâmetro `iss` (RFC 9207), permitindo vincular o ChatGPT sem inserção manual de chaves.
- **Tokens de API Bearer com Hash SHA-256**: Geração de chaves `opm_live_...` salvas no Cloudflare D1 exclusivamente sob hash SHA-256, com confirmação obrigatória de revogação na UI e invalidação em tempo real.
- **Trilha de Auditoria e Anti-Wipe**: Ações de inclusão ou edição via IA recebem o marcador `[MCP Remoto]` nos logs do sistema. Salvaguardas anti-wipe garantem operações unitárias por ID e impedem qualquer exclusão ou sobregravação indevida da base.
- **Cálculo Determinístico de Saldos**: Separação clara entre **Saldo Atual do Dia (Conciliado)** (apenas lançamentos conciliados até a data de hoje, idêntico ao extrato do banco) e **Saldo Previsto no Mês** (projeção matemática incluindo pendências).
- **Paridade Completa com Investimentos**: Consulta de posições, operações, Fundos CVM (*Come-cotas* e IOF/IR), Previdência Privada (`PGBL`/`VGBL`) e pesquisa de ativos/títulos no mercado via `openmoney_search_market_assets`.

---

## 📁 Estrutura do Projeto

```text
OpenMoneyFlutter/
├── pubspec.yaml                     # Dependências Dart/Flutter, assets e versão+build
├── wrangler.toml                    # Configuração Cloudflare Pages & D1 Database
├── version.json                     # Feed oficial de versão e hashes SHA-256 (macOS, Windows, Web)
├── install.sh / install.ps1 / .bat  # Instaladores rápidos via Terminal / PowerShell / CMD
├── lib/
│   ├── main.dart                    # Entry point, atalhos de URL, tema e bootstrap síncrono
│   ├── models/
│   │   ├── openmoney_models.dart    # Modelos canônicos Schema v: 7, faturas (ik) e serialização JSON
│   │   ├── prediction_models.dart   # Estruturas de controle e abatimento de previsões
│   │   ├── investment_models.dart   # Ativos, operações, planos de aporte e indicadores de mercado
│   │   └── agenda_models.dart       # Modelos e totalizadores da Agenda Financeira
│   ├── store/
│   │   ├── money_store.dart         # MoneyStore (estado global híbrido Local/Cloud, índices O(1), boot/save)
│   │   ├── money_store_accounts.dart       # Consultas, saldos, contas, cartões e faturas
│   │   ├── money_store_cloud_backup.dart   # Cloud Sync v2, troca Local ↔ Cloud e backups ZIP
│   │   ├── money_store_investments.dart    # Carteira de investimentos e planos de aporte mensal
│   │   ├── money_store_planning.dart       # Orçamento, previsões inteligentes e contas a pagar/receber
│   │   ├── money_store_preferences.dart    # Persistência de config.json, tema, IA, privacidade e UI
│   │   ├── money_store_reports_io.dart     # Relatório mensal, importadores/exportadores e busca global
│   │   ├── money_store_taxonomy.dart       # Categorias, tags, edição em massa e catálogo de favorecidos
│   │   └── money_store_transactions.dart   # Ações de lançamentos, transferências, parcelas e recorrências
│   ├── services/
│   │   ├── sync_engine.dart         # Motor Sync v2 granular por registro, outbox offline, WebSocket e Anti-Wipe
│   │   ├── cloud_sync_service.dart  # Cliente REST Cloudflare (Auth 2FA, snapshots Gzip, backups na nuvem, logs D1)
│   │   ├── cash_flow_engine.dart    # Motor matricial de Fluxo de Caixa (diário, mensal, trimestral, semestral, anual)
│   │   ├── ofx_reconciliation_service.dart # Parser OFX 1.x/2.x e motor de conciliação bancária e de faturas
│   │   ├── importers_exporters.dart # Importação/Exportação CSV (17 colunas + contas), QIF (Money 99) e Coletor Mobile
│   │   ├── investment_engine.dart   # Motor de Preço Médio, lucro realizado, IR regressivo e proventos
│   │   ├── investment_quote_service.dart # Cotações online (B3/Exterior, BCB CDI/Selic/IPCA e Cripto)
│   │   ├── b3_import_service.dart   # Importação de planilhas B3 (.xlsx/.csv)
│   │   ├── ai_assistant_service.dart # Assistente IA multi-provedor (Gemini, OpenRouter, Claude, ChatGPT, Apple Intelligence)
│   │   ├── financial_insights_engine.dart # Motor determinístico local para análise de gastos e faturas
│   │   ├── analytics_engine.dart    # Cálculos do Dashboard de Gráficos (fl_chart)
│   │   ├── agenda_engine.dart       # Motor de projeção da Agenda / Calendário Financeiro
│   │   ├── passkey_auth_service.dart # Autenticação sem senha via Passkeys / WebAuthn / FIDO2
│   │   ├── biometric_service.dart   # Bloqueio biométrico opcional (Touch ID, Face ID, Windows Hello)
│   │   ├── backup_manager.dart      # Backups automáticos em ZIP (até 4 snapshots diários, retenção de 7+ dias)
│   │   ├── pdf_report_generator.dart # Geração vetorial de Faturas, Extratos, Investimentos e Relatórios em PDF A4
│   │   ├── currency_rate_service.dart # Cotações multi-moeda (AwesomeAPI + histórico PTAX Banco Central)
│   │   ├── local_ocr_service.dart   # OCR nativo local (Apple Vision/PDFKit no macOS e Windows.Media.Ocr)
│   │   ├── gemini_receipt_service.dart # Extração multimodal de comprovantes via Google Gemini Flash (BYOK)
│   │   ├── date_validator.dart      # Máscara automática, validação estrita de calendário e janela temporal
│   │   ├── math_expression_evaluator.dart # Avaliação aritmética inline nos campos de valor
│   │   ├── category_icon_registry.dart # Registro de ícones vetoriais e cores semânticas das categorias
│   │   ├── audit_log_manager.dart   # Registro e sincronização de logs de auditoria
│   │   ├── help_manager.dart        # Leitor e indexador dinâmico do README.md para a Ajuda integrada
│   │   └── update_service.dart      # Auto-Update in-place com verificação SHA-256 para macOS e Windows
│   └── ui/
│       ├── app_shell.dart           # Shell responsivo Desktop/Web/Mobile, barra lateral, Mini Rail e menus
│       ├── theme/                   # Design System Liquid Glass / Flat Clean e 6 paletas de destaque
│       ├── views/                   # Telas principais (Dashboard, Extrato, Lançamentos, Investimentos, Gráficos, etc.)
│       ├── modals/                  # Modais de lançamento, conciliação OFX, ajustes, conta Cloud, edição em lote, etc.
│       └── widgets/                 # Componentes visuais reutilizáveis
├── functions/api/[[route]].js       # Backend Cloudflare Pages Functions (API REST, Auth, MCP/OAuth, D1, Anti-Wipe Guard)
├── cloudflare/sync-worker/          # Cloudflare Worker & Durable Object (UserSyncRoom WebSocket realtime)
├── coletor/                         # OpenMoney Coletor Mobile PWA (legado / uso residual — entrada rápida offline + OCR)
├── docs/                            # Documentação oficial (ADRs 001-042, Arquitetura, Dicionário de Dados e Manuais)
├── scripts/                         # Scripts automatizados de build e publicação (macOS, Windows e Web)
└── test/                            # Suíte de testes automatizados de regras contábeis e sincronização
```

---

## 🛠️ Tecnologias Utilizadas

- **Framework & Linguagem**: Flutter 3.x / Dart 3.x (Compilação nativa `arm64`/`x64` para macOS e Windows, e Web PWA responsivo para desktop e mobile).
- **Design System**: Liquid Glass & Flat Clean adaptativo com 6 paletas de destaque, modo claro/escuro e suporte a Lista Diária e Datagrid Contínua.
- **Cloud & Sincronização em Tempo Real (Sync v2)**: Cloudflare Pages Functions, Cloudflare D1 (SQLite distribuído), Cloudflare Durable Objects (WebSockets em tempo real), criptografia `AES-256-GCM` por usuário (`HKDF-SHA256`) e compressão binária Gzip.
- **Armazenamento Local e Performance**: JSON Schema `v: 7` atômico com indexação em memória $O(1)$, salvamento assíncrono com *debounce* de 350ms e cache isolado `cloud_cache/`.

---

## 📚 Documentação Oficial do Ecossistema (`docs/`)

- [📋 Histórico de Versões (CHANGELOG.md)](CHANGELOG.md)

### Arquitetura e Dados (`docs/architecture/`)
- [Compilado de Engenharia, Regras de Negócio e Funcionalidades](docs/architecture/compilado-do-sistema.md)
- [Diagrama Completo da Arquitetura OpenMoney Flutter](docs/architecture/diagrama-arquitetura-flutter.md)
- [Dicionário de Dados Completo (Schema v: 7)](docs/architecture/dicionario-de-dados.md)
- [Relatório de Comparação Técnica e Paridade Multi-Stack](docs/architecture/relatorio-comparacao-paridade.md)

### Apresentação Comercial (`docs/apresentacao/`)
- [Apresentação Interativa do OpenMoney (HTML, 14 slides)](docs/apresentacao/openmoney-apresentacao.html)
- [Base de Demonstração para Prints (`openmoney-demo.json`, gerada por `scripts/gerar_base_demo.py`)](docs/apresentacao/openmoney-demo.json)

### Guias e Manuais do Usuário (`docs/manual/`)
- [❓ Perguntas Frequentes (FAQ Completo do OpenMoney)](docs/manual/faq.md)
- [Guia do Usuário: Boas-Vindas e Primeiros Passos](docs/manual/guia-boas-vindas.md)
- [Guia do Usuário: Abas de Bases e Contas no Desktop](docs/manual/guia-abas-de-bases.md)
- [Guia do Usuário: Agenda e Calendário Financeiro](docs/manual/guia-agenda-financeira.md)
- [Guia do Usuário: Assistente Financeira com IA (Gemini, Claude, ChatGPT, Apple Intelligence e Siri)](docs/manual/guia-assistente-ia.md)
- [Guia do Usuário: Atualizações do Sistema, Versionamento por Data (CalVer) e Releases](docs/manual/guia-atualizacao-e-versionamento.md)
- [Guia do Usuário: Preenchimento Automático (Autofill), Chaves-senha (Passkeys) e Bloqueio Biométrico](docs/manual/guia-autofill-passkeys-e-biometria.md)
- [Guia do Usuário: Carteira de Investimentos (Ações, FIIs, Renda Fixa, Tesouro, Fundos CVM, Previdência e Cripto)](docs/manual/guia-investimentos.md)
- [Guia do Usuário: Catálogo e Seletor de Favorecidos](docs/manual/guia-favorecidos.md)
- [Guia do Usuário: Conciliação Bancária e de Faturas via Extrato OFX](docs/manual/guia-conciliacao-bancaria-ofx.md)
- [Guia do Usuário: Contas Multi-Moeda, Câmbio e Cotações Históricas](docs/manual/guia-multi-moeda-e-cambio.md)
- [Guia do Usuário: Controle de Empresa (PJ), Simples Nacional (DAS) e Fator R](docs/manual/guia-empresa-simples-nacional-e-das.md)
- [Guia do Usuário: Dashboard Geral, Cockpit e Central de Personalização](docs/manual/guia-dashboard-e-personalizacao.md)
- [Guia do Usuário: Filtros Avançados e Edição em Massa (Lote)](docs/manual/guia-edicao-em-massa.md)
- [Guia do Usuário: Gestão e Acompanhamento de Previsões Orçamentárias](docs/manual/guia-gestao-de-previsoes.md)
- [Guia do Usuário: Importação e Exportação (CSV, OFX e Contas)](docs/manual/guia-importacao-e-exportacao-csv-ofx.md)
- [Guia do Usuário: Inteligência Tributária e IRPF](docs/manual/guia-inteligencia-tributaria-e-irpf.md)
- [Guia do Usuário: Lançamentos Parcelados e Transferências Recorrentes](docs/manual/guia-lancamentos-e-transferencias-recorrentes.md)
- [Guia do Usuário: Limite de Gastos e Alerta Preventivo de Orçamento](docs/manual/guia-limite-de-gastos-e-alertas.md)
- [Guia do Usuário: Servidor MCP Remoto & Agentes de IA Externos (ChatGPT, Claude, Gemini, Cursor e LM Studio)](docs/manual/guia-servidor-mcp-e-ia.md)
- [Guia do Usuário: Sincronização em Tempo Real (OpenMoney Cloud — Sync v2)](docs/manual/guia-sincronizacao-cloud.md)
- [Guia do Usuário: Sistema de Tags (`#tags`)](docs/manual/guia-tags.md)

### Decisões de Arquitetura (`docs/adr/`)
- [ADR 001: Adoção do Schema v: 7 como Padrão Unificado Multi-Stack](docs/adr/001-schema-v7-adoption.md)
- [ADR 002: Histórico de Versões do Schema e Alinhamento de Versão Padrão](docs/adr/002-schema-default-version.md)
- [ADR 003: Estratégia e Implementação da Vigência de Fatura (`isVigenteInvoice`)](docs/adr/003-is-vigente-invoice-strategy.md)
- [ADR 004: Conciliação e Quitação Automática de Faturas de Cartão (`syncCards`)](docs/adr/004-card-invoice-settlement.md)
- [ADR 005: Cálculo de Contas a Pagar e Faturas Vencidas (`dueBillItems`)](docs/adr/005-due-bill-overdue-calculation.md)
- [ADR 006: Síntese de Auditoria Técnica e Resolução de Divergências Multi-Stack](docs/adr/006-divergence-summary.md)
- [ADR 007: Arquitetura de Importação de Comprovantes via OCR Nativo e IA Multimodal (BYOK)](docs/adr/007-receipts-ocr-ai-import.md)
- [ADR 008: Arquitetura do Coletor Mobile PWA, Automação via Atalhos do iOS e Resolução de Contas em 4 Níveis](docs/adr/008-coletor-smart-account-ios-automation.md)
- [ADR 009: Padronização de Design System, Visibilidade de Patrimônio e Fluxo de Novo Lançamento](docs/adr/009-design-system-patrimony-and-transaction-flow.md)
- [ADR 010: Rotina de Abatimento de Previsões Orçamentárias (`adjustPredictions`) — Modos por Mês e por Fatura de Cartão](docs/adr/010-smart-predictions-offset-modes.md)
- [ADR 011: Arquitetura Web Multiusuário Cloudflare e Manutenção do Modo Tradicional Local no Desktop](docs/adr/011-web-multiuser-cloudflare-architecture.md)
- [ADR 012: Design Responsivo Mobile Web e Otimização para Telas Estreitas](docs/adr/012-mobile-responsive-web-design.md)
- [ADR 013: Motor de Sincronização Granular por Registro em Tempo Real (Sync v2)](docs/adr/013-realtime-record-sync.md)
- [ADR 014: Arquitetura Híbrida Desktop (Local ↔ Nuvem), Backups de Segurança Locais e Logs de Auditoria Online](docs/adr/014-desktop-hybrid-sync-audit-and-safety-backups.md)
- [ADR 015: Hardening de Segurança Web, Proteção Anti-Força-Bruta D1, Isolamento de Segredos e Mitigação de Ataques](docs/adr/015-web-and-d1-security-hardening.md)
- [ADR 016: Tela Consolidada de Lançamentos de Todas as Contas, Filtro Temporal e Resolução por Fatura](docs/adr/016-consolidated-transactions-view.md)
- [ADR 017: Modernização de UI/UX Desktop & Web, Central de Ajustes, Dashboard Customizável, Mini Rail, Datagrid e Paridade Multi-Stack](docs/adr/017-desktop-web-ui-dashboard-and-customization.md)
- [ADR 018: Arquitetura Multi-Moeda, Câmbio em Transferências e Cotações Históricas](docs/adr/018-multi-currency-and-historical-rates.md)
- [ADR 019: Paridade Integral do Modo Online e Sync v2 no OpenMoney Swift (macOS e iOS)](docs/adr/019-swift-cloud-sync-v2-parity.md)
- [ADR 020: Tela Dedicada de Gestão de Previsões e Retenção de Previsões Esgotadas com Saldo Zerado](docs/adr/020-predictions-management-view-and-zero-balance-retention.md)
- [ADR 021: Verificação Ativa de Limite de Gastos (Budget Excess Warning) na Inserção de Lançamentos](docs/adr/021-budget-limit-verification-on-transaction-entry.md)
- [ADR 022: Padronização Visual Integral da Cor de Destaque, Eliminação de Resíduos Lilases do M3 e Otimização do Fluxo de Lançamentos e Extratos](docs/adr/022-complete-accent-color-standardization-and-entry-flow-optimizations.md)
- [ADR 023: Sistema de Tags nos Lançamentos, Filtros Avançados e Edição em Massa](docs/adr/023-tags-and-batch-transaction-editing.md)
- [ADR 024: Aperfeiçoamento do Modal de Detalhe de Lançamentos (Drill-Down), Filtro de Conciliação e Limpeza Visual](docs/adr/024-drill-down-reconciliation-filter-and-ui-cleanup.md)
- [ADR 025: Persistência Local do Key-Value Store de Sincronização (sync_kv_store.json) e Paridade Multiplataforma](docs/adr/025-sync-kv-store-local-persistence.md)
- [ADR 026: Paridade de Transferências Recorrentes Automáticas](docs/adr/026-recurring-transfers-parity.md)
- [ADR 027: Conciliação Bancária e de Faturas de Cartão via Arquivo OFX](docs/adr/027-ofx-bank-and-invoice-reconciliation.md)
- [ADR 028: Seletor de Fatura na Barra de Inserção Rápida de Cartão de Crédito](docs/adr/028-quick-entry-invoice-selector-parity.md)
- [ADR 029: Descontinuação da Stack Swift e Unificação Oficial na Stack Flutter Multiplataforma](docs/adr/029-swift-deprecation-and-flutter-single-stack-unification.md)
- [ADR 030: Assistente Financeira Multi-Provedor com IA (Gemini, Claude, ChatGPT, Apple Intelligence e Siri)](docs/adr/030-ai-assistant-multi-provider-and-siri.md)
- [ADR 031: Isolamento de Armazenamento em Ambiente de Testes e Proteção do Config.json Real](docs/adr/031-test-environment-storage-isolation-and-config-guard.md)
- [ADR 032: Filtros de Sugestão de Favorecido por Tipo e Escopo Configurável](docs/adr/032-payee-suggestion-filters-and-configurable-scope.md)
- [ADR 033: Saldo Inicial no CSV, Exportação/Importação de Contas, Máscara de Data e Calculadora Integrada](docs/adr/033-csv-opening-balance-accounts-auto-date-calculator.md)
- [ADR 034: Validação Estrita de Datas, Alertas de Janela Temporal e Exclusão de Previsões no Autocompletar](docs/adr/034-date-validation-range-warnings-and-prediction-payee-exclusion.md)
- [ADR 035: Dashboard de Gráficos (Analytics) com fl_chart](docs/adr/035-charts-dashboard-analytics.md)
- [ADR 036: Servidor MCP Remoto (Streamable HTTP), OAuth 2.1, PKCE S256 e Isolamento de Segurança](docs/adr/036-mcp-remote-server-and-oauth2.md)
- [ADR 037: Preenchimento Automático (Autofill), Chaves-senha (Passkeys / WebAuthn / FIDO2) e Bloqueio Biométrico](docs/adr/037-autofill-passkeys-webauthn-and-biometric-lock.md)
- [ADR 038: Adoção do Padrão de Versionamento por Data (CalVer YYYY.M.D+BUILD) e Automação de Releases](docs/adr/038-calver-date-versioning-and-release-automation.md)
- [ADR 039: Módulo Unificado de Carteira de Investimentos](docs/adr/039-investment-portfolio-management.md)
- [ADR 040: Ícones Vetoriais, Cores Semânticas e Herança Visual nas Categorias](docs/adr/040-category-icons-and-visual-taxonomy.md)
- [ADR 041: Catálogo de Favorecidos, Seletor Pesquisável e Limpeza de Parcelas](docs/adr/041-payees-catalog-and-searchable-selector.md)
- [ADR 042: Indentação de Categorias em Lote, Ações Rápidas no Extrato, Auto-Preenchimento de Transferência e Seletor de Logos](docs/adr/042-batch-edit-categories-quick-actions-transfer-autofill-and-logo-picker.md)
- [ADR 043: Modularização do Backend Cloudflare, Pipeline de CI e Otimização de Rebuilds](docs/adr/043-cloudflare-backend-modularization-and-ci-pipeline.md)
- [ADR 044: Abas de Múltiplas Bases e Contas no Desktop](docs/adr/044-desktop-workspace-tabs.md)
- [ADR 045: Motor de Inteligência Tributária, Apuração de DARF e Espelho Anual do IRPF](docs/adr/045-tax-intelligence-and-irpf-engine.md)
- [ADR 046: Modo Empresa (PJ) com Faturamento Bruto, Simples Nacional (DAS) e Fator R Isolado por Base](docs/adr/046-pj-simples-nacional-gross-billing-and-fator-r.md)
- [ADR 047: Rateio de Lançamentos em Múltiplas Categorias (Split Transactions)](docs/adr/047-split-transactions-multiple-categories.md)

---

## 📄 Licença

Distribuído sob a licença **MIT**. Consulte o arquivo `LICENSE` para mais detalhes.

*OpenMoney é um projeto independente de código aberto, concebido por entusiastas de finanças pessoais. - FSF Consultoria*
