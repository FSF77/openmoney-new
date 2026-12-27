import '../models/openmoney_models.dart';

enum CashFlowPeriodKind {
  daily('Diário'),
  monthly('Mensal'),
  quarterly('Trimestral'),
  semiannual('Semestral'),
  yearly('Anual');

  final String label;
  const CashFlowPeriodKind(this.label);
}

enum CashFlowStatusFilter {
  all('Todos os status', 'Todos os status'),
  reconciledOnly('Apenas Conciliados', 'Conciliados'),
  pendingOnly('Apenas Não Conciliados', 'Não conciliados');

  final String label;
  final String shortLabel;
  const CashFlowStatusFilter(this.label, this.shortLabel);
}

enum CashFlowKindFilter {
  all('Todos os lançamentos', 'Todos'),
  installmentOnly('Apenas parcelados', 'Parcelados'),
  recurringOnly('Apenas recorrentes', 'Recorrentes');

  final String label;
  final String shortLabel;
  const CashFlowKindFilter(this.label, this.shortLabel);

  bool matches(Transaction tx) {
    switch (this) {
      case CashFlowKindFilter.all:
        return true;
      case CashFlowKindFilter.installmentOnly:
        return (tx.pt ?? 0) > 1;
      case CashFlowKindFilter.recurringOnly:
        return tx.recId != null;
    }
  }
}

enum CashFlowDateMode {
  transactionDate('Data do Lançamento', 'Data Lançamento'),
  paymentDate('Data de Pagamento (Fatura)', 'Data Pagamento');

  final String label;
  final String shortLabel;
  const CashFlowDateMode(this.label, this.shortLabel);
}

class CashFlowColumnDef {
  final String id;
  final String title;
  final String shortTitle;
  final bool isCurrent;
  final bool Function(String date) matchesDate;

  const CashFlowColumnDef({
    required this.id,
    required this.title,
    required this.shortTitle,
    required this.isCurrent,
    required this.matchesDate,
  });
}

class CashFlowSubcategoryRow {
  final String name;
  final List<int> periodAmounts; // In cents per column
  final int total;

  const CashFlowSubcategoryRow({
    required this.name,
    required this.periodAmounts,
    required this.total,
  });
}

class CashFlowCategoryGroup {
  final String name;
  final bool hasSubcategories;
  final List<CashFlowSubcategoryRow> subcategories;
  final List<int> periodTotals;
  final int grandTotal;

  const CashFlowCategoryGroup({
    required this.name,
    required this.hasSubcategories,
    required this.subcategories,
    required this.periodTotals,
    required this.grandTotal,
  });
}

class CashFlowSection {
  final String title; // "Rendimento" ou "Despesas"
  final List<CashFlowCategoryGroup> groups;
  final List<int> periodTotals;
  final int grandTotal;

  const CashFlowSection({
    required this.title,
    required this.groups,
    required this.periodTotals,
    required this.grandTotal,
  });
}

class CashFlowMatrix {
  final CashFlowPeriodKind periodKind;
  final int year;
  final String periodSubtitle;
  final CashFlowStatusFilter statusFilter;
  final CashFlowKindFilter kindFilter;
  final CashFlowDateMode dateMode;
  final List<CashFlowColumnDef> columns;
  final CashFlowSection incomeSection;
  final CashFlowSection expenseSection;
  final List<int> netPeriodTotals;
  final int netGrandTotal;
  final List<int> priorBalancePeriodTotals;
  final int priorBalanceGrandTotal;
  final List<int> endingBalancePeriodTotals;
  final int endingBalanceGrandTotal;
  final String currency;
  final int? totalIncomeInBase;
  final int? totalExpenseInBase;
  final int? netGrandTotalInBase;

  const CashFlowMatrix({
    required this.periodKind,
    required this.year,
    required this.periodSubtitle,
    required this.statusFilter,
    this.kindFilter = CashFlowKindFilter.all,
    required this.dateMode,
    required this.columns,
    required this.incomeSection,
    required this.expenseSection,
    required this.netPeriodTotals,
    required this.netGrandTotal,
    required this.priorBalancePeriodTotals,
    required this.priorBalanceGrandTotal,
    required this.endingBalancePeriodTotals,
    required this.endingBalanceGrandTotal,
    this.currency = 'BRL',
    this.totalIncomeInBase,
    this.totalExpenseInBase,
    this.netGrandTotalInBase,
  });
}

String fmtCashFlowCents(int cents, {bool showZero = false, String currency = 'BRL'}) {
  if (cents == 0 && !showZero) return '';
  final isNeg = cents < 0;
  final absCents = cents.abs();
  final intPart = absCents ~/ 100;
  final remCents = absCents % 100;
  final meta = currencyMetaFor(currency);

  final intStr = intPart.toString();
  final buffer = StringBuffer();
  for (int i = 0; i < intStr.length; i++) {
    if (i > 0 && (intStr.length - i) % 3 == 0) {
      buffer.write('.');
    }
    buffer.write(intStr[i]);
  }
  final String formatted;
  if (meta.decimals == 0 && remCents == 0) {
    formatted = buffer.toString();
  } else {
    final decPart = remCents.toString().padLeft(2, '0');
    formatted = '${buffer.toString()},$decPart';
  }
  return isNeg ? '-$formatted' : formatted;
}

