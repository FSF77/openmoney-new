part of 'account_ledger_view.dart';

class _DayGroup {
  final String date;
  final List<Transaction> items;
  int closingReal;
  int closingPred;

  _DayGroup({
    required this.date,
    required this.items,
    required this.closingReal,
    required this.closingPred,
  });
}

class _HeaderBalancePill extends StatelessWidget {
  final String label;
  final int cents;
  final OpenMoneyColors colors;
  final String currency;
  final String? baseCurrency;
  final int? convertedBaseCents;

  const _HeaderBalancePill({
    required this.label,
    required this.cents,
    required this.colors,
    this.currency = 'BRL',
    this.baseCurrency,
    this.convertedBaseCents,
  });

  @override
  Widget build(BuildContext context) {
    final valColor = cents >= 0 ? colors.income : colors.expense;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 11, color: colors.textSecondary),
        ),
        Text(
          formatCurrency(cents, currency),
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: valColor,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        if (convertedBaseCents != null && baseCurrency != null)
          Text(
            '≈ ${formatCurrency(convertedBaseCents!, baseCurrency!)}',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
              color: colors.textMuted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
      ],
    );
  }
}
