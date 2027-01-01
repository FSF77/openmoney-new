# Guia do Usuário: Carteira de Investimentos (Ações, FIIs, Renda Fixa, Tesouro, Previdência e Cripto)

Gerencie sua carteira de **Ações**, **FIIs**, **ETFs**, **BDRs**, **Renda Fixa (CDB, RDB, LC, LCI, LCA, Debêntures, CRI/CRA)**, **Tesouro Direto**, **Previdência Privada (PGBL / VGBL e Corporativa)** e **Criptomoedas** diretamente no OpenMoney (macOS, Windows, Web e Mobile), com cálculo automático de **Preço Médio de Compra e Venda**, **IR Regressivo**, **Proventos** e **Saldo Atualizado da Conta de Investimentos**.

---

## 1. Passo a Passo de Configuração e Uso

### Acessando a Carteira
- No menu lateral esquerdo, clique em **Investimentos** (posicionado logo abaixo de **Lançamentos**).
- No **Dashboard**, o card **Investimentos** também exibe o resumo atualizado (`Caixa Livre + Carteira Atualizada`) e o botão de atalho **Carteira**.

### Como começar sem duplicar seu saldo histórico
Se você já possuía uma conta do tipo `Investimento` com transferências antigas vindas da conta corrente:

#### Opção A: Importar planilha da Área do Investidor B3 (`.xlsx` ou `.csv`)
1. Acesse a **Área do Investidor B3** e exporte o relatório de **Posição** ou **Movimentação** em `.xlsx` (multi-aba) ou `.csv`.
2. Em **Investimentos**, clique em **Importar B3** e selecione a **Conta de Destino (Corretora)**.
3. O sistema identifica automaticamente as abas e classes (**Ações**, **FIIs**, **ETFs**, **BDRs**, **Tesouro Direto**, **Renda Fixa**) e preserva as datas originais do arquivo (inclusive formato serial do Excel).
4. Escolha como tratar o caixa da conta:
   - **Deixar desmarcado** se você quer apenas registrar os ativos sem mexer no saldo atual da conta; ou
   - **Marcar "Converter saldo atual da conta em Posição Inicial (Transferência -)"** para abater o valor aplicado do caixa da conta com um único lançamento `Transferência (-)`. Assim, `Caixa Livre + Ativos Atualizados` reflete exatamente o seu patrimônio real na corretora, sem dupla contagem.

#### Opção B: Cadastrar Posição Inicial manualmente (ou pela busca automática)
1. Clique em **+ Novo Ativo**, escolha a **Classe** e use o botão de busca correspondente no topo da janela para preencher os dados com 1 clique (sem precisar decorar códigos):
   - **Ações, FIIs, ETFs e BDRs:** clique em **Buscar ... por Nome ou Ticker** e digite o nome da empresa ou código (ex.: *Petrobras*, *Maxi Renda*, *S&P 500*, *Apple*) — preenche ticker, nome oficial e moeda (`BRL`, `USD` ou `EUR`);
   - **Tesouro Direto:** clique em **Selecionar Título do Tesouro Direto** para escolher entre os títulos vigentes no Tesouro Transparente, preenchendo automaticamente nome, indexador, **data de vencimento exata** (para alertas na Agenda) e PU do dia;
   - **Criptomoedas:** clique em **Buscar Criptomoedas por Nome ou Ticker** (lista instantânea das principais moedas + busca no CoinGecko);
   - **Fundos / Previdência:** clique em **Buscar Fundo na Lista CVM** para preencher nome e CNPJ (nos Fundos, também traz classificação, regime e cota; na Previdência, é opcional e mantém o saldo bruto manual);
   - **Renda Fixa (CDB, LCI, LCA):** clique em **Modelos Rápidos e Bancos Emissores** para aplicar o tipo/indexador/isenção de IR e escolher o banco emissor.
   - *(Dica: ativos já cadastrados continuam funcionando normalmente e não são alterados; se quiser padronizar algum ativo antigo, basta clicar em **Editar**, escolher na busca e salvar. Caso tenha o mesmo título do **Tesouro Direto** repetido em várias linhas por taxas diferentes — ex.: `TESOURO IPCA+ 2040 / IPCA + 6,91%`, `7,02%`, etc. — abra **Editar** em um deles e clique em **Consolidar / Mesclar outros ativos neste...** para unir todas as compras em um único ativo sem mexer no caixa, preservando a taxa original na observação de cada aporte e mantendo o cálculo de IR lote a lote FIFO.)*