bool isTransferTransaction(Transaction tx) {
  if (tx.xfer != null) return true;
  if (tx.auto == true) return true;
  final trimmed = tx.cat.trim();
  if (trimmed.isEmpty) return false;
  if (trimmed.startsWith('xfer:')) return true;

  final norm = removeDiacritics(trimmed).toLowerCase();
  if (norm.startsWith('transferencia') ||
      norm.startsWith('transf:') ||
      norm.startsWith('transf.') ||
      norm == 'transf') {
    return true;
  }

  final parts = trimmed.split(RegExp(r'[›:/]'));
  if (parts.isNotEmpty) {
    final firstNorm = removeDiacritics(parts.first.trim()).toLowerCase();
    if (firstNorm == 'transferencia' ||
        firstNorm == 'transf' ||
        firstNorm == 'transfer') {
      return true;
    }
  }
  return false;
}

String effectiveDateForTransaction(
  Transaction tx,
  List<Account> accounts,
  CashFlowDateMode dateMode, {
  Map<String, Account>? accountById,
}) {
  if (dateMode != CashFlowDateMode.paymentDate) {
    return tx.date;
  }
  Account? acc = accountById?[tx.acc];
  if (acc == null && accountById == null) {
    for (final a in accounts) {
      if (a.id == tx.acc) {
        acc = a;
        break;
      }
    }
  }
  if (acc == null || (acc.type != kCardType && acc.card == null)) {
    return tx.date;
  }
  final cardCfg = acc.card;
  if (cardCfg != null) {
    final ik = tx.ik ?? invKeyFor(cardCfg, tx.date);
    final invInfo = acc.invoices?[ik];
    if (invInfo != null && invInfo.due.isNotEmpty) {
      return invInfo.due;
    }
    return invDates(cardCfg, ik).due;
  }
  return tx.date;
}

class CashFlowDetailItem {
  final Transaction tx;
  final String effectiveDate;
  final String top;
  final String? sub;
  final String accountName;
  const CashFlowDetailItem({
    required this.tx,
    required this.effectiveDate,
    required this.top,
    required this.sub,
    required this.accountName,
  });
}

class CashFlowEngine {
  static List<Transaction> filterTransactions(
    List<Transaction> transactions, {
    required Set<String>? activeAccountFilter,
    required CashFlowStatusFilter statusFilter,
    CashFlowKindFilter kindFilter = CashFlowKindFilter.all,
  }) {
    final isSpecificAccounts =
        activeAccountFilter != null && activeAccountFilter.isNotEmpty;
    return transactions.where((tx) {
      if (isSpecificAccounts && !activeAccountFilter.contains(tx.acc)) {
        return false;
      }
      if (!kindFilter.matches(tx)) return false;
      // Regra de transferências entre contas no Fluxo de Caixa:
      // 1. Quando estiver em "Todas as Contas", não devem aparecer e nem somar como receita ou despesa.
      // 2. Quando contas específicas estiverem selecionadas:
      //    - Se a contraparte (peer/card) também estiver entre as contas selecionadas: IGNORAR (transferência interna ao grupo).
      //    - Se a contraparte NÃO estiver entre as contas selecionadas: MOSTRAR (para conciliar o saldo do grupo).
      if (isTransferTransaction(tx)) {
        if (tx.investOpId != null) return false;
        if (!isSpecificAccounts) {
          return false;
        }
        final counterpartId = tx.peer ?? tx.card;
        if (counterpartId != null &&
            activeAccountFilter.contains(counterpartId)) {
          return false;
        }
      }
      switch (statusFilter) {
        case CashFlowStatusFilter.all:
          break;
        case CashFlowStatusFilter.reconciledOnly:
          if (!tx.rec) return false;
          break;
        case CashFlowStatusFilter.pendingOnly:
          if (tx.rec) return false;
          break;
      }
      return true;
    }).toList();
  }

