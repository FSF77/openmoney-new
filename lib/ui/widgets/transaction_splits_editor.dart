import 'package:flutter/material.dart';
import '../../models/openmoney_models.dart';
import '../../services/math_expression_evaluator.dart';
import '../../store/money_store.dart';
import '../theme/liquid_glass.dart';
import 'category_select_form_field.dart';

class _SplitRowState {
  String cat;
  bool isExpense;
  final TextEditingController amtCtrl;
  final TextEditingController memoCtrl;

  _SplitRowState({
    required this.cat,
    required this.isExpense,
    required String amtText,
    required String memoText,
  })  : amtCtrl = TextEditingController(text: amtText),
        memoCtrl = TextEditingController(text: memoText);

  void dispose() {
    amtCtrl.dispose();
    memoCtrl.dispose();
  }
}

/// Editor interativo de rateio em múltiplas categorias (Split Transactions).
class TransactionSplitsEditor extends StatefulWidget {
  final MoneyStore store;
  final int totalSignedCents;
  final bool defaultIsExpense;
  final String currencyCode;
  final List<TransactionSplit> initialSplits;
  final ValueChanged<List<TransactionSplit>> onChanged;
  final ValueChanged<int>? onAutoFillTotal;

  const TransactionSplitsEditor({
    super.key,
    required this.store,
    required this.totalSignedCents,
    required this.defaultIsExpense,
    required this.currencyCode,
    required this.initialSplits,
    required this.onChanged,
    this.onAutoFillTotal,
  });

  @override
  State<TransactionSplitsEditor> createState() =>
      _TransactionSplitsEditorState();
}

class _TransactionSplitsEditorState extends State<TransactionSplitsEditor> {
  final List<_SplitRowState> _rows = [];

  @override
  void initState() {
    super.initState();
    if (widget.initialSplits.isNotEmpty) {
      for (final s in widget.initialSplits) {
        final isExp = s.amt == 0 ? widget.defaultIsExpense : s.amt < 0;
        _rows.add(_SplitRowState(
          cat: s.cat,
          isExpense: isExp,
          amtText: s.amt != 0 ? formatInputCents(s.amt.abs()) : '',
          memoText: s.memo ?? '',
        ));
      }
    } else {
      final defCat = _defaultCategoryFor(widget.defaultIsExpense);
      _rows.add(_SplitRowState(
        cat: defCat,
        isExpense: widget.defaultIsExpense,
        amtText: '',
        memoText: '',
      ));
      _rows.add(_SplitRowState(
        cat: defCat,
        isExpense: widget.defaultIsExpense,
        amtText: '',
        memoText: '',
      ));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _emit());
  }

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  String _defaultCategoryFor(bool isExpense) {
    final list =
        widget.store.allCategoryPaths(isExpense ? 'Despesa' : 'Receita');
    return list.isNotEmpty ? list.first : (isExpense ? 'Outros' : 'Outras Rendas');
  }

  int _parseRowAbsCents(_SplitRowState r) {
    final raw = r.amtCtrl.text.trim();
    if (raw.isEmpty) return 0;
    final eval = MathExpressionEvaluator.evaluate(raw);
    if (eval != null) {
      return (eval * 100).round().abs();
    }
    return (parseCents(raw) ?? 0).abs();
  }

  List<TransactionSplit> _buildSplits() {
    return [
      for (final r in _rows)
        TransactionSplit(
          cat: r.cat.trim(),
          amt: (r.isExpense ? -1 : 1) * _parseRowAbsCents(r),
          memo: r.memoCtrl.text.trim(),
        ),
    ];
  }

  void _emit() {
    widget.onChanged(_buildSplits());
  }

  void _addRow({int? prefillSignedCents}) {
    final isExp = prefillSignedCents != null
        ? prefillSignedCents < 0
        : widget.defaultIsExpense;
    setState(() {
      _rows.add(_SplitRowState(
        cat: _defaultCategoryFor(isExp),
        isExpense: isExp,
        amtText: prefillSignedCents != null && prefillSignedCents != 0
            ? formatInputCents(prefillSignedCents.abs())
            : '',
        memoText: '',
      ));
    });
    _emit();
  }

