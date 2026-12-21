import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/openmoney_models.dart';
import '../../services/pdf_report_generator.dart';
import '../../services/tax_darf_engine.dart';
import '../../store/money_store.dart';
import '../theme/liquid_glass.dart';
import '../widgets/ai_assistant_drawer.dart';

part 'tax_optimizer_tab.dart';
part 'tax_darf_tab.dart';
part 'tax_irpf_mirror_tab.dart';
part 'tax_settings_tab.dart';

class TaxIrpfView extends StatefulWidget {
  final MoneyStore store;
  const TaxIrpfView({super.key, required this.store});

  @override
  State<TaxIrpfView> createState() => _TaxIrpfViewState();
}

class _TaxIrpfViewState extends State<TaxIrpfView>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  late int _selectedYear;
  late int _selectedMonth; // 1..12
  String _mirrorSection = 'all';

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedYear = now.year;
    _selectedMonth = now.month;
    _tabCtrl = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  void _updateState(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  void _copyText(String label, String text) {
    Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('✓ $label copiado para a área de transferência.'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = OpenMoneyColors(isDark);
    final isMobile = MediaQuery.of(context).size.width < 760;

    final annualTax = widget.store.computeAnnualTax(
      _selectedYear,
      businessScope: 'ALL',
    );
    final optimization = widget.store.computeTaxOptimization(
      businessScope: 'ALL',
    );
    final irpfReport = widget.store.computeIrpfAnnualReport(
      _selectedYear,
      businessScope: 'ALL',
    );

    final availableYears = <int>{
      DateTime.now().year,
      DateTime.now().year - 1,
      DateTime.now().year - 2,
      for (final op in widget.store.db.investOps)
        if (op.date.length >= 4)
          int.tryParse(op.date.substring(0, 4)) ?? DateTime.now().year,
    }.toList()
      ..sort((a, b) => b.compareTo(a));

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
                            color: colors.income.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.account_balance_rounded,
                            color: colors.income,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Inteligência Tributária & IRPF',
                              style: TextStyle(
                                fontSize: isMobile ? 15 : 17,
                                fontWeight: FontWeight.w800,
                                color: colors.textPrimary,
                              ),
                            ),
                            Text(
                              'DARF mensal, otimização fiscal ativa e Espelho para Receita Federal',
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
                                  setState(() => _selectedYear = v);
                                }
                              },
                            ),
                          ),
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.table_chart_outlined, size: 16),
                          label: const Text('CSV'),
                          onPressed: () {
                            PdfReportGenerator.exportIrpfAnnualCsv(
                              context,
                              irpfReport,
                            );
                          },
                        ),
                        FilledButton.icon(
                          icon: const Icon(Icons.picture_as_pdf_outlined,
                              size: 16),
                          label: const Text('PDF'),
                          onPressed: () {
                            PdfReportGenerator.exportIrpfAnnualDossierPdf(
                              context,
                              widget.store,
                              irpfReport,
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: colors.warning.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                        color: colors.warning.withValues(alpha: 0.25)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline_rounded,
                          size: 15, color: colors.warning),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Conferência obrigatória: os cálculos seguem as regras da RFB com base nos seus lançamentos. Confira sempre com os informes oficiais antes de transmitir.',
                          style: TextStyle(
                            fontSize: 11,
                            color: colors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                TabBar(
                  controller: _tabCtrl,
                  isScrollable: isMobile,
                  tabAlignment: isMobile ? TabAlignment.start : TabAlignment.fill,
                  labelColor: colors.income,
                  unselectedLabelColor: colors.textSecondary,
                  indicatorColor: colors.income,
                  tabs: const [
                    Tab(text: 'Visão & Otimizador'),
                    Tab(text: 'DARF Mensal'),
                    Tab(text: 'Espelho IRPF'),
                    Tab(text: 'Configuração Fiscal'),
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
              _buildOptimizerTab(context, colors, optimization, annualTax.months),
              _buildDarfTab(context, colors, annualTax.months, annualTax.foreign),
              _buildIrpfMirrorTab(context, colors, irpfReport),
              _buildTaxSettingsTab(context, colors),
            ],
          ),
        ),
      ],
    );
  }
}