  static ({String top, String? sub}) parseCategory(
      Transaction tx, List<Account> accounts) {
      final isXfer = isTransferTransaction(tx);
      final trimmed = tx.cat.trim();
      if (trimmed.isEmpty) {
        if (isXfer) {
          String? peerName;
          if (tx.peer != null) {
            for (final a in accounts) {
              if (a.id == tx.peer) {
                peerName = a.name;
                break;
              }
            }
          }
          if (peerName == null && tx.card != null) {
            for (final a in accounts) {
              if (a.id == tx.card) {
                peerName = a.name;
                break;
              }
            }
          }
          return (top: 'Transferência', sub: peerName);
        }
        return (top: 'Sem categoria', sub: null);
      }

      List<String> parts;
      if (trimmed.contains(kCategorySep)) {
        parts = trimmed.split(kCategorySep);
      } else if (trimmed.contains(' : ')) {
        parts = trimmed.split(' : ');
      } else if (trimmed.contains(':')) {
        parts = trimmed.split(':');
      } else if (trimmed.contains(' / ')) {
        parts = trimmed.split(' / ');
      } else {
        parts = [trimmed];
      }

      var top = parts[0].trim();
      String? sub = parts.length > 1 ? parts[1].trim() : null;

      final topNorm = removeDiacritics(top).toLowerCase();
      if (topNorm == 'transferencia' ||
          topNorm == 'transf' ||
          topNorm == 'transfer') {
        top = 'Transferência';
      }

      if ((sub == null || sub.isEmpty) && isXfer) {
        if (tx.peer != null) {
          for (final a in accounts) {
            if (a.id == tx.peer) {
              sub = a.name;
              break;
            }
          }
        } else if (tx.card != null) {
          for (final a in accounts) {
            if (a.id == tx.card) {
              sub = a.name;
              break;
            }
          }
        }
      }

      return (
        top: top.isEmpty ? 'Sem categoria' : top,
        sub: (sub != null && sub.isEmpty) ? null : sub,
      );
    }

  static const String directSubKey = '___DIRECT___';

  /// Lançamentos que compõem uma célula da matriz (mesmos filtros/classificação do buildMatrix).
  /// columnIndex null = todas as colunas; isIncome null = receitas e despesas;
  /// top null = todas as categorias; sub null = todas as subcategorias (directSubKey = sem subcategoria).
  static List<CashFlowDetailItem> detail({
    required List<Transaction> transactions,
    required List<Account> accounts,
    required List<CashFlowColumnDef> columns,
    int? columnIndex,
    bool? isIncome,
    String? top,
    String? sub,
    Set<String>? accountFilterIds,
    CashFlowStatusFilter statusFilter = CashFlowStatusFilter.all,
    CashFlowKindFilter kindFilter = CashFlowKindFilter.all,
    CashFlowDateMode dateMode = CashFlowDateMode.transactionDate,
    String searchQuery = '',
  }) {
    final active = (accountFilterIds != null && accountFilterIds.isNotEmpty)
        ? accountFilterIds
        : null;
    final q = searchQuery.trim().toLowerCase();
    final items = <CashFlowDetailItem>[];
    for (final tx in filterTransactions(transactions,
        activeAccountFilter: active,
        statusFilter: statusFilter,
        kindFilter: kindFilter)) {
      if (tx.amt == 0) continue;
      final effDate = effectiveDateForTransaction(tx, accounts, dateMode);
      final colIdx = columns.indexWhere((c) => c.matchesDate(effDate));
      if (colIdx < 0) continue;
      if (columnIndex != null && columnIndex != colIdx) continue;
      if (isIncome != null && isIncome != (tx.amt > 0)) continue;
      final parsed = parseCategory(tx, accounts);
      if (top != null && top != parsed.top) continue;
      if (sub != null && sub != (parsed.sub ?? directSubKey)) continue;
      if (q.isNotEmpty && !parsed.top.toLowerCase().contains(q)) {
        final label = parsed.sub ?? '${parsed.top} - Não-atribuído';
        if (!label.toLowerCase().contains(q)) continue;
      }
      String accName = 'Conta';
      for (final a in accounts) {
        if (a.id == tx.acc) {
          accName = a.name;
          break;
        }
      }
      items.add(CashFlowDetailItem(
        tx: tx,
        effectiveDate: effDate,
        top: parsed.top,
        sub: parsed.sub,
        accountName: accName,
      ));
    }
    items.sort((a, b) {
      final c = a.effectiveDate.compareTo(b.effectiveDate);
      return c != 0 ? c : a.tx.id.compareTo(b.tx.id);
    });
    return items;
  }

