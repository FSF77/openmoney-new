import 'package:flutter/material.dart';
import '../../models/openmoney_models.dart';
import '../../services/pdf_report_generator.dart';
import '../../services/pj_invoice_import_service.dart';
import '../../services/simples_nacional_engine.dart';
import '../../store/money_store.dart';
import '../modals/pj_invoice_import_modal.dart';
import '../theme/liquid_glass.dart';
import '../widgets/date_input_formatter.dart';

part 'pj_simples_tabs.dart';

/// Pergunta ao usuário o que fazer quando o valor da NF e o valor do lançamento
/// bancário vinculado são diferentes:
/// - retorna `null` se cancelar;
/// - retorna `false` para manter os valores diferentes;
/// - retorna `true` para atualizar o lançamento com o valor da NF.
Future<bool?> showPjInvoiceAmountMismatchDialog(
  BuildContext context, {
  required String invoiceNumber,
  required int invoiceAmountCents,
  required int txAmountCents,
  required String txDateIso,
  required String txPayee,
}) {
  final nfLabel = invoiceNumber.trim().isNotEmpty ? 'NF $invoiceNumber' : 'NF';
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Valores diferentes ao vincular NF'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'O valor da $nfLabel (${brl(invoiceAmountCents)}) é diferente do lançamento selecionado:',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Colors.orange.withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '• $nfLabel: ${brl(invoiceAmountCents)}',
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '• Lançamento (${fmtDate(txDateIso)} · $txPayee): ${brl(txAmountCents.abs())}',
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Deseja manter os valores diferentes ou atualizar o lançamento do caixa com o valor da NF?',
              style: TextStyle(fontSize: 12.5),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(null),
          child: const Text('Cancelar'),
        ),
        OutlinedButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Manter diferentes'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Atualizar lançamento'),
        ),
      ],
    ),
  );
}

/// Pergunta ao usuário o que fazer quando o valor líquido do Pró-labore e o
/// valor do lançamento correspondente no caixa são diferentes:
/// - retorna `null` se cancelar;
/// - retorna `false` para manter os valores diferentes;
/// - retorna `true` para atualizar o lançamento com o valor líquido do Pró-labore.
Future<bool?> showPjProLaboreAmountMismatchDialog(
  BuildContext context, {
  required String monthYM,
  required int netProLaboreCents,
  required int txAmountCents,
  required String txDateIso,
  required String txPayee,
}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Valores diferentes no Pró-labore'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'O Pró-labore líquido de ${fmtMonth(monthYM)} (${brl(netProLaboreCents)}) é diferente do lançamento correspondente no caixa:',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Colors.orange.withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '• Pró-labore líquido (${fmtMonth(monthYM)}): ${brl(netProLaboreCents)}',
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '• Lançamento (${fmtDate(txDateIso)} · $txPayee): ${brl(txAmountCents.abs())}',
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Deseja manter os valores diferentes ou atualizar o lançamento do caixa com o valor líquido do Pró-labore?',
              style: TextStyle(fontSize: 12.5),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(null),
          child: const Text('Cancelar'),
        ),
        OutlinedButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Manter diferentes'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Atualizar lançamento'),
        ),
      ],
    ),
  );
}

/// Pergunta ao usuário o que fazer ao alterar o valor de um lançamento no caixa
/// que está vinculado ao Pró-labore de uma competência no painel PJ:
/// - retorna `null` se cancelar;
/// - retorna `false` para atualizar apenas o lançamento no caixa;
/// - retorna `true` para atualizar também o Pró-labore (bruto/INSS/IRRF) no painel PJ.
Future<bool?> showPjProLaboreFromTxMismatchDialog(
  BuildContext context, {
  required String monthYM,
  required int currentGrossCents,
  required int currentNetCents,
  required int newNetCents,
  required int suggestedGrossCents,
  required int suggestedInssCents,
  required int suggestedIrrfCents,
}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Atualizar Pró-labore no painel PJ?'),
      content: SizedBox(
        width: 450,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Este lançamento está vinculado ao Pró-labore de ${fmtMonth(monthYM)}. O novo valor líquido informado (${brl(newNetCents)}) é diferente do Pró-labore registrado (${brl(currentNetCents)}).',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Colors.orange.withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '• Pró-labore atual (${fmtMonth(monthYM)}): Líquido ${brl(currentNetCents)} (Bruto ${brl(currentGrossCents)})',
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '• Novo Pró-labore recalculado: Bruto ${brl(suggestedGrossCents)} · INSS ${brl(suggestedInssCents)}${suggestedIrrfCents > 0 ? " · IRRF ${brl(suggestedIrrfCents)}" : ""} · Líquido ${brl(newNetCents)}',
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Deseja manter os valores diferentes (alterar apenas no caixa) ou atualizar também o Pró-labore no painel Empresa & Simples?',
              style: TextStyle(fontSize: 12.5),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(null),
          child: const Text('Cancelar'),
        ),
        OutlinedButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Manter diferentes'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Atualizar Pró-labore'),
        ),
      ],
    ),
  );
}

/// Pergunta ao usuário o que fazer quando o valor da distribuição de lucros
/// e o valor do lançamento vinculado no caixa são diferentes:
/// - retorna `null` se cancelar;
/// - retorna `false` para manter os valores diferentes;
/// - retorna `true` para atualizar o lançamento no caixa.
Future<bool?> showPjProfitAmountMismatchDialog(
  BuildContext context, {
  required String partnerName,
  required String competenceYM,
  required int profitAmountCents,
  required int txAmountCents,
  required String txDateIso,
  required String txPayee,
}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Valores diferentes na Distribuição de Lucros'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'O valor da distribuição para $partnerName (${fmtMonth(competenceYM)}) é diferente do lançamento vinculado no caixa:',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Colors.orange.withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '• Distribuição (${fmtMonth(competenceYM)}): ${brl(profitAmountCents)}',
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '• Lançamento (${fmtDate(txDateIso)} · $txPayee): ${brl(txAmountCents.abs())}',
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Deseja manter os valores diferentes ou atualizar o lançamento do caixa com o valor da distribuição?',
              style: TextStyle(fontSize: 12.5),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(null),
          child: const Text('Cancelar'),
        ),
        OutlinedButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Manter diferentes'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Atualizar lançamento'),
        ),
      ],
    ),
  );
}

/// Pergunta ao usuário o que fazer ao alterar o valor de um lançamento no caixa
/// vinculado a uma Distribuição de Lucros no painel PJ:
/// - retorna `null` se cancelar;
/// - retorna `false` para manter os valores diferentes (alterar apenas no caixa);
/// - retorna `true` para atualizar também a Distribuição de Lucros no painel PJ.
Future<bool?> showPjProfitFromTxMismatchDialog(
  BuildContext context, {
  required String partnerName,
  required String competenceYM,
  required int currentProfitAmountCents,
  required int newTxAmountCents,
}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Atualizar Distribuição de Lucros?'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Este lançamento está vinculado à distribuição de lucros de $partnerName (${fmtMonth(competenceYM)}). O novo valor informado (${brl(newTxAmountCents)}) é diferente do registrado (${brl(currentProfitAmountCents)}).',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Colors.orange.withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '• Distribuição atual (${fmtMonth(competenceYM)}): ${brl(currentProfitAmountCents)}',
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '• Novo valor do lançamento: ${brl(newTxAmountCents)}',
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Deseja manter os valores diferentes (alterar apenas no caixa) ou atualizar também a Distribuição de Lucros no painel Empresa & Simples?',
              style: TextStyle(fontSize: 12.5),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(null),
          child: const Text('Cancelar'),
        ),
        OutlinedButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Manter diferentes'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Atualizar Distribuição'),
        ),
      ],
    ),
  );
}

class PjSimplesView extends StatefulWidget {
  final MoneyStore store;
  const PjSimplesView({super.key, required this.store});

  @override
  State<PjSimplesView> createState() => _PjSimplesViewState();
}