  void _removeRow(int index) {
    if (_rows.length <= 2) return;
    setState(() {
      final removed = _rows.removeAt(index);
      removed.dispose();
    });
    _emit();
  }

  void _fillRemaining() {
    final splits = _buildSplits();
    final allocated = splits.fold<int>(0, (acc, s) => acc + s.amt);
    final diff = widget.totalSignedCents - allocated;
    if (diff == 0) return;

    // Se houver uma linha com valor zero, preenche ela; senão adiciona nova linha
    final emptyIdx = _rows.indexWhere((r) => _parseRowAbsCents(r) == 0);
    if (emptyIdx != -1) {
      setState(() {
        _rows[emptyIdx].isExpense = diff < 0;
        _rows[emptyIdx].amtCtrl.text = formatInputCents(diff.abs());
      });
      _emit();
    } else {
      _addRow(prefillSignedCents: diff);
    }
  }

  void _splitEqually() {
    if (widget.totalSignedCents == 0 || _rows.isEmpty) return;
    final parts = splitAmt(widget.totalSignedCents, _rows.length);
    setState(() {
      for (int i = 0; i < _rows.length; i++) {
        _rows[i].isExpense = parts[i] < 0;
        _rows[i].amtCtrl.text = formatInputCents(parts[i].abs());
      }
    });
    _emit();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = OpenMoneyColors(isDark);

    final splits = _buildSplits();
    final allocated = splits.fold<int>(0, (acc, s) => acc + s.amt);
    final total = widget.totalSignedCents;
    final remaining = total - allocated;
    final isBalanced = total != 0 && remaining == 0;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceCard.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isBalanced
              ? colors.income.withValues(alpha: 0.45)
              : colors.borderGlass,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.call_split_rounded,
                  size: 16, color: colors.accent),
              const SizedBox(width: 6),
              Text(
                'Rateio por Categorias (${_rows.length})',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: colors.textPrimary,
                ),
              ),
              const Spacer(),
              if (total != 0)
                TextButton.icon(
                  onPressed: _splitEqually,
                  icon: const Icon(Icons.balance_rounded, size: 14),
                  label: const Text('Dividir igual',
                      style: TextStyle(fontSize: 11.5)),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  ),
                ),
              TextButton.icon(
                onPressed: () => _addRow(),
                icon: const Icon(Icons.add_rounded, size: 15),
                label:
                    const Text('Fatia', style: TextStyle(fontSize: 11.5)),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final isCompact = constraints.maxWidth < 460;
              return Column(
                children: [
                  for (int i = 0; i < _rows.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    _buildRow(i, _rows[i], isCompact, colors),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: isBalanced
                  ? colors.income.withValues(alpha: 0.1)
                  : colors.expense.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isBalanced
                    ? colors.income.withValues(alpha: 0.35)
                    : colors.expense.withValues(alpha: 0.3),
              ),
            ),
            child: Wrap(
              spacing: 12,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Rateado: ${formatCurrency(allocated, widget.currencyCode)}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
                if (total != 0)
                  Text(
                    isBalanced
                        ? '✓ Rateio fechado'
                        : 'Restante: ${formatCurrency(remaining, widget.currencyCode)}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: isBalanced ? colors.income : colors.expense,
                    ),
                  ),
                if (total != 0 && remaining != 0)
                  TextButton(
                    onPressed: _fillRemaining,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                    ),
                    child: const Text('Preencher restante',
                        style: TextStyle(fontSize: 11.5)),
                  ),
                if (allocated != 0 &&
                    remaining != 0 &&
                    widget.onAutoFillTotal != null)
                  TextButton(
                    onPressed: () => widget.onAutoFillTotal!(allocated),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                    ),
                    child: const Text('Usar soma como total',
                        style: TextStyle(fontSize: 11.5)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRow(
    int idx,
    _SplitRowState row,
    bool isCompact,
    OpenMoneyColors colors,
  ) {
    final catField = CategorySelectFormField(
      store: widget.store,
      categoryType: row.isExpense ? 'Despesa' : 'Receita',
      currentSelection: row.cat,
      allowTransfers: false,
      labelText: 'Categoria ${idx + 1}',
      onChanged: (v) {
        setState(() => row.cat = v);
        _emit();
      },
    );

    final signToggle = Tooltip(
      message: row.isExpense
          ? 'Despesa (-) — clique para alternar para Receita (+)'
          : 'Receita (+) — clique para alternar para Despesa (-)',
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () {
          setState(() {
            row.isExpense = !row.isExpense;
            final opts = widget.store
                .allCategoryPaths(row.isExpense ? 'Despesa' : 'Receita');
            if (opts.isNotEmpty && !opts.contains(row.cat)) {
              row.cat = opts.first;
            }
          });
          _emit();
        },
        child: Container(
          width: 28,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: (row.isExpense ? colors.expense : colors.income)
                .withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: (row.isExpense ? colors.expense : colors.income)
                  .withValues(alpha: 0.4),
            ),
          ),
          child: Text(
            row.isExpense ? '−' : '+',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: row.isExpense ? colors.expense : colors.income,
            ),
          ),
        ),
      ),
    );

    final amtField = TextField(
      controller: row.amtCtrl,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      style: const TextStyle(fontSize: 12.5),
      onChanged: (_) {
        setState(() {});
        _emit();
      },
      decoration: InputDecoration(
        labelText: 'Valor',
        labelStyle: const TextStyle(fontSize: 12),
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        border: const OutlineInputBorder(),
      ),
    );

    final memoField = TextField(
      controller: row.memoCtrl,
      style: const TextStyle(fontSize: 12.5),
      onChanged: (_) => _emit(),
      decoration: InputDecoration(
        labelText: 'Nota da fatia (opcional)',
        labelStyle: const TextStyle(fontSize: 12),
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        border: const OutlineInputBorder(),
      ),
    );

    final deleteBtn = _rows.length > 2
        ? IconButton(
            icon: Icon(Icons.close_rounded, size: 17, color: colors.textMuted),
            tooltip: 'Remover fatia',
            visualDensity: VisualDensity.compact,
            onPressed: () => _removeRow(idx),
          )
        : const SizedBox(width: 32);

    if (isCompact) {
      return Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: colors.surfaceCard,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: colors.borderGlass),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(child: catField),
                const SizedBox(width: 4),
                deleteBtn,
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                signToggle,
                const SizedBox(width: 6),
                Expanded(flex: 2, child: amtField),
                const SizedBox(width: 6),
                Expanded(flex: 3, child: memoField),
              ],
            ),
          ],
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(flex: 4, child: catField),
        const SizedBox(width: 6),
        signToggle,
        const SizedBox(width: 6),
        Expanded(flex: 2, child: amtField),
        const SizedBox(width: 6),
        Expanded(flex: 3, child: memoField),
        deleteBtn,
      ],
    );
  }
}

/// Pill/badge compacto para exibir lançamentos rateados em múltiplas categorias com tooltip detalhado.
class SplitCategoryBadge extends StatelessWidget {
  final Transaction tx;
  final String currencyCode;
  final double fontSize;
  final EdgeInsetsGeometry padding;

  const SplitCategoryBadge({
    super.key,
    required this.tx,
    required this.currencyCode,
    this.fontSize = 11.5,
    this.padding = const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = OpenMoneyColors(isDark);
    final splits = tx.splits ?? const <TransactionSplit>[];
    final tooltipText = splits
        .map((s) {
          final memoSuffix = (s.memo != null && s.memo!.isNotEmpty)
              ? ' (${s.memo})'
              : '';
          return '• ${s.cat}: ${formatCurrency(s.amt, currencyCode)}$memoSuffix';
        })
        .join('\n');

    return Tooltip(
      message: tooltipText.isEmpty ? kSplitCategoryLabel : tooltipText,
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: colors.accent.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: colors.accent.withValues(alpha: 0.3),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.call_split_rounded, size: fontSize + 1.5, color: colors.accent),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                tx.displayCategorySummary,
                style: TextStyle(
                  fontSize: fontSize,
                  fontWeight: FontWeight.w600,
                  color: colors.accent,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