  static CashFlowMatrix buildMatrix({
    required List<Transaction> transactions,
    List<Account> accounts = const [],
    required CashFlowPeriodKind periodKind,
    required int year,
    int? month,
    String? accountFilterId,
    Set<String>? accountFilterIds,
    CashFlowStatusFilter statusFilter = CashFlowStatusFilter.all,
    CashFlowKindFilter kindFilter = CashFlowKindFilter.all,
    CashFlowDateMode dateMode = CashFlowDateMode.transactionDate,
    String searchQuery = '',
    String baseCurrency = 'BRL',
    Map<String, CurrencyRateInfo> rates = const {},
    Map<String, int> investmentMarketValueByAccount = const {},
    bool Function(String categoryPath)? isCategoryIncludedInCashFlow,
  }) {
    final currentISO = todayISO();
    final currentYM = currentISO.substring(0, 7);
    final currentYearInt = int.tryParse(currentISO.substring(0, 4)) ?? year;

    late final List<CashFlowColumnDef> columns;
    late final String periodSubtitle;

    final effectiveMonth = (month != null && month >= 1 && month <= 12)
        ? month
        : (int.tryParse(currentISO.substring(5, 7)) ?? 1);

    switch (periodKind) {
      case CashFlowPeriodKind.daily:
        final mStr = pad2(effectiveMonth);
        final yStr = year.toString().padLeft(4, '0');
        final daysInMonth = DateTime(year, effectiveMonth + 1, 0).day;
        periodSubtitle = '01/$mStr/$yStr até ${pad2(daysInMonth)}/$mStr/$yStr';
        columns = List.generate(daysInMonth, (idx) {
          final day = idx + 1;
          final dStr = pad2(day);
          final fullDate = '$yStr-$mStr-$dStr';
          return CashFlowColumnDef(
            id: fullDate,
            title: '$dStr/$mStr',
            shortTitle: dStr,
            isCurrent: fullDate == currentISO,
            matchesDate: (d) => d == fullDate || d.startsWith(fullDate),
          );
        });
        break;

      case CashFlowPeriodKind.monthly:
        periodSubtitle = '01/01/$year até 31/12/$year';
        const monthNames = [
          'Jan',
          'Fev',
          'Mar',
          'Abr',
          'Mai',
          'Jun',
          'Jul',
          'Ago',
          'Set',
          'Out',
          'Nov',
          'Dez'
        ];
        columns = List.generate(12, (idx) {
          final m = idx + 1;
          final ymPrefix = '${year.toString().padLeft(4, '0')}-${pad2(m)}';
          final title = '${pad2(m)}/${year.toString().padLeft(4, '0')}';
          final short = monthNames[m - 1].toUpperCase();
          return CashFlowColumnDef(
            id: ymPrefix,
            title: title,
            shortTitle: short,
            isCurrent: ymPrefix == currentYM,
            matchesDate: (d) => d.startsWith(ymPrefix),
          );
        });
        break;

      case CashFlowPeriodKind.quarterly:
        periodSubtitle = '01/01/$year até 31/12/$year';
        columns = List.generate(4, (idx) {
          final q = idx + 1;
          final startM = (q - 1) * 3 + 1;
          final ymPrefixes = List.generate(
            3,
            (i) => '${year.toString().padLeft(4, '0')}-${pad2(startM + i)}',
          );
          final isCurrentQ =
              (year == currentYearInt) && ymPrefixes.contains(currentYM);
          return CashFlowColumnDef(
            id: 'Q$q-$year',
            title: '$qº Trimestre',
            shortTitle: '$qº TRIM',
            isCurrent: isCurrentQ,
            matchesDate: (d) => ymPrefixes.any((p) => d.startsWith(p)),
          );
        });
        break;

      case CashFlowPeriodKind.semiannual:
        periodSubtitle = '01/01/$year até 31/12/$year';
        columns = List.generate(2, (idx) {
          final s = idx + 1;
          final startM = s == 1 ? 1 : 7;
          final ymPrefixes = List.generate(
            6,
            (i) => '${year.toString().padLeft(4, '0')}-${pad2(startM + i)}',
          );
          final isCurrentS =
              (year == currentYearInt) && ymPrefixes.contains(currentYM);
          return CashFlowColumnDef(
            id: 'S$s-$year',
            title: '$sº Semestre',
            shortTitle: '$sº SEM',
            isCurrent: isCurrentS,
            matchesDate: (d) => ymPrefixes.any((p) => d.startsWith(p)),
          );
        });
        break;

      case CashFlowPeriodKind.yearly:
        // Janela de no máximo 10 anos: 7 anos anteriores, atual e próximos 2 anos
        final minAllowedYear = currentYearInt - 7;
        final maxAllowedYear = currentYearInt + 2;
        final distinctYears = <int>{currentYearInt};
        if (year >= minAllowedYear && year <= maxAllowedYear) {
          distinctYears.add(year);
        }
        for (final tx in transactions) {
          final d = effectiveDateForTransaction(tx, accounts, dateMode);
          if (d.length >= 4) {
            final y = int.tryParse(d.substring(0, 4));
            if (y != null && y >= minAllowedYear && y <= maxAllowedYear) {
              distinctYears.add(y);
            }
          }
        }
        final sortedYears = distinctYears.toList()..sort();
        final minYear = sortedYears.first;
        final maxYear = sortedYears.last;
        periodSubtitle = '01/01/$minYear até 31/12/$maxYear';
        columns = sortedYears.map((y) {
          final yStr = y.toString();
          return CashFlowColumnDef(
            id: yStr,
            title: yStr,
            shortTitle: yStr,
            isCurrent: y == currentYearInt,
            matchesDate: (d) => d.startsWith(yStr),
          );
        }).toList();
        break;
    }

    final numCols = columns.length;

    final Set<String>? activeAccountFilter = () {
      if (accountFilterIds != null && accountFilterIds.isNotEmpty) {
        return accountFilterIds;
      }
      if (accountFilterId != null &&
          accountFilterId.isNotEmpty &&
          accountFilterId != 'all') {
        return {accountFilterId};
      }
      return null;
    }();
    final isSpecificAccounts =
        activeAccountFilter != null && activeAccountFilter.isNotEmpty;

    final accMap = {for (final a in accounts) a.id: a};
    String targetCurrency = baseCurrency.trim().isNotEmpty
        ? baseCurrency.trim().toUpperCase()
        : 'BRL';
    if (isSpecificAccounts) {
      final filteredCurrencies = accounts
          .where((a) => activeAccountFilter.contains(a.id))
          .map((a) => a.effectiveCurrency)
          .toSet();
      if (filteredCurrencies.length == 1) {
        targetCurrency = filteredCurrencies.first;
      }
    }

    int convertTxAmount(Transaction tx, int rawCents, {String? toCurrency}) {
      final dest = toCurrency ?? targetCurrency;
      final fromCur = accMap[tx.acc]?.effectiveCurrency ?? 'BRL';
      if (fromCur == dest) return rawCents;
      if (tx.rate != null && tx.rate! > 0) {
        final toBrl = dest == 'BRL'
            ? 1.0
            : exchangeRateBetween(
                fromCurrency: dest,
                toCurrency: 'BRL',
                rates: rates,
              );
        if (toBrl > 0) {
          return (rawCents * (tx.rate! / toBrl)).round();
        }
      }
      return convertCents(
        rawCents,
        fromCurrency: fromCur,
        toCurrency: dest,
        rates: rates,
      );
    }

    final filteredTxs = filterTransactions(
      transactions,
      activeAccountFilter: activeAccountFilter,
      statusFilter: statusFilter,
      kindFilter: kindFilter,
    );

    ({String top, String? sub}) parseCat(Transaction tx) =>
        parseCategory(tx, accounts);

    final incMap = <String, Map<String, List<int>>>{};
    final expMap = <String, Map<String, List<int>>>{};
    final baseIncMap = <String, Map<String, int>>{};
    final baseExpMap = <String, Map<String, int>>{};
    final needSeparateBase = targetCurrency != baseCurrency;
    final cashFlowCatCache = <String, bool>{};

    for (final tx in filteredTxs) {
      if (tx.amt == 0) continue;
      final isXfer = isTransferTransaction(tx);
      final effDate = effectiveDateForTransaction(tx, accounts, dateMode,
          accountById: accMap);
      int colIdx = -1;
      for (int i = 0; i < numCols; i++) {
        if (columns[i].matchesDate(effDate)) {
          colIdx = i;
          break;
        }
      }
      if (colIdx < 0) continue;

      if (isXfer || !tx.isSplit) {
        if (isCategoryIncludedInCashFlow != null &&
            !isXfer &&
            !(cashFlowCatCache[tx.cat] ??=
                isCategoryIncludedInCashFlow(tx.cat))) {
          continue;
        }
        final isIncome = tx.amt > 0;
        final rawAbs = tx.amt.abs();
        final absCents = convertTxAmount(tx, rawAbs);
        final parsed = parseCat(tx);
        final subKey = parsed.sub ?? '___DIRECT___';

        final targetMap = isIncome ? incMap : expMap;
        final topEntry = targetMap.putIfAbsent(parsed.top, () => {});
        final subEntry =
            topEntry.putIfAbsent(subKey, () => List<int>.filled(numCols, 0));
        subEntry[colIdx] += absCents;

        if (needSeparateBase) {
          final baseAbs = convertTxAmount(tx, rawAbs, toCurrency: baseCurrency);
          final targetBaseMap = isIncome ? baseIncMap : baseExpMap;
          final topBase = targetBaseMap.putIfAbsent(parsed.top, () => {});
          topBase[subKey] = (topBase[subKey] ?? 0) + baseAbs;
        }
      } else {
        for (final s in tx.splits!) {
          if (s.amt == 0) continue;
          if (isCategoryIncludedInCashFlow != null &&
              !(cashFlowCatCache[s.cat] ??=
                  isCategoryIncludedInCashFlow(s.cat))) {
            continue;
          }
          final isIncome = s.amt > 0;
          final rawAbs = s.amt.abs();
          final absCents = convertTxAmount(tx, rawAbs);
          final trimmed = s.cat.trim();
          final String top;
          final String? sub;
          if (trimmed.isEmpty) {
            top = 'Sem categoria';
            sub = null;
          } else {
            final idx = trimmed.indexOf(kCategorySep);
            if (idx == -1) {
              top = trimmed;
              sub = null;
            } else {
              top = trimmed.substring(0, idx).trim();
              final sPart = trimmed.substring(idx + kCategorySep.length).trim();
              sub = sPart.isEmpty ? null : sPart;
            }
          }
          final subKey = sub ?? '___DIRECT___';

          final targetMap = isIncome ? incMap : expMap;
          final topEntry = targetMap.putIfAbsent(top, () => {});
          final subEntry =
              topEntry.putIfAbsent(subKey, () => List<int>.filled(numCols, 0));
          subEntry[colIdx] += absCents;

          if (needSeparateBase) {
            final baseAbs =
                convertTxAmount(tx, rawAbs, toCurrency: baseCurrency);
            final targetBaseMap = isIncome ? baseIncMap : baseExpMap;
            final topBase = targetBaseMap.putIfAbsent(top, () => {});
            topBase[subKey] = (topBase[subKey] ?? 0) + baseAbs;
          }
        }
      }
    }

    CashFlowSection buildSection(
      String title,
      Map<String, Map<String, List<int>>> dataMap,
    ) {
      final groups = <CashFlowCategoryGroup>[];
      final sectionPeriodTotals = List<int>.filled(numCols, 0);
      int sectionGrandTotal = 0;

      final q = searchQuery.trim().toLowerCase();
      final sortedTops = dataMap.keys.toList()..sort(cmpPt);

      for (final top in sortedTops) {
        final subMap = dataMap[top]!;
        final realSubKeys =
            subMap.keys.where((k) => k != '___DIRECT___').toList();
        final hasNamedSubs = realSubKeys.isNotEmpty;

        var subRows = <CashFlowSubcategoryRow>[];
        final topPeriodTotals = List<int>.filled(numCols, 0);
        int topGrandTotal = 0;

        if (hasNamedSubs) {
          final directAmounts = subMap['___DIRECT___'];
          if (directAmounts != null) {
            final directSum = directAmounts.fold<int>(0, (a, b) => a + b);
            if (directSum > 0) {
              subRows.add(
                CashFlowSubcategoryRow(
                  name: '$top - Não-atribuído',
                  periodAmounts: directAmounts,
                  total: directSum,
                ),
              );
            }
          }

          realSubKeys.sort(cmpPt);
          for (final subName in realSubKeys) {
            final amounts = subMap[subName] ?? List<int>.filled(numCols, 0);
            final subSum = amounts.fold<int>(0, (a, b) => a + b);
            subRows.add(
              CashFlowSubcategoryRow(
                name: subName,
                periodAmounts: amounts,
                total: subSum,
              ),
            );
          }

          for (int i = 0; i < numCols; i++) {
            int sumForCol = 0;
            for (final r in subRows) {
              sumForCol += r.periodAmounts[i];
            }
            topPeriodTotals[i] = sumForCol;
          }
          topGrandTotal = topPeriodTotals.fold<int>(0, (a, b) => a + b);

          if (q.isNotEmpty) {
            final matchTop = top.toLowerCase().contains(q);
            final filteredSubs = subRows
                .where((r) => r.name.toLowerCase().contains(q))
                .toList();
            if (!matchTop && filteredSubs.isEmpty) {
              continue;
            }
            if (!matchTop) {
              subRows = filteredSubs;
              for (int i = 0; i < numCols; i++) {
                topPeriodTotals[i] =
                    subRows.fold<int>(0, (a, r) => a + r.periodAmounts[i]);
              }
              topGrandTotal = topPeriodTotals.fold<int>(0, (a, b) => a + b);
            }
          }

          if (topGrandTotal > 0) {
            groups.add(
              CashFlowCategoryGroup(
                name: top,
                hasSubcategories: true,
                subcategories: subRows,
                periodTotals: topPeriodTotals,
                grandTotal: topGrandTotal,
              ),
            );
            for (int i = 0; i < numCols; i++) {
              sectionPeriodTotals[i] += topPeriodTotals[i];
            }
            sectionGrandTotal += topGrandTotal;
          }
        } else {
          final amounts =
              subMap['___DIRECT___'] ?? List<int>.filled(numCols, 0);
          final catSum = amounts.fold<int>(0, (a, b) => a + b);
          if (q.isNotEmpty && !top.toLowerCase().contains(q)) {
            continue;
          }
          if (catSum > 0) {
            groups.add(
              CashFlowCategoryGroup(
                name: top,
                hasSubcategories: false,
                subcategories: const [],
                periodTotals: amounts,
                grandTotal: catSum,
              ),
            );
            for (int i = 0; i < numCols; i++) {
              sectionPeriodTotals[i] += amounts[i];
            }
            sectionGrandTotal += catSum;
          }
        }
      }

      return CashFlowSection(
        title: title,
        groups: groups,
        periodTotals: sectionPeriodTotals,
        grandTotal: sectionGrandTotal,
      );
    }

    final incomeSection = buildSection('Rendimento', incMap);
    final expenseSection = buildSection('Despesas', expMap);

    final netTotals = List<int>.generate(
      numCols,
      (i) => incomeSection.periodTotals[i] - expenseSection.periodTotals[i],
    );
    final netGrand = incomeSection.grandTotal - expenseSection.grandTotal;

    final colStartDates = List<String>.generate(numCols, (i) {
      switch (periodKind) {
        case CashFlowPeriodKind.daily:
          return columns[i].id;
        case CashFlowPeriodKind.monthly:
          return '${year.toString().padLeft(4, '0')}-${pad2(i + 1)}-01';
        case CashFlowPeriodKind.quarterly:
          final qMonth = i * 3 + 1;
          return '${year.toString().padLeft(4, '0')}-${pad2(qMonth)}-01';
        case CashFlowPeriodKind.semiannual:
          final sMonth = (i == 0 ? 1 : 7);
          return '${year.toString().padLeft(4, '0')}-${pad2(sMonth)}-01';
        case CashFlowPeriodKind.yearly:
          return '${columns[i].id}-01-01';
      }
    });

    final colEndDates = List<String>.generate(numCols, (i) {
      final yStr = year.toString().padLeft(4, '0');
      switch (periodKind) {
        case CashFlowPeriodKind.daily:
          return columns[i].id;
        case CashFlowPeriodKind.monthly:
          return '$yStr-${pad2(i + 1)}-31';
        case CashFlowPeriodKind.quarterly:
          return '$yStr-${pad2(i * 3 + 3)}-31';
        case CashFlowPeriodKind.semiannual:
          return '$yStr-${pad2(i == 0 ? 6 : 12)}-31';
        case CashFlowPeriodKind.yearly:
          return '${columns[i].id}-12-31';
      }
    });

    bool isNonWealthInvestTx(Transaction tx) {
      if (tx.investOpId != null && isTransferTransaction(tx)) return true;
      final acc = accMap[tx.acc];
      if (acc != null &&
          acc.type == 'Investimento' &&
          isCategoryIncludedInCashFlow != null &&
          !isTransferTransaction(tx) &&
          !(cashFlowCatCache[tx.cat] ??=
              isCategoryIncludedInCashFlow(tx.cat))) {
        return true;
      }
      return false;
    }

    final includedAccounts = <Account>[
      for (final a in accounts)
        if (!isSpecificAccounts || activeAccountFilter.contains(a.id)) a,
    ];
    final nonWealthByAcc = <String, int>{};
    final beforeFirstColByAcc = <String, int>{};
    final colDeltasByAcc = <String, List<int>>{
      for (final a in includedAccounts) a.id: List<int>.filled(numCols, 0),
    };
    int beforeFirstColFallback = 0;
    final colDeltasFallback = List<int>.filled(numCols, 0);

    final firstColStart = colStartDates.isNotEmpty ? colStartDates.first : '';
    final validAccountIds = accounts.map((a) => a.id).toSet();

    for (final tx in transactions) {
      if (isSpecificAccounts && !activeAccountFilter.contains(tx.acc)) continue;
      if (accounts.isNotEmpty && !validAccountIds.contains(tx.acc)) continue;
      if (!kindFilter.matches(tx)) continue;

      switch (statusFilter) {
        case CashFlowStatusFilter.all:
          break;
        case CashFlowStatusFilter.reconciledOnly:
          if (!tx.rec) continue;
          break;
        case CashFlowStatusFilter.pendingOnly:
          if (tx.rec) continue;
          break;
      }

      if (isNonWealthInvestTx(tx)) {
        nonWealthByAcc[tx.acc] = (nonWealthByAcc[tx.acc] ?? 0) + tx.amt;
        continue;
      }

      final effDate = effectiveDateForTransaction(tx, accounts, dateMode,
          accountById: accMap);
      if (effDate.compareTo(firstColStart) < 0) {
        if (accounts.isEmpty) {
          beforeFirstColFallback += tx.amt;
        } else {
          beforeFirstColByAcc[tx.acc] =
              (beforeFirstColByAcc[tx.acc] ?? 0) + tx.amt;
        }
      } else {
        for (int c = 0; c < numCols; c++) {
          if (effDate.compareTo(colStartDates[c]) >= 0 &&
              effDate.compareTo(colEndDates[c]) <= 0) {
            if (accounts.isEmpty) {
              colDeltasFallback[c] += tx.amt;
            } else {
              colDeltasByAcc[tx.acc]![c] += tx.amt;
            }
            break;
          }
        }
      }
    }

    final priorBalances = List<int>.filled(numCols, 0);
    final endingBalances = List<int>.filled(numCols, 0);

    if (accounts.isEmpty) {
      int running = beforeFirstColFallback;
      for (int i = 0; i < numCols; i++) {
        priorBalances[i] = running;
        running += colDeltasFallback[i];
        endingBalances[i] = running;
      }
    } else {
      final includeBaseOpening = statusFilter != CashFlowStatusFilter.pendingOnly &&
          kindFilter == CashFlowKindFilter.all;
      final runningNative = <String, int>{};
      for (final a in includedAccounts) {
        final op = !includeBaseOpening
            ? 0
            : ((a.type == kCardType ? 0 : a.opening) +
                (investmentMarketValueByAccount[a.id] ?? 0) +
                (nonWealthByAcc[a.id] ?? 0));
        runningNative[a.id] = op + (beforeFirstColByAcc[a.id] ?? 0);
      }

      int sumConvertedRunning() {
        int sum = 0;
        for (final a in includedAccounts) {
          sum += convertCents(
            runningNative[a.id] ?? 0,
            fromCurrency: a.effectiveCurrency,
            toCurrency: targetCurrency,
            rates: rates,
          );
        }
        return sum;
      }

      for (int i = 0; i < numCols; i++) {
        priorBalances[i] = sumConvertedRunning();
        for (final a in includedAccounts) {
          runningNative[a.id] =
              (runningNative[a.id] ?? 0) + colDeltasByAcc[a.id]![i];
        }
        endingBalances[i] = sumConvertedRunning();
      }
    }

    final priorGrandTotal = priorBalances.isNotEmpty ? priorBalances.first : 0;
    final endingGrandTotal =
        endingBalances.isNotEmpty ? endingBalances.last : priorGrandTotal;

    int sumInBaseForSection(
      Map<String, Map<String, int>> baseMap,
      CashFlowSection built,
    ) {
      int total = 0;
      for (final g in built.groups) {
        final subMap = baseMap[g.name];
        if (subMap == null) continue;
        if (!g.hasSubcategories) {
          total += subMap['___DIRECT___'] ?? 0;
        } else {
          for (final sr in g.subcategories) {
            final key = sr.name == '${g.name} - Não-atribuído'
                ? '___DIRECT___'
                : sr.name;
            total += subMap[key] ?? 0;
          }
        }
      }
      return total;
    }

    final incBaseGrand = needSeparateBase
        ? sumInBaseForSection(baseIncMap, incomeSection)
        : incomeSection.grandTotal;
    final expBaseGrand = needSeparateBase
        ? sumInBaseForSection(baseExpMap, expenseSection)
        : expenseSection.grandTotal;

    return CashFlowMatrix(
      periodKind: periodKind,
      year: year,
      periodSubtitle: periodSubtitle,
      statusFilter: statusFilter,
      kindFilter: kindFilter,
      dateMode: dateMode,
      columns: columns,
      incomeSection: incomeSection,
      expenseSection: expenseSection,
      netPeriodTotals: netTotals,
      netGrandTotal: netGrand,
      priorBalancePeriodTotals: priorBalances,
      priorBalanceGrandTotal: priorGrandTotal,
      endingBalancePeriodTotals: endingBalances,
      endingBalanceGrandTotal: endingGrandTotal,
      currency: targetCurrency,
      totalIncomeInBase: incBaseGrand,
      totalExpenseInBase: expBaseGrand,
      netGrandTotalInBase: incBaseGrand - expBaseGrand,
    );
  }

