part of 'tax_irpf_view.dart';

extension _TaxOptimizerTabExt on _TaxIrpfViewState {
  Widget _buildOptimizerTab(
    BuildContext context,
    OpenMoneyColors colors,
    TaxOptimizationReport report,
    List<MonthlyTaxSummary> yearMonths,
  ) {
    final isMobile = MediaQuery.of(context).size.width < 760;
    final currentMonthSummary = yearMonths.firstWhere(
      (m) => m.monthYM == report.monthYM,
      orElse: () => yearMonths.last,
    );

    final stockPct = (report.stocksSoldMonthCents /
            TaxDarfEngine.stockMonthlyExemptionCents)
        .clamp(0.0, 1.0);
    final cryptoPct = (report.cryptoSoldMonthCents /
            TaxDarfEngine.cryptoMonthlyExemptionCents)
        .clamp(0.0, 1.0);
    final pgblPct = report.pgbl.maxDeductible12PctCents > 0
        ? (report.pgbl.pgblContributedOwnCents /
                report.pgbl.maxDeductible12PctCents)
            .clamp(0.0, 1.0)
        : 0.0;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        isMobile ? 12 : 20,
        4,
        isMobile ? 12 : 20,
        24,
      ),
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final colCount = constraints.maxWidth >= 900
                ? 4
                : (constraints.maxWidth >= 560 ? 2 : 1);
            const spacing = 12.0;
            final cardWidth =
                (constraints.maxWidth - (colCount - 1) * spacing) / colCount;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                SizedBox(
                  width: cardWidth,
                  child: _kpiCard(
                    colors,
                    title: 'DARF Pendente (${report.monthYM})',
                    value: brl(currentMonthSummary.remainingToPayCents),
                    subtitle: currentMonthSummary.status.label,
                    accent: currentMonthSummary.remainingToPayCents > 0
                        ? colors.expense
                        : colors.income,
                    icon: Icons.receipt_long_rounded,
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: _progressKpiCard(
                    colors,
                    title: 'Isenção Ações BR (R\$ 20k/mês)',
                    value: brl(report.stocksExemptionRemainingCents),
                    subtitle:
                        'Vendido: ${brl(report.stocksSoldMonthCents)} · Restante',
                    progress: stockPct,
                    accent: stockPct >= 1.0 ? colors.warning : colors.income,
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: _progressKpiCard(
                    colors,
                    title: 'Isenção Cripto BR (R\$ 35k/mês)',
                    value: brl(report.cryptoExemptionRemainingCents),
                    subtitle:
                        'Vendido: ${brl(report.cryptoSoldMonthCents)} · Restante',
                    progress: cryptoPct,
                    accent: cryptoPct >= 1.0 ? colors.warning : colors.income,
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: _progressKpiCard(
                    colors,
                    title: 'Economia PGBL 12% (${report.pgbl.year})',
                    value: brl(report.pgbl.estimatedTaxSavingsCents),
                    subtitle: report.pgbl.taxableIncomeCents > 0
                        ? 'Gap: ${brl(report.pgbl.remainingGapCents)} (Teto: ${brl(report.pgbl.maxDeductible12PctCents)})'
                        : 'Configure sua renda tributável na aba Config.',
                    progress: pgblPct,
                    accent: colors.accent,
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.auto_awesome_rounded,
                      color: colors.accent, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    'Oportunidades & Alertas Fiscais Ativos',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (report.alerts.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'Nenhum alerta fiscal urgente no momento. Continue mantendo suas operações e categorias atualizadas.',
                    style: TextStyle(
                      fontSize: 13,
                      color: colors.textSecondary,
                    ),
                  ),
                )
              else
                ...report.alerts.map((al) {
                  final Color sevColor = switch (al.severity) {
                    TaxAlertSeverity.positive => colors.income,
                    TaxAlertSeverity.warning => colors.warning,
                    TaxAlertSeverity.critical => colors.expense,
                    TaxAlertSeverity.info => colors.accent,
                  };
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: sevColor.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: sevColor.withValues(alpha: 0.28)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                al.title,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: colors.textPrimary,
                                ),
                              ),
                            ),
                            if (al.estimatedSavingsCents > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: colors.income.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'Economia est.: ${brl(al.estimatedSavingsCents)}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: colors.income,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          al.detail,
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.4,
                            color: colors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            icon: const Icon(Icons.chat_bubble_outline_rounded,
                                size: 15),
                            label: const Text('Perguntar à IA'),
                            onPressed: () {
                              if (MediaQuery.of(context).size.width >= 860) {
                                widget.store.openAiAssistant(
                                    initialPrompt: al.aiPrompt);
                              } else {
                                showAiAssistantModal(
                                  context,
                                  widget.store,
                                  initialPrompt: al.aiPrompt,
                                );
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
      ],
    );
  }

  Widget _kpiCard(
    OpenMoneyColors colors, {
    required String title,
    required String value,
    required String subtitle,
    required Color accent,
    required IconData icon,
  }) {
    return GlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: colors.textSecondary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }

  Widget _progressKpiCard(
    OpenMoneyColors colors, {
    required String title,
    required String value,
    required String subtitle,
    required double progress,
    required Color accent,
  }) {
    return GlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: colors.textSecondary,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 5,
              backgroundColor: colors.borderGlass.withValues(alpha: 0.35),
              valueColor: AlwaysStoppedAnimation<Color>(accent),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 11,
              color: colors.textSecondary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