2. Clique em **+ Nova Operação**, escolha **Posição Inicial**, informe **Data** (digite apenas os números que as `/` são inseridas automaticamente), **Quantidade** e **Preço Unitário** (ou **Total da Operação**).
3. Marque **"Converter saldo da conta Investimento (Transferência -)"** caso o valor já esteja somado no saldo antigo da conta.

#### Opção C: Migração limpa quando a conta já tem saldo histórico (sem mexer no passado)
Se você já transferia dinheiro da Conta Corrente (ex: *Nubank*) para a Conta Investimento (*Nubank Investimentos*) antes deste módulo existir, o extrato da conta de investimentos já acumula esse saldo histórico (inclusive eventuais rendimentos lançados no passado):
1. No extrato da conta de investimentos, faça **1 único lançamento de ajuste negativo** na data de hoje no valor já aplicado (ex: `-R$ 200.000,00`), deixando no extrato apenas o **caixa livre real** parado hoje (geralmente `R$ 0,00`).
2. **Importante:** use para esse ajuste uma categoria com **"Incluir nos Relatórios" DESMARCADO** e **"Incluir no Fluxo de Caixa" DESMARCADO** (ex: `Investimentos (-) › Ajuste de Carteira`), para não distorcer despesas, gráficos nem o Fluxo de Caixa. Já categorias históricas antigas podem manter *"Incluir no Fluxo de Caixa"* marcado (padrão) para continuar compondo o saldo normalmente.
3. Em seguida, cadastre todos os seus títulos antigos como **Posição Inicial** com **"Movimentar caixa da conta selecionada" DESMARCADO**. Ao final, `Caixa Livre + Carteira Atualizada` refletirá exatamente o seu patrimônio real sem duplicação, e o **Saldo Final Acumulado** do Fluxo de Caixa continuará batendo com o seu patrimônio em todas as visões (Diária, Mensal, Trimestral, Semestral e Anual).

### Rotina do dia a dia (Automática via aba **Aportes** ou manual)
- **Forma automática (recomendada — aba `Aportes`):**
  1. Em **Investimentos › Aportes**, clique em **+ Novo Plano** e informe **Nome**, **Valor Mensal**, **Dia do mês**, **Conta Origem** (ex.: *Nubank*) e **Conta Destino** (*Investimento*, *Caixinha*, *Cofrinhos* ou *Poupança*).
  2. Deixe marcado **"Provisionar transferência recorrente no extrato"** para que o valor mensal já apareça pendente no extrato dia a dia e no **Saldo Previsto** (como uma transferência recorrente comum).
  3. Em contas **Investimento**, distribua o aporte nos seus ativos por **Percentual (`%`)** ou **Valor Fixo (`R$`)**.
  4. No dia do aporte (pela aba **Aportes** ou direto pelo lembrete na **Agenda**), clique em **Executar Aporte**: o sistema concilia a transferência já provisionada (sem duplicar), pré-calcula as compras pela última cotação para você só conferir e lança tudo com **1 clique**, atualizando sua meta mensal e constância.
- **Forma manual:**
  1. Faça uma **Transferência** da sua Conta Corrente para a Conta Investimento.
  2. Ao comprar o ativo, lance a **Compra** na tela de **Investimentos** com **"Movimentar caixa da conta selecionada" MARCADO**.
  3. Ao resgatar ou receber proventos, lance a **Venda** ou **Dividendo/JCP/Rendimento** com **"Movimentar caixa" MARCADO**.

---

## 2. Operações do Dia a Dia e Exemplos Práticos