class _PjSimplesViewState extends State<PjSimplesView>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  late int _selectedYear;
  late int _selectedMonth; // 1..12
  String _invoiceFilter = 'month'; // 'month' | 'year' | 'pending'
  String _profitFilter = 'month'; // 'month' | 'year'

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedYear = now.year;
    _selectedMonth = now.month;
    _tabCtrl = TabController(length: 5, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  String get _selectedMonthYM =>
      '$_selectedYear-${_selectedMonth.toString().padLeft(2, '0')}';

  void _updateState(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  String? _parseBrOrIsoDate(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;
    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s)) return s;
    final m = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(s);
    if (m != null) {
      final d = int.tryParse(m.group(1)!);
      final mo = int.tryParse(m.group(2)!);
      final y = int.tryParse(m.group(3)!);
      if (d != null && mo != null && y != null && mo >= 1 && mo <= 12 && d >= 1 && d <= 31) {
        return '${y.toString().padLeft(4, '0')}-${mo.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
      }
    }
    return null;
  }

  int _parseCentsNonNeg(String raw) => (parseCents(raw) ?? 0).abs();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = OpenMoneyColors(isDark);
    final isMobile = MediaQuery.of(context).size.width < 760;

    final profile = widget.store.pjProfile;
    final yearSummary = widget.store.computePjYearSummary(_selectedYear);
    final monthSummary = yearSummary.months[_selectedMonth - 1];
    final profitSummary = widget.store.computePjProfitDistributionSummary(
      _selectedYear,
      selectedMonthYM: _selectedMonthYM,
    );

    final availableYears = <int>{
      DateTime.now().year,
      DateTime.now().year - 1,
      DateTime.now().year - 2,
      for (final inv in widget.store.pjInvoices)
        if (inv.competenceYM.length >= 4)
          int.tryParse(inv.competenceYM.substring(0, 4)) ??
              DateTime.now().year,
      for (final pay in widget.store.pjPayrolls)
        if (pay.monthYM.length >= 4)
          int.tryParse(pay.monthYM.substring(0, 4)) ?? DateTime.now().year,
    }.toList()
      ..sort((a, b) => b.compareTo(a));

    final companyLabel = (profile.companyName?.isNotEmpty == true)
        ? profile.companyName!
        : 'Empresa — Simples Nacional';
    final cnpjLabel =
        (profile.cnpj?.isNotEmpty == true) ? ' · CNPJ ${profile.cnpj}' : '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            isMobile ? 12 : 20,
            isMobile ? 10 : 14,
            isMobile ? 12 : 20,
            8,
          ),
          child: GlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: colors.accent.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.domain_rounded,
                            color: colors.accent,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              companyLabel,
                              style: TextStyle(
                                fontSize: isMobile ? 15 : 17,
                                fontWeight: FontWeight.w800,
                                color: colors.textPrimary,
                              ),
                            ),
                            Text(
                              'Simples Nacional · Faturamento Bruto, Fator R e DAS$cnpjLabel',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        DropdownButtonHideUnderline(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: colors.bgSecondary.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                  color: colors.borderGlass.withValues(alpha: 0.5)),
                            ),
                            child: DropdownButton<int>(
                              value: availableYears.contains(_selectedYear)
                                  ? _selectedYear
                                  : availableYears.first,
                              isDense: true,
                              items: availableYears
                                  .map((y) => DropdownMenuItem(
                                        value: y,
                                        child: Text(
                                          'Ano $y',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: colors.textPrimary,
                                          ),
                                        ),
                                      ))
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() {
                                    _selectedYear = v;
                                    if (v > DateTime.now().year &&
                                        _invoiceFilter == 'month') {
                                      _invoiceFilter = 'year';
                                    }
                                  });
                                }
                              },
                            ),
                          ),
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.table_chart_outlined, size: 16),
                          label: const Text('CSV'),
                          onPressed: () {
                            PdfReportGenerator.exportPjSimplesAnnualCsv(
                              context,
                              widget.store,
                              _selectedYear,
                            );
                          },
                        ),
                        FilledButton.icon(
                          icon: const Icon(Icons.picture_as_pdf_outlined,
                              size: 16),
                          label: const Text('PDF'),
                          onPressed: () {
                            PdfReportGenerator.exportPjSimplesAnnualPdf(
                              context,
                              widget.store,
                              _selectedYear,
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TabBar(
                  controller: _tabCtrl,
                  isScrollable: isMobile,
                  tabAlignment: isMobile ? TabAlignment.start : TabAlignment.fill,
                  labelColor: colors.accent,
                  unselectedLabelColor: colors.textSecondary,
                  indicatorColor: colors.accent,
                  tabs: const [
                    Tab(text: 'Apuração DAS & Fator R'),
                    Tab(text: 'Notas Fiscais'),
                    Tab(text: 'Pró-labore & Folha (12M)'),
                    Tab(text: 'Lucros & Sócios'),
                    Tab(text: 'Configuração & Tabelas'),
                  ],
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabCtrl,
            children: [
              _buildDasSummaryTab(context, colors, monthSummary, yearSummary),
              _buildInvoicesTab(context, colors, monthSummary, yearSummary),
              _buildPayrollTab(context, colors, monthSummary, yearSummary),
              _buildProfitDistributionsTab(
                  context, colors, monthSummary, yearSummary, profitSummary),
              _buildPjConfigTab(context, colors, monthSummary),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _showInvoiceDialog(
    BuildContext context, {
    PjInvoiceRecord? existing,
  }) async {
    final isEdit = existing != null;
    final profile = widget.store.pjProfile;
    final initialIssueIso = existing?.issueDate ??
        '$_selectedMonthYM-${DateTime.now().day.toString().padLeft(2, '0')}';
    final numCtrl = TextEditingController(
      text: existing?.number ??
          (widget.store.pjInvoices.isNotEmpty
              ? SimplesNacionalEngine.nextInvoiceNumber(
                  widget.store.pjInvoices,
                  referenceMonthYM: initialIssueIso.substring(0, 7),
                )
              : ''),
    );
    bool numManuallyEdited = isEdit;
    final issueCtrl = TextEditingController(
      text: fmtDate(initialIssueIso),
    );
    final compCtrl = TextEditingController(
      text: existing?.competenceYM ?? _selectedMonthYM,
    );
    final clientCtrl = TextEditingController(text: existing?.clientName ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final amtCtrl = TextEditingController(
      text: existing != null && existing.amountCents > 0
          ? formatInputCents(existing.amountCents)
          : '',
    );
    final initialExpectedIso = existing?.expectedReceiptDate ??
        SimplesNacionalEngine.computeDefaultReceiptDateIso(
          issueDateIso: initialIssueIso,
          defaultReceiptDay: profile.defaultReceiptDay,
          defaultReceiptMonthOffset: profile.defaultReceiptMonthOffset,
        );
    final expectedCtrl = TextEditingController(
      text: initialExpectedIso != null ? fmtDate(initialExpectedIso) : '',
    );
    bool expectedManuallyEdited = existing?.expectedReceiptDate != null;

    SimplesAnnexMode annex = existing?.annexMode ?? profile.defaultAnnexMode;
    bool canceled = existing?.canceled ?? false;
    bool createReceivableTx = false;
    String? selectedLinkedTxId = existing?.linkedTxIds.firstOrNull;
    String currentIssueIso = initialIssueIso;
    String currentClientName = existing?.clientName.trim() ?? '';

    final activeAccs = widget.store.activeAccounts
        .where((a) => a.type != kCardType)
        .toList();
    String selectedAccId = profile.defaultDasAccountId ??
        (activeAccs.isNotEmpty ? activeAccs.first.id : 'a1');
    if (activeAccs.isNotEmpty && !activeAccs.any((a) => a.id == selectedAccId)) {
      selectedAccId = activeAccs.first.id;
    }
    String? errorMsg;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final candidateLinkTxs =
              PjInvoiceImportService.filterLinkableCashTransactions(
            transactions: widget.store.db.txs,
            existingInvoices: widget.store.pjInvoices,
            issueDateIso: currentIssueIso,
            editingInvoiceId: existing?.id,
            clientName: currentClientName,
            keepTxIds:
                selectedLinkedTxId != null ? {selectedLinkedTxId!} : const {},
          );
          final effectiveLinkedTxId = (selectedLinkedTxId != null &&
                  candidateLinkTxs.any((t) => t.id == selectedLinkedTxId))
              ? selectedLinkedTxId
              : null;

          return AlertDialog(
          title: Text(isEdit ? 'Editar Nota Fiscal' : 'Nova Nota Fiscal (PJ)'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: numCtrl,
                          onChanged: (_) => numManuallyEdited = true,
                          decoration: const InputDecoration(
                            labelText: 'Número da NF *',
                            hintText: 'Ex: 142',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: issueCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [DateInputFormatter()],
                          decoration: const InputDecoration(
                            labelText: 'Data Emissão (DD/MM/AAAA)',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (v) {
                            final iso = _parseBrOrIsoDate(v.trim());
                            if (iso != null && iso.length >= 10) {
                              if (!isEdit) {
                                final newYM = iso.substring(0, 7);
                                compCtrl.text = newYM;
                                if (!numManuallyEdited &&
                                    widget.store.pjInvoices.isNotEmpty) {
                                  numCtrl.text =
                                      SimplesNacionalEngine.nextInvoiceNumber(
                                    widget.store.pjInvoices,
                                    referenceMonthYM: newYM,
                                  );
                                }
                                if (!expectedManuallyEdited) {
                                  final autoExp = SimplesNacionalEngine
                                      .computeDefaultReceiptDateIso(
                                    issueDateIso: iso,
                                    defaultReceiptDay:
                                        profile.defaultReceiptDay,
                                    defaultReceiptMonthOffset:
                                        profile.defaultReceiptMonthOffset,
                                  );
                                  if (autoExp != null) {
                                    expectedCtrl.text = fmtDate(autoExp);
                                  }
                                }
                              }
                              if (iso != currentIssueIso) {
                                setLocal(() => currentIssueIso = iso);
                              }
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: compCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Competência DAS (YYYY-MM)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: amtCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: const InputDecoration(
                            labelText: 'Valor da NF (R\$) *',
                            hintText: '0,00',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Autocomplete<String>(
                    initialValue: TextEditingValue(text: clientCtrl.text),
                    optionsBuilder: (textEditingValue) {
                      final q = textEditingValue.text.trim().toLowerCase();
                      final all = <String>{
                        ...widget.store.db.payees,
                        ...widget.store.pjInvoices.map((i) => i.clientName),
                      }.where((s) => s.trim().isNotEmpty).toList()
                        ..sort();
                      if (q.isEmpty) return all.take(12);
                      return all
                          .where((s) => s.toLowerCase().contains(q))
                          .take(12);
                    },
                    onSelected: (val) {
                      clientCtrl.text = val;
                      final trimmed = val.trim();
                      if (trimmed != currentClientName) {
                        setLocal(() => currentClientName = trimmed);
                      }
                    },
                    fieldViewBuilder: (ctx, ctrl, focus, onSubmitted) {
                      return TextField(
                        controller: ctrl,
                        focusNode: focus,
                        decoration: const InputDecoration(
                          labelText: 'Cliente / Tomador *',
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (v) {
                          clientCtrl.text = v;
                          final trimmed = v.trim();
                          if (trimmed != currentClientName) {
                            setLocal(() => currentClientName = trimmed);
                          }
                        },
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: descCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Descrição dos Serviços (opcional)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<SimplesAnnexMode>(
                    initialValue: annex,
                    decoration: const InputDecoration(
                      labelText: 'Enquadramento no Simples Nacional',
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
                      if (v != null) setLocal(() => annex = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: expectedCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [DateInputFormatter()],
                    onChanged: (_) => expectedManuallyEdited = true,
                    decoration: const InputDecoration(
                      labelText: 'Previsão de Recebimento (DD/MM/AAAA, opcional)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (candidateLinkTxs.isNotEmpty ||
                      effectiveLinkedTxId != null) ...[
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String?>(
                      key: ValueKey(
                          'nf_dlg_link_${currentIssueIso}_${currentClientName}_${effectiveLinkedTxId ?? "none"}'),
                      initialValue: effectiveLinkedTxId,
                      isExpanded: true,
                      isDense: true,
                      decoration: InputDecoration(
                        labelText:
                            'Vincular a pagamento já existente no caixa (opcional)',
                        helperText: currentClientName.isNotEmpty
                            ? 'Receitas de "$currentClientName" não vinculadas até 6 meses após a emissão.'
                            : 'Exibe receitas não vinculadas até 6 meses após a emissão.',
                        border: const OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Nenhum lançamento vinculado'),
                        ),
                        ...candidateLinkTxs.map((t) {
                          final accName =
                              widget.store.accById(t.acc)?.name ?? t.acc;
                          final obsPart = t.memo.trim().isNotEmpty
                              ? ' · Obs: ${t.memo.trim()}'
                              : '';
                          return DropdownMenuItem<String?>(
                            value: t.id,
                            child: Text(
                              '${fmtDate(t.date)} · $accName · ${t.payee}$obsPart · ${brl(t.amt)}',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12),
                            ),
                          );
                        }),
                      ],
                      onChanged: (v) {
                        setLocal(() {
                          selectedLinkedTxId = v;
                          if (v != null) {
                            createReceivableTx = false;
                          }
                        });
                      },
                    ),
                  ],
                  if (!isEdit &&
                      selectedLinkedTxId == null &&
                      activeAccs.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: createReceivableTx,
                      title: const Text(
                        'Criar lançamento pendente "A Receber" no caixa',
                        style: TextStyle(fontSize: 13),
                      ),
                      subtitle: const Text(
                        'Mantém o DAS na competência da NF e agenda a entrada na conta bancária.',
                        style: TextStyle(fontSize: 11.5),
                      ),
                      onChanged: (v) =>
                          setLocal(() => createReceivableTx = v ?? false),
                    ),
                    if (createReceivableTx) ...[
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        initialValue: selectedAccId,
                        decoration: const InputDecoration(
                          labelText: 'Conta de Recebimento',
                          border: OutlineInputBorder(),
                        ),
                        items: activeAccs
                            .map((a) => DropdownMenuItem(
                                  value: a.id,
                                  child: Text(a.name),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setLocal(() => selectedAccId = v);
                        },
                      ),
                    ],
                  ],
                  if (isEdit) ...[
                    const SizedBox(height: 6),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: canceled,
                      title: const Text('Nota Fiscal Cancelada'),
                      subtitle: const Text(
                        'NFs canceladas não entram no faturamento nem no RBT12.',
                        style: TextStyle(fontSize: 11.5),
                      ),
                      onChanged: (v) => setLocal(() => canceled = v),
                    ),
                  ],
                  if (errorMsg != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errorMsg!,
                      style: const TextStyle(color: Colors.red, fontSize: 12),
                    ),
                  ],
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
              onPressed: () async {
                final issueIso = _parseBrOrIsoDate(issueCtrl.text.trim());
                final amtCents = _parseCentsNonNeg(amtCtrl.text);
                final comp = compCtrl.text.trim();
                final numStr = numCtrl.text.trim();
                final clientStr = clientCtrl.text.trim();

                if (numStr.isEmpty || clientStr.isEmpty) {
                  setLocal(() =>
                      errorMsg = 'Informe o número da NF e o nome do cliente.');
                  return;
                }
                if (issueIso == null) {
                  setLocal(() => errorMsg = 'Data de emissão inválida.');
                  return;
                }
                if (!RegExp(r'^\d{4}-\d{2}$').hasMatch(comp)) {
                  setLocal(() =>
                      errorMsg = 'Competência inválida (use YYYY-MM).');
                  return;
                }
                if (amtCents <= 0 && !canceled) {
                  setLocal(
                      () => errorMsg = 'Informe um valor maior que zero.');
                  return;
                }

                String? expIso;
                if (expectedCtrl.text.trim().isNotEmpty) {
                  expIso = _parseBrOrIsoDate(expectedCtrl.text.trim());
                  if (expIso == null) {
                    setLocal(() => errorMsg =
                        'Data prevista de recebimento inválida.');
                    return;
                  }
                }

                final List<String> updatedLinks;
                if (selectedLinkedTxId != null) {
                  final existingExtras = (existing?.linkedTxIds ?? const <String>[])
                      .skip(1)
                      .where((id) => id != selectedLinkedTxId);
                  updatedLinks = [selectedLinkedTxId!, ...existingExtras];
                } else {
                  updatedLinks = const [];
                }

                final rec = (existing ??
                        PjInvoiceRecord(
                          number: numStr,
                          issueDate: issueIso,
                          competenceYM: comp,
                          clientName: clientStr,
                          amountCents: amtCents,
                        ))
                    .copyWith(
                  number: numStr,
                  issueDate: issueIso,
                  competenceYM: comp,
                  clientName: clientStr,
                  description: descCtrl.text.trim(),
                  amountCents: amtCents,
                  annexMode: annex,
                  expectedReceiptDate: expIso,
                  clearExpectedReceiptDate: expIso == null,
                  canceled: canceled,
                  linkedTxIds: updatedLinks,
                );

                bool syncLinkedTxAmount = false;
                if (updatedLinks.length == 1 && amtCents > 0) {
                  final linkedTx = widget.store.db.txs
                      .where((t) => t.id == updatedLinks.single)
                      .firstOrNull;
                  if (linkedTx != null && linkedTx.amt.abs() != amtCents) {
                    final decision = await showPjInvoiceAmountMismatchDialog(
                      ctx,
                      invoiceNumber: numStr,
                      invoiceAmountCents: amtCents,
                      txAmountCents: linkedTx.amt.abs(),
                      txDateIso: linkedTx.date,
                      txPayee: linkedTx.payee,
                    );
                    if (decision == null) return;
                    syncLinkedTxAmount = decision;
                  }
                }

                widget.store.upsertPjInvoice(
                  rec,
                  createReceivableTx:
                      !isEdit && selectedLinkedTxId == null && createReceivableTx,
                  receivableAccountId: selectedAccId,
                  syncLinkedTxAmount: syncLinkedTxAmount,
                );
                if (ctx.mounted) {
                  Navigator.of(ctx).pop();
                }
              },
              child: const Text('Salvar NF'),
            ),
          ],
        );
        },
      ),
    );
  }

  Future<void> _showCopyInvoiceDialog(
    BuildContext context,
    PjInvoiceRecord source,
  ) async {
    final profile = widget.store.pjProfile;
    String startYM = SimplesNacionalEngine.addMonthsYM(source.competenceYM, 1);
    String nextSeq = SimplesNacionalEngine.nextInvoiceNumber(
      widget.store.pjInvoices,
      referenceMonthYM: startYM,
    );
    final numCtrl = TextEditingController(text: nextSeq);
    bool numManuallyEdited = false;
    final parsedIssue = DateTime.tryParse(source.issueDate);
    final dayCtrl = TextEditingController(
      text: (parsedIssue?.day ?? 1).toString(),
    );
    int monthCount = 1;
    bool createReceivableTx = false;

    final activeAccs = widget.store.activeAccounts
        .where((a) => a.type != kCardType)
        .toList();
    String selectedAccId = profile.defaultDasAccountId ??
        (activeAccs.isNotEmpty ? activeAccs.first.id : 'a1');
    if (activeAccs.isNotEmpty && !activeAccs.any((a) => a.id == selectedAccId)) {
      selectedAccId = activeAccs.first.id;
    }
    String? errorMsg;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final baseNum = int.tryParse(numCtrl.text.trim()) ??
              (int.tryParse(nextSeq) ?? 1);
          final issueDay = (int.tryParse(dayCtrl.text.trim()) ?? 1).clamp(1, 31);
          final previewCount = monthCount.clamp(1, 5);

          return AlertDialog(
            title: Text(
                'Copiar NF ${source.number.isEmpty ? "(s/n)" : source.number}'),
            content: SizedBox(
              width: 470,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.blueGrey.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${source.clientName} · ${brl(source.amountCents)} · ${source.annexMode.shortLabel}',
                        style: const TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                  color: Colors.grey.withValues(alpha: 0.4)),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.chevron_left),
                                  onPressed: () => setLocal(() {
                                    startYM =
                                        SimplesNacionalEngine.addMonthsYM(
                                            startYM, -1);
                                    nextSeq =
                                        SimplesNacionalEngine.nextInvoiceNumber(
                                      widget.store.pjInvoices,
                                      referenceMonthYM: startYM,
                                    );
                                    if (!numManuallyEdited) {
                                      numCtrl.text = nextSeq;
                                    }
                                  }),
                                ),
                                Column(
                                  children: [
                                    const Text(
                                      'Mês inicial',
                                      style: TextStyle(fontSize: 10.5),
                                    ),
                                    Text(
                                      fmtMonth(startYM),
                                      style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700),
                                    ),
                                  ],
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.chevron_right),
                                  onPressed: () => setLocal(() {
                                    startYM =
                                        SimplesNacionalEngine.addMonthsYM(
                                            startYM, 1);
                                    nextSeq =
                                        SimplesNacionalEngine.nextInvoiceNumber(
                                      widget.store.pjInvoices,
                                      referenceMonthYM: startYM,
                                    );
                                    if (!numManuallyEdited) {
                                      numCtrl.text = nextSeq;
                                    }
                                  }),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: DropdownButtonFormField<int>(
                            initialValue: monthCount,
                            decoration: const InputDecoration(
                              labelText: 'Repetir por',
                              border: OutlineInputBorder(),
                            ),
                            items: List.generate(
                              12,
                              (i) => DropdownMenuItem(
                                value: i + 1,
                                child: Text(
                                    '${i + 1} ${i == 0 ? "mês" : "meses"}'),
                              ),
                            ),
                            onChanged: (v) {
                              if (v != null) setLocal(() => monthCount = v);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: numCtrl,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setLocal(() {
                              numManuallyEdited = true;
                            }),
                            decoration: InputDecoration(
                              labelText: 'Número Inicial da NF',
                              helperText: 'Sugerido p/ $startYM: $nextSeq',
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: dayCtrl,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setLocal(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Dia Emissão (1-31)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (activeAccs.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: createReceivableTx,
                        title: const Text(
                          'Criar lançamento pendente "A Receber" no caixa',
                          style: TextStyle(fontSize: 13),
                        ),
                        onChanged: (v) =>
                            setLocal(() => createReceivableTx = v ?? false),
                      ),
                      if (createReceivableTx) ...[
                        const SizedBox(height: 6),
                        DropdownButtonFormField<String>(
                          initialValue: selectedAccId,
                          decoration: const InputDecoration(
                            labelText: 'Conta de Recebimento',
                            border: OutlineInputBorder(),
                          ),
                          items: activeAccs
                              .map((a) => DropdownMenuItem(
                                    value: a.id,
                                    child: Text(a.name),
                                  ))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setLocal(() => selectedAccId = v);
                          },
                        ),
                      ],
                    ],
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.green.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                            color: Colors.green.withValues(alpha: 0.25)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Prévia das NFs a gerar:',
                            style: TextStyle(
                                fontSize: 11.5, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          ...List.generate(previewCount, (i) {
                            final ym =
                                SimplesNacionalEngine.addMonthsYM(startYM, i);
                            final issIso =
                                SimplesNacionalEngine.shiftDateToMonthYM(
                              '$ym-${issueDay.toString().padLeft(2, '0')}',
                              ym,
                            );
                            final expIso = SimplesNacionalEngine
                                .computeDefaultReceiptDateIso(
                              issueDateIso: issIso,
                              defaultReceiptDay: profile.defaultReceiptDay,
                              defaultReceiptMonthOffset:
                                  profile.defaultReceiptMonthOffset,
                            );
                            return Text(
                              '• NF ${baseNum + i} · Emissão ${fmtDate(issIso)}${expIso != null ? " · Prev. ${fmtDate(expIso)}" : ""}',
                              style: const TextStyle(fontSize: 11.5),
                            );
                          }),
                          if (monthCount > previewCount)
                            Text(
                              '... e mais ${monthCount - previewCount} mês(es) até NF ${baseNum + monthCount - 1}.',
                              style: const TextStyle(
                                  fontSize: 11, fontStyle: FontStyle.italic),
                            ),
                        ],
                      ),
                    ),
                    if (errorMsg != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        errorMsg!,
                        style:
                            const TextStyle(color: Colors.red, fontSize: 12),
                      ),
                    ],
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
                  final parsedStartNum = int.tryParse(numCtrl.text.trim());
                  if (parsedStartNum == null || parsedStartNum < 1) {
                    setLocal(() => errorMsg =
                        'Informe um número inicial válido (maior que zero).');
                    return;
                  }
                  final created = widget.store.copyPjInvoiceToMonths(
                    source: source,
                    startMonthYM: startYM,
                    monthCount: monthCount,
                    startingNumber: parsedStartNum,
                    issueDay: issueDay,
                    createReceivableTx: createReceivableTx,
                    receivableAccountId: selectedAccId,
                  );
                  Navigator.of(ctx).pop();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          '${created.length} NF(s) copiada(s): NF ${created.first.number}'
                          '${created.length > 1 ? " até NF ${created.last.number}" : ""}.',
                        ),
                      ),
                    );
                  }
                },
                child: Text(
                  monthCount > 1 ? 'Gerar $monthCount NFs' : 'Copiar NF',
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _confirmDeleteInvoice(
    BuildContext context,
    PjInvoiceRecord inv,
  ) async {
    final linkedTxs = widget.store.db.txs
        .where((t) => inv.linkedTxIds.contains(t.id))
        .toList();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Excluir Nota Fiscal?'),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'NF ${inv.number.isEmpty ? "(s/n)" : inv.number} · ${inv.clientName}',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Emissão: ${fmtDate(inv.issueDate)} · Competência: ${fmtMonth(inv.competenceYM)} · Valor: ${brl(inv.amountCents)}',
                style: const TextStyle(fontSize: 12.5),
              ),
              if (linkedTxs.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.orange.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Esta NF possui lançamento(s) vinculado(s) no caixa:',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      ...linkedTxs.map((t) {
                        final accName =
                            widget.store.accById(t.acc)?.name ?? t.acc;
                        return Text(
                          '• ${fmtDate(t.date)} · $accName · ${brl(t.amt)} (${t.rec ? "Conciliado" : "Pendente"})',
                          style: const TextStyle(fontSize: 11.5),
                        );
                      }),
                      const SizedBox(height: 6),
                      const Text(
                        'Deseja excluir apenas a NF ou também o(s) lançamento(s) vinculado(s)?',
                        style: TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                const SizedBox(height: 10),
                const Text(
                  'Essa ação removerá a Nota Fiscal e atualizará o cálculo do Simples Nacional desta competência.',
                  style: TextStyle(fontSize: 12),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancelar'),
          ),
          if (linkedTxs.isNotEmpty)
            OutlinedButton(
              onPressed: () {
                widget.store.deletePjInvoice(
                  inv.id,
                  deleteLinkedTransactions: false,
                );
                Navigator.of(ctx).pop();
              },
              child: const Text('Excluir só a NF'),
            ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () {
              widget.store.deletePjInvoice(
                inv.id,
                deleteLinkedTransactions: linkedTxs.isNotEmpty,
              );
              Navigator.of(ctx).pop();
            },
            child: Text(
              linkedTxs.isNotEmpty
                  ? 'Excluir NF e Lançamento(s)'
                  : 'Excluir NF',
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showLinkTransactionsDialog(
    BuildContext context,
    PjInvoiceRecord inv,
  ) async {
    final selectedIds = Set<String>.from(inv.linkedTxIds);
    bool filterByClient = inv.clientName.trim().isNotEmpty;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final candidateTxs =
              PjInvoiceImportService.filterLinkableCashTransactions(
            transactions: widget.store.db.txs,
            existingInvoices: widget.store.pjInvoices,
            issueDateIso: inv.issueDate,
            editingInvoiceId: inv.id,
            clientName: filterByClient ? inv.clientName : null,
            keepTxIds: selectedIds,
          );
          return AlertDialog(
            title: Text('Vincular Recebimentos — NF ${inv.number}'),
            content: SizedBox(
              width: 500,
              height: 380,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (inv.clientName.trim().isNotEmpty)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: filterByClient,
                      title: Text(
                        'Filtrar pelo cliente (${inv.clientName})',
                        style: const TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                      onChanged: (v) =>
                          setLocal(() => filterByClient = v ?? false),
                    ),
                  Expanded(
                    child: candidateTxs.isEmpty
                        ? Center(
                            child: Text(
                              filterByClient && inv.clientName.trim().isNotEmpty
                                  ? 'Nenhuma receita de "${inv.clientName}" não vinculada encontrada até 6 meses após a emissão.'
                                  : 'Nenhuma receita não vinculada encontrada até 6 meses após a emissão.',
                              textAlign: TextAlign.center,
                            ),
                          )
                        : ListView.builder(
                            itemCount: candidateTxs.length,
                            itemBuilder: (ctx, i) {
                              final t = candidateTxs[i];
                              final accName =
                                  widget.store.accById(t.acc)?.name ?? t.acc;
                              final checked = selectedIds.contains(t.id);
                              return CheckboxListTile(
                                dense: true,
                                value: checked,
                                title: Text(
                                  '${fmtDate(t.date)} · ${t.payee} · ${brl(t.amt)}',
                                  style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600),
                                ),
                                subtitle: Text(
                                  '$accName · ${t.rec ? "Conciliado" : "Pendente"}${t.memo.isNotEmpty ? " · ${t.memo}" : ""}',
                                  style: const TextStyle(fontSize: 11),
                                ),
                                onChanged: (v) {
                                  setLocal(() {
                                    if (v == true) {
                                      selectedIds.add(t.id);
                                    } else {
                                      selectedIds.remove(t.id);
                                    }
                                  });
                                },
                              );
                            },
                          ),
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
              onPressed: () async {
                final linksList = selectedIds.toList();
                bool syncLinkedTxAmount = false;
                if (linksList.length == 1 && inv.amountCents > 0) {
                  final linkedTx = widget.store.db.txs
                      .where((t) => t.id == linksList.single)
                      .firstOrNull;
                  if (linkedTx != null &&
                      linkedTx.amt.abs() != inv.amountCents) {
                    final decision = await showPjInvoiceAmountMismatchDialog(
                      ctx,
                      invoiceNumber: inv.number,
                      invoiceAmountCents: inv.amountCents,
                      txAmountCents: linkedTx.amt.abs(),
                      txDateIso: linkedTx.date,
                      txPayee: linkedTx.payee,
                    );
                    if (decision == null) return;
                    syncLinkedTxAmount = decision;
                  }
                }
                widget.store.linkPjInvoiceTransactions(
                  inv.id,
                  linksList,
                  syncLinkedTxAmount: syncLinkedTxAmount,
                );
                if (ctx.mounted) {
                  Navigator.of(ctx).pop();
                }
              },
              child: const Text('Salvar Vínculos'),
            ),
          ],
          );
        },
      ),
    );
  }

  Future<void> _showPayrollDialog(
    BuildContext context, {
    required String monthYM,
    PjPayrollRecord? existing,
    int? suggestedProLaboreCents,
  }) async {
    final profile = widget.store.pjProfile;
    final initialProLabore = existing?.proLaboreGrossCents ??
        suggestedProLaboreCents ??
        profile.defaultProLaboreGrossCents;
    final initTaxes =
        SimplesNacionalEngine.computeProLaboreTaxes(initialProLabore);

    final proLaboreCtrl = TextEditingController(
      text: initialProLabore > 0 ? formatInputCents(initialProLabore) : '',
    );
    final inssCtrl = TextEditingController(
      text: (existing?.inssCents ?? initTaxes.inssCents) > 0
          ? formatInputCents(existing?.inssCents ?? initTaxes.inssCents)
          : '',
    );
    final irrfCtrl = TextEditingController(
      text: (existing?.irrfCents ?? initTaxes.irrfCents) > 0
          ? formatInputCents(existing?.irrfCents ?? initTaxes.irrfCents)
          : '',
    );
    final salariesCtrl = TextEditingController(
      text: (existing?.salariesGrossCents ?? 0) > 0
          ? formatInputCents(existing!.salariesGrossCents)
          : '',
    );
    final fgtsCtrl = TextEditingController(
      text: (existing?.fgtsAndCppCents ?? 0) > 0
          ? formatInputCents(existing!.fgtsAndCppCents)
          : '',
    );
    final payeeCtrl = TextEditingController(
      text: existing?.proLaborePayee ?? profile.defaultProLaborePayee ?? '',
    );
    final memoCtrl = TextEditingController(text: existing?.memo ?? '');

    final activeAccs = widget.store.activeAccounts
        .where((a) => a.type != kCardType)
        .toList();
    String selectedAccId = profile.defaultDasAccountId ??
        (activeAccs.isNotEmpty ? activeAccs.first.id : 'a1');
    if (activeAccs.isNotEmpty &&
        !activeAccs.any((a) => a.id == selectedAccId)) {
      selectedAccId = activeAccs.first.id;
    }
    bool syncCash = activeAccs.isNotEmpty;
    String? selectedProLaboreTxId = existing?.proLaboreTxId;
    final nextYM = SimplesNacionalEngine.addMonthsYM(monthYM, 1);
    final alreadyLinkedPayrollTxs = <String>{
      for (final other in widget.store.pjPayrolls)
        if (other.id != existing?.id &&
            other.proLaboreTxId != null &&
            other.proLaboreTxId!.isNotEmpty)
          other.proLaboreTxId!,
    };

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final grossCents = _parseCentsNonNeg(proLaboreCtrl.text);
          final inssCents = _parseCentsNonNeg(inssCtrl.text);
          final irrfCents = _parseCentsNonNeg(irrfCtrl.text);
          final netCents =
              (grossCents - inssCents - irrfCents).clamp(0, grossCents);

          final refDate = DateTime.tryParse('$nextYM-01');
          String? minIso;
          String? maxIso;
          if (refDate != null) {
            String fmtIso(DateTime d) =>
                '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
            minIso = fmtIso(refDate.subtract(const Duration(days: 15)));
            maxIso = fmtIso(refDate.add(const Duration(days: 45)));
          }
          final normCat = profile.defaultProLaboreCategory.trim().toLowerCase();
          final candidateProLaboreTxs = widget.store.db.txs.where((t) {
            if (t.auto == true || t.xfer != null || t.amt >= 0) return false;
            if (t.id == selectedProLaboreTxId) return true;
            if (alreadyLinkedPayrollTxs.contains(t.id)) return false;
            if (normCat.isNotEmpty && t.cat.trim().toLowerCase() != normCat) {
              return false;
            }
            if (minIso != null && maxIso != null) {
              return t.date.compareTo(minIso) >= 0 &&
                  t.date.compareTo(maxIso) <= 0;
            }
            return true;
          }).toList()
            ..sort((a, b) => a.date.compareTo(b.date));

          final effectiveProLaboreTxId = (selectedProLaboreTxId != null &&
                  candidateProLaboreTxs
                      .any((t) => t.id == selectedProLaboreTxId))
              ? selectedProLaboreTxId
              : null;

          return AlertDialog(
            title: Text('Pró-labore & Folha — ${fmtMonth(monthYM)}'),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: proLaboreCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Pró-labore Bruto dos Sócios (R\$)',
                        hintText: '0,00',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) {
                        final g = _parseCentsNonNeg(proLaboreCtrl.text);
                        final t =
                            SimplesNacionalEngine.computeProLaboreTaxes(g);
                        inssCtrl.text = t.inssCents > 0
                            ? formatInputCents(t.inssCents)
                            : '';
                        irrfCtrl.text = t.irrfCents > 0
                            ? formatInputCents(t.irrfCents)
                            : '';
                        setLocal(() {});
                      },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: inssCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: const InputDecoration(
                              labelText: 'INSS 11% (R\$)',
                              hintText: '0,00',
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (_) => setLocal(() {}),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: irrfCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: const InputDecoration(
                              labelText: 'IRRF (> R\$ 5k)',
                              hintText: '0,00',
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (_) => setLocal(() {}),
                          ),
                        ),
                      ],
                    ),
                    if (grossCents > 0) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Pró-labore Líquido: ${brl(netCents)} (dia 01/$nextYM) · INSS/IRRF: ${brl(inssCents + irrfCents)} (dia 20/$nextYM)',
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ],
                    const SizedBox(height: 10),
                    TextField(
                      controller: payeeCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Favorecido do Pró-labore (Sócio)',
                        hintText: 'Ex: Nome do Sócio',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: salariesCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: const InputDecoration(
                              labelText: 'Salários Brutos (opc.)',
                              hintText: '0,00',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: fgtsCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: const InputDecoration(
                              labelText: 'FGTS / CPP (opc.)',
                              hintText: '0,00',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: memoCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Observação (opcional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    if (candidateProLaboreTxs.isNotEmpty ||
                        effectiveProLaboreTxId != null) ...[
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String?>(
                        key: ValueKey(
                            'pay_dlg_link_${effectiveProLaboreTxId ?? "none"}'),
                        initialValue: effectiveProLaboreTxId,
                        isExpanded: true,
                        isDense: true,
                        decoration: InputDecoration(
                          labelText:
                              'Vincular a lançamento de Pró-labore no caixa (opcional)',
                          helperText:
                              'Categoria: ${profile.defaultProLaboreCategory}',
                          border: const OutlineInputBorder(),
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Gerar / atualizar automático'),
                          ),
                          ...candidateProLaboreTxs.map((t) {
                            final accName =
                                widget.store.accById(t.acc)?.name ?? t.acc;
                            return DropdownMenuItem<String?>(
                              value: t.id,
                              child: Text(
                                '${fmtDate(t.date)} · $accName · ${t.payee} · ${brl(t.amt.abs())}',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12),
                              ),
                            );
                          }),
                        ],
                        onChanged: (v) {
                          setLocal(() => selectedProLaboreTxId = v);
                        },
                      ),
                    ],
                    if (activeAccs.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: syncCash,
                        title: Text(
                          'Lançar no caixa: Líquido dia 01 e INSS/IRRF dia 20 ($nextYM)',
                          style: const TextStyle(fontSize: 12),
                        ),
                        onChanged: (v) =>
                            setLocal(() => syncCash = v ?? false),
                      ),
                      if (syncCash)
                        DropdownButtonFormField<String>(
                          initialValue: selectedAccId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Conta Bancária',
                            border: OutlineInputBorder(),
                          ),
                          items: activeAccs
                              .map((a) => DropdownMenuItem(
                                    value: a.id,
                                    child: Text(a.name),
                                  ))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setLocal(() => selectedAccId = v);
                          },
                        ),
                    ],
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
                onPressed: () async {
                  final rec = PjPayrollRecord(
                    id: existing?.id ?? 'pay_$monthYM',
                    monthYM: monthYM,
                    proLaboreGrossCents: _parseCentsNonNeg(proLaboreCtrl.text),
                    salariesGrossCents: _parseCentsNonNeg(salariesCtrl.text),
                    fgtsAndCppCents: _parseCentsNonNeg(fgtsCtrl.text),
                    inssCents: _parseCentsNonNeg(inssCtrl.text),
                    irrfCents: _parseCentsNonNeg(irrfCtrl.text),
                    proLaborePayee: payeeCtrl.text.trim(),
                    proLaboreTxId: effectiveProLaboreTxId,
                    inssTxId: existing?.inssTxId,
                    irrfTxId: existing?.irrfTxId,
                    linkedTxIds: existing?.linkedTxIds,
                    memo: memoCtrl.text.trim(),
                  );

                  Transaction? matchedTx;
                  if (effectiveProLaboreTxId != null) {
                    matchedTx = widget.store.db.txs
                        .where((t) => t.id == effectiveProLaboreTxId)
                        .firstOrNull;
                  } else if (syncCash) {
                    final targetPayeeLower =
                        payeeCtrl.text.trim().toLowerCase();
                    matchedTx = candidateProLaboreTxs.where((t) {
                      if (!t.date.startsWith('$nextYM-')) return false;
                      if (targetPayeeLower.isNotEmpty) {
                        return t.payee.trim().toLowerCase() == targetPayeeLower;
                      }
                      return true;
                    }).firstOrNull;
                  }

                  bool updateProLaboreTxAmount = true;
                  bool forceUpdateReconciledProLabore = false;
                  if (matchedTx != null &&
                      rec.netProLaboreCents > 0 &&
                      matchedTx.amt.abs() != rec.netProLaboreCents) {
                    final decision = await showPjProLaboreAmountMismatchDialog(
                      ctx,
                      monthYM: monthYM,
                      netProLaboreCents: rec.netProLaboreCents,
                      txAmountCents: matchedTx.amt.abs(),
                      txDateIso: matchedTx.date,
                      txPayee: matchedTx.payee,
                    );
                    if (decision == null) return;
                    updateProLaboreTxAmount = decision;
                    forceUpdateReconciledProLabore = decision;
                  }

                  final effectiveRec = (matchedTx != null &&
                          effectiveProLaboreTxId == null)
                      ? rec.copyWith(proLaboreTxId: matchedTx.id)
                      : rec;

                  widget.store.upsertPjPayroll(
                    effectiveRec,
                    syncCashTransactions: syncCash,
                    accountId: selectedAccId,
                    payeeName: payeeCtrl.text.trim(),
                    updateProLaboreTxAmount: updateProLaboreTxAmount,
                    forceUpdateReconciledProLabore:
                        forceUpdateReconciledProLabore,
                  );
                  if (ctx.mounted) {
                    Navigator.of(ctx).pop();
                  }
                },
                child: const Text('Salvar Folha'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showQuickHistoryGridDialog(
    BuildContext context,
    String referenceMonthYM,
  ) async {
    final profile = widget.store.pjProfile;
    final offsets = SimplesNacionalEngine.windowOffsetsForMonth(referenceMonthYM);
    final months = <String>[
      for (int offset = offsets.startOffset; offset <= offsets.endOffset; offset++)
        SimplesNacionalEngine.addMonthsYM(referenceMonthYM, offset),
    ];
    final revCtrls = <String, TextEditingController>{};
    final payCtrls = <String, TextEditingController>{};

    for (final ym in months) {
      final existingHist = profile.monthlyHistory[ym];
      revCtrls[ym] = TextEditingController(
        text: (existingHist?.grossRevenueCents ?? 0) > 0
            ? formatInputCents(existingHist!.grossRevenueCents)
            : '',
      );
      payCtrls[ym] = TextEditingController(
        text: (existingHist?.payrollGrossCents ?? 0) > 0
            ? formatInputCents(existingHist!.payrollGrossCents)
            : '',
      );
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Grade Rápida de Histórico (12 Meses Anteriores)'),
        content: SizedBox(
          width: 560,
          height: 440,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Informe os totais fechados dos últimos 12 meses para calcular RBT12 e Fator R imediatamente (meses com NFs ou folha cadastrada usam os registros detalhados).',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: ListView.separated(
                  itemCount: months.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (ctx, idx) {
                    final ym = months[idx];
                    return Row(
                      children: [
                        SizedBox(
                          width: 96,
                          child: Text(
                            fmtMonth(ym),
                            style: const TextStyle(
                                fontSize: 12.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            controller: revCtrls[ym],
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: const InputDecoration(
                              isDense: true,
                              labelText: 'Faturamento Bruto (R\$)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: payCtrls[ym],
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: const InputDecoration(
                              isDense: true,
                              labelText: 'Pró-labore/Folha (R\$)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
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
              final batch =
                  <String, ({int grossRevenueCents, int payrollGrossCents})>{};
              for (final ym in months) {
                batch[ym] = (
                  grossRevenueCents: _parseCentsNonNeg(revCtrls[ym]!.text),
                  payrollGrossCents: _parseCentsNonNeg(payCtrls[ym]!.text),
                );
              }
              widget.store.savePjMonthlyHistoryBatch(batch);
              Navigator.of(ctx).pop();
            },
            child: const Text('Salvar Histórico 12M'),
          ),
        ],
      ),
    );

    for (final c in revCtrls.values) {
      c.dispose();
    }
    for (final c in payCtrls.values) {
      c.dispose();
    }
  }

  Future<void> _showMarkDasPaidDialog(
    BuildContext context,
    PjSimplesMonthSummary summary,
  ) async {
    final profile = widget.store.pjProfile;
    final amtCtrl = TextEditingController(
      text: formatInputCents(summary.totalDasCents),
    );
    final dateCtrl = TextEditingController(text: fmtDate(todayISO()));
    final memoCtrl = TextEditingController();
    final activeAccs = widget.store.activeAccounts
        .where((a) => a.type != kCardType)
        .toList();
    bool createCashTx = activeAccs.isNotEmpty;
    String selectedAccId = profile.defaultDasAccountId ??
        (activeAccs.isNotEmpty ? activeAccs.first.id : 'a1');
    if (activeAccs.isNotEmpty && !activeAccs.any((a) => a.id == selectedAccId)) {
      selectedAccId = activeAccs.first.id;
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Registrar Pagamento DAS — ${fmtMonth(summary.monthYM)}'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: amtCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Valor Pago (R\$)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: dateCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [DateInputFormatter()],
                  decoration: const InputDecoration(
                    labelText: 'Data do Pagamento (DD/MM/AAAA)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: memoCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Observação (opcional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (activeAccs.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: createCashTx,
                    title: const Text('Lançar saída conciliada no caixa'),
                    onChanged: (v) =>
                        setLocal(() => createCashTx = v ?? false),
                  ),
                  if (createCashTx)
                    DropdownButtonFormField<String>(
                      initialValue: selectedAccId,
                      decoration: const InputDecoration(
                        labelText: 'Conta Bancária',
                        border: OutlineInputBorder(),
                      ),
                      items: activeAccs
                          .map((a) => DropdownMenuItem(
                                value: a.id,
                                child: Text(a.name),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setLocal(() => selectedAccId = v);
                      },
                    ),
                ],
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
                final paidIso =
                    _parseBrOrIsoDate(dateCtrl.text.trim()) ?? todayISO();
                final paidCents = _parseCentsNonNeg(amtCtrl.text);
                widget.store.markPjDasAsPaid(
                  monthYM: summary.monthYM,
                  paidAmountCents: paidCents,
                  paidDate: paidIso,
                  calculatedAmountCents: summary.totalDasCents,
                  payFromAccountId: createCashTx ? selectedAccId : null,
                  memo: memoCtrl.text.trim(),
                );
                Navigator.of(ctx).pop();
              },
              child: const Text('Confirmar Pagamento'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showProfitDistributionDialog(
    BuildContext context, {
    PjProfitDistributionRecord? existing,
  }) async {
    final isEdit = existing != null;
    final profile = widget.store.pjProfile;
    final defaultDateIso = existing?.paymentDate ??
        '$_selectedMonthYM-${DateTime.now().day.toString().padLeft(2, '0')}';
    final partnerCtrl = TextEditingController(
      text: existing?.partnerName ??
          profile.defaultProLaborePayee ??
          'Sócio',
    );
    final dateCtrl = TextEditingController(text: fmtDate(defaultDateIso));
    final compCtrl = TextEditingController(
      text: existing?.competenceYM ?? _selectedMonthYM,
    );
    final amtCtrl = TextEditingController(
      text: existing != null && existing.amountCents > 0
          ? formatInputCents(existing.amountCents)
          : '',
    );
    final memoCtrl = TextEditingController(text: existing?.memo ?? '');

    bool isAnticipation = existing?.isAnticipation ?? true;
    bool createCashTx = false;
    String? selectedLinkedTxId = existing?.linkedTxId;

    final activeAccs = widget.store.activeAccounts
        .where((a) => a.type != kCardType)
        .toList();
    String selectedAccId = profile.defaultDasAccountId ??
        (activeAccs.isNotEmpty ? activeAccs.first.id : 'a1');
    if (activeAccs.isNotEmpty && !activeAccs.any((a) => a.id == selectedAccId)) {
      selectedAccId = activeAccs.first.id;
    }

    String currentPayIso = defaultDateIso;
    String currentPartnerName = partnerCtrl.text.trim();
    String? errorMsg;

    final partnerSuggestions = <String>{
      if (profile.defaultProLaborePayee != null &&
          profile.defaultProLaborePayee!.trim().isNotEmpty)
        profile.defaultProLaborePayee!.trim(),
      ...widget.store.pjProfitDistributions
          .map((e) => e.partnerName.trim())
          .where((s) => s.isNotEmpty),
      ...widget.store.pjPayrolls
          .map((p) => (p.proLaborePayee ?? '').trim())
          .where((s) => s.isNotEmpty),
    }.toList()
      ..sort();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final candidateTxs =
              PjInvoiceImportService.filterLinkableProfitCashTransactions(
            transactions: widget.store.db.txs,
            existingDistributions: widget.store.pjProfitDistributions,
            paymentDateIso: currentPayIso,
            partnerName: currentPartnerName,
            profitCategory: profile.defaultProfitDistributionCategory,
            editingRecordId: existing?.id,
            keepTxId: selectedLinkedTxId,
          );

          final effectiveLinkedTxId = (selectedLinkedTxId != null &&
                  candidateTxs.any((t) => t.id == selectedLinkedTxId))
              ? selectedLinkedTxId
              : null;

          return AlertDialog(
            title: Text(isEdit
                ? 'Editar Distribuição de Lucros'
                : 'Nova Distribuição / Antecipação de Lucros'),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Autocomplete<String>(
                      initialValue: TextEditingValue(text: partnerCtrl.text),
                      optionsBuilder: (val) {
                        final q = val.text.trim().toLowerCase();
                        if (q.isEmpty) return partnerSuggestions;
                        return partnerSuggestions
                            .where((s) => s.toLowerCase().contains(q));
                      },
                      onSelected: (v) {
                        partnerCtrl.text = v;
                        final trimmed = v.trim();
                        if (trimmed != currentPartnerName) {
                          setLocal(() => currentPartnerName = trimmed);
                        }
                      },
                      fieldViewBuilder: (ctx, ctrl, focus, onSubmitted) {
                        return TextField(
                          controller: ctrl,
                          focusNode: focus,
                          onChanged: (v) {
                            partnerCtrl.text = v;
                            final trimmed = v.trim();
                            if (trimmed != currentPartnerName) {
                              setLocal(() => currentPartnerName = trimmed);
                            }
                          },
                          decoration: const InputDecoration(
                            labelText: 'Sócio Beneficiário *',
                            border: OutlineInputBorder(),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: dateCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [DateInputFormatter()],
                            onChanged: (v) {
                              final iso = _parseBrOrIsoDate(v.trim());
                              if (iso != null && iso.length >= 10) {
                                if (!isEdit) {
                                  compCtrl.text = iso.substring(0, 7);
                                }
                                if (iso != currentPayIso) {
                                  setLocal(() => currentPayIso = iso);
                                }
                              }
                            },
                            decoration: const InputDecoration(
                              labelText: 'Data do Pagamento (DD/MM/AAAA) *',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: compCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Competência (YYYY-MM)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: amtCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Valor Distribuído (R\$) *',
                        hintText: '0,00',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 6),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: isAnticipation,
                      title: const Text('Antecipação de Lucros'),
                      subtitle: const Text(
                        'Retirada antecipada antes do balanço anual (não entra no Fator R nem sofre INSS).',
                        style: TextStyle(fontSize: 11.5),
                      ),
                      onChanged: (v) => setLocal(() => isAnticipation = v),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: memoCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Observação (opcional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    if (candidateTxs.isNotEmpty ||
                        effectiveLinkedTxId != null) ...[
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String?>(
                        key: ValueKey(
                            'luc_dlg_link_${currentPayIso}_${currentPartnerName}_${effectiveLinkedTxId ?? "none"}'),
                        initialValue: effectiveLinkedTxId,
                        isExpanded: true,
                        isDense: true,
                        decoration: InputDecoration(
                          labelText:
                              'Vincular a saída já existente no caixa (opcional)',
                          helperText:
                              'Filtrado por "${currentPartnerName.isEmpty ? "Sócio" : currentPartnerName}" e categoria "${profile.defaultProfitDistributionCategory}".',
                          border: const OutlineInputBorder(),
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Nenhum lançamento vinculado'),
                          ),
                          ...candidateTxs.map((t) {
                            final accName =
                                widget.store.accById(t.acc)?.name ?? t.acc;
                            return DropdownMenuItem<String?>(
                              value: t.id,
                              child: Text(
                                '${fmtDate(t.date)} · $accName · ${t.payee} · ${brl(t.amt.abs())}',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12),
                              ),
                            );
                          }),
                        ],
                        onChanged: (v) {
                          setLocal(() {
                            selectedLinkedTxId = v;
                            if (v != null) createCashTx = false;
                          });
                        },
                      ),
                    ],
                    if (!isEdit &&
                        effectiveLinkedTxId == null &&
                        activeAccs.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: createCashTx,
                        title: const Text(
                          'Criar lançamento de saída pendente no caixa',
                          style: TextStyle(fontSize: 13),
                        ),
                        onChanged: (v) =>
                            setLocal(() => createCashTx = v ?? false),
                      ),
                      if (createCashTx) ...[
                        const SizedBox(height: 6),
                        DropdownButtonFormField<String>(
                          initialValue: selectedAccId,
                          decoration: const InputDecoration(
                            labelText: 'Conta Bancária de Saída',
                            border: OutlineInputBorder(),
                          ),
                          items: activeAccs
                              .map((a) => DropdownMenuItem(
                                    value: a.id,
                                    child: Text(a.name),
                                  ))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setLocal(() => selectedAccId = v);
                          },
                        ),
                      ],
                    ],
                    if (errorMsg != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        errorMsg!,
                        style:
                            const TextStyle(color: Colors.red, fontSize: 12),
                      ),
                    ],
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
                onPressed: () async {
                  final partner = partnerCtrl.text.trim();
                  final payIso = _parseBrOrIsoDate(dateCtrl.text.trim());
                  final comp = compCtrl.text.trim();
                  final amtCents = _parseCentsNonNeg(amtCtrl.text);

                  if (partner.isEmpty) {
                    setLocal(
                        () => errorMsg = 'Informe o nome do sócio beneficiário.');
                    return;
                  }
                  if (payIso == null) {
                    setLocal(() => errorMsg = 'Data do pagamento inválida.');
                    return;
                  }
                  if (!RegExp(r'^\d{4}-\d{2}$').hasMatch(comp)) {
                    setLocal(() =>
                        errorMsg = 'Competência inválida (use YYYY-MM).');
                    return;
                  }
                  if (amtCents <= 0) {
                    setLocal(
                        () => errorMsg = 'Informe um valor maior que zero.');
                    return;
                  }

                  final rec = (existing ??
                          PjProfitDistributionRecord(
                            paymentDate: payIso,
                            competenceYM: comp,
                            partnerName: partner,
                            amountCents: amtCents,
                          ))
                      .copyWith(
                    paymentDate: payIso,
                    competenceYM: comp,
                    partnerName: partner,
                    amountCents: amtCents,
                    isAnticipation: isAnticipation,
                    linkedTxId: effectiveLinkedTxId,
                    clearLinkedTxId: effectiveLinkedTxId == null,
                    memo: memoCtrl.text.trim(),
                  );

                  bool updateLinkedTxAmount = false;
                  if (effectiveLinkedTxId != null) {
                    final matchedTx = widget.store.db.txs
                        .where((t) => t.id == effectiveLinkedTxId)
                        .firstOrNull;
                    if (matchedTx != null && matchedTx.amt.abs() != amtCents) {
                      final decision = await showPjProfitAmountMismatchDialog(
                        ctx,
                        partnerName: partner,
                        competenceYM: comp,
                        profitAmountCents: amtCents,
                        txAmountCents: matchedTx.amt.abs(),
                        txDateIso: matchedTx.date,
                        txPayee: matchedTx.payee,
                      );
                      if (decision == null) return;
                      updateLinkedTxAmount = decision;
                    }
                  }

                  widget.store.upsertPjProfitDistribution(
                    rec,
                    createCashTx:
                        !isEdit && effectiveLinkedTxId == null && createCashTx,
                    accountId: selectedAccId,
                    updateLinkedTxAmount: updateLinkedTxAmount,
                  );
                  if (ctx.mounted) {
                    Navigator.of(ctx).pop();
                  }
                },
                child: const Text('Salvar Distribuição'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _confirmDeleteProfitDistribution(
    BuildContext context,
    PjProfitDistributionRecord rec,
  ) async {
    final linkedTx = (rec.linkedTxId != null && rec.linkedTxId!.isNotEmpty)
        ? widget.store.db.txs
            .where((t) => t.id == rec.linkedTxId)
            .firstOrNull
        : null;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Excluir Distribuição de Lucros?'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${rec.partnerName} · ${brl(rec.amountCents)}',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Pagamento: ${fmtDate(rec.paymentDate)} · Competência: ${fmtMonth(rec.competenceYM)}',
                style: const TextStyle(fontSize: 12.5),
              ),
              if (linkedTx != null) ...[
                const SizedBox(height: 10),
                Text(
                  'Há um lançamento vinculado no caixa (${fmtDate(linkedTx.date)} · ${brl(linkedTx.amt.abs())}). Deseja excluir apenas este registro ou também o lançamento no caixa?',
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancelar'),
          ),
          if (linkedTx != null)
            OutlinedButton(
              onPressed: () {
                widget.store.deletePjProfitDistribution(
                  rec.id,
                  deleteLinkedTransaction: false,
                );
                Navigator.of(ctx).pop();
              },
              child: const Text('Excluir só o registro'),
            ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () {
              widget.store.deletePjProfitDistribution(
                rec.id,
                deleteLinkedTransaction: linkedTx != null,
              );
              Navigator.of(ctx).pop();
            },
            child: Text(
              linkedTx != null
                  ? 'Excluir Registro e Lançamento'
                  : 'Excluir Registro',
            ),
          ),
        ],
      ),
    );
  }
}
