import 'package:flutter/material.dart';
import '../../models/openmoney_models.dart';
import '../../store/money_store.dart';
import '../theme/liquid_glass.dart';

/// Alterna a conciliação de um lançamento.
/// Ao marcar como conciliado um lançamento pendente (não-automático) com data
/// diferente de hoje, pergunta se deseja manter a data original ou alterar para hoje.
/// Se for cartão de crédito e mudar para hoje resultar em outra fatura, pergunta
/// também se deseja manter a fatura original ou mudar para a nova fatura.
Future<void> handleToggleReconciled(
  BuildContext context,
  MoneyStore store,
  Transaction tx,
) async {
  final today = todayISO();
  if (tx.rec || tx.auto == true || tx.date == today) {
    store.toggleReconciled(tx.id);
    return;
  }

  final isDark = Theme.of(context).brightness == Brightness.dark;
  final colors = OpenMoneyColors(isDark);
  final acc = store.accById(tx.acc);
  final cur = acc?.effectiveCurrency ?? store.baseCurrency;
  final isPast = tx.date.compareTo(today) < 0;

  final choice = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: colors.bgSecondary,
      title: Text(
        'Conciliar Lançamento',
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w800,
          color: colors.textPrimary,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${tx.payee} • ${formatCurrency(tx.amt, cur)}',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Este lançamento está na data ${fmtDate(tx.date)} (${isPast ? "anterior" : "posterior"} a hoje, ${fmtDate(today)}). Em qual data deseja conciliar?',
            style: TextStyle(
              fontSize: 13,
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(null),
          child: const Text('Cancelar'),
        ),
        OutlinedButton(
          onPressed: () => Navigator.of(ctx).pop('original'),
          child: Text('Manter ${fmtDate(tx.date)}'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop('today'),
          child: Text('Usar Hoje (${fmtDate(today)})'),
        ),
      ],
    ),
  );

  if (choice == null || !context.mounted) return;

  if (choice == 'original') {
    store.reconcileTransactionWithDate(tx.id);
    return;
  }

  if (acc != null && acc.type == kCardType && acc.card != null) {
    final originalIk = (tx.ik != null && tx.ik!.isNotEmpty)
        ? tx.ik!
        : invKeyFor(acc.card!, tx.date);
    final todayIk = invKeyFor(acc.card!, today);
    if (todayIk != originalIk) {
      final chosenIk = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: colors.bgSecondary,
          title: Text(
            'Fatura do Cartão',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: colors.textPrimary,
            ),
          ),
          content: Text(
            'Ao alterar a data para hoje (${fmtDate(today)}), deseja manter este lançamento na fatura ${fmtMonth(originalIk)} ou mudar para a fatura ${fmtMonth(todayIk)}?',
            style: TextStyle(
              fontSize: 13,
              color: colors.textSecondary,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(null),
              child: const Text('Cancelar'),
            ),
            OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop(originalIk),
              child: Text('Manter ${fmtMonth(originalIk)}'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(todayIk),
              child: Text('Mudar para ${fmtMonth(todayIk)}'),
            ),
          ],
        ),
      );
      if (chosenIk == null) return;
      store.reconcileTransactionWithDate(
        tx.id,
        newDate: today,
        newIk: chosenIk,
      );
      return;
    }
  }

  store.reconcileTransactionWithDate(tx.id, newDate: today);
}