### Exemplo 1: Compra e Venda de Ações / FIIs (sem poluir Relatórios)
- Ao registrar uma **Compra** com **"Movimentar caixa da conta selecionada"** ativado, o OpenMoney debita o valor total (incluindo corretagem/taxas) da conta escolhida usando a categoria **`Transferência (-)`**.
- Ao registrar uma **Venda**, a quantidade disponível em custódia já vem **pré-preenchida e editável**; o crédito cai na conta usando **`Transferência (+)`**.
- Por usarem categorias de transferência, compras e vendas **não distorcem** suas despesas, receitas, orçamentos ou Fluxo de Caixa.

### Exemplo 2: Criptomoedas (`BTC`, `USDC`, `ETH`, `SOL`) com edição pelo Total
- Para **Criptomoedas**, o campo **Quantidade** suporta até **8 casas decimais** (ex: `10,036` USDC ou `0,00452100` BTC), sem alterar a precisão de **2 casas decimais** (centavos) dos valores financeiros e saldos das contas.
- **Preenchimento bidirecional:** você pode informar `Quantidade` e `Preço Unitário` (ex: `10,036 × 5,5639697 → R$ 55,84`) **ou** digitar `Quantidade` e editar diretamente o campo **Total da Operação** (ex: `55,84`) para que o preço unitário seja recalculado automaticamente.

### Exemplo 3: Venda / Resgate de Renda Fixa e Tesouro Direto com IR Regressivo
- Para títulos tributados (**CDB**, **RDB**, **LC**, **Debêntures comuns**, **Tesouro Direto**), ao selecionar **Venda**:
  1. Informe o **Valor Bruto da Venda** (e a quantidade — já pré-preenchida com o total disponível).
  2. O campo **IR Retido na Fonte** é **pré-preenchido automaticamente** em ordem FIFO pela Tabela Regressiva de IR (contando dias corridos a partir da data de cada aporte: `22,5%` até 180d, `20,0%` de 181 a 360d, `17,5%` de 361 a 720d, `15,0%` acima de 720d), exibindo a alíquota e o valor líquido estimado.
  3. Confira ou ajuste o valor do IR se necessário e escolha a **Categoria do lançamento de IR** (padrão **`Investimentos (-) › IR`**, criada automaticamente se ainda não existir).
  4. Ao salvar com movimentação de caixa ativa, o OpenMoney gera o crédito bruto (`Transferência (+)`) e o débito do IR (`IR Resgate <Ativo>`), resultando no valor líquido exato na conta destino.
- Títulos isentos (**LCI**, **LCA**, **CRI**, **CRA**) têm IR zerado automaticamente.

### Exemplo 4: Proventos e Agendamento Automático B3 (FIIs e Ações)
- Lance manualmente como **Dividendo**, **JCP** ou **Rendimento**, ou clique em **Proventos B3** no cabeçalho da tela de Investimentos.
- Em **Proventos B3**, o OpenMoney consulta automaticamente na **B3** (com fallback automático para o **Fundamentus** caso a B3 esteja lenta ou instável) os dividendos, JCP e rendimentos anunciados para todos os seus **FIIs e Ações B3 ativos**, multiplica pela quantidade que você possuía na **Data-Com** em cada corretora (aplicando automaticamente o desconto de **15% de IR na fonte** no caso de JCP) e agenda o lançamento pendente na **Agenda** para a data de pagamento (sem duplicar proventos já lançados).
- **Previsão mensal automática com data final configurável:** com a opção **Provisionar previsão mensal de proventos** marcada (padrão para FIIs, com opção de incluir Ações), o OpenMoney projeta os próximos meses usando o último rendimento oficial até a data informada em **Provisionar previsões até** (preenchida por padrão com `31/12` do ano corrente), para dar visibilidade no **Fluxo de Caixa Previsto** e na **Agenda**. Quando o valor oficial do mês sai, a previsão é substituída automaticamente pelos dados oficiais (sem duplicar); se você comprar ou vender cotas, as quantidades futuras são recalculadas na hora (e removidas em caso de venda total).
- **Por que alguns proventos aparecem com etiqueta `PREVISÃO` e outros não na aba Operações:** proventos que a B3/Fundamentus já anunciou oficialmente são gravados como **oficiais** (exibindo a etiqueta `CONFIRMADO` enquanto o lançamento na conta ainda estiver pendente de conciliação, e ficando sem etiqueta após conciliado), enquanto apenas os meses projetados além do último anúncio oficial recebem a etiqueta `PREVISÃO` (e editar manualmente uma previsão também a promove para oficial). Na aba **Operações**, a barra de limpeza permite remover separadamente apenas as previsões (`Limpar previsões`), todos os proventos futuros pendentes — oficiais e previsões — (`Limpar proventos futuros`) ou proventos órfãos cujo lançamento já foi apagado da conta (`Limpar órfãos sem extrato`, identificados pela etiqueta `SEM EXTRATO`).
- **Sincronismo ao excluir na conta:** excluir um lançamento de provento no extrato da conta remove automaticamente o provento correspondente da aba **Operações**; excluir um lançamento de compra/venda preserva a operação na carteira (mantendo posição e preço médio) e apenas desvincula do caixa.
- A categoria padrão é **`Investimentos (+) › Dividendos`** (customizável diretamente no modal de agendamento ou nos lançamentos de proventos).

