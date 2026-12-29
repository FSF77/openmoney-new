part of 'investments_view.dart';

extension _InvestmentsOperationsTabExt on _InvestmentsViewState {
  Widget _buildOperationsTab(OpenMoneyColors colors, bool isMobile) {
    final ops = List<InvestOperation>.from(widget.store.db.investOps)
      ..sort((a, b) => b.date.compareTo(a.date));
    if (ops.isEmpty) {
      return Center(
        child: Text('Nenhuma operação registrada ainda.',
            style: TextStyle(fontSize: 13, color: colors.textSecondary)),
      );
    }
    final estCount = widget.store.pendingEstimatedDividendsCount;
    final futureOffCount = widget.store.pendingFutureOfficialDividendsCount;
    final orphanCount = widget.store.orphanedIncomeOpsCount;
    final hasAnyCleanup = estCount > 0 || futureOffCount > 0 || orphanCount > 0;

    final listView = ListView.builder(
      padding: EdgeInsets.fromLTRB(
        isMobile ? 10 : 16,
        8,
        isMobile ? 10 : 16,
        14,
      ),
      itemCount: ops.length,
      itemBuilder: (ctx, i) {
        final op = ops[i];
        final asset = widget.store.investAssetById(op.assetId);
        final accName = widget.store.accById(op.accountId)?.name ?? '';
        final cur = asset?.currency ?? widget.store.baseCurrency;
        final isOrphanIncome =
            op.type.isIncome && widget.store.isInvestOpLinkedTxMissing(op);
        final isConfirmedPending =
            widget.store.isInvestOpConfirmedPending(op);
        return Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: isMobile
              ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
              : null,
          decoration: BoxDecoration(
            color: colors.surfaceCard,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: colors.borderGlass),
          ),
          child: isMobile
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Text(
                            '${op.type.label} · ${asset?.displayCode ?? "Ativo"}',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              color: colors.textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (op.isEstimated) ...[
                          _buildOpBadge('PREVISÃO', colors.accent),
                          const SizedBox(width: 6),
                        ],
                        if (isConfirmedPending) ...[
                          _buildOpBadge('CONFIRMADO', colors.income),
                          const SizedBox(width: 6),
                        ],
                        if (isOrphanIncome) ...[
                          _buildOpBadge('SEM EXTRATO', colors.warning),
                          const SizedBox(width: 6),
                        ],
                        Text(
                          formatCurrency(op.totalCents, cur),
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                            color: op.type.isCashIn
                                ? colors.income
                                : colors.textPrimary,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${fmtDate(op.date)}${accName.isNotEmpty ? " · $accName" : ""}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: colors.accent,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Qtde: ${formatInvestQty(op.quantity, asset?.assetClass ?? InvestAssetClass.stock)} · Unit: ${formatCurrency(op.unitPriceCents, cur)}'
                                '${op.taxCents > 0 ? " · IR: ${formatCurrency(op.taxCents, cur)}" : ""}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: colors.textSecondary,
                                ),
                              ),
                              if (op.memo.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  op.memo,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: colors.textMuted,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          tooltip: 'Editar operação',
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(),
                          padding: const EdgeInsets.all(4),
                          icon: const Icon(Icons.edit_outlined, size: 17),
                          onPressed: () => showInvestmentOperationModal(
                            context,
                            widget.store,
                            existingOp: op,
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: 'Excluir operação',
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(),
                          padding: const EdgeInsets.all(4),
                          icon: Icon(Icons.delete_outline,
                              size: 17, color: colors.expense),
                          onPressed: () => confirmDeleteInvestOperation(
                            context,
                            widget.store,
                            op,
                          ),
                        ),
                      ],
                    ),
                  ],
                )
              : ListTile(
                  dense: true,
                  title: Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${op.type.label} · ${asset?.displayCode ?? "Ativo"}${accName.isNotEmpty ? " · $accName" : ""}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            color: colors.textPrimary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (op.isEstimated) ...[
                        const SizedBox(width: 6),
                        _buildOpBadge('PREVISÃO', colors.accent),
                      ],
                      if (isConfirmedPending) ...[
                        const SizedBox(width: 6),
                        _buildOpBadge('CONFIRMADO', colors.income),
                      ],
                      if (isOrphanIncome) ...[
                        const SizedBox(width: 6),
                        _buildOpBadge('SEM EXTRATO', colors.warning),
                      ],
                    ],
                  ),
                  subtitle: Text(
                    '${fmtDate(op.date)} · Qtde: ${formatInvestQty(op.quantity, asset?.assetClass ?? InvestAssetClass.stock)} · Unit: ${formatCurrency(op.unitPriceCents, cur)}'
                    '${op.taxCents > 0 ? " · IR: ${formatCurrency(op.taxCents, cur)}" : ""}'
                    '${op.memo.isNotEmpty ? " · ${op.memo}" : ""}',
                    style: TextStyle(fontSize: 11.5, color: colors.textSecondary),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        formatCurrency(op.totalCents, cur),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: op.type.isCashIn
                              ? colors.income
                              : colors.textPrimary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Editar operação',
                        visualDensity: VisualDensity.compact,
                        constraints:
                            const BoxConstraints(minWidth: 30, minHeight: 30),
                        padding: const EdgeInsets.all(4),
                        icon: const Icon(Icons.edit_outlined, size: 17),
                        onPressed: () => showInvestmentOperationModal(
                          context,
                          widget.store,
                          existingOp: op,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Excluir operação',
                        visualDensity: VisualDensity.compact,
                        constraints:
                            const BoxConstraints(minWidth: 30, minHeight: 30),
                        padding: const EdgeInsets.all(4),
                        icon: Icon(Icons.delete_outline,
                            size: 17, color: colors.expense),
                        onPressed: () => confirmDeleteInvestOperation(
                          context,
                          widget.store,
                          op,
                        ),
                      ),
                    ],
                  ),
                ),
        );
      },
    );

    if (!hasAnyCleanup) return listView;

    return Column(
      children: [
        _buildOperationsCleanupBar(
          colors,
          isMobile: isMobile,
          estCount: estCount,
          futureTotalCount: estCount + futureOffCount,
          orphanCount: orphanCount,
        ),
        Expanded(child: listView),
      ],
    );
  }

  Widget _buildOpBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }

  Future<void> _confirmAndRunOpCleanup({
    required String title,
    required String message,
    required String confirmLabel,
    required int Function() action,
    required String Function(int removed) feedbackBuilder,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final removed = action();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(feedbackBuilder(removed))),
    );
  }

  Widget _buildOperationsCleanupBar(
    OpenMoneyColors colors, {
    required bool isMobile,
    required int estCount,
    required int futureTotalCount,
    required int orphanCount,
  }) {
    return Container(
      width: double.infinity,
      margin: EdgeInsets.fromLTRB(isMobile ? 10 : 16, 8, isMobile ? 10 : 16, 2),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surfaceCard,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.borderGlass),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (estCount > 0)
            OutlinedButton.icon(
              icon: const Icon(Icons.auto_fix_off_outlined, size: 15),
              label: Text('Limpar previsões ($estCount)'),
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.accent,
                side: BorderSide(color: colors.accent.withValues(alpha: 0.45)),
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () => _confirmAndRunOpCleanup(
                title: 'Limpar previsões de proventos',
                message:
                    'Remove $estCount previsão(ões) futura(s) marcada(s) como PREVISÃO (e seus lançamentos pendentes na conta). Proventos oficiais divulgados pela B3 serão mantidos.',
                confirmLabel: 'Limpar previsões',
                action: widget.store.clearEstimatedDividends,
                feedbackBuilder: (n) => '$n previsão(ões) removida(s).',
              ),
            ),
          if (futureTotalCount > 0)
            OutlinedButton.icon(
              icon: const Icon(Icons.event_busy_outlined, size: 15),
              label: Text('Limpar proventos futuros ($futureTotalCount)'),
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.expense,
                side: BorderSide(color: colors.expense.withValues(alpha: 0.45)),
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () => _confirmAndRunOpCleanup(
                title: 'Limpar todos os proventos futuros',
                message:
                    'Remove $futureTotalCount provento(s) futuro(s) ainda pendente(s) (previsões e oficiais não conciliados) tanto da aba Operações quanto dos movimentos da conta.',
                confirmLabel: 'Limpar futuros',
                action: () =>
                    widget.store.clearPendingFutureDividends(includeOfficial: true),
                feedbackBuilder: (n) =>
                    '$n provento(s) futuro(s) pendente(s) removido(s).',
              ),
            ),
          if (orphanCount > 0)
            OutlinedButton.icon(
              icon: const Icon(Icons.link_off_outlined, size: 15),
              label: Text('Limpar órfãos sem extrato ($orphanCount)'),
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.warning,
                side: BorderSide(color: colors.warning.withValues(alpha: 0.55)),
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () => _confirmAndRunOpCleanup(
                title: 'Limpar proventos órfãos',
                message:
                    'Remove $orphanCount provento(s) da aba Operações cujo lançamento já foi excluído do extrato da conta.',
                confirmLabel: 'Limpar órfãos',
                action: widget.store.clearOrphanedIncomeOps,
                feedbackBuilder: (n) =>
                    '$n provento(s) órfão(s) removido(s).',
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildAnalyticsTab(
      OpenMoneyColors colors, PortfolioSummary summary, String baseCur) {
    if (summary.byClass.isEmpty) {
      return Center(
        child: Text('Adicione ativos para visualizar a alocação.',
            style: TextStyle(fontSize: 13, color: colors.textSecondary)),
      );
    }
    final palette = [
      colors.accent,
      colors.income,
      colors.warning,
      colors.accentIndigo,
      Colors.teal,
      Colors.deepOrange,
      Colors.pink,
      Colors.blueGrey,
    ];
    final entries = summary.byClass.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final total = summary.totalMarketValueGrossCents;
    final cashBal = widget.store.investmentCashBalance(accountId: _accountFilter);
    final aiReport = InvestmentInsightsEngine.analyze(
      summary: summary,
      cashBalanceCents: cashBal,
      baseCurrency: baseCur,
    );

    final curYear = DateTime.now().year;
    final hasPgbl = widget.store.db.investAssets.any((a) =>
        !a.inactive &&
        a.isPension &&
        (a.pensionType ?? '').trim().toUpperCase() == 'PGBL');
    final pgblYearCents =
        hasPgbl ? widget.store.pgblContributionsInYearCents(curYear) : 0;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Wrap(
        spacing: 16,
        runSpacing: 16,
        children: [
          if (hasPgbl)
            GlassCard(
              padding: const EdgeInsets.all(16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.savings_outlined,
                            size: 18, color: colors.accent),
                        const SizedBox(width: 8),
                        Text(
                          'Aportes PGBL em $curYear',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      formatCurrency(pgblYearCents, baseCur),
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: colors.accent,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Aportes em PGBL são dedutíveis até 12% da renda bruta tributável anual na declaração completa do IRPF.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          GlassCard(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Alocação por Classe',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      )),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 190,
                    child: PieChart(
                      PieChartData(
                        centerSpaceRadius: 40,
                        sectionsSpace: 2,
                        sections: [
                          for (int i = 0; i < entries.length; i++)
                            PieChartSectionData(
                              value: entries[i].value.toDouble(),
                              color: palette[i % palette.length],
                              title: total > 0
                                  ? '${((entries[i].value / total) * 100).toStringAsFixed(0)}%'
                                  : '',
                              titleStyle: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (int i = 0; i < entries.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: palette[i % palette.length],
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                              child: Text(entries[i].key.label,
                                  style: const TextStyle(fontSize: 12))),
                          Text(formatCurrency(entries[i].value, baseCur),
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          GlassCard(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 280, maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.auto_awesome_rounded,
                          size: 18, color: colors.accent),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Análise de IA Local',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: (aiReport.diversificationScore >= 70
                                  ? colors.income
                                  : aiReport.diversificationScore >= 45
                                      ? colors.warning
                                      : colors.expense)
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'Score ${aiReport.diversificationScore}/100 · ${aiReport.scoreLabel}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: aiReport.diversificationScore >= 70
                                ? colors.income
                                : aiReport.diversificationScore >= 45
                                    ? colors.warning
                                    : colors.expense,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Diagnóstico 100% offline da carteira. Toque em um insight para aprofundar com a IA.',
                          style: TextStyle(
                              fontSize: 11.5, color: colors.textSecondary),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () => showAiAssistantModal(
                          context,
                          widget.store,
                          initialPrompt:
                              'Faça uma análise completa da minha carteira de investimentos: diversificação, riscos, renda fixa/IR e oportunidades.',
                        ),
                        icon: const Icon(Icons.chat_bubble_outline_rounded,
                            size: 14),
                        label: const Text('Perguntar à IA'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          minimumSize: const Size(0, 30),
                          textStyle: const TextStyle(
                              fontSize: 11.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  if (aiReport.fixedIncomeByIndexer.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: aiReport.fixedIncomeByIndexer.entries
                          .map((e) => Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: colors.surfaceCard,
                                  borderRadius: BorderRadius.circular(6),
                                  border:
                                      Border.all(color: colors.borderGlass),
                                ),
                                child: Text(
                                  'RF ${e.key}: ${formatCurrency(e.value, baseCur)}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: colors.textPrimary,
                                  ),
                                ),
                              ))
                          .toList(),
                    ),
                  ],
                  const SizedBox(height: 10),
                  if (aiReport.insights.isEmpty)
                    Text(
                      'Nenhum alerta relevante identificado no momento.',
                      style: TextStyle(
                          fontSize: 12, color: colors.textSecondary),
                    )
                  else
                    for (final ins in aiReport.insights) ...[
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => showAiAssistantModal(
                          context,
                          widget.store,
                          initialPrompt: ins.aiPrompt,
                        ),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 7),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: colors.surfaceCard,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: ins.severity ==
                                      InvestmentInsightSeverity.critical
                                  ? colors.expense.withValues(alpha: 0.45)
                                  : ins.severity ==
                                          InvestmentInsightSeverity.warning
                                      ? colors.warning.withValues(alpha: 0.45)
                                      : ins.severity ==
                                              InvestmentInsightSeverity.positive
                                          ? colors.income
                                              .withValues(alpha: 0.40)
                                          : colors.borderGlass,
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                ins.severity ==
                                        InvestmentInsightSeverity.critical
                                    ? Icons.error_outline_rounded
                                    : ins.severity ==
                                            InvestmentInsightSeverity.warning
                                        ? Icons.warning_amber_rounded
                                        : ins.severity ==
                                                InvestmentInsightSeverity
                                                    .positive
                                            ? Icons.trending_up_rounded
                                            : Icons.lightbulb_outline_rounded,
                                size: 16,
                                color: ins.severity ==
                                        InvestmentInsightSeverity.critical
                                    ? colors.expense
                                    : ins.severity ==
                                            InvestmentInsightSeverity.warning
                                        ? colors.warning
                                        : ins.severity ==
                                                InvestmentInsightSeverity
                                                    .positive
                                            ? colors.income
                                            : colors.accent,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${ins.category} · ${ins.title}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: colors.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      ins.detail,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: colors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.chevron_right_rounded,
                                  size: 16, color: colors.textMuted),
                            ],
                          ),
                        ),
                      ),
                    ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
