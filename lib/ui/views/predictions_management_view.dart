import 'package:flutter/material.dart';
import '../../models/openmoney_models.dart';
import '../../models/prediction_models.dart';
import '../../services/category_icon_registry.dart';
import '../../store/money_store.dart';
import '../theme/liquid_glass.dart';
import '../modals/transaction_modal.dart';
import '../modals/batch_delete_modal.dart';
import '../widgets/ai_assistant_drawer.dart';
import '../widgets/category_select_form_field.dart';

class PredictionsManagementView extends StatefulWidget {
  final MoneyStore store;

  const PredictionsManagementView({super.key, required this.store});

  @override
  State<PredictionsManagementView> createState() => _PredictionsManagementViewState();
}

class _PredictionsManagementViewState extends State<PredictionsManagementView> {
  final Set<String> _expandedCategories = {};

  MoneyStore get store => widget.store;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = OpenMoneyColors(isDark);
    final report = store.getPredictionsReport(store.month);
    final cur = store.baseCurrency;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        // 1. Header Card
        GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.auto_fix_high, color: colors.accent, size: 22),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Previsões',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                          ),
                        ),
                        Text(
                          'Gerencie tetos de gastos previstos e acompanhe os abatimentos reais',
                          style: TextStyle(fontSize: 12, color: colors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  MonthYearPickerBar(
                    currentMonthYM: store.month,
                    availableYears: store.allYearsInDatabase(),
                    onMonthChanged: (ym) => setState(() => store.month = ym),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Modo de apuração',
                    icon: const Icon(Icons.tune, size: 20),
                    initialValue: store.db.predMode,
                    onSelected: (val) {
                      store.setPredMode(val);
                      setState(() {});
                    },
                    itemBuilder: (ctx) => const [
                      PopupMenuItem(value: 'month', child: Text('Por Mês')),
                      PopupMenuItem(value: 'invoice', child: Text('Por Fatura do Cartão')),
                    ],
                  ),
                  if (store.isAiAssistantEnabled)
                    OutlinedButton.icon(
                      icon: Icon(
                        Icons.auto_awesome,
                        size: 16,
                        color: colors.accent,
                      ),
                      label: Text(
                        'Analisar IA',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: colors.accent,
                        ),
                      ),
                      onPressed: () {
                        final prompt =
                            'Explique minhas previsões orçamentárias e aumentos de categorias em ${store.month}';
                        final isDesktop =
                            MediaQuery.of(context).size.width >= 860;
                        if (isDesktop) {
                          store.openAiAssistant(initialPrompt: prompt);
                        } else {
                          showAiAssistantModal(
                            context,
                            store,
                            initialPrompt: prompt,
                          );
                        }
                      },
                    ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.auto_fix_normal, size: 16),
                    label: const Text('Ajustar'),
                    onPressed: () => runPredictionsAdjustmentWithPrompt(
                      context,
                      store,
                    ),
                  ),
                  FilledButton.icon(
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Nova Previsão'),
                    onPressed: () => _openNewPredictionDialog(context),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2. KPI Cards
        LayoutBuilder(
          builder: (context, c) {
            final isWide = c.maxWidth >= 780;
            final w = isWide ? (c.maxWidth - 36) / 4 : (c.maxWidth - 12) / 2;
            final spentPct = report.totalPlannedBaseCents > 0
                ? ((report.totalSpentCents / report.totalPlannedBaseCents) * 100).round()
                : 0;
            final predCount = report.allPredictions.length;
            final catCount = report.groups.length;
            final overrunCats = report.overrunCategoriesCount;

            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: w,
                  child: KpiMetricCard(
                    label: 'Teto Previsto',
                    value: formatCurrency(report.totalPlannedBaseCents, cur, showSymbol: false),
                    subtitle: '$predCount ${predCount == 1 ? 'previsão' : 'previsões'} ($catCount ${catCount == 1 ? 'cat.' : 'cats.'})',
                    valueColor: colors.textPrimary,
                    icon: Icons.track_changes,
                  ),
                ),
                SizedBox(
                  width: w,
                  child: KpiMetricCard(
                    label: 'Gasto Real',
                    value: formatCurrency(report.totalSpentCents, cur, showSymbol: false),
                    subtitle: report.totalPlannedBaseCents > 0
                        ? '$spentPct% do teto previsto'
                        : 'Sem teto definido',
                    valueColor: report.totalSpentCents > report.totalPlannedBaseCents
                        ? colors.expense
                        : colors.warning,
                    icon: Icons.call_made,
                  ),
                ),
                SizedBox(
                  width: w,
                  child: KpiMetricCard(
                    label: 'Estouro',
                    value: formatCurrency(report.totalOverrunCents, cur, showSymbol: false),
                    subtitle: overrunCats > 0
                        ? '$overrunCats ${overrunCats == 1 ? 'cat. estourada' : 'cats. estouradas'}'
                        : 'Dentro dos tetos',
                    valueColor: report.totalOverrunCents > 0 ? colors.expense : colors.income,
                    icon: report.totalOverrunCents > 0
                        ? Icons.warning_amber_rounded
                        : Icons.check_circle_outline,
                  ),
                ),
                SizedBox(
                  width: w,
                  child: KpiMetricCard(
                    label: 'Saldo',
                    value: formatCurrency(report.globalRemainingCents, cur, showSymbol: false),
                    subtitle: report.totalOverrunCents > 0
                        ? 'Nos tetos: ${formatCurrency(report.totalRemainingCents, cur, showSymbol: false)}'
                        : 'Disponível no orçamento',
                    valueColor: report.globalRemainingCents > 0 ? colors.income : colors.expense,
                    icon: Icons.account_balance_wallet,
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 14),

        // 3. Content List
        if (report.groups.isEmpty)
          GlassCard(
            padding: const EdgeInsets.symmetric(vertical: 42),
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.auto_fix_high, size: 48, color: colors.textMuted.withValues(alpha: 0.4)),
                  const SizedBox(height: 12),
                  const Text('Nenhuma Previsão Encontrada', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text('Crie previsões com o prefixo "Previsão" para reservar tetos no mês.', style: TextStyle(fontSize: 12, color: colors.textSecondary)),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    icon: const Icon(Icons.add),
                    label: const Text('Criar Primeira Previsão'),
                    onPressed: () => _openNewPredictionDialog(context),
                  ),
                ],
              ),
            ),
          )
        else
          ...report.groups.map((grp) => _buildCategoryCard(grp, colors)),
      ],
    );
  }

  Widget _buildCategoryCard(PredictionCategoryGroup grp, OpenMoneyColors colors) {
    final cur = store.baseCurrency;
    final isExpanded = _expandedCategories.contains(grp.category);

    return GlassCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 620;

          final metricsWidgets = [
            Text('Base: ${formatCurrency(grp.totalBaseCents, cur)}', style: TextStyle(fontSize: 11, color: colors.textSecondary)),
            const SizedBox(width: 12),
            Text('Gasto: ${formatCurrency(grp.totalSpentCents, cur)}', style: TextStyle(fontSize: 11, color: colors.expense)),
            const SizedBox(width: 12),
            Text(
              'Saldo: ${formatCurrency(grp.remainingCents, cur)}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: grp.remainingCents > 0 ? colors.income : colors.expense,
              ),
            ),
          ];

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Linha 1: Ícone + Nome da Categoria (e métricas se tela larga)
              Row(
                children: [
                  CategoryIconBadge(
                    store: store,
                    categoryPath: grp.category,
                    fallbackType: 'Despesa',
                    size: 24,
                    borderRadius: 6,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      grp.category.isEmpty ? 'Sem Categoria' : grp.category,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (!isNarrow) ...metricsWidgets,
                ],
              ),
              // Linha 2 (Apenas em telas estreitas/mobile): Base, Gasto e Saldo
              if (isNarrow) ...[
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.only(left: 26),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('Base: ${formatCurrency(grp.totalBaseCents, cur)}', style: TextStyle(fontSize: 11, color: colors.textSecondary)),
                      Text('Gasto: ${formatCurrency(grp.totalSpentCents, cur)}', style: TextStyle(fontSize: 11, color: colors.expense)),
                      Text(
                        'Saldo: ${formatCurrency(grp.remainingCents, cur)}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: grp.remainingCents > 0 ? colors.income : colors.expense,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: grp.percentSpent,
                  minHeight: 6,
                  backgroundColor: colors.borderGlass,
                  valueColor: AlwaysStoppedAnimation(
                    grp.percentSpent >= 1.0 ? colors.expense : (grp.percentSpent > 0.7 ? colors.warning : colors.income),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              ...grp.predictions.map((p) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.tx.payee,
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Wrap(
                            spacing: 6,
                            runSpacing: 2,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                p.accountName,
                                style: TextStyle(fontSize: 10.5, color: colors.textSecondary),
                              ),
                              if (p.isExhausted)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: colors.expense,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text(
                                    'ESGOTADA',
                                    style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.white),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      formatCurrency(p.currentCents, p.accountCurrency),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: p.isExhausted ? colors.textMuted : colors.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      icon: const Icon(Icons.edit, size: 15),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                      onPressed: () async {
                        await showTransactionEditModal(context, store, p.tx);
                        setState(() {});
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.refresh, size: 15),
                      tooltip: 'Restaurar teto original',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                      onPressed: () {
                        store.restorePredictionBase(p.tx.id);
                        setState(() {});
                      },
                    ),
                  ],
                ),
              )),
              if (grp.spentTransactions.isNotEmpty) ...[
                const SizedBox(height: 6),
                InkWell(
                  onTap: () {
                    setState(() {
                      if (isExpanded) {
                        _expandedCategories.remove(grp.category);
                      } else {
                        _expandedCategories.add(grp.category);
                      }
                    });
                  },
                  child: Row(
                    children: [
                      Icon(isExpanded ? Icons.expand_more : Icons.chevron_right, size: 14, color: colors.textSecondary),
                      const SizedBox(width: 4),
                      Text(
                        'Ver ${grp.spentTransactions.length} lançamentos que abateram este teto',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: colors.textSecondary),
                      ),
                    ],
                  ),
                ),
                if (isExpanded)
                  Padding(
                    padding: const EdgeInsets.only(left: 14, top: 6),
                    child: Column(
                      children: grp.spentTransactions.map((st) {
                        final stCur = store.accById(st.acc)?.effectiveCurrency ?? cur;
                        final sliceAmt = st.isSplit
                            ? st.amountForCategoryPath(grp.category)
                            : st.amt;
                        final splitMemo = st.isSplit
                            ? st.splits!
                                .where((s) => s.cat == grp.category && (s.memo ?? '').isNotEmpty)
                                .map((s) => s.memo!)
                                .join(' • ')
                            : '';
                        final effectiveMemo = splitMemo.isNotEmpty ? splitMemo : st.memo.trim();
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            children: [
                              Text(fmtDate(st.date), style: TextStyle(fontSize: 10, color: colors.textSecondary)),
                              const SizedBox(width: 8),
                              Text(st.payee, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500)),
                              if (st.isSplit) ...[
                                const SizedBox(width: 5),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: colors.accent.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'Rateio (de ${formatCurrency(st.amt.abs(), stCur)})',
                                    style: TextStyle(fontSize: 9.5, color: colors.accent, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                              if (effectiveMemo.isNotEmpty) ...[
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    '• $effectiveMemo',
                                    style: TextStyle(fontSize: 10, color: colors.textSecondary),
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 1,
                                  ),
                                ),
                              ] else
                                const Spacer(),
                              Text(
                                formatCurrency(sliceAmt.abs(), stCur),
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: colors.expense),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }

  void _openNewPredictionDialog(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = OpenMoneyColors(isDark);
    final accounts = store.activeAccounts;
    if (accounts.isEmpty) return;

    String selectedAccId = accounts.first.id;
    String category = '';
    String dateIso = '${store.month}-01';
    String mode = 'single';
    String freq = 'monthly';
    bool hasEndDate = false;
    String endDateIso =
        '${int.parse(store.month.substring(0, 4)) + 1}-${store.month.substring(5, 7)}-01';
    final descCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    bool autoAdjust = true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          title: const Text('Nova Previsão'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selectedAccId,
                  decoration: const InputDecoration(labelText: 'Conta'),
                  items: accounts.map((a) => DropdownMenuItem(value: a.id, child: Text(a.name))).toList(),
                  onChanged: (v) { if (v != null) setDlgState(() => selectedAccId = v); },
                ),
                const SizedBox(height: 8),
                TextFormField(
                  readOnly: true,
                  decoration: const InputDecoration(
                    labelText: 'Data',
                    suffixIcon: Icon(Icons.calendar_today, size: 18),
                  ),
                  controller: TextEditingController(text: fmtDate(dateIso)),
                  onTap: () async {
                    final current = DateTime.tryParse(dateIso) ?? DateTime.now();
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: current,
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null) {
                      setDlgState(() {
                        dateIso = '${picked.year.toString().padLeft(4, '0')}-${pad2(picked.month)}-${pad2(picked.day)}';
                      });
                    }
                  },
                ),
                const SizedBox(height: 8),
                CategorySelectFormField(
                  store: store,
                  categoryType: 'Despesa',
                  currentSelection: category,
                  labelText: 'Categoria',
                  allowTransfers: false,
                  onChanged: (val) {
                    setDlgState(() => category = val);
                  },
                ),
                const SizedBox(height: 10),
                const Text(
                  'Tipo de Previsão',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                ),
                const SizedBox(height: 6),
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  style: SegmentedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    selectedBackgroundColor:
                        colors.accent.withValues(alpha: 0.18),
                    selectedForegroundColor: colors.accent,
                    foregroundColor: colors.textSecondary,
                    textStyle: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w700),
                    visualDensity: VisualDensity.compact,
                  ),
                  segments: const [
                    ButtonSegment(
                      value: 'single',
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Única', maxLines: 1),
                      ),
                    ),
                    ButtonSegment(
                      value: 'recurring',
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Recorrente', maxLines: 1),
                      ),
                    ),
                  ],
                  selected: {mode},
                  onSelectionChanged: (s) => setDlgState(() => mode = s.first),
                ),
                if (mode == 'recurring') ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: freq,
                    isDense: true,
                    style: TextStyle(fontSize: 13, color: colors.textPrimary),
                    decoration: const InputDecoration(
                      labelText: 'Frequência',
                      labelStyle: TextStyle(fontSize: 13),
                      isDense: true,
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      border: OutlineInputBorder(),
                    ),
                    items: kRecurrenceFrequencyOptions
                        .map((o) => DropdownMenuItem(
                              value: o.id,
                              child: Text(o.label,
                                  style: const TextStyle(fontSize: 13)),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDlgState(() => freq = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('Definir Data de Término',
                        style: TextStyle(fontSize: 13)),
                    value: hasEndDate,
                    onChanged: (v) => setDlgState(() => hasEndDate = v ?? false),
                  ),
                  if (hasEndDate) ...[
                    const SizedBox(height: 4),
                    TextFormField(
                      readOnly: true,
                      decoration: const InputDecoration(
                        labelText: 'Data de Término',
                        suffixIcon: Icon(Icons.calendar_today, size: 18),
                      ),
                      controller:
                          TextEditingController(text: fmtDate(endDateIso)),
                      onTap: () async {
                        final current =
                            DateTime.tryParse(endDateIso) ?? DateTime.now();
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: current,
                          firstDate:
                              DateTime.tryParse(dateIso) ?? DateTime(2000),
                          lastDate: DateTime(2100),
                        );
                        if (picked != null) {
                          setDlgState(() {
                            endDateIso =
                                '${picked.year.toString().padLeft(4, '0')}-${pad2(picked.month)}-${pad2(picked.day)}';
                          });
                        }
                      },
                    ),
                  ],
                ],
                const SizedBox(height: 8),
                TextField(
                  controller: descCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Complemento da Descrição',
                    prefixText: 'Previsão ',
                    hintText: 'ex: Mercado, Posto...',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Valor do Teto (R\$)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(labelText: 'Observações'),
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Ajustar imediatamente com gastos do mês', style: TextStyle(fontSize: 12)),
                  value: autoAdjust,
                  onChanged: (v) => setDlgState(() => autoAdjust = v ?? true),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () async {
                final cents = parseCents(amountCtrl.text);
                if (cents == null || cents <= 0 || category.isEmpty) return;

                final suffix = descCtrl.text.trim();
                final payee = suffix.isEmpty ? 'Previsão' : 'Previsão $suffix';
                final memoTag = memoWithBaseTag(notesCtrl.text, cents);

                store.addTransaction(
                  accId: selectedAccId,
                  date: dateIso,
                  payee: payee,
                  catSelection: category,
                  memo: memoTag,
                  signedAmt: -cents,
                  mode: mode,
                  freq: mode == 'recurring' ? freq : '',
                  installments: 1,
                  endDate: (mode == 'recurring' && hasEndDate) ? endDateIso : null,
                );

                final targetMonth = dateIso.substring(0, 7);
                Navigator.pop(ctx);
                if (autoAdjust && context.mounted) {
                  await runPredictionsAdjustmentWithPrompt(
                    context,
                    store,
                    selectedMonthOverride: targetMonth,
                    showResultModal: false,
                  );
                }
                if (mounted) {
                  setState(() {});
                }
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
  }
}