### Exemplo 5: Previdência Privada (PGBL / VGBL e Corporativa) — Como Incluir e Acompanhar

#### Passo 1: Cadastrar o plano de Previdência
1. Em **Investimentos**, clique em **+ Novo Ativo**.
2. Em **Classe do Ativo**, selecione **Previdência**.
3. Preencha **Código / Apelido** (ex: `PGBL-ITAU`, `VGBL-XP` ou `PREV-EMPRESA`), **Nome** e a **Conta / Corretora de Custódia**.
4. Configure os campos específicos da previdência:
   - **Modalidade:** **VGBL** *(IR incide apenas sobre o rendimento)* ou **PGBL** *(IR incide sobre o valor bruto total; dedutível até 12% da renda bruta tributável anual na declaração completa do IRPF)*.
   - **Regime Tributário:** **Regressivo (`35% → 10%` em 10 anos por lote)** ou **Progressivo (`15%` na fonte com ajuste no IRPF)**.
   - **Perfil / Subtipo** (opcional, ex: *Renda Fixa*, *Multimercado*, *Inflação*, *Ações*) e **CNPJ do fundo** (opcional).
   - **Previdência corporativa (contrapartida da empresa):** ative se o plano recebe depósitos da sua empresa.
5. Em **Saldo Bruto Atual (opcional)**, informe o saldo bruto atual exibido no app do banco/seguradora e clique em **Salvar Ativo**.

#### Passo 2: Lançar Posição Inicial, Aportes Mensais e Contrapartida da Empresa
- **Se você já tinha o plano antes:** clique em **+ Nova Operação**, escolha **Posição Inicial**, informe a **Data de início** (ou do aporte antigo), **Quantidade** `1` e o **Total Aplicado** (quanto saiu do seu bolso/acumulado). Se não quiser mexer no saldo atual da sua conta corrente/investimento, deixe **"Movimentar caixa da conta selecionada" DESMARCADO**. *(Dica: se já informou o Saldo Bruto Atual no Passo 1 e lançar a Posição Inicial depois, confira na sequência pelo clique no saldo se ele está exatamente igual ao do banco.)*
- **Aportes mensais seus:** você pode automatizar pela aba **Aportes** (`+ Novo Plano`) ou lançar manualmente como **Compra** (`Quantidade = 1`, `Preço/Total = valor do aporte`). Sempre que você lança uma nova **Compra**, o OpenMoney já soma automaticamente o aporte ao **Saldo Bruto Atual**.
- **Contrapartida da empresa (Previdência Corporativa):** quando a empresa depositar a parte dela, lance uma **Compra** com o valor depositado pela empresa e marque o checkbox **"Aporte da empresa (contrapartida corporativa — não debita minha conta)"** — assim o valor entra no plano e no saldo bruto sem debitar sua conta bancária.

