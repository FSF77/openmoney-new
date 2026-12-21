part of 'tax_irpf_view.dart';

extension _TaxDarfTabExt on _TaxIrpfViewState {
  Widget _buildDarfTab(
    BuildContext context,
    OpenMoneyColors colors,
    List<MonthlyTaxSummary> months,
    IrpfForeignAnnualSummary foreign,
  ) {
    final isMobile = MediaQuery.of(context).size.width < 760;
    final targetYM = '$_selectedYear-${pad2(_selectedMonth)}';
    final selected = months.firstWhere(
      (m) => m.monthYM == targetYM,
      orElse: () => months.first,
    );

    const monthAbbr = [
      'Jan', 'Fev', 'Mar', 'Abr', 'Mai', 'Jun',
      'Jul', 'Ago', 'Set', 'Out', 'Nov', 'Dez',
    ];

    return ListView(
      padding: EdgeInsets.fromLTRB(
        isMobile ? 12 : 20,
        4,
        isMobile ? 12 : 20,
        24,
      ),
      children: [
        // Seletor de Meses Jan..Dez com badge de status
        GlassCard(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: List.generate(months.length, (i) {
              final m = months[i];
              final isSelected = (i + 1) == _selectedMonth;
              final Color badgeColor = switch (m.status) {
                MonthlyTaxStatus.due => colors.expense,
                MonthlyTaxStatus.paid => colors.income,
                MonthlyTaxStatus.accumulated => colors.warning,
                MonthlyTaxStatus.loss => colors.accent,
                MonthlyTaxStatus.exempt => colors.textSecondary,
              };
              return ChoiceChip(
                selected: isSelected,
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(monthAbbr[i]),
                    if (m.totalDarfPayableCents > 0 ||
                        m.status == MonthlyTaxStatus.loss ||
                        m.status == MonthlyTaxStatus.paid) ...[
                      const SizedBox(width: 5),
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: badgeColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ],
                ),
                onSelected: (_) {
                  _updateState(() => _selectedMonth = i + 1);
                },
              );
            }),
          ),
        ),
        const SizedBox(height: 12),

        // Resumo dos DARFs do Mês
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Competência ${fmtMonth(selected.monthYM)} · ${selected.status.label}',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Vencimento do DARF: ${fmtDate(selected.darf6015DueDateIso)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (selected.darf6015PayableCents > 0)
                        FilledButton.icon(
                          icon: const Icon(Icons.check_circle_outline, size: 16),
                          label: Text(
                              'Pagar DARF 6015 (${brl(selected.darf6015PayableCents)})'),
                          onPressed: () => _showPayDarfDialog(
                            context,
                            monthYM: selected.monthYM,
                            code: '6015',
                            amountCents: selected.darf6015PayableCents,
                          ),
                        ),
                      if (selected.darf4600PayableCents > 0)
                        FilledButton.icon(
                          icon: const Icon(Icons.check_circle_outline, size: 16),
                          label: Text(
                              'Pagar DARF 4600 (${brl(selected.darf4600PayableCents)})'),
                          onPressed: () => _showPayDarfDialog(
                            context,
                            monthYM: selected.monthYM,
                            code: '4600',
                            amountCents: selected.darf4600PayableCents,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              if (selected.darf6015CarryOutCents > 0 ||
                  selected.darf4600CarryOutCents > 0) ...[
                const SizedBox(height: 10),
                Text(
                  'DARF < R\$ 10,00 acumulado para o próximo mês: '
                  '${selected.darf6015CarryOutCents > 0 ? "6015 (${brl(selected.darf6015CarryOutCents)}) " : ""}'
                  '${selected.darf4600CarryOutCents > 0 ? "4600 (${brl(selected.darf4600CarryOutCents)})" : ""}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.warning,
                  ),
                ),
              ],
              if (selected.paidRecords.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: selected.paidRecords
                      .map((r) => Chip(
                            avatar: Icon(Icons.verified_rounded,
                                size: 16, color: colors.income),
                            label: Text(
                              'DARF ${r.code} pago: ${brl(r.amountCents)} (${r.paidDate != null ? fmtDate(r.paidDate!) : "-"})',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            onDeleted: () =>
                                widget.store.deleteDarfRecord(r.id),
                          ))
                      .toList(),
                ),
              ],
              const SizedBox(height: 14),
              // Tabela por cesta
              ...TaxPoolKind.values.map((pool) {
                final res = selected.pools[pool];
                if (res == null) return const SizedBox.shrink();
                if (res.grossSalesCents == 0 &&
                    res.lossCarryInCents == 0 &&
                    res.netTaxCents == 0) {
                  return const SizedBox.shrink();
                }
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.bgSecondary.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(8),
                    border:
                        Border.all(color: colors.borderGlass.withValues(alpha: 0.35)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${pool.label} (DARF ${pool.darfCode})',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: colors.textPrimary,
                              ),
                            ),
                          ),
                          if (res.isExemptMonth)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: colors.income.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                'ISENTO NO MÊS',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: colors.income,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 16,
                        runSpacing: 4,
                        children: [
                          _miniMetric(colors, 'Vendas Brutas',
                              brl(res.grossSalesCents)),
                          _miniMetric(colors, 'Resultado',
                              brl(res.realizedPnlCents)),
                          if (res.exemptProfitCents > 0)
                            _miniMetric(colors, 'Lucro Isento',
                                brl(res.exemptProfitCents)),
                          _miniMetric(colors, 'Prejuízo Ant.',
                              brl(res.lossCarryInCents)),
                          _miniMetric(colors, 'Compensado',
                              brl(res.lossCompensatedCents)),
                          _miniMetric(colors, 'Imposto (${res.irRatePct}%)',
                              brl(res.netTaxCents)),
                          _miniMetric(colors, 'Prejuízo Seg.',
                              brl(res.lossCarryOutCents)),
                        ],
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Vendas do mês
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Operações de Venda em ${fmtMonth(selected.monthYM)} (${selected.sales.length})',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              if (selected.sales.isEmpty)
                Text(
                  'Nenhuma venda tributável registrada neste mês.',
                  style: TextStyle(fontSize: 12.5, color: colors.textSecondary),
                )
              else
                ...selected.sales.map((s) {
                  final pnlColor =
                      s.pnlCents >= 0 ? colors.income : colors.expense;
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '${fmtDate(s.date)} · ${s.ticker} (${s.pool.shortLabel})'
                      '${s.isExempt ? " · ISENTO" : ""}',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: colors.textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      'Qtd: ${formatInvestQty(s.quantity, s.assetClass)} · '
                      'Venda líq.: ${brl(s.netProceedsCents)} · '
                      'Custo: ${brl(s.costBasisCents)}'
                      '${s.irrfCents > 0 ? " · IRRF: ${brl(s.irrfCents)}" : ""}',
                      style:
                          TextStyle(fontSize: 11.5, color: colors.textSecondary),
                    ),
                    trailing: Text(
                      brl(s.pnlCents),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: pnlColor,
                      ),
                    ),
                  );
                }),
            ],
          ),
        ),

        if (foreign.totalGainsCents > 0 ||
            foreign.totalLossesCents > 0 ||
            foreign.dividendsCents > 0) ...[
          const SizedBox(height: 12),
          GlassCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Exterior — Lei 14.754/2023 (Apuração Anual $_selectedYear)',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 16,
                  runSpacing: 6,
                  children: [
                    _miniMetric(
                        colors, 'Ganhos', brl(foreign.totalGainsCents)),
                    _miniMetric(
                        colors, 'Perdas', brl(foreign.totalLossesCents)),
                    _miniMetric(
                        colors, 'Dividendos', brl(foreign.dividendsCents)),
                    _miniMetric(colors, 'IR Pago Ext.',
                        brl(foreign.foreignTaxPaidCents)),
                    _miniMetric(colors, 'IR 15% DAA',
                        brl(foreign.taxDue15PctCents)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _miniMetric(OpenMoneyColors colors, String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 10.5, color: colors.textSecondary),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: colors.textPrimary,
          ),
        ),
      ],
    );
  }

  Future<void> _showPayDarfDialog(
    BuildContext context, {
    required String monthYM,
    required String code,
    required int amountCents,
  }) async {
    final nonCardAccounts = widget.store.db.accounts
        .where((a) => !a.isInactive && a.type != kCardType)
        .toList();
    String? selectedAccId =
        nonCardAccounts.isNotEmpty ? nonCardAccounts.first.id : null;
    bool createTx = selectedAccId != null;
    final dateCtrl = TextEditingController(text: todayISO());
    final amountCtrl = TextEditingController(text: formatInputCents(amountCents));

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocalState) => AlertDialog(
          title: Text('Registrar Pagamento DARF $code ($monthYM)'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: amountCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Valor Pago (R\$)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: dateCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Data do Pagamento (AAAA-MM-DD)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: createTx,
                  title: const Text('Lançar despesa no extrato da conta'),
                  onChanged: nonCardAccounts.isEmpty
                      ? null
                      : (v) => setLocalState(() => createTx = v ?? false),
                ),
                if (createTx && nonCardAccounts.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue: selectedAccId,
                    decoration: const InputDecoration(
                      labelText: 'Conta de Débito',
                      border: OutlineInputBorder(),
                    ),
                    items: nonCardAccounts
                        .map((a) => DropdownMenuItem(
                              value: a.id,
                              child: Text(a.name),
                            ))
                        .toList(),
                    onChanged: (v) => setLocalState(() => selectedAccId = v),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                final parsedCents = parseCents(amountCtrl.text) ?? amountCents;
                widget.store.markDarfAsPaid(
                  monthYM: monthYM,
                  code: code,
                  amountCents: parsedCents,
                  paidDate: dateCtrl.text.trim().isNotEmpty
                      ? dateCtrl.text.trim()
                      : todayISO(),
                  payFromAccountId: createTx ? selectedAccId : null,
                );
                Navigator.of(ctx).pop();
              },
              child: const Text('Confirmar Pagamento'),
            ),
          ],
        ),
      ),
    );
    dateCtrl.dispose();
    amountCtrl.dispose();
  }
}
