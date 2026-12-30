part of 'pj_simples_view.dart';

extension _PjSimplesTabsExt on _PjSimplesViewState {
  static const List<String> _mShort = [
    'Jan', 'Fev', 'Mar', 'Abr', 'Mai', 'Jun',
    'Jul', 'Ago', 'Set', 'Out', 'Nov', 'Dez',
  ];

  Widget _buildMonthSelectorRow(
    OpenMoneyColors colors,
    PjSimplesYearSummary yearSummary,
  ) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: List.generate(12, (idx) {
        final m = idx + 1;
        final ms = yearSummary.months[idx];
        final isSelected = _selectedMonth == m;
        Color dotColor = Colors.transparent;
        if (ms.dasStatus == PjDasStatus.paid) {
          dotColor = colors.income;
        } else if (ms.dasStatus == PjDasStatus.overdue) {
          dotColor = colors.expense;
        } else if (ms.dasStatus == PjDasStatus.pending) {
          dotColor = colors.warning;
        }
        return InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => _updateState(() => _selectedMonth = m),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: isSelected
                  ? colors.accent.withValues(alpha: 0.18)
                  : colors.surfaceGlass,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isSelected ? colors.accent : colors.borderGlass,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _mShort[idx],
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                    color: isSelected ? colors.accent : colors.textPrimary,
                  ),
                ),
                if (dotColor != Colors.transparent) ...[
                  const SizedBox(width: 5),
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      }),
    );
  }

  Widget _buildDasSummaryTab(
    BuildContext context,
    OpenMoneyColors colors,
    PjSimplesMonthSummary summary,
    PjSimplesYearSummary yearSummary,
  ) {
    final isMobile = MediaQuery.of(context).size.width < 760;
    final fatorPct = (summary.fatorR * 100).toStringAsFixed(2);
    final effRatePct = (summary.effectiveCompositeRate * 100).toStringAsFixed(2);
    final sim = summary.nextMonthSimulation;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        isMobile ? 12 : 20,
        4,
        isMobile ? 12 : 20,
        24,
      ),
      children: [
        _buildMonthSelectorRow(colors, yearSummary),
        const SizedBox(height: 12),

        // KPIs Principais
        LayoutBuilder(
          builder: (ctx, c) {
            final cols = c.maxWidth >= 980 ? 4 : (c.maxWidth >= 560 ? 2 : 1);
            final spacing = 10.0;
            final w = (c.maxWidth - (cols - 1) * spacing) / cols;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                SizedBox(
                  width: w,
                  child: _kpiCard(
                    colors,
                    title: 'Faturamento Bruto (${fmtMonth(summary.monthYM)})',
                    value: brl(summary.totalMonthRevenueCents),
                    subtitle:
                        '${summary.invoices.where((i) => !i.invoice.canceled).length} NF(s) · Caixa recebido: ${brl(summary.cashReceivedForInvoicesCents)}',
                    accent: colors.income,
                    icon: Icons.receipt_long_rounded,
                  ),
                ),
                SizedBox(
                  width: w,
                  child: _kpiCard(
                    colors,
                    title: 'A — Faturamento 12M (RBT12)',
                    value: brl(summary.effectiveRbt12Cents),
                    subtitle: summary.isProportionalized
                        ? 'Proporcionalizado · Faixa ${summary.anexo3Bracket.bracket}'
                        : 'Faixa ${summary.anexo3Bracket.bracket} (Anexo III ${(summary.anexo3EffectiveRate * 100).toStringAsFixed(2)}%)',
                    accent: colors.accent,
                    icon: Icons.timeline_rounded,
                  ),
                ),
                SizedBox(
                  width: w,
                  child: _kpiCard(
                    colors,
                    title: 'Fator R (FS12 ÷ RBT12)',
                    value: '$fatorPct%',
                    subtitle: summary.qualifiesFatorR
                        ? '>= 28,00% -> Enquadra no Anexo III'
                        : '< 28,00% -> Anexo V (FS12: ${brl(summary.fs12Cents)})',
                    accent: summary.qualifiesFatorR
                        ? colors.income
                        : colors.warning,
                    icon: Icons.percent_rounded,
                  ),
                ),
                SizedBox(
                  width: w,
                  child: _kpiCard(
                    colors,
                    title: 'DAS da Competência (${summary.dasStatus.label})',
                    value: (summary.dasStatus == PjDasStatus.paid &&
                            summary.dasRecord != null)
                        ? brl(summary.dasRecord!.paidAmountCents)
                        : brl(summary.totalDasCents),
                    subtitle: (summary.dasStatus == PjDasStatus.paid &&
                            summary.dasRecord?.paidDate != null)
                        ? 'Pago em ${fmtDate(summary.dasRecord!.paidDate!)}${summary.dasRecord!.paidAmountCents != summary.totalDasCents ? " · Calc.: ${brl(summary.totalDasCents)}" : ""}'
                        : 'Alíquota efetiva: $effRatePct% · Vence ${fmtDate(summary.dueDate)}',
                    accent: summary.dasStatus == PjDasStatus.paid
                        ? colors.income
                        : (summary.dasStatus == PjDasStatus.overdue
                            ? colors.expense
                            : colors.warning),
                    icon: Icons.account_balance_wallet_rounded,
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 12),

        // Barra de Ações do DAS
        GlassCard(
          padding: const EdgeInsets.all(14),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    summary.dasStatus == PjDasStatus.paid
                        ? 'DAS Pago em ${fmtDate(summary.dasRecord!.paidDate!)} (${brl(summary.dasRecord!.paidAmountCents)})'
                        : 'Guia DAS — Vencimento em ${fmtDate(summary.dueDate)}',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: colors.textPrimary,
                    ),
                  ),
                  Text(
                    'Competência ${fmtMonth(summary.monthYM)} · Apuração pelo faturamento bruto das NFs emitidas.',
                    style:
                        TextStyle(fontSize: 11.5, color: colors.textSecondary),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (summary.dasRecord != null && summary.dasRecord!.isPaid)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.undo_rounded, size: 16),
                      label: const Text('Desfazer Pagamento'),
                      onPressed: () {
                        widget.store.deletePjDasRecord(summary.dasRecord!.id);
                      },
                    ),
                  FilledButton.icon(
                    icon: Icon(
                      summary.dasStatus == PjDasStatus.paid
                          ? Icons.edit_outlined
                          : Icons.check_circle_outline,
                      size: 16,
                    ),
                    label: Text(
                      summary.dasStatus == PjDasStatus.paid
                          ? 'Atualizar Pagamento'
                          : 'Marcar DAS como Pago',
                    ),
                    onPressed: () => _showMarkDasPaidDialog(context, summary),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Memória de Cálculo Passo a Passo: (Total Fatura) * ((A * B) - C) / A
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Memória de Cálculo Oficial (LC 123/2006)',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Fórmula: (Faturamento do Mês) × ((A × B) − C) / A',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: colors.accent,
                ),
              ),
              const SizedBox(height: 10),
              if (summary.revenueAnexo3Cents > 0)
                _formulaRow(
                  colors,
                  label: 'Anexo III',
                  monthRev: summary.revenueAnexo3Cents,
                  rbt12: summary.effectiveRbt12Cents,
                  bracket: summary.anexo3Bracket,
                  effRate: summary.anexo3EffectiveRate,
                  dasCents: summary.dasAnexo3Cents,
                ),
              if (summary.revenueAnexo5FatorRCents > 0)
                _formulaRow(
                  colors,
                  label: summary.qualifiesFatorR
                      ? 'Anexo V (Fator R >= 28% -> tributado no Anexo III)'
                      : 'Anexo V (Fator R < 28% -> tributado no Anexo V)',
                  monthRev: summary.revenueAnexo5FatorRCents,
                  rbt12: summary.effectiveRbt12Cents,
                  bracket: summary.qualifiesFatorR
                      ? summary.anexo3Bracket
                      : summary.anexo5Bracket,
                  effRate: summary.qualifiesFatorR
                      ? summary.anexo3EffectiveRate
                      : summary.anexo5EffectiveRate,
                  dasCents: summary.dasAnexo5FatorRCents,
                ),
              if (summary.revenueAnexo5PureCents > 0)
                _formulaRow(
                  colors,
                  label: 'Anexo V (Sem Fator R)',
                  monthRev: summary.revenueAnexo5PureCents,
                  rbt12: summary.effectiveRbt12Cents,
                  bracket: summary.anexo5Bracket,
                  effRate: summary.anexo5EffectiveRate,
                  dasCents: summary.dasAnexo5PureCents,
                ),
              if (summary.totalMonthRevenueCents == 0)
                Text(
                  'Sem faturamento registrado nesta competência. Cadastre uma NF na aba "Notas Fiscais" ou preencha o histórico.',
                  style: TextStyle(fontSize: 12, color: colors.textSecondary),
                ),
              if (summary.fatorRSavingsCents > 0 && summary.qualifiesFatorR) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.income.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                        color: colors.income.withValues(alpha: 0.3)),
                  ),
                  child: Text(
                    '✓ Economia neste mês com Fator R >= 28%: ${brl(summary.fatorRSavingsCents)} a menos de DAS comparado ao Anexo V.',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: colors.income,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Simulador Preventivo do Fator R para o próximo mês
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Simulador Preventivo do Fator R (Competência Impactada: ${fmtMonth(sim.nextMonthYM)})',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.bolt_rounded, size: 16),
                    label: const Text('Lançar Pró-labore'),
                    onPressed: () => _showPayrollDialog(
                      context,
                      monthYM: summary.monthYM,
                      existing: widget.store.pjPayrolls
                          .cast<PjPayrollRecord?>()
                          .firstWhere((p) => p?.monthYM == summary.monthYM,
                              orElse: () => null),
                      suggestedProLaboreCents:
                          sim.recommendedPayrollInCurrentMonthCents,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '• RBT12 projetado para ${fmtMonth(sim.nextMonthYM)}: ${brl(sim.nextRbt12Cents)} · Folha mínima acumulada (28%): ${brl(sim.requiredTotalFs12Cents)}',
                style: TextStyle(fontSize: 12, color: colors.textSecondary),
              ),
              const SizedBox(height: 4),
              Text(
                '• Pró-labore/Folha já acumulado nos 11 meses anteriores: ${brl(sim.prior11PayrollCents)} · Lançado neste mês: ${brl(sim.currentMonthPayrollCents)}',
                style: TextStyle(fontSize: 12, color: colors.textSecondary),
              ),
              if (sim.nextMonthYM !=
                  SimplesNacionalEngine.addMonthsYM(summary.monthYM, 1)) ...[
                const SizedBox(height: 4),
                Text(
                  '• Pela regra 2027 (LC 214/2025 · CGSN 190/2026), o Pró-labore lançado em ${fmtMonth(summary.monthYM)} passa a compor a janela de ${fmtMonth(sim.nextMonthYM)}.',
                  style: TextStyle(fontSize: 11.5, color: colors.accent),
                ),
              ],
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (sim.willQualifyWithCurrentPayroll
                          ? colors.income
                          : colors.warning)
                      .withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  sim.willQualifyWithCurrentPayroll
                      ? '✓ Com o Pró-labore atual (${brl(sim.currentMonthPayrollCents)}), o Fator R em ${fmtMonth(sim.nextMonthYM)} será ${(sim.projectedNextFatorR * 100).toStringAsFixed(2)}% (>= 28%).'
                      : '⚠ Para atingir 28% em ${fmtMonth(sim.nextMonthYM)}, o Pró-labore bruto ideal em ${fmtMonth(summary.monthYM)} é de ${brl(sim.recommendedPayrollInCurrentMonthCents)} (faltam ${brl(sim.additionalPayrollNeededCents)}).',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: sim.willQualifyWithCurrentPayroll
                        ? colors.income
                        : colors.warning,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Composição dos 12 Meses Anteriores
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Composição da Janela de 12 Meses (${fmtMonth(summary.window12Months.first.monthYM)} a ${fmtMonth(summary.window12Months.last.monthYM)})',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.edit_note_rounded, size: 18),
                    label: const Text('Editar Histórico 12M'),
                    onPressed: () => _showQuickHistoryGridDialog(
                        context, summary.monthYM),
                  ),
                ],
              ),
              if (summary.usesLag2027Window) ...[
                const SizedBox(height: 4),
                Text(
                  'Regra 2027 (LC 214/2025 · CGSN 190/2026): 12 meses antecedentes ao mês anterior — ${fmtMonth(SimplesNacionalEngine.addMonthsYM(summary.monthYM, -1))} entra na próxima apuração.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: colors.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  headingRowHeight: 34,
                  dataRowMinHeight: 32,
                  dataRowMaxHeight: 36,
                  columns: const [
                    DataColumn(label: Text('Mês')),
                    DataColumn(label: Text('Faturamento Bruto'), numeric: true),
                    DataColumn(label: Text('Origem')),
                    DataColumn(label: Text('Pró-labore / Folha'), numeric: true),
                    DataColumn(label: Text('Origem Folha')),
                  ],
                  rows: summary.window12Months
                      .map((w) => DataRow(cells: [
                            DataCell(Text(fmtMonth(w.monthYM))),
                            DataCell(Text(brl(w.revenueCents))),
                            DataCell(Text(w.revenueFromInvoices
                                ? 'NFs'
                                : (w.revenueCents > 0 ? 'Histórico' : '—'))),
                            DataCell(Text(brl(w.payrollCents))),
                            DataCell(Text(w.payrollFromRecords
                                ? 'Folha'
                                : (w.payrollCents > 0 ? 'Histórico' : '—'))),
                          ]))
                      .toList(),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildInvoicesTab(
    BuildContext context,
    OpenMoneyColors colors,
    PjSimplesMonthSummary monthSummary,
    PjSimplesYearSummary yearSummary,
  ) {
    final isMobile = MediaQuery.of(context).size.width < 760;
    final txById = {for (final t in widget.store.db.txs) t.id: t};
    final today = todayISO();
    final isFutureYear = _selectedYear > DateTime.now().year;
    final effectiveFilter =
        (isFutureYear && _invoiceFilter == 'month') ? 'year' : _invoiceFilter;

    List<PjInvoiceWithStatus> list;
    if (effectiveFilter == 'month') {
      list = monthSummary.invoices;
    } else if (effectiveFilter == 'year') {
      list = [for (final m in yearSummary.months) ...m.invoices];
    } else {
      list = widget.store.pjInvoices
          .map((inv) => SimplesNacionalEngine.resolveInvoiceStatus(inv,
              txById: txById, todayIso: today))
          .where((w) =>
              w.status == PjInvoiceReceiptStatus.pending ||
              w.status == PjInvoiceReceiptStatus.partial ||
              w.status == PjInvoiceReceiptStatus.overdue)
          .toList();
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(
        isMobile ? 12 : 20,
        4,
        isMobile ? 12 : 20,
        24,
      ),
      children: [
        GlassCard(
          padding: const EdgeInsets.all(14),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<String>(
                segments: [
                  if (!isFutureYear)
                    ButtonSegment(
                      value: 'month',
                      label: Text('Mês (${fmtMonth(monthSummary.monthYM)})'),
                    ),
                  ButtonSegment(
                    value: 'year',
                    label: Text('Ano $_selectedYear'),
                  ),
                  const ButtonSegment(
                    value: 'pending',
                    label: Text('A Receber'),
                  ),
                ],
                selected: {effectiveFilter},
                onSelectionChanged: (s) =>
                    _updateState(() => _invoiceFilter = s.first),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.upload_file_rounded, size: 18),
                    label: const Text('Importar NFs (XML/ZIP/CSV)'),
                    onPressed: () =>
                        showPjInvoiceImportModal(context, widget.store),
                  ),
                  FilledButton.icon(
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Nova Nota Fiscal'),
                    onPressed: () => _showInvoiceDialog(context),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (list.isEmpty)
          GlassCard(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Text(
                'Nenhuma Nota Fiscal encontrada para este filtro.',
                style: TextStyle(color: colors.textSecondary),
              ),
            ),
          )
        else
          ...list.map((item) {
            final inv = item.invoice;
            Color statusColor = colors.warning;
            if (item.status == PjInvoiceReceiptStatus.received) {
              statusColor = colors.income;
            } else if (item.status == PjInvoiceReceiptStatus.overdue ||
                item.status == PjInvoiceReceiptStatus.canceled) {
              statusColor = colors.expense;
            }
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GlassCard(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'NF ${inv.number} · ${inv.clientName}',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: colors.textPrimary,
                                  decoration: inv.canceled
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                              _badge(colors, item.status.label, statusColor),
                              _badge(colors, inv.annexMode.shortLabel,
                                  colors.accent),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Emissão: ${fmtDate(inv.issueDate)} · Competência DAS: ${fmtMonth(inv.competenceYM)}'
                            '${inv.expectedReceiptDate != null ? " · Prev. Recebimento: ${fmtDate(inv.expectedReceiptDate!)}" : ""}'
                            '${inv.description.isNotEmpty ? " · ${inv.description}" : ""}',
                            style: TextStyle(
                                fontSize: 11.5, color: colors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          brl(inv.amountCents),
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                          ),
                        ),
                        if (item.reconciledCents > 0 &&
                            item.reconciledCents < inv.amountCents)
                          Text(
                            'Recebido: ${brl(item.reconciledCents)}',
                            style:
                                TextStyle(fontSize: 11, color: colors.income),
                          ),
                      ],
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Vincular ao Caixa',
                      icon: Icon(
                        Icons.link_rounded,
                        size: 19,
                        color: inv.linkedTxIds.isNotEmpty
                            ? colors.income
                            : colors.textSecondary,
                      ),
                      onPressed: () =>
                          _showLinkTransactionsDialog(context, inv),
                    ),
                    IconButton(
                      tooltip: 'Copiar NF para outro(s) mês(es)',
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      onPressed: () => _showCopyInvoiceDialog(context, inv),
                    ),
                    IconButton(
                      tooltip: 'Editar NF',
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      onPressed: () =>
                          _showInvoiceDialog(context, existing: inv),
                    ),
                    IconButton(
                      tooltip: 'Excluir NF',
                      icon: Icon(Icons.delete_outline,
                          size: 18, color: colors.expense),
                      onPressed: () => _confirmDeleteInvoice(context, inv),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildPayrollTab(
    BuildContext context,
    OpenMoneyColors colors,
    PjSimplesMonthSummary monthSummary,
    PjSimplesYearSummary yearSummary,
  ) {
    final isMobile = MediaQuery.of(context).size.width < 760;
    final profile = widget.store.pjProfile;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        isMobile ? 12 : 20,
        4,
        isMobile ? 12 : 20,
        24,
      ),
      children: [
        GlassCard(
          padding: const EdgeInsets.all(14),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Controle de Pró-labore & Folha (Fator R)',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: colors.textPrimary,
                    ),
                  ),
                  Text(
                    'Total em $_selectedYear: ${brl(yearSummary.annualPayrollCents)} · Pró-labore padrão: ${brl(profile.defaultProLaboreGrossCents)}',
                    style:
                        TextStyle(fontSize: 11.5, color: colors.textSecondary),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.history_rounded, size: 16),
                    label: const Text('Grade Histórico 12M'),
                    onPressed: () => _showQuickHistoryGridDialog(
                        context, monthSummary.monthYM),
                  ),
                  if (profile.defaultProLaboreGrossCents > 0)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.copy_rounded, size: 16),
                      label: Text(
                          'Aplicar Padrão em ${_mShort[_selectedMonth - 1]}'),
                      onPressed: () {
                        widget.store
                            .repeatProLaboreForMonth(monthSummary.monthYM);
                      },
                    ),
                  FilledButton.icon(
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Registrar Folha do Mês'),
                    onPressed: () {
                      final existing = widget.store.pjPayrolls
                          .cast<PjPayrollRecord?>()
                          .firstWhere(
                              (p) => p?.monthYM == monthSummary.monthYM,
                              orElse: () => null);
                      _showPayrollDialog(
                        context,
                        monthYM: monthSummary.monthYM,
                        existing: existing,
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GlassCard(
          padding: const EdgeInsets.all(14),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 36,
              dataRowMinHeight: 36,
              dataRowMaxHeight: 42,
              columns: const [
                DataColumn(label: Text('Competência')),
                DataColumn(label: Text('Folha Mês'), numeric: true),
                DataColumn(label: Text('Faturamento Mês'), numeric: true),
                DataColumn(label: Text('FS12 (12M Ant.)'), numeric: true),
                DataColumn(label: Text('RBT12 (12M Ant.)'), numeric: true),
                DataColumn(label: Text('Fator R'), numeric: true),
                DataColumn(label: Text('Ações')),
              ],
              rows: yearSummary.months.map((ms) {
                final existing = widget.store.pjPayrolls
                    .cast<PjPayrollRecord?>()
                    .firstWhere((p) => p?.monthYM == ms.monthYM,
                        orElse: () => null);
                final fatorPct = (ms.fatorR * 100).toStringAsFixed(2);
                return DataRow(
                  cells: [
                    DataCell(Text(fmtMonth(ms.monthYM),
                        style: const TextStyle(fontWeight: FontWeight.w700))),
                    DataCell(Text(brl(ms.currentMonthPayrollCents))),
                    DataCell(Text(brl(ms.totalMonthRevenueCents))),
                    DataCell(Text(brl(ms.fs12Cents))),
                    DataCell(Text(brl(ms.effectiveRbt12Cents))),
                    DataCell(
                      _badge(
                        colors,
                        '$fatorPct%',
                        ms.qualifiesFatorR ? colors.income : colors.warning,
                      ),
                    ),
                    DataCell(
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Editar Folha',
                            icon: const Icon(Icons.edit_outlined, size: 17),
                            onPressed: () => _showPayrollDialog(
                              context,
                              monthYM: ms.monthYM,
                              existing: existing,
                            ),
                          ),
                          if (existing != null)
                            IconButton(
                              tooltip: 'Remover Folha',
                              icon: Icon(Icons.delete_outline,
                                  size: 17, color: colors.expense),
                              onPressed: () =>
                                  widget.store.deletePjPayroll(existing.id),
                            ),
                        ],
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildProfitDistributionsTab(
    BuildContext context,
    OpenMoneyColors colors,
    PjSimplesMonthSummary monthSummary,
    PjSimplesYearSummary yearSummary,
    PjProfitDistributionSummary profitSummary,
  ) {
    final isMobile = MediaQuery.of(context).size.width < 760;
    final txById = {for (final t in widget.store.db.txs) t.id: t};
    final isFutureYear = _selectedYear > DateTime.now().year;
    final effectiveFilter =
        (isFutureYear && _profitFilter == 'month') ? 'year' : _profitFilter;

    final list = widget.store.pjProfitDistributions.where((rec) {
      final pYM = rec.paymentDate.length >= 7
          ? rec.paymentDate.substring(0, 7)
          : rec.competenceYM;
      if (effectiveFilter == 'month') {
        return pYM == monthSummary.monthYM;
      }
      return pYM.startsWith('$_selectedYear-');
    }).toList()
      ..sort((a, b) => b.paymentDate.compareTo(a.paymentDate));

    final has50kAlert = profitSummary.exceededMonthly50kPartners.isNotEmpty;
    final monthPercentOf50k = profitSummary.monthTotalDistributedCents /
        SimplesNacionalEngine.profitMonthlyExemptLimitCents;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        isMobile ? 12 : 20,
        4,
        isMobile ? 12 : 20,
        24,
      ),
      children: [
        LayoutBuilder(
          builder: (ctx, c) {
            final cols = c.maxWidth >= 980 ? 4 : (c.maxWidth >= 560 ? 2 : 1);
            const spacing = 10.0;
            final w = (c.maxWidth - (cols - 1) * spacing) / cols;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                SizedBox(
                  width: w,
                  child: _kpiCard(
                    colors,
                    title:
                        'Distribuído em ${fmtMonth(monthSummary.monthYM)}',
                    value: brl(profitSummary.monthTotalDistributedCents),
                    subtitle: has50kAlert
                        ? '⚠ Acima de R\$ 50 mil/mês (${profitSummary.exceededMonthly50kPartners.join(", ")})'
                        : 'Teto mensal Lei 15.270: R\$ 50.000/sócio (${(monthPercentOf50k * 100).toStringAsFixed(0)}%)',
                    accent: has50kAlert
                        ? colors.expense
                        : (monthPercentOf50k >= 0.85
                            ? colors.warning
                            : colors.income),
                    icon: Icons.payments_outlined,
                  ),
                ),
                SizedBox(
                  width: w,
                  child: _kpiCard(
                    colors,
                    title: 'Total Distribuído ($_selectedYear)',
                    value: brl(profitSummary.yearTotalDistributedCents),
                    subtitle:
                        'Antecipações: ${brl(profitSummary.yearAnticipationsCents)} · Fechados: ${brl(profitSummary.yearClosedProfitsCents)}',
                    accent: colors.accent,
                    icon: Icons.savings_outlined,
                  ),
                ),
                SizedBox(
                  width: w,
                  child: _kpiCard(
                    colors,
                    title: 'Lucro Operacional Estimado ($_selectedYear)',
                    value: brl(profitSummary.estimatedNetProfitCents),
                    subtitle:
                        'Margem após retiradas: ${brl(profitSummary.estimatedAvailableMarginCents)}',
                    accent: profitSummary.estimatedAvailableMarginCents >= 0
                        ? colors.income
                        : colors.expense,
                    icon: Icons.analytics_outlined,
                  ),
                ),
                SizedBox(
                  width: w,
                  child: Tooltip(
                    message:
                        'Art. 14 da LC 123/2006: sem balanço/DRE contábil assinado, a isenção de lucros para serviços limita-se a 32% do faturamento bruto menos o DAS. Com contabilidade regular, distribua até 100% do lucro líquido apurado.',
                    child: _kpiCard(
                      colors,
                      title: 'Ref. Presunção 32% (Serviços)',
                      value: brl(profitSummary.presumed32ProfitLimitCents),
                      subtitle: 'Teto isento sem balanço contábil',
                      accent: colors.textSecondary,
                      icon: Icons.balance_outlined,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        if (has50kAlert) ...[
          const SizedBox(height: 10),
          GlassCard(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.warning_amber_rounded,
                    color: colors.expense, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Atenção (Lei nº 15.270/2025): o(s) sócio(s) ${profitSummary.exceededMonthly50kPartners.join(", ")} ultrapassaram R\$ 50.000,00 de lucros pagos em ${fmtMonth(monthSummary.monthYM)}. Pela regra da Receita Federal, há incidência de 10% de IRRF sobre o total do mês (verifique com seu contador eventual proteção judicial da LC 123/2006).',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: colors.expense,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (profitSummary.yearByPartnerCents.isNotEmpty) ...[
          const SizedBox(height: 12),
          GlassCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Consolidado Anual por Sócio — $_selectedYear (IRPF · Rendimentos Isentos Cód. 09)',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: profitSummary.yearByPartnerCents.entries
                      .map(
                        (e) => Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: colors.surfaceGlass,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: colors.borderGlass),
                          ),
                          child: Text(
                            '${e.key}: ${brl(e.value)}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: colors.textPrimary,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        GlassCard(
          padding: const EdgeInsets.all(14),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<String>(
                segments: [
                  if (!isFutureYear)
                    ButtonSegment(
                      value: 'month',
                      label: Text('Mês (${fmtMonth(monthSummary.monthYM)})'),
                    ),
                  ButtonSegment(
                    value: 'year',
                    label: Text('Ano $_selectedYear'),
                  ),
                ],
                selected: {effectiveFilter},
                onSelectionChanged: (s) =>
                    _updateState(() => _profitFilter = s.first),
              ),
              FilledButton.icon(
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Nova Distribuição / Antecipação'),
                onPressed: () => _showProfitDistributionDialog(context),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (list.isEmpty)
          GlassCard(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Text(
                'Nenhuma distribuição ou antecipação de lucros registrada para este filtro.',
                style: TextStyle(color: colors.textSecondary),
              ),
            ),
          )
        else
          ...list.map((rec) {
            final linkedTx =
                rec.linkedTxId != null ? txById[rec.linkedTxId!] : null;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GlassCard(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                rec.partnerName,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: colors.textPrimary,
                                ),
                              ),
                              _badge(
                                colors,
                                rec.isAnticipation
                                    ? 'Antecipação'
                                    : 'Lucro Apurado',
                                rec.isAnticipation
                                    ? colors.accent
                                    : colors.income,
                              ),
                              if (linkedTx != null)
                                _badge(
                                  colors,
                                  linkedTx.rec
                                      ? 'Caixa Conciliado'
                                      : 'Caixa Pendente',
                                  linkedTx.rec ? colors.income : colors.warning,
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Pagamento: ${fmtDate(rec.paymentDate)} · Competência: ${fmtMonth(rec.competenceYM)}'
                            '${rec.memo.isNotEmpty ? " · ${rec.memo}" : ""}',
                            style: TextStyle(
                                fontSize: 11.5, color: colors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      brl(rec.amountCents),
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Editar Distribuição',
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      onPressed: () => _showProfitDistributionDialog(
                        context,
                        existing: rec,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Excluir Distribuição',
                      icon: Icon(Icons.delete_outline,
                          size: 18, color: colors.expense),
                      onPressed: () =>
                          _confirmDeleteProfitDistribution(context, rec),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildPjConfigTab(
    BuildContext context,
    OpenMoneyColors colors,
    PjSimplesMonthSummary summary,
  ) {
    final isMobile = MediaQuery.of(context).size.width < 760;
    final profile = widget.store.pjProfile;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        isMobile ? 12 : 20,
        4,
        isMobile ? 12 : 20,
        24,
      ),
      children: [
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Parâmetros da Empresa (Exclusivos desta Base)',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: colors.textPrimary,
                    ),
                  ),
                  FilledButton.icon(
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Editar Dados PJ'),
                    onPressed: () => _showEditPjProfileDialog(context, profile),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 24,
                runSpacing: 10,
                children: [
                  _infoField(colors, 'Razão Social / Nome',
                      profile.companyName ?? 'Não informado'),
                  _infoField(colors, 'CNPJ', profile.cnpj ?? 'Não informado'),
                  _infoField(colors, 'Anexo Padrão das NFs',
                      profile.defaultAnnexMode.shortLabel),
                  _infoField(colors, 'Pró-labore Bruto Padrão',
                      brl(profile.defaultProLaboreGrossCents)),
                  _infoField(
                      colors,
                      'Conta Bancária Padrão',
                      widget.store
                              .accById(profile.defaultDasAccountId ?? '')
                              ?.name ??
                          'Primeira conta ativa'),
                  _infoField(colors, 'Categoria Faturamento',
                      profile.defaultBillingCategory),
                  _infoField(colors, 'Categoria DAS Simples',
                      profile.defaultDasCategory),
                  _infoField(colors, 'Categoria Pró-labore',
                      profile.defaultProLaboreCategory),
                  _infoField(colors, 'Favorecido Pró-labore',
                      profile.defaultProLaborePayee ?? 'Sócio (Pró-labore)'),
                  _infoField(colors, 'Categoria INSS Pró-labore',
                      profile.defaultInssCategory),
                  _infoField(colors, 'Categoria IRRF Pró-labore',
                      profile.defaultIrrfCategory),
                  _infoField(colors, 'Categoria Dist. Lucros',
                      profile.defaultProfitDistributionCategory),
                  _infoField(
                      colors,
                      'Agendar DAS Dia 20',
                      profile.autoScheduleDasInCash
                          ? 'Ativado'
                          : 'Desativado'),
                  _infoField(
                    colors,
                    'Recebimento Padrão NF',
                    profile.defaultReceiptDay != null
                        ? 'Dia ${profile.defaultReceiptDay} (${profile.defaultReceiptMonthOffset == 0 ? "mesmo mês" : "+${profile.defaultReceiptMonthOffset} mês(es)"})'
                        : 'Não definido',
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _buildBracketTableCard(
          colors,
          title: 'Tabela Oficial — Anexo III (Serviços Gerais / Fator R >= 28%)',
          brackets: SimplesNacionalEngine.anexo3Brackets,
          activeBracket: summary.anexo3Bracket.bracket,
        ),
        const SizedBox(height: 12),
        _buildBracketTableCard(
          colors,
          title: 'Tabela Oficial — Anexo V (Sem Fator R ou Fator R < 28%)',
          brackets: SimplesNacionalEngine.anexo5Brackets,
          activeBracket: summary.anexo5Bracket.bracket,
        ),
      ],
    );
  }

  Widget _buildBracketTableCard(
    OpenMoneyColors colors, {
    required String title,
    required List<SimplesBracketInfo> brackets,
    required int activeBracket,
  }) {
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 34,
              dataRowMinHeight: 32,
              dataRowMaxHeight: 36,
              columns: const [
                DataColumn(label: Text('Faixa')),
                DataColumn(label: Text('Receita Bruta 12M (A)')),
                DataColumn(label: Text('Alíquota Nominal (B)'), numeric: true),
                DataColumn(label: Text('Parcela a Deduzir (C)'), numeric: true),
              ],
              rows: brackets.map((b) {
                final isCurrent = b.bracket == activeBracket;
                return DataRow(
                  color: isCurrent
                      ? WidgetStatePropertyAll(
                          colors.accent.withValues(alpha: 0.12))
                      : null,
                  cells: [
                    DataCell(Text('${b.bracket}ª Faixa${isCurrent ? " (Atual)" : ""}',
                        style: TextStyle(
                          fontWeight:
                              isCurrent ? FontWeight.w800 : FontWeight.w500,
                          color: isCurrent ? colors.accent : colors.textPrimary,
                        ))),
                    DataCell(Text(
                        '${brl(b.minRbt12Cents)} a ${brl(b.maxRbt12Cents)}')),
                    DataCell(Text('${b.nominalRatePct.toStringAsFixed(2)}%')),
                    DataCell(Text(brl(b.deductionCents))),
                  ],
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showEditPjProfileDialog(
    BuildContext context,
    PjSimplesProfile current,
  ) async {
    final nameCtrl = TextEditingController(text: current.companyName ?? '');
    final cnpjCtrl = TextEditingController(text: current.cnpj ?? '');
    final openingCtrl = TextEditingController(
      text: current.openingDate != null ? fmtDate(current.openingDate!) : '',
    );
    final proLaboreCtrl = TextEditingController(
      text: current.defaultProLaboreGrossCents > 0
          ? formatInputCents(current.defaultProLaboreGrossCents)
          : '',
    );
    final proLaborePayeeCtrl =
        TextEditingController(text: current.defaultProLaborePayee ?? '');
    final receiptDayCtrl = TextEditingController(
      text: current.defaultReceiptDay?.toString() ?? '',
    );
    int receiptMonthOffset = current.defaultReceiptMonthOffset;
    SimplesAnnexMode defaultAnnex = current.defaultAnnexMode;
    bool autoScheduleDas = current.autoScheduleDasInCash;

    final activeAccs = widget.store.activeAccounts
        .where((a) => a.type != kCardType)
        .toList();
    String? selectedAccId = current.defaultDasAccountId;
    if (selectedAccId != null &&
        !activeAccs.any((a) => a.id == selectedAccId)) {
      selectedAccId = null;
    }

    final incomeCats = widget.store.allCategoryPaths('Receita');
    final expenseCats = widget.store.allCategoryPaths('Despesa');
    String billingCat = incomeCats.contains(current.defaultBillingCategory)
        ? current.defaultBillingCategory
        : (incomeCats.isNotEmpty
            ? incomeCats.first
            : current.defaultBillingCategory);
    String dasCat = expenseCats.contains(current.defaultDasCategory)
        ? current.defaultDasCategory
        : (expenseCats.isNotEmpty
            ? expenseCats.first
            : current.defaultDasCategory);
    String proLaboreCat = expenseCats.contains(current.defaultProLaboreCategory)
        ? current.defaultProLaboreCategory
        : (expenseCats.isNotEmpty
            ? expenseCats.first
            : current.defaultProLaboreCategory);
    String inssCat = expenseCats.contains(current.defaultInssCategory)
        ? current.defaultInssCategory
        : (expenseCats.isNotEmpty
            ? expenseCats.first
            : current.defaultInssCategory);
    String irrfCat = expenseCats.contains(current.defaultIrrfCategory)
        ? current.defaultIrrfCategory
        : (expenseCats.isNotEmpty
            ? expenseCats.first
            : current.defaultIrrfCategory);
    String profitCat =
        expenseCats.contains(current.defaultProfitDistributionCategory)
            ? current.defaultProfitDistributionCategory
            : (expenseCats.isNotEmpty
                ? expenseCats.first
                : current.defaultProfitDistributionCategory);

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Configuração da Empresa (PJ)'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Razão Social / Nome da Empresa',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: cnpjCtrl,
                    decoration: const InputDecoration(
                      labelText: 'CNPJ (opcional)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: openingCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [DateInputFormatter()],
                    decoration: const InputDecoration(
                      labelText: 'Data de Abertura (DD/MM/AAAA, opcional)',
                      helperText:
                          'Use apenas se a empresa tiver menos de 12 meses.',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<SimplesAnnexMode>(
                    initialValue: defaultAnnex,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Anexo Padrão das Notas Fiscais',
                      border: OutlineInputBorder(),
                    ),
                    items: SimplesAnnexMode.values
                        .map((m) => DropdownMenuItem(
                              value: m,
                              child: Text(m.label,
                                  overflow: TextOverflow.ellipsis),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setLocal(() => defaultAnnex = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  if (activeAccs.isNotEmpty) ...[
                    DropdownButtonFormField<String?>(
                      initialValue: selectedAccId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Conta Bancária Padrão PJ (DAS / Pró-labore)',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Primeira conta ativa'),
                        ),
                        ...activeAccs.map((a) => DropdownMenuItem<String?>(
                              value: a.id,
                              child: Text(a.name,
                                  overflow: TextOverflow.ellipsis),
                            )),
                      ],
                      onChanged: (v) => setLocal(() => selectedAccId = v),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (incomeCats.isNotEmpty) ...[
                    DropdownButtonFormField<String>(
                      initialValue: billingCat,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Categoria de Faturamento (Receita NF)',
                        border: OutlineInputBorder(),
                      ),
                      items: incomeCats
                          .map((c) => DropdownMenuItem(
                                value: c,
                                child: Text(c, overflow: TextOverflow.ellipsis),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setLocal(() => billingCat = v);
                      },
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (expenseCats.isNotEmpty) ...[
                    DropdownButtonFormField<String>(
                      initialValue: dasCat,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Categoria do DAS Simples Nacional',
                        border: OutlineInputBorder(),
                      ),
                      items: expenseCats
                          .map((c) => DropdownMenuItem(
                                value: c,
                                child: Text(c, overflow: TextOverflow.ellipsis),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setLocal(() => dasCat = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: proLaboreCat,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Categoria do Pró-labore (Despesa)',
                        border: OutlineInputBorder(),
                      ),
                      items: expenseCats
                          .map((c) => DropdownMenuItem(
                                value: c,
                                child: Text(c, overflow: TextOverflow.ellipsis),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setLocal(() => proLaboreCat = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: inssCat,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Categoria do INSS Pró-labore',
                        border: OutlineInputBorder(),
                      ),
                      items: expenseCats
                          .map((c) => DropdownMenuItem(
                                value: c,
                                child: Text(c, overflow: TextOverflow.ellipsis),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setLocal(() => inssCat = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: irrfCat,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Categoria do IRRF Pró-labore',
                        border: OutlineInputBorder(),
                      ),
                      items: expenseCats
                          .map((c) => DropdownMenuItem(
                                value: c,
                                child: Text(c, overflow: TextOverflow.ellipsis),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setLocal(() => irrfCat = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: profitCat,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Categoria de Distribuição de Lucros',
                        border: OutlineInputBorder(),
                      ),
                      items: expenseCats
                          .map((c) => DropdownMenuItem(
                                value: c,
                                child: Text(c, overflow: TextOverflow.ellipsis),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setLocal(() => profitCat = v);
                      },
                    ),
                    const SizedBox(height: 10),
                  ],
                  TextField(
                    controller: proLaborePayeeCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Favorecido Padrão do Pró-labore (opcional)',
                      hintText: 'Ex: Nome do Sócio',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: proLaboreCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Pró-labore Bruto Padrão Mensal (R\$)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: receiptDayCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Dia Recebimento NF',
                            hintText: 'Ex: 25',
                            helperText: 'Opcional (1-31)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 3,
                        child: DropdownButtonFormField<int>(
                          initialValue: receiptMonthOffset.clamp(0, 2),
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Mês do Recebimento Padrão',
                            border: OutlineInputBorder(),
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 0,
                              child: Text('Mesmo mês da emissão',
                                  overflow: TextOverflow.ellipsis),
                            ),
                            DropdownMenuItem(
                              value: 1,
                              child: Text('Mês posterior (+1 mês)',
                                  overflow: TextOverflow.ellipsis),
                            ),
                            DropdownMenuItem(
                              value: 2,
                              child: Text('2 meses após (+2 meses)',
                                  overflow: TextOverflow.ellipsis),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setLocal(() => receiptMonthOffset = v);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: autoScheduleDas,
                    title: const Text(
                      'Agendar DAS automaticamente no caixa (dia 20 do mês seguinte)',
                      style: TextStyle(fontSize: 12.5),
                    ),
                    onChanged: (v) => setLocal(() => autoScheduleDas = v),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                final openIso = openingCtrl.text.trim().isNotEmpty
                    ? _parseBrOrIsoDate(openingCtrl.text.trim())
                    : null;
                final parsedReceiptDay =
                    int.tryParse(receiptDayCtrl.text.trim());
                final validReceiptDay = (parsedReceiptDay != null &&
                        parsedReceiptDay >= 1 &&
                        parsedReceiptDay <= 31)
                    ? parsedReceiptDay
                    : null;
                widget.store.updatePjProfile(
                  current.copyWith(
                    enabled: true,
                    companyName: nameCtrl.text.trim(),
                    clearCompanyName: nameCtrl.text.trim().isEmpty,
                    cnpj: cnpjCtrl.text.trim(),
                    clearCnpj: cnpjCtrl.text.trim().isEmpty,
                    openingDate: openIso,
                    clearOpeningDate: openIso == null,
                    defaultAnnexMode: defaultAnnex,
                    defaultBillingCategory: billingCat,
                    defaultDasCategory: dasCat,
                    defaultProLaboreCategory: proLaboreCat,
                    defaultInssCategory: inssCat,
                    defaultIrrfCategory: irrfCat,
                    defaultProfitDistributionCategory: profitCat,
                    defaultProLaborePayee: proLaborePayeeCtrl.text.trim(),
                    clearDefaultProLaborePayee:
                        proLaborePayeeCtrl.text.trim().isEmpty,
                    defaultDasAccountId: selectedAccId,
                    clearDefaultDasAccountId: selectedAccId == null,
                    defaultReceiptDay: validReceiptDay,
                    clearDefaultReceiptDay: validReceiptDay == null,
                    defaultReceiptMonthOffset: receiptMonthOffset,
                    autoScheduleDasInCash: autoScheduleDas,
                    defaultProLaboreGrossCents:
                        _parseCentsNonNeg(proLaboreCtrl.text),
                  ),
                );
                Navigator.of(ctx).pop();
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _formulaRow(
    OpenMoneyColors colors, {
    required String label,
    required int monthRev,
    required int rbt12,
    required SimplesBracketInfo bracket,
    required double effRate,
    required int dasCents,
  }) {
    final effPct = (effRate * 100).toStringAsFixed(4);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: colors.surfaceGlass,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: colors.borderGlass.withValues(alpha: 0.6)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                Text(
                  'DAS: ${brl(dasCents)}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: colors.accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Faturamento Mês: ${brl(monthRev)} · Faixa ${bracket.bracket} · B=${bracket.nominalRatePct.toStringAsFixed(2)}% · C=${brl(bracket.deductionCents)} · A=${brl(rbt12)} -> Alíquota Efetiva: $effPct%',
              style: TextStyle(fontSize: 11.5, color: colors.textSecondary),
            ),
          ],
        ),
      ),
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
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 88),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
          Row(
            children: [
              Icon(icon, size: 17, color: accent),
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
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(fontSize: 11, color: colors.textSecondary),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    ),
    );
  }

  Widget _badge(OpenMoneyColors colors, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  Widget _infoField(OpenMoneyColors colors, String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label,
            style: TextStyle(fontSize: 11, color: colors.textSecondary)),
        const SizedBox(height: 2),
        Text(value,
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary)),
      ],
    );
  }
}