  static String generateCSV(CashFlowMatrix matrix) {
    final lines = <String>[];
    lines.add('Fluxo de caixa ${matrix.periodKind.label.toLowerCase()}');
    lines.add('');
    lines.add(matrix.periodSubtitle);
    lines.add(
      'Filtros: Status: ${matrix.statusFilter.label};Tipo: ${matrix.kindFilter.label};Regime: ${matrix.dateMode.label};Moeda: ${matrix.currency}',
    );
    lines.add('');
    lines.add('');

    final headerCells = <String>[
      'Subcategoria',
      ...matrix.columns.map((c) => c.title),
      'Total (${matrix.currency})',
    ];
    lines.add(headerCells.join(';'));
    lines.add('');

    String escape(String str) {
      if (str.contains(';') || str.contains('"') || str.contains('\n')) {
        return '"${str.replaceAll('"', '""')}"';
      }
      return str;
    }

    String fmtAmt(int amt, {bool showZero = false}) =>
        fmtCashFlowCents(amt, showZero: showZero, currency: matrix.currency);

    void writeSection(CashFlowSection sec) {
      lines.add(escape(sec.title));
      for (final group in sec.groups) {
        if (group.hasSubcategories) {
          lines.add(escape(group.name));
          for (final sub in group.subcategories) {
            final rowCells = <String>[
              escape(sub.name),
              ...sub.periodAmounts.map((amt) => fmtAmt(amt)),
              fmtAmt(sub.total, showZero: true),
            ];
            lines.add(rowCells.join(';'));
          }
          final totalRowCells = <String>[
            escape('Total ${group.name}'),
            ...group.periodTotals.map((amt) => fmtAmt(amt)),
            fmtAmt(group.grandTotal, showZero: true),
          ];
          lines.add(totalRowCells.join(';'));
        } else {
          final rowCells = <String>[
            escape(group.name),
            ...group.periodTotals.map((amt) => fmtAmt(amt)),
            fmtAmt(group.grandTotal, showZero: true),
          ];
          lines.add(rowCells.join(';'));
        }
      }

      final secTotalCells = <String>[
        escape('Total ${sec.title}'),
        ...sec.periodTotals.map((amt) => fmtAmt(amt)),
        fmtAmt(sec.grandTotal, showZero: true),
      ];
      lines.add(secTotalCells.join(';'));
      lines.add('');
    }

    writeSection(matrix.incomeSection);
    writeSection(matrix.expenseSection);

    lines.add([
      escape('Rendimento menos Despesas'),
      ...matrix.netPeriodTotals
          .map((amt) => fmtAmt(amt, showZero: true)),
      fmtAmt(matrix.netGrandTotal, showZero: true),
    ].join(';'));

    lines.add([
      escape('Saldo Anterior Acumulado'),
      ...matrix.priorBalancePeriodTotals
          .map((amt) => fmtAmt(amt, showZero: true)),
      fmtAmt(matrix.priorBalanceGrandTotal, showZero: true),
    ].join(';'));

    lines.add([
      escape('Saldo Final Acumulado'),
      ...matrix.endingBalancePeriodTotals
          .map((amt) => fmtAmt(amt, showZero: true)),
      fmtAmt(matrix.endingBalanceGrandTotal, showZero: true),
    ].join(';'));

    return '\uFEFF${lines.join('\r\n')}';
  }
}