#### Passo 3: Como Acompanhar e Atualizar o Saldo
1. Na aba **Posição Atual**, use o filtro de classe **Previdência** para isolar seus planos (ou veja tudo junto na carteira consolidada).
2. Quando quiser atualizar a rentabilidade (ex: 1× por mês ou após conferir o extrato do banco/seguradora), clique diretamente sobre o valor na coluna **Preço Atual** (ou **`Saldo Bruto: ... ✎`** no mobile), digite o novo **Saldo Bruto Atual** e salve.
3. O sistema recalcula na hora:
   - **Valor Aplicado** × **Saldo Bruto Atual** e **Rentabilidade (`R$` e `%`)**;
   - **IR Estimado** por lote FIFO (aplicando `35% → 10%` ou `15%` sobre o **rendimento** no VGBL ou sobre o **bruto total** no PGBL) e **Valor Líquido Estimado**;
   - **Aportes PGBL no ano:** na aba **Análise & Alocação**, um card exclusivo soma automaticamente tudo o que foi aportado em planos **PGBL** no ano atual para você acompanhar o limite fiscal de 12% no IRPF.

#### Passo 4: Resgate (`Venda`)
- Ao resgatar parcial ou totalmente, registre uma operação de **Venda** informando o **Valor Bruto do Resgate** — o OpenMoney pré-calcula automaticamente o **IR Retido na Fonte** por lote FIFO conforme a modalidade (`PGBL`/`VGBL`) e o regime (`Regressivo`/`Progressivo`), credita na conta e atualiza/zera o saldo do plano.

### Exemplo 6: Fundos de Investimento (Lista CVM, Cotas, IOF/IR e Come-cotas)
1. **Cadastrar pela lista CVM:** em **Investimentos › + Novo Ativo**, escolha a classe **Fundos** e clique em **Buscar Fundo na Lista CVM (Nome ou CNPJ)** para preencher automaticamente CNPJ, Classificação, Regime Tributário e a cota mais recente da CVM. *(Fundos não listados, como FIDC/FIP, podem ser cadastrados manualmente.)*
2. **Aportes e Cotas:** lance a **Posição Inicial** ou **Compra** informando a quantidade de cotas (até **6 casas decimais**) e o valor total — ou automatize pela aba **Aportes**.
3. **Atualização diária (D-1):** ao clicar em **Cotações**, todas as cotas de fundos com CNPJ preenchido são atualizadas automaticamente via catálogo oficial da CVM (Desktop e Web).
4. **Resgates e Come-cotas:** no resgate (**Venda**), o OpenMoney calcula automaticamente o **IOF regressivo** (se < 30 dias) e o **IR FIFO** conforme o regime do fundo (`Longo Prazo`, `Curto Prazo` ou `Ações 15%`). Em **Maio e Novembro**, um lembrete automático avisa para registrar o **Come-cotas** (que reduz suas cotas mantendo o custo aplicado).

---

## 3. Multi-Corretora, Detalhes, Inativação e Exclusão

- **Mesmo ativo em mais de uma corretora:** a custódia fica vinculada à **operação**. Você pode comprar `PETR4` na XP e também na Rico usando o seletor **"Conta / Corretora de Custódia"** em cada operação. O filtro por corretora mostra a posição individual de cada conta, enquanto a visão geral consolida seu Preço Médio unificado.
- **Ver e editar movimentações de um ativo:** clique diretamente sobre o nome/código do ativo na tabela **Posição Atual** (ou no card no mobile) para abrir o histórico completo do título, com botões para **Editar** ou **Excluir** qualquer operação (sempre com confirmação). Em telas pequenas/mobile, o cabeçalho do modal exibe o título e o nome do ativo em largura total com os botões **Ativo** e **+ Operação** posicionados logo abaixo, e cada operação é organizada em múltiplas linhas para facilitar a leitura sem espremer textos ou valores.
- **Inativar ou Excluir um ativo:** abra **Editar Ativo** para ativar **"Ativo inativo (arquivado)"** (oculta da lista principal e de novos lançamentos, preservando o histórico; pode ser exibido pelo filtro **"Mostrar inativos"**) ou clique em **Excluir Ativo** (com opção de remover também os lançamentos vinculados no caixa).

