part of 'investments_view.dart';

extension _InvestmentsPositionsTabExt on _InvestmentsViewState {
  Widget _buildPlansTab(
    OpenMoneyColors colors,
    bool isMobile,
    String baseCur,
  ) {
    final plans = widget.store.db.investPlans;
    final currentYM = todayISO().substring(0, 7);
    final currentYearPrefix = '${currentYM.substring(0, 4)}-';
    final activePlans = plans.where((p) => p.active).toList();
    int metaMensal = 0;
    int aportadoMes = 0;
    final monthsWithAporte = <String>{};

    for (final p in activePlans) {
      final srcAcc = widget.store.accById(p.sourceAccountId);
      final cur = srcAcc?.effectiveCurrency ?? baseCur;
      final valBase = widget.store.convertToBase(p.amountCents, cur);
      metaMensal += valBase;
      if (p.isExecutedForMonth(currentYM)) {
        aportadoMes += valBase;
      }
      for (final m in p.executedMonths) {
        if (m.startsWith(currentYearPrefix)) monthsWithAporte.add(m);
      }
    }
    final pct = metaMensal > 0 ? (aportadoMes / metaMensal).clamp(0.0, 1.0) : 0.0;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        isMobile ? 10 : 16,
        8,
        isMobile ? 10 : 16,
        18,
      ),
      children: [
        GlassCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Planos de Aporte Mensal',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Meta ${fmtMonth(currentYM)}: ${formatCurrency(aportadoMes, baseCur)} / ${formatCurrency(metaMensal, baseCur)} · ${monthsWithAporte.length} mês(es) cumpridos no ano',
                          style: TextStyle(
                              fontSize: 11.5, color: colors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    icon: const Icon(Icons.add, size: 16),
                    label: Text(isMobile ? 'Novo' : 'Novo Plano'),
                    onPressed: () =>
                        showInvestPlanFormModal(context, widget.store),
                  ),
                ],
              ),
              if (metaMensal > 0) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: pct,
                    minHeight: 7,
                    backgroundColor: colors.borderGlass.withValues(alpha: 0.3),
                    valueColor: AlwaysStoppedAnimation(
                      pct >= 1.0 ? colors.income : colors.accent,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (plans.isEmpty)
          GlassCard(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Icon(Icons.auto_graph_rounded, size: 36, color: colors.accent),
                const SizedBox(height: 8),
                Text(
                  'Automatize seus aportes mensais',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Configure origem, destino (Corretora ou Caixinha/Poupança), dia do mês e divisão nos ativos. O sistema provisiona no extrato e executa as compras em 1 clique.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: colors.textSecondary),
                ),
              ],
            ),
          )
        else
          for (final p in plans)
            _buildPlanCard(colors, p, currentYM, isMobile, baseCur),
      ],
    );
  }

  Widget _buildPlanCard(
    OpenMoneyColors colors,
    InvestContributionPlan plan,
    String currentYM,
    bool isMobile,
    String baseCur,
  ) {
    final srcName =
        widget.store.accById(plan.sourceAccountId)?.name ?? 'Origem';
    final dstAcc = widget.store.accById(plan.destAccountId);
    final dstName = dstAcc?.name ?? 'Destino';
    final cur = dstAcc?.effectiveCurrency ?? baseCur;
    final doneThisMonth = plan.isExecutedForMonth(currentYM);

    return GlassCard(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          plan.name,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: plan.active
                                ? colors.textPrimary
                                : colors.textMuted,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: (doneThisMonth
                                    ? colors.income
                                    : (plan.active
                                        ? colors.warning
                                        : colors.textMuted))
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            !plan.active
                                ? 'PAUSADO'
                                : (doneThisMonth
                                    ? '✓ Aportado (${fmtMonth(currentYM)})'
                                    : 'Pendente · Dia ${plan.dayOfMonth}'),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: !plan.active
                                  ? colors.textMuted
                                  : (doneThisMonth
                                      ? colors.income
                                      : colors.warning),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$srcName → $dstName · ${formatCurrency(plan.amountCents, cur)}/mês${plan.provisionTransfer ? " · Provisionado no extrato" : ""}',
                      style: TextStyle(
                          fontSize: 11.5, color: colors.textSecondary),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Editar Plano',
                icon: const Icon(Icons.edit_outlined, size: 17),
                visualDensity: VisualDensity.compact,
                onPressed: () => showInvestPlanFormModal(
                  context,
                  widget.store,
                  existing: plan,
                ),
              ),
              IconButton(
                tooltip: 'Excluir Plano',
                icon: Icon(Icons.delete_outline,
                    size: 17, color: colors.expense),
                visualDensity: VisualDensity.compact,
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      backgroundColor: colors.surfaceCard,
                      title: const Text('Excluir plano de aporte?'),
                      content: Text(
                        'Deseja excluir "${plan.name}"?\n\n'
                        'Isso removerá o plano e as transferências futuras ainda não conciliadas. Lançamentos e compras já conciliados serão preservados.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancelar'),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: colors.expense,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Excluir'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true) {
                    widget.store.deleteInvestPlan(plan.id);
                  }
                },
              ),
            ],
          ),
          if (plan.allocations.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final a in plan.allocations)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: colors.accent.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                          color: colors.borderGlass.withValues(alpha: 0.6)),
                    ),
                    child: Text(
                      '${widget.store.investAssetById(a.assetId)?.displayCode ?? a.assetId}: ${plan.allocationMode == InvestPlanAllocationMode.percent ? "${a.percent.toStringAsFixed(a.percent % 1 == 0 ? 0 : 1)}%" : formatCurrency(a.fixedAmountCents, cur)}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (plan.active) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  backgroundColor:
                      doneThisMonth ? colors.surfaceCard : colors.income,
                  foregroundColor:
                      doneThisMonth ? colors.textPrimary : Colors.white,
                ),
                icon: Icon(
                  doneThisMonth ? Icons.replay : Icons.bolt_rounded,
                  size: 15,
                ),
                label: Text(
                  doneThisMonth ? 'Aportar Novamente' : 'Executar Aporte',
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w700),
                ),
                onPressed: () => showExecuteInvestPlanModal(
                  context,
                  widget.store,
                  plan: plan,
                  targetYM: currentYM,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPositionsTab(
    OpenMoneyColors colors,
    double screenWidth,
    bool isMobile,
    List<AssetPositionSummary> positions,
    List<Account> investAccounts,
  ) {
    const sortOptions = <(int, String)>[
      (0, 'Ativo'),
      (1, 'Classe'),
      (2, 'Qtde'),
      (3, 'Valor Compra'),
      (4, 'PM Compra'),
      (5, 'PM Venda'),
      (6, 'Preço Atual'),
      (7, 'Valor Atual'),
      (8, 'Rentabilidade'),
      (9, 'Proventos'),
    ];
    final filtersExpanded = _filtersExpandedOverride ?? !isMobile;
    final activeFilterCount = (_classFilter != null ? 1 : 0) +
        (_accountFilter != null ? 1 : 0) +
        (!_hideZeroPositions ? 1 : 0) +
        (_showInactive ? 1 : 0);

    final accountDropdown = investAccounts.length > 1
        ? SizedBox(
            height: 34,
            child: DropdownButtonFormField<String?>(
              initialValue: _accountFilter,
              isExpanded: true,
              style: TextStyle(fontSize: 12, color: colors.textPrimary),
              decoration: const InputDecoration(
                labelText: 'Corretora',
                isDense: true,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text(
                    'Todas as corretoras',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ...investAccounts.map((a) => DropdownMenuItem<String?>(
                      value: a.id,
                      child: Text(
                        a.name,
                        overflow: TextOverflow.ellipsis,
                      ),
                    )),
              ],
              onChanged: (v) => _updateState(() => _accountFilter = v),
            ),
          )
        : null;

    final sortDropdown = SizedBox(
      height: 34,
      child: DropdownButtonFormField<int>(
        initialValue: _sortColumnIndex,
        isExpanded: true,
        style: TextStyle(fontSize: 12, color: colors.textPrimary),
        decoration: const InputDecoration(
          labelText: 'Ordenar por',
          isDense: true,
          contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          border: OutlineInputBorder(),
        ),
        items: sortOptions
            .map((opt) => DropdownMenuItem<int>(
                  value: opt.$1,
                  child: Text(
                    opt.$2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ))
            .toList(),
        onChanged: (v) {
          if (v != null) _onSort(v, _sortAscending);
        },
      ),
    );

    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            isMobile ? 10 : 16,
            6,
            isMobile ? 10 : 16,
            4,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 34,
                      child: TextField(
                        style: const TextStyle(fontSize: 12.5),
                        decoration: const InputDecoration(
                          hintText: 'Buscar ticker ou nome...',
                          prefixIcon: Icon(Icons.search, size: 16),
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (v) => _updateState(() => _search = v),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Tooltip(
                    message: filtersExpanded
                        ? 'Ocultar filtros'
                        : 'Mostrar filtros',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () => _updateState(
                          () => _filtersExpandedOverride = !filtersExpanded),
                      child: Container(
                        height: 34,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        decoration: BoxDecoration(
                          color: (filtersExpanded || activeFilterCount > 0)
                              ? colors.accent.withValues(alpha: 0.12)
                              : colors.surfaceCard,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: (filtersExpanded || activeFilterCount > 0)
                                ? colors.accent
                                : colors.borderGlass,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.tune_rounded,
                              size: 15,
                              color: (filtersExpanded || activeFilterCount > 0)
                                  ? colors.accent
                                  : colors.textPrimary,
                            ),
                            if (screenWidth >= 400) ...[
                              const SizedBox(width: 4),
                              Text(
                                'Filtros',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: (filtersExpanded ||
                                          activeFilterCount > 0)
                                      ? colors.accent
                                      : colors.textPrimary,
                                ),
                              ),
                            ],
                            if (activeFilterCount > 0) ...[
                              const SizedBox(width: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(
                                  color: colors.accent,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '$activeFilterCount',
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(width: 2),
                            Icon(
                              filtersExpanded
                                  ? Icons.expand_less_rounded
                                  : Icons.expand_more_rounded,
                              size: 16,
                              color: (filtersExpanded || activeFilterCount > 0)
                                  ? colors.accent
                                  : colors.textSecondary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Tooltip(
                    message: _sortAscending
                        ? 'Ordem crescente'
                        : 'Ordem decrescente',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () => _onSort(_sortColumnIndex, !_sortAscending),
                      child: Container(
                        height: 34,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        decoration: BoxDecoration(
                          color: colors.surfaceCard,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: colors.borderGlass),
                        ),
                        child: Icon(
                          _sortAscending
                              ? Icons.arrow_upward_rounded
                              : Icons.arrow_downward_rounded,
                          size: 16,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (filtersExpanded) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: colors.surfaceCard,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: colors.borderGlass),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (isMobile)
                        Row(
                          children: [
                            if (accountDropdown != null) ...[
                              Expanded(child: accountDropdown),
                              const SizedBox(width: 6),
                            ],
                            Expanded(child: sortDropdown),
                          ],
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            if (accountDropdown != null)
                              SizedBox(width: 200, child: accountDropdown),
                            SizedBox(width: 175, child: sortDropdown),
                          ],
                        ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 5,
                        runSpacing: 5,
                        children: [
                          _CompactFilterChip(
                            label: 'Todas',
                            selected: _classFilter == null,
                            colors: colors,
                            onSelected: (_) =>
                                _updateState(() => _classFilter = null),
                          ),
                          ...InvestAssetClass.values.map((c) =>
                              _CompactFilterChip(
                                label: c.label,
                                selected: _classFilter == c,
                                colors: colors,
                                onSelected: (_) => _updateState(() =>
                                    _classFilter = _classFilter == c ? null : c),
                              )),
                          _CompactFilterChip(
                            label: 'Ocultar zerados',
                            selected: _hideZeroPositions,
                            colors: colors,
                            onSelected: (v) =>
                                _updateState(() => _hideZeroPositions = v),
                          ),
                          _CompactFilterChip(
                            label: 'Mostrar inativos',
                            selected: _showInactive,
                            colors: colors,
                            onSelected: (v) =>
                                _updateState(() => _showInactive = v),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: positions.isEmpty
              ? Center(
                  child: Text(
                    'Nenhum ativo encontrado. Clique em "+ Novo Ativo" ou "Importar B3".',
                    style:
                        TextStyle(fontSize: 13, color: colors.textSecondary),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final availW = constraints.maxWidth;
                    if (availW < 960) {
                      final cols = availW >= 620 ? 2 : 1;
                      if (cols == 1) {
                        return ListView.builder(
                          padding: const EdgeInsets.fromLTRB(10, 4, 10, 14),
                          itemCount: positions.length,
                          itemBuilder: (ctx, i) =>
                              _buildMobilePositionCard(colors, positions[i]),
                        );
                      }
                      final cardW = (availW - 32) / 2;
                      return SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(10, 4, 10, 14),
                        child: Wrap(
                          spacing: 10,
                          runSpacing: 0,
                          children: positions
                              .map((p) => SizedBox(
                                    width: cardW,
                                    child: _buildMobilePositionCard(colors, p),
                                  ))
                              .toList(),
                        ),
                      );
                    }

                    return Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                      child: GlassCard(
                        padding: EdgeInsets.zero,
                        child: LayoutBuilder(
                          builder: (context, tableBox) {
                            const double minTableWidth = 1134.0;
                            final innerW = tableBox.maxWidth;
                            final innerH = tableBox.maxHeight;
                            final needsHScroll = innerW < minTableWidth;

                            Widget headerCell(
                              String label,
                              int colIndex, {
                              double? width,
                              bool numeric = false,
                              bool sortable = true,
                            }) {
                              final isSorted =
                                  sortable && _sortColumnIndex == colIndex;
                              final content = Row(
                                mainAxisAlignment: numeric
                                    ? MainAxisAlignment.end
                                    : MainAxisAlignment.start,
                                mainAxisSize: MainAxisSize.max,
                                children: [
                                  if (isSorted && numeric) ...[
                                    Icon(
                                      _sortAscending
                                          ? Icons.arrow_upward
                                          : Icons.arrow_downward,
                                      size: 13,
                                      color: colors.accent,
                                    ),
                                    const SizedBox(width: 2),
                                  ],
                                  Flexible(
                                    child: Text(
                                      label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        color: isSorted
                                            ? colors.accent
                                            : colors.textSecondary,
                                      ),
                                    ),
                                  ),
                                  if (isSorted && !numeric) ...[
                                    const SizedBox(width: 2),
                                    Icon(
                                      _sortAscending
                                          ? Icons.arrow_upward
                                          : Icons.arrow_downward,
                                      size: 13,
                                      color: colors.accent,
                                    ),
                                  ],
                                ],
                              );

                              final cell = sortable
                                  ? InkWell(
                                      onTap: () => _onSort(
                                        colIndex,
                                        _sortColumnIndex == colIndex
                                            ? !_sortAscending
                                            : true,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 8),
                                        child: content,
                                      ),
                                    )
                                  : Padding(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 8),
                                      child: content,
                                    );

                              return width != null
                                  ? SizedBox(width: width, child: cell)
                                  : Expanded(child: cell);
                            }

                            Widget numCell(
                              double width,
                              Widget child,
                            ) {
                              return SizedBox(
                                width: width,
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerRight,
                                    child: child,
                                  ),
                                ),
                              );
                            }

                            final headerRow = Container(
                              height: 36,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 14),
                              decoration: BoxDecoration(
                                color:
                                    colors.borderGlass.withValues(alpha: 0.14),
                                border: Border(
                                  bottom: BorderSide(
                                    color: colors.borderGlass,
                                    width: 1,
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  headerCell('Ativo', 0),
                                  headerCell('Classe', 1, width: 58),
                                  headerCell('Qtde', 2,
                                      width: 72, numeric: true),
                                  headerCell('Valor Compra', 3,
                                      width: 108, numeric: true),
                                  headerCell('PM Compra', 4,
                                      width: 96, numeric: true),
                                  headerCell('PM Venda', 5,
                                      width: 90, numeric: true),
                                  headerCell('Preço Atual', 6,
                                      width: 118, numeric: true),
                                  headerCell('Valor Atual', 7,
                                      width: 114, numeric: true),
                                  headerCell('Rentab.', 8,
                                      width: 102, numeric: true),
                                  headerCell('Proventos', 9,
                                      width: 96, numeric: true),
                                  headerCell('Ações', 10,
                                      width: 72,
                                      numeric: true,
                                      sortable: false),
                                ],
                              ),
                            );

                            final dataTextStyle = TextStyle(
                              fontSize: 12,
                              color: colors.textPrimary,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ],
                            );

                            final bodyList = Expanded(
                              child: Scrollbar(
                                controller: _tableVScrollCtrl,
                                thumbVisibility: true,
                                interactive: true,
                                notificationPredicate: (n) =>
                                    n.metrics.axis == Axis.vertical,
                                child: DefaultTextStyle(
                                  style: dataTextStyle,
                                  child: ListView.separated(
                                    controller: _tableVScrollCtrl,
                                    physics: const ClampingScrollPhysics(),
                                    itemCount: positions.length,
                                    separatorBuilder: (_, _) => Divider(
                                      height: 1,
                                      thickness: 0.6,
                                      color: colors.borderGlass
                                          .withValues(alpha: 0.55),
                                    ),
                                    itemBuilder: (ctx, i) {
                                      final p = positions[i];
                                      final cur = p.asset.currency;
                                      final pnlColor =
                                          p.unrealizedPnlCents >= 0
                                              ? colors.income
                                              : colors.expense;
                                      return Container(
                                        constraints:
                                            const BoxConstraints(minHeight: 42),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 4,
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: InkWell(
                                                onTap: () =>
                                                    showAssetOperationsModal(
                                                  context,
                                                  widget.store,
                                                  p.asset,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                                child: Tooltip(
                                                  message:
                                                      'Ver movimentações de ${p.asset.displayCode}',
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    mainAxisAlignment:
                                                        MainAxisAlignment
                                                            .center,
                                                    children: [
                                                      Text(
                                                        p.asset.displayCode,
                                                        style: TextStyle(
                                                          fontSize: 12.5,
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          color: colors.accent,
                                                        ),
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                      Text(
                                                        p.asset.isPension
                                                            ? '${p.asset.name} · ${p.asset.pensionBadgeSummary}'
                                                            : (p.asset.isFund
                                                                ? '${p.asset.name} · ${p.asset.fundBadgeSummary}'
                                                                : p.asset.name),
                                                        style: TextStyle(
                                                          fontSize: 10.5,
                                                          color: colors
                                                              .textSecondary,
                                                        ),
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                            SizedBox(
                                              width: 58,
                                              child: Text(
                                                p.asset.assetClass.shortLabel,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            numCell(
                                              72,
                                              Text(formatInvestQty(p.currentQty,
                                                  p.asset.assetClass)),
                                            ),
                                            numCell(
                                              108,
                                              Text(formatCurrency(
                                                  p.currentCostBasisCents,
                                                  cur)),
                                            ),
                                            numCell(
                                              96,
                                              Text(formatCurrency(
                                                  p.avgBuyPriceCents, cur)),
                                            ),
                                            numCell(
                                              90,
                                              Text(p.avgSellPriceCents > 0
                                                  ? formatCurrency(
                                                      p.avgSellPriceCents, cur)
                                                  : '—'),
                                            ),
                                            numCell(
                                              118,
                                              InkWell(
                                                onTap: () =>
                                                    _editPriceInline(p),
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Text(
                                                      (p.asset.isFund &&
                                                              p.asset.quotaValue !=
                                                                  null &&
                                                              p.asset.quotaValue! >
                                                                  0)
                                                          ? p.asset.quotaValue!
                                                              .toStringAsFixed(4)
                                                              .replaceAll('.', ',')
                                                          : formatCurrency(
                                                              p.currentUnitPriceCents,
                                                              cur),
                                                    ),
                                                    if (p.asset.manualPrice) ...[
                                                      const SizedBox(width: 4),
                                                      Tooltip(
                                                        message:
                                                            'Preço em modo Manual (clique para editar ou voltar ao automático)',
                                                        child: Container(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                                  horizontal: 4,
                                                                  vertical: 1),
                                                          decoration:
                                                              BoxDecoration(
                                                            color: colors
                                                                .warning
                                                                .withValues(
                                                                    alpha:
                                                                        0.18),
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        4),
                                                          ),
                                                          child: Text(
                                                            'M',
                                                            style: TextStyle(
                                                              fontSize: 9.5,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w800,
                                                              color: colors
                                                                  .warning,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                    const SizedBox(width: 4),
                                                    Icon(Icons.edit_outlined,
                                                        size: 12,
                                                        color:
                                                            colors.textMuted),
                                                  ],
                                                ),
                                              ),
                                            ),
                                            numCell(
                                              114,
                                              Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.end,
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Text(
                                                    formatCurrency(
                                                        p.currentGrossValueCents,
                                                        cur),
                                                    style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w700),
                                                  ),
                                                  if (p.estimatedTaxCents > 0)
                                                    Text(
                                                      'Líq. ${formatCurrency(p.currentNetValueCents, cur)}',
                                                      style: TextStyle(
                                                        fontSize: 9.5,
                                                        color: colors.textMuted,
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                            numCell(
                                              102,
                                              Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.end,
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Text(
                                                    formatCurrency(
                                                        p.unrealizedPnlCents,
                                                        cur),
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      color: pnlColor,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                  Text(
                                                    '${p.unrealizedPnlPct >= 0 ? "+" : ""}${p.unrealizedPnlPct.toStringAsFixed(2)}%',
                                                    style: TextStyle(
                                                      fontSize: 10.5,
                                                      color: pnlColor,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            numCell(
                                              96,
                                              Text(formatCurrency(
                                                  p.totalDividendsCents, cur)),
                                            ),
                                            SizedBox(
                                              width: 72,
                                              child: Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.end,
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  IconButton(
                                                    tooltip: 'Nova Operação',
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                    padding: EdgeInsets.zero,
                                                    style: IconButton.styleFrom(
                                                      tapTargetSize:
                                                          MaterialTapTargetSize
                                                              .shrinkWrap,
                                                    ),
                                                    constraints:
                                                        const BoxConstraints(
                                                      minWidth: 32,
                                                      minHeight: 32,
                                                    ),
                                                    icon: const Icon(
                                                        Icons
                                                            .add_circle_outline,
                                                        size: 16),
                                                    onPressed: () =>
                                                        showInvestmentOperationModal(
                                                      context,
                                                      widget.store,
                                                      initialAsset: p.asset,
                                                    ),
                                                  ),
                                                  IconButton(
                                                    tooltip: 'Editar Ativo',
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                    padding: EdgeInsets.zero,
                                                    style: IconButton.styleFrom(
                                                      tapTargetSize:
                                                          MaterialTapTargetSize
                                                              .shrinkWrap,
                                                    ),
                                                    constraints:
                                                        const BoxConstraints(
                                                      minWidth: 32,
                                                      minHeight: 32,
                                                    ),
                                                    icon: const Icon(
                                                        Icons.edit_outlined,
                                                        size: 16),
                                                    onPressed: () =>
                                                        showInvestmentAssetModal(
                                                      context,
                                                      widget.store,
                                                      existing: p.asset,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                            );

                            final tableContent = Column(
                              children: [
                                headerRow,
                                bodyList,
                              ],
                            );

                            if (!needsHScroll) {
                              return tableContent;
                            }

                            return Scrollbar(
                              controller: _tableHScrollCtrl,
                              thumbVisibility: true,
                              trackVisibility: true,
                              interactive: true,
                              notificationPredicate: (n) =>
                                  n.metrics.axis == Axis.horizontal,
                              child: SingleChildScrollView(
                                controller: _tableHScrollCtrl,
                                scrollDirection: Axis.horizontal,
                                physics: const ClampingScrollPhysics(),
                                padding: const EdgeInsets.only(bottom: 12),
                                child: SizedBox(
                                  width: minTableWidth,
                                  height: (innerH - 12)
                                      .clamp(120.0, double.infinity),
                                  child: tableContent,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    );
                  },
                ),
        ),
        if (positions.isNotEmpty)
          _buildPositionsTotalsFooter(colors, isMobile, positions),
      ],
    );
  }

  Widget _buildPositionsTotalsFooter(
    OpenMoneyColors colors,
    bool isMobile,
    List<AssetPositionSummary> positions,
  ) {
    final baseCur = widget.store.baseCurrency;
    int totalCost = 0;
    int totalGross = 0;
    int totalNet = 0;
    int totalTax = 0;
    for (final p in positions) {
      final cur = p.asset.currency;
      totalCost += widget.store.convertToBase(p.currentCostBasisCents, cur);
      totalGross += widget.store.convertToBase(p.currentGrossValueCents, cur);
      totalNet += widget.store.convertToBase(p.currentNetValueCents, cur);
      totalTax += widget.store.convertToBase(p.estimatedTaxCents, cur);
    }
    final totalPnl = totalGross - totalCost;
    final totalPnlPct = totalCost > 0 ? (totalPnl / totalCost) * 100.0 : 0.0;
    final pnlColor = totalPnl >= 0 ? colors.income : colors.expense;

    Widget stat(String label, String val, {Color? color, String? sub}) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 10, color: colors.textSecondary),
          ),
          Wrap(
            spacing: 4,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                val,
                style: TextStyle(
                  fontSize: isMobile ? 12 : 13,
                  fontWeight: FontWeight.w800,
                  color: color ?? colors.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (sub != null)
                Text(
                  sub,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: color ?? colors.textMuted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
        ],
      );
    }

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: isMobile ? 12 : 20,
        vertical: isMobile ? 8 : 10,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        border: Border(top: BorderSide(color: colors.borderGlass)),
      ),
      child: Wrap(
        spacing: isMobile ? 14 : 24,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Text(
            'Totais (${positions.length} ativo${positions.length == 1 ? "" : "s"})',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: colors.textSecondary,
            ),
          ),
          Wrap(
            spacing: isMobile ? 14 : 24,
            runSpacing: 6,
            children: [
              stat('Valor Compra', formatCurrency(totalCost, baseCur)),
              stat(
                'Valor Atual',
                formatCurrency(totalGross, baseCur),
                sub: totalTax > 0
                    ? '(Líq. ${formatCurrency(totalNet, baseCur)})'
                    : null,
              ),
              stat(
                'Rentabilidade',
                formatCurrency(totalPnl, baseCur),
                color: pnlColor,
                sub:
                    '(${totalPnlPct >= 0 ? "+" : ""}${totalPnlPct.toStringAsFixed(2)}%)',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMobilePositionCard(
      OpenMoneyColors colors, AssetPositionSummary p) {
    final cur = p.asset.currency;
    final pnlColor =
        p.unrealizedPnlCents >= 0 ? colors.income : colors.expense;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => showAssetOperationsModal(context, widget.store, p.asset),
      child: GlassCard(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${p.asset.displayCode} · ${p.asset.assetClass.shortLabel}',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                          color: colors.accent,
                        ),
                      ),
                      Text(
                        p.asset.name,
                        style: TextStyle(
                            fontSize: 11, color: colors.textSecondary),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      formatCurrency(p.currentGrossValueCents, cur),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                        color: colors.textPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      '${formatCurrency(p.unrealizedPnlCents, cur)} (${p.unrealizedPnlPct.toStringAsFixed(2)}%)',
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: pnlColor),
                    ),
                  ],
                ),
              ],
            ),
            const Divider(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(
                    'Qtde: ${formatInvestQty(p.currentQty, p.asset.assetClass)}',
                    style: const TextStyle(fontSize: 11.5)),
                Text(
                    'Compra: ${formatCurrency(p.currentCostBasisCents, cur)}',
                    style: const TextStyle(fontSize: 11.5)),
                Text('PM Compra: ${formatCurrency(p.avgBuyPriceCents, cur)}',
                    style: const TextStyle(fontSize: 11.5)),
                if (p.avgSellPriceCents > 0)
                  Text('PM Venda: ${formatCurrency(p.avgSellPriceCents, cur)}',
                      style: const TextStyle(fontSize: 11.5)),
                InkWell(
                  onTap: () => _editPriceInline(p),
                  child: Text(
                    p.asset.isPension
                        ? 'Saldo Bruto: ${formatCurrency(p.currentGrossValueCents, cur)} ✎'
                        : 'Atual: ${formatCurrency(p.currentUnitPriceCents, cur)} ✎',
                    style: TextStyle(
                        fontSize: 11.5,
                        color: colors.accent,
                        fontWeight: FontWeight.w700),
                  ),
                ),
                if (p.estimatedTaxCents > 0)
                  Text(
                    'Líq.: ${formatCurrency(p.currentNetValueCents, cur)} · IR est.: ${formatCurrency(p.estimatedTaxCents, cur)}',
                    style: TextStyle(
                        fontSize: 11, color: colors.textSecondary),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

}
