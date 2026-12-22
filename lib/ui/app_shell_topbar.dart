part of 'app_shell.dart';

extension _AppShellTopbarExt on _OpenMoneyAppShellState {
  Widget _buildDesktopTopBar(BuildContext context, OpenMoneyColors colors) {
    String moduleTitle = 'OpenMoney';
    String? subTitle;

    switch (widget.store.activeModule) {
      case NavModule.dashboard:
        moduleTitle = 'Dashboard Geral';
        subTitle = 'Cockpit';
        break;
      case NavModule.account:
        final acc = widget.store.accById(widget.store.selectedAccountId);
        moduleTitle = acc?.name ?? 'Conta';
        subTitle = acc?.type;
        break;
      case NavModule.transactions:
        moduleTitle = 'Lançamentos';
        subTitle = 'Consolidado';
        break;
      case NavModule.investments:
        moduleTitle = 'Carteira de Investimentos';
        subTitle = 'Posição & Rentabilidade';
        break;
      case NavModule.cashFlow:
        moduleTitle = 'Fluxo de Caixa';
        subTitle = fmtMonth(widget.store.month);
        break;
      case NavModule.reports:
        moduleTitle = 'Relatórios';
        break;
      case NavModule.taxIrpf:
        moduleTitle = 'Fiscal & IRPF';
        subTitle = 'DARF, Otimizador & Declaração';
        break;
      case NavModule.pjSimples:
        moduleTitle = 'Empresa & Simples Nacional';
        subTitle = 'Faturamento Bruto, DAS & Fator R';
        break;
      case NavModule.charts:
        moduleTitle = 'Gráficos';
        break;
      case NavModule.budget:
        moduleTitle = 'Limite de Gastos';
        break;
      case NavModule.predictions:
        moduleTitle = 'Previsões';
        break;
      case NavModule.categories:
        moduleTitle = 'Categorias';
        break;
      case NavModule.payees:
        moduleTitle = 'Favorecidos';
        break;
      case NavModule.tags:
        moduleTitle = 'Tags';
        break;
      case NavModule.agenda:
        moduleTitle = 'Agenda';
        subTitle = 'Calendário Financeiro';
        break;
      case NavModule.dueBills:
        moduleTitle = 'Contas a Pagar & Receber';
        break;
      case NavModule.installments:
        moduleTitle = 'Compras Parceladas';
        break;
      case NavModule.search:
        moduleTitle = 'Pesquisa Global';
        break;
      case NavModule.settings:
        moduleTitle = 'Ajustes & Personalização';
        break;
    }

    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: colors.bgSecondary,
        border: Border(
          bottom: BorderSide(color: colors.borderGlass),
        ),
      ),
      child: Row(
        children: [
          // Breadcrumbs
          Flexible(
            flex: 3,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                  icon: _DashboardVectorIcon(
                    size: 18,
                    color: colors.accent,
                    filled: widget.store.activeModule == NavModule.dashboard,
                  ),
                  tooltip: 'Dashboard Geral',
                  onPressed: () {
                    widget.store.navigateTo(NavModule.dashboard);
                  },
                ),
                const SizedBox(width: 8),
                InkWell(
                  borderRadius: BorderRadius.circular(4),
                  onTap: () {
                    widget.store.navigateTo(NavModule.dashboard);
                  },
                  child: Text(
                    'OpenMoney',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: colors.accent,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Icon(Icons.chevron_right, size: 14, color: colors.textMuted),
                ),
                Flexible(
                  child: Text(
                    moduleTitle,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                if (subTitle != null) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Icon(Icons.chevron_right, size: 14, color: colors.textMuted),
                  ),
                  Flexible(
                    child: Text(
                      subTitle,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),

          // Spotlight / Command Palette Button
          Flexible(
            flex: 2,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => showCommandPaletteModal(context, widget.store),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: colors.surfaceGlass,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.borderGlass),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.search, size: 13, color: colors.textSecondary),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Buscar (Cmd+K)...',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: colors.textMuted),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: colors.bgSecondary,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: colors.borderGlass),
                      ),
                      child: Text(
                        '⌘K',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),

          // Status de Conexão / Nuvem
          ListenableBuilder(
            listenable: CloudSyncService.instance,
            builder: (context, _) {
              final isCloud = widget.store.isCloudMode;
              if (isCloud) {
                return Tooltip(
                  message: 'Conectado à Nuvem (Cloud Sync v2)',
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: colors.income.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: colors.income.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: colors.income,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Online',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: colors.income,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }
              return Tooltip(
                message:
                    'Base de dados local ativa: ${widget.store.databaseDisplayName}',
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: colors.surfaceGlass,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: colors.borderGlass),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.folder_outlined,
                          size: 13, color: colors.textSecondary),
                      const SizedBox(width: 6),
                      Text(
                        'Local',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          if (widget.store.isAiAssistantEnabled) ...[
            const SizedBox(width: 8),

            // Botão Assistente Financeira IA (Cmd/Ctrl+J)
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: widget.store.toggleAiAssistantPanel,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: widget.store.isAiAssistantPanelOpen
                      ? colors.accent
                      : colors.accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: colors.accent.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.auto_awesome,
                      size: 14,
                      color: widget.store.isAiAssistantPanelOpen
                          ? Colors.white
                          : colors.accent,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Assistente IA',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: widget.store.isAiAssistantPanelOpen
                            ? Colors.white
                            : colors.accent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(width: 4),

          // Botão Ajustes e Personalização
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Ajustes & Personalização (Cmd+,)',
            icon: Icon(
              Icons.tune,
              size: 18,
              color: widget.store.activeModule == NavModule.settings
                  ? colors.accent
                  : colors.textSecondary,
            ),
            onPressed: () => widget.store.navigateTo(NavModule.settings),
          ),

          // Botão Alternar Tema
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Alternar Tema Claro / Escuro (Cmd+D)',
            icon: Icon(
              widget.store.isDarkMode
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
              size: 18,
              color: colors.textSecondary,
            ),
            onPressed: widget.store.toggleThemeMode,
          ),
        ],
      ),
    );
  }


  Widget _buildActiveMainView(
    BuildContext context, {
    required bool isDesktopOrTablet,
    required OpenMoneyColors colors,
  }) {
    switch (widget.store.activeModule) {
      case NavModule.dashboard:
        return DashboardOverviewView(store: widget.store);
      case NavModule.charts:
        return ChartsDashboardView(store: widget.store);
      case NavModule.settings:
        return SettingsView(store: widget.store);
      case NavModule.account:
        final acc = widget.store.accById(widget.store.selectedAccountId) ??
            (widget.store.db.accounts.isNotEmpty
                ? widget.store.db.accounts.first
                : Account(
                    id: 'a1',
                    name: 'Conta Corrente',
                    type: 'Corrente',
                    opening: 0,
                  ));
        return AccountLedgerView(store: widget.store, account: acc);
      case NavModule.transactions:
        return AllTransactionsView(store: widget.store);
      case NavModule.investments:
        return InvestmentsView(store: widget.store);
      case NavModule.cashFlow:
        return CashFlowView(store: widget.store);
      case NavModule.reports:
        return ReportsView(store: widget.store);
      case NavModule.taxIrpf:
        return TaxIrpfView(store: widget.store);
      case NavModule.pjSimples:
        if (!widget.store.isPjSimplesEnabled) {
          return DashboardOverviewView(store: widget.store);
        }
        return PjSimplesView(store: widget.store);
      case NavModule.budget:
        return BudgetView(store: widget.store);
      case NavModule.predictions:
        return PredictionsManagementView(store: widget.store);
      case NavModule.categories:
        return CategoriesView(store: widget.store);
      case NavModule.payees:
        return PayeesView(store: widget.store);
      case NavModule.tags:
        return TagsView(store: widget.store);
      case NavModule.agenda:
        return AgendaView(store: widget.store);
      case NavModule.dueBills:
        return DueBillsView(store: widget.store);
      case NavModule.installments:
        return InstallmentsView(store: widget.store);
      case NavModule.search:
        return GlobalSearchView(store: widget.store);
    }
  }


}