---

## 4. Cotações Automáticas, Preço Manual, ANBIMA e Relatórios

- **Atualização automática (botão `Cotações`):**
  - **Ações, FIIs, ETFs, BDRs:** Yahoo Finance (B3 `.SA` e exterior).
  - **Tesouro Direto (Marcação a Mercado):** busca automática do **PU de Resgate oficial (`PU Venda`)** no **Tesouro Transparente (Gov.br)**. Você pode cadastrar múltiplos títulos com suas taxas no nome (ex: `TESOURO IPCA+ 2029 / IPCA + 7,89%`, `TESOURO IPCA+ 2040 / IPCA + 6,91%`, `Tesouro Prefixado 2032`, `Tesouro Selic 2029`) — basta conter o **tipo** (`IPCA+`, `Prefixado`, `Selic`, `Renda+`, `Educa+`, com ou sem `Juros Semestrais`) e o **ano** (no nome ou no campo Vencimento) para atualizar automaticamente.
  - **Criptomoedas (`BTC`, `USDC`, `ETH`, etc.):** cadeia automática **Binance → Coinbase → Mercado Bitcoin → CoinGecko → AwesomeAPI → Yahoo Finance**.
  - **Indicadores Renda Fixa:** **CDI**, **Selic**, **IPCA** e a **série histórica diária oficial do CDI** (BCB SGS `12`), além do **calendário bancário oficial ANBIMA** embutido (descontando fins de semana e feriados nacionais como Carnaval, Sexta-Feira Santa, Corpus Christi e 20/11). Com isso, CDBs pós-fixados acompanham automaticamente as mudanças da taxa do CDI dia a dia, e CDBs pré-fixados/IPCA+ contam os dias úteis bancários exatos.
- **Saldo Bruto como padrão (com Líquido e IR complementar):**
  - Assim como os bancos e corretoras, a coluna **Valor Atual**, os cards de resumo e o patrimônio total exibem o **Valor Bruto** atualizado do ativo.
  - Quando há IR estimado (ex: CDBs, Tesouro Direto e Previdência), o **Valor Líquido Estimado** e o **IR Estimado** aparecem logo abaixo como informação complementar.
- **Edição manual de preço:** clique sobre o preço na coluna **Preço Atual** para editar manualmente (exibe badge **`M`**). Para reativar a atualização automática, clique no preço e selecione **"Voltar p/ Automático"**.
- **Ordenação, Filtros e Responsividade:**
  - A tabela sempre abre ordenada por **Ativo (A → Z)** e permite clicar em qualquer coluna (ou usar o seletor **Ordenar por**) para ordenar por Ativo, Classe, Quantidade, Valores, Rentabilidade ou Proventos.
  - Em telas menores e dispositivos móveis, os 6 botões superiores aparecem como ícones compactos com `Tooltip`, os cartões de resumo se organizam lado a lado em grade **2×2** recolhível e a barra de filtros pode ser ocultada/expandida com 1 toque.
- **Relatórios e Exportação:**
  - **Posição Atual:** exibe Ativo, Classe, Qtde, Valor Compra (Aplicado), PM Compra, PM Venda, Preço Atualizado, Valor Atual Bruto (com Líquido estimado em Renda Fixa e Previdência), Rentabilidade (R$ e %) e Proventos, além de um **rodapé fixo** que soma **Valor Compra**, **Valor Atual** e **Rentabilidade** conforme os filtros aplicados. Use os filtros de classe (**Renda Fixa**, **Tesouro Direto**, **Previdência**, **Ações**, **FIIs**, etc.) para visualizar cada grupo em segundos — títulos vencidos ou vencendo hoje também exibem alertas de vencimento e botão **Resgatar** com 1 clique.
  - **Alertas na Agenda e em Vencimentos:** títulos de Renda Fixa e Tesouro Direto com data de vencimento também aparecem automaticamente no calendário da **Agenda** (com botão **Resgatar**) e na seção **Vencimentos de Renda Fixa & Tesouro** da tela **Contas a Pagar & Receber**, além dos alertas de vencido/vencendo em **Análise & Alocação** e **Gráficos**.
  - **Análise & Alocação + IA Local:** além do gráfico de alocação por classe (`fl_chart`), exibe o painel **Análise de IA Local** (100% offline e instantâneo) com **Score de Diversificação**, mix de indexadores da Renda Fixa, alertas de concentração, radar de queda de alíquota de IR (≤ 30 dias), vencimentos próximos (≤ 90 dias), caixa parado em corretora, maiores altas/baixas e *Yield on Cost*. Clicar em **Perguntar à IA** (ou em qualquer insight) abre o Assistente IA do OpenMoney (incluindo **Apple Intelligence** offline) já com os dados completos da sua carteira no contexto.
  - **Painel de Gráficos (aba Gráficos):** seletor superior **Tudo · Finanças · Investimentos**, subindicador de **Liquidez imediata** (`Corrente + Dinheiro + Poupança + Caixinha + Cofrinhos + Caixa livre`) no card **Reserva de emergência**, gráficos de **Proventos mensais** (Dividendos, JCP e FIIs com % de cobertura das despesas), **Alocação da carteira** (Por Classe, Por Corretora e Indexador RF), **Aplicado × Valor atual por classe**, **Escada de vencimentos (RF & Tesouro)** e fusão dos alertas prioritários em **Insights automáticos**.
  - **Exportação:** botão **PDF** (relatório A4 Paisagem) e botão **CSV** com opção de escolher entre **Posição Consolidada** (resumo atual por ativo) ou **Operações Detalhadas** (histórico cronológico completo de todas as compras, vendas, proventos, taxas e IR), ambos compatíveis com Excel no macOS e Windows (UTF-8 BOM).

---

## 5. Perguntas Frequentes (FAQ)

- **Como o saldo da minha conta de Investimentos aparece no Dashboard e no menu lateral?**  
  O saldo exibido é **`Caixa Livre + Valor Atualizado Bruto dos Ativos`**. Sempre que as cotações sobem/caem ou são editadas manualmente, o saldo total da conta e o **Patrimônio Líquido Total** são atualizados na hora.
- **Preciso criar um ativo de Renda Fixa novo a cada aporte?**  
  Se for o **mesmo título** (ex: vários aportes no mesmo *Tesouro Selic 2029* ou *CDB Liquidez Diária 100% CDI*), **não precisa** — lance todas as compras no mesmo ativo, pois o motor controla lote a lote com a data de cada aporte. Crie ativos separados apenas para títulos com emissor, taxa, indexador ou vencimento diferentes.
- **A venda altera meu Preço Médio de Compra?**  
  Não. Seguindo a regra contábil e fiscal padrão, a venda mantém o Preço Médio de Compra inalterado, apura o **Lucro/Prejuízo Realizado** e calcula o **Preço Médio de Venda**.

---

## 6. Detalhes Técnicos (Desenvolvedores)

- **Schema `v: 7` (`openmoney.json`):** campos opcionais `investAssets`, `investOps`, `investIndicators` (incluindo `cdiDailySeries`) no objeto `Database`, e `investOpId` em `Transaction` (omitidos quando vazios/nulos). Ver [Dicionário de Dados](../architecture/dicionario-de-dados.md) e [ADR 039](../adr/039-investment-portfolio-management.md).
- **Cloud Sync v2:** coleções granulares `investAssets/<id>`, `investOps/<id>` e `meta/investIndicators` sincronizadas via WebSocket/D1 entre Desktop, Web e Mobile.
- **Proxy CORS (Web):** endpoints `GET /api/market/quotes`, `GET /api/market/indicators?cdiFrom=YYYY-MM-DD`, `GET /api/market/tesouro` e `GET /api/market/fii-dividends` em Cloudflare Pages Functions (`cloudflare/api/routes/market.js`).
