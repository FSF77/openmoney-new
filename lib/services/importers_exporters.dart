import 'dart:convert';
import 'dart:typed_data';
import '../models/openmoney_models.dart';
import 'category_icon_registry.dart';

class ImportSummary {
  final String title;
  final int importedCount;
  final int skippedCount;
  final int newCategoriesCount;
  final int newAccountsCount;
  final String details;
  final String? customMessage;

  const ImportSummary({
    this.title = 'Importação Concluída',
    this.importedCount = 0,
    this.skippedCount = 0,
    this.newCategoriesCount = 0,
    this.newAccountsCount = 0,
    this.details = '',
    this.customMessage,
  });

  String get formattedMessage {
    if (customMessage != null && customMessage!.isNotEmpty) {
      return customMessage!;
    }
    final lines = <String>[];
    if (title.contains('Categoria')) {
      lines.add('✓ $importedCount categoria(s) importada(s) com sucesso.');
      if (skippedCount > 0) {
        lines.add('• $skippedCount categoria(s) já existiam e foram mantidas.');
      }
    } else {
      lines.add('✓ $importedCount lançamento(s) importado(s) com sucesso.');
      if (skippedCount > 0) {
        lines.add('• $skippedCount lançamento(s) duplicado(s) foram ignorados.');
      }
      if (newCategoriesCount > 0) {
        lines.add('• $newCategoriesCount nova(s) categoria(s) cadastrada(s).');
      }
      if (newAccountsCount > 0) {
        lines.add('• $newAccountsCount nova(s) conta(s) criada(s).');
      }
    }
    if (details.isNotEmpty) {
      lines.add('\n$details');
    }
    return lines.join('\n');
  }
}

/// Decodifica bytes com suporte a UTF-8 e fallback para Windows CP1252 / Latin-1 (Microsoft Money 99).
String readTextBytesWithEncoding(Uint8List bytes) {
  try {
    return utf8.decode(bytes);
  } catch (_) {
    // Fallback para Windows-1252 / Latin-1 preservando acentuação brasileira
    final codes = List<int>.generate(bytes.length, (i) {
      final b = bytes[i];
      return _cp1252Map[b] ?? b;
    });
    return String.fromCharCodes(codes);
  }
}

const Map<int, int> _cp1252Map = {
  0x80: 0x20AC,
  0x82: 0x201A,
  0x83: 0x0192,
  0x84: 0x201E,
  0x85: 0x2026,
  0x86: 0x2020,
  0x87: 0x2021,
  0x88: 0x02C6,
  0x89: 0x2030,
  0x8A: 0x0160,
  0x8B: 0x2039,
  0x8C: 0x0152,
  0x8E: 0x017D,
  0x91: 0x2018,
  0x92: 0x2019,
  0x93: 0x201C,
  0x94: 0x201D,
  0x95: 0x2022,
  0x96: 0x2013,
  0x97: 0x2014,
  0x98: 0x02DC,
  0x99: 0x2122,
  0x9A: 0x0161,
  0x9B: 0x203A,
  0x9C: 0x0153,
  0x9E: 0x017E,
  0x9F: 0x0178,
};

String? parseDateString(String raw) {
  final clean = raw.trim();
  if (clean.isEmpty) return null;

  if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(clean)) {
    return clean;
  }

  final parts = clean
      .split(RegExp(r"[\/\-'`. ]+"))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  if (parts.length != 3) return null;

  final p0 = int.tryParse(parts[0]) ?? 0;
  final p1 = int.tryParse(parts[1]) ?? 0;
  final p2 = int.tryParse(parts[2]) ?? 0;

  int day = 0;
  int month = 0;
  int year = 0;

  if (parts[0].length == 4) {
    year = p0;
    month = p1;
    day = p2;
  } else {
    year = p2;
    if (year < 100) {
      year = year >= 70 ? (1900 + year) : (2000 + year);
    }
    if (p0 > 12) {
      day = p0;
      month = p1;
    } else if (p1 > 12) {
      month = p0;
      day = p1;
    } else {
      day = p0;
      month = p1;
    }
  }

  if (year < 1970 || year > 2099 || month < 1 || month > 12 || day < 1 || day > 31) {
    return null;
  }

  return '${year.toString().padLeft(4, '0')}-${pad2(month)}-${pad2(day)}';
}

int? parseAmountCents(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return null;

  var isNeg = false;
  if (s.startsWith('(') && s.endsWith(')')) {
    isNeg = true;
    s = s.substring(1, s.length - 1);
  } else if (s.startsWith('-')) {
    isNeg = true;
    s = s.substring(1);
  } else if (s.endsWith('-')) {
    isNeg = true;
    s = s.substring(0, s.length - 1);
  }

  s = s
      .replaceAll('R\$', '')
      .replaceAll('\$', '')
      .replaceAll('BRL', '')
      .trim();

  final hasComma = s.contains(',');
  final hasDot = s.contains('.');

  if (hasComma && hasDot) {
    final lastComma = s.lastIndexOf(',');
    final lastDot = s.lastIndexOf('.');
    if (lastComma > lastDot) {
      s = s.replaceAll('.', '').replaceAll(',', '.');
    } else {
      s = s.replaceAll(',', '');
    }
  } else if (hasComma) {
    s = s.replaceAll(',', '.');
  }

  s = s.replaceAll(RegExp(r'[^0-9.]'), '');
  final val = double.tryParse(s);
  if (val == null || val.isNaN) return null;
  final cents = (val * 100.0).round();
  return isNeg ? -cents : cents;
}

String? parseInvoiceKey(String raw) {
  final clean = raw.trim();
  if (clean.isEmpty) return null;

  if (RegExp(r'^\d{4}-\d{2}$').hasMatch(clean)) {
    return clean;
  }

  final parts = clean
      .split(RegExp(r'[\/\-. ]+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  if (parts.length == 2) {
    final p0 = int.tryParse(parts[0]) ?? 0;
    final p1 = int.tryParse(parts[1]) ?? 0;
    if (parts[0].length == 4 && p1 >= 1 && p1 <= 12) {
      return '${p0.toString().padLeft(4, '0')}-${pad2(p1)}';
    } else if (parts[1].length == 4 && p0 >= 1 && p0 <= 12) {
      return '${p1.toString().padLeft(4, '0')}-${pad2(p0)}';
    } else if (parts[1].length == 2 && p0 >= 1 && p0 <= 12) {
      final year = 2000 + p1;
      return '${year.toString().padLeft(4, '0')}-${pad2(p0)}';
    }
  }

  final mYMatch = RegExp(r'\b(\d{1,2})[\/\-.](\d{2,4})\b').firstMatch(clean);
  if (mYMatch != null) {
    final m = int.tryParse(mYMatch.group(1)!) ?? 0;
    final yRaw = mYMatch.group(2)!;
    final y = int.tryParse(yRaw) ?? 0;
    if (m >= 1 && m <= 12) {
      final fullY = yRaw.length == 2 ? 2000 + y : y;
      return '${fullY.toString().padLeft(4, '0')}-${pad2(m)}';
    }
  }

  final yMMatch = RegExp(r'\b(\d{4})[\/\-.](\d{1,2})\b').firstMatch(clean);
  if (yMMatch != null) {
    final y = int.tryParse(yMMatch.group(1)!) ?? 0;
    final m = int.tryParse(yMMatch.group(2)!) ?? 0;
    if (m >= 1 && m <= 12) {
      return '${y.toString().padLeft(4, '0')}-${pad2(m)}';
    }
  }

  const months = {
    'jan': 1,
    'fev': 2,
    'mar': 3,
    'abr': 4,
    'mai': 5,
    'jun': 6,
    'jul': 7,
    'ago': 8,
    'set': 9,
    'out': 10,
    'nov': 11,
    'dez': 12,
  };
  final lower = removeDiacritics(clean).toLowerCase();
  for (final entry in months.entries) {
    if (lower.contains(entry.key)) {
      final digits = RegExp(r'\d+').allMatches(lower).map((m) => m.group(0)!);
      for (final d in digits) {
        if (d.length == 4) {
          final y = int.tryParse(d);
          if (y != null) {
            return '${y.toString().padLeft(4, '0')}-${pad2(entry.value)}';
          }
        } else if (d.length == 2) {
          final y = int.tryParse(d);
          if (y != null) {
            return '${(2000 + y).toString().padLeft(4, '0')}-${pad2(entry.value)}';
          }
        }
      }
    }
  }
  return null;
}


String _detectCsvDelimiter(String firstLine) {
  final semi = ';'.allMatches(firstLine).length;
  final comma = ','.allMatches(firstLine).length;
  final tab = '\t'.allMatches(firstLine).length;
  if (tab > semi && tab > comma) return '\t';
  if (semi >= comma) return ';';
  return ',';
}

List<String> _parseCsvLine(String line, String delimiter) {
  final fields = <String>[];
  final current = StringBuffer();
  bool inQuotes = false;

  for (int i = 0; i < line.length; i++) {
    final ch = line[i];
    if (ch == '"') {
      inQuotes = !inQuotes;
    } else if (ch == delimiter && !inQuotes) {
      fields.add(current.toString().trim());
      current.clear();
    } else {
      current.write(ch);
    }
  }
  fields.add(current.toString().trim());
  return fields;
}

String _escapeCSV(String value) => value.replaceAll('"', '""');

String _formatCSVAmount(int cents) {
  final isNeg = cents < 0;
  final absCents = cents.abs();
  return '${isNeg ? "-" : ""}${absCents ~/ 100},${(absCents % 100).toString().padLeft(2, "0")}';
}

String _formatCSVRate(double rate, {int? decimals}) {
  final d = decimals ?? (rate < 0.1 ? 6 : 4);
  return rate.toStringAsFixed(d).replaceAll('.', ',');
}

double? _parseDecimalRate(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return null;
  final hasComma = s.contains(',');
  final hasDot = s.contains('.');
  if (hasComma && hasDot) {
    if (s.lastIndexOf(',') > s.lastIndexOf('.')) {
      s = s.replaceAll('.', '').replaceAll(',', '.');
    } else {
      s = s.replaceAll(',', '');
    }
  } else if (hasComma) {
    s = s.replaceAll(',', '.');
  }
  s = s.replaceAll(RegExp(r'[^0-9.]'), '');
  final v = double.tryParse(s);
  if (v == null || v.isNaN || v <= 0) return null;
  return v;
}

String? _normalizeSupportedCurrencyCode(String raw) {
  final code = raw.trim().toUpperCase();
  if (code.length != 3) return null;
  if (kSupportedCurrencies.any((c) => c.code == code)) return code;
  return null;
}

class CSVExporter {
  static String generateCSV({
    required List<Transaction> transactions,
    required List<Account> accounts,
    String baseCurrency = 'BRL',
    Map<String, CurrencyRateInfo>? rates,
    List<Transaction>? allTransactionsForPairs,
    String? accountFilterId,
    String? startDate,
    String? endDate,
  }) {
    final accMap = {for (final a in accounts) a.id: a};
    final effectiveBase = baseCurrency.isEmpty ? 'BRL' : baseCurrency;
    final pairPool = allTransactionsForPairs ?? transactions;
    final xferIndex = <String, List<Transaction>>{};
    for (final t in pairPool) {
      if (t.xfer != null && t.xfer!.isNotEmpty) {
        (xferIndex[t.xfer!] ??= []).add(t);
      }
    }

    var filtered = (accountFilterId != null && accountFilterId.isNotEmpty)
        ? transactions.where((t) => t.acc == accountFilterId).toList()
        : List<Transaction>.from(transactions);

    if (startDate != null && startDate.isNotEmpty) {
      filtered = filtered.where((t) => t.date.compareTo(startDate) >= 0).toList();
    }
    if (endDate != null && endDate.isNotEmpty) {
      filtered = filtered.where((t) => t.date.compareTo(endDate) <= 0).toList();
    }

    // Inclui lançamento com o saldo inicial da conta (positivo ou negativo)
    final initialBalanceTxs = <Transaction>[];
    if (accountFilterId != null && accountFilterId.isNotEmpty) {
      final acc = accMap[accountFilterId];
      if (acc != null && acc.opening != 0) {
        final date = (startDate != null && startDate.isNotEmpty)
            ? startDate
            : (filtered.isNotEmpty ? filtered.first.date : todayISO());
        initialBalanceTxs.add(
          Transaction(
            id: 'init_${acc.id}',
            acc: acc.id,
            date: date,
            payee: 'SALDO INICIAL',
            cat: '',
            memo: '',
            amt: acc.opening,
            rec: true,
            createdAt: -9999999999.0,
          ),
        );
      }
    } else {
      for (final acc in accounts) {
        if (acc.opening != 0) {
          final accTxs = filtered.where((t) => t.acc == acc.id).toList();
          final date = (startDate != null && startDate.isNotEmpty)
              ? startDate
              : (accTxs.isNotEmpty ? accTxs.first.date : todayISO());
          initialBalanceTxs.add(
            Transaction(
              id: 'init_${acc.id}',
              acc: acc.id,
              date: date,
              payee: 'SALDO INICIAL',
              cat: '',
              memo: '',
              amt: acc.opening,
              rec: true,
              createdAt: -9999999999.0,
            ),
          );
        }
      }
    }
    filtered.addAll(initialBalanceTxs);

    filtered.sort((a, b) {
      final dc = a.date.compareTo(b.date);
      if (dc != 0) return dc;
      final tA = a.createdAt ?? 0.0;
      final tB = b.createdAt ?? 0.0;
      if (tA != tB) return tA.compareTo(tB);
      return a.id.compareTo(b.id);
    });

    final lines = <String>[
      '"Data";"Conta";"Descrição";"Categoria";"Nota";"Valor";"Conciliado";"Fatura";"Conta Favorita";"Conta Ativa";"Moeda";"Moeda Padrão";"Valor Moeda Padrão";"Taxa Câmbio";"Valor Contrapartida";"Moeda Contrapartida";"Taxa Transferência";"Tags";"ID Rateio";"Nota Rateio"',
    ];

    for (final tx in filtered) {
      final acc = accMap[tx.acc];
      final accName = _escapeCSV(acc?.name ?? 'Conta');
      final accCur = acc?.effectiveCurrency ?? 'BRL';
      final dateStr = tx.date;
      final payeeStr = _escapeCSV(tx.payee);

      // Ao exportar uma categoria que seja transferência entre contas,
      // não use "Transferência › nome da conta" e sim "Transferência: nome da conta"
      var exportedCat = tx.cat;
      final xferChevronRegex = RegExp(
        r'^\s*transfer[eê]ncia\s*[›>]\s*(.*)$',
        caseSensitive: false,
      );
      final xferMatch = xferChevronRegex.firstMatch(exportedCat);
      if (xferMatch != null) {
        final targetAccName = xferMatch.group(1)?.trim() ?? '';
        exportedCat = 'Transferência: $targetAccName';
      } else if (tx.xfer != null && !exportedCat.startsWith('Transferência:')) {
        exportedCat = exportedCat
            .replaceAll(' › ', ': ')
            .replaceAll(' ›', ': ')
            .replaceAll('› ', ': ')
            .replaceAll('›', ': ');
      }
      final catStr = _escapeCSV(exportedCat);
      final memoStr = _escapeCSV(tx.memo);
      final amtStr = _formatCSVAmount(tx.amt);
      final recStr = tx.rec ? 'Sim' : 'Não';

      var invoiceStr = '';
      if (acc != null && acc.type == kCardType) {
        if (tx.ik != null && tx.ik!.isNotEmpty) {
          invoiceStr = formatInvoiceKeyForDisplay(tx.ik!);
        } else if (acc.card != null) {
          final ik = invKeyFor(acc.card!, tx.date);
          invoiceStr = formatInvoiceKeyForDisplay(ik);
        }
      }

      final accFav = (acc?.isFavorite == true) ? 'Sim' : 'Não';
      final accAtiva = (acc?.isInactive == true) ? 'Não' : 'Sim';

      double? effRate;
      String fxRateStr = '';
      if (accCur != effectiveBase) {
        final accToBrl = (tx.rate != null && tx.rate! > 0 && accCur != 'BRL')
            ? tx.rate!
            : exchangeRateBetween(
                fromCurrency: accCur,
                toCurrency: 'BRL',
                rates: rates,
              );
        final baseToBrl = exchangeRateBetween(
          fromCurrency: effectiveBase,
          toCurrency: 'BRL',
          rates: rates,
        );
        effRate = baseToBrl > 0 ? (accToBrl / baseToBrl) : accToBrl;
        fxRateStr = _formatCSVRate(effRate);
      } else if (tx.rate != null && tx.rate! > 0 && accCur != 'BRL') {
        fxRateStr = _formatCSVRate(tx.rate!);
      }

      final baseCents = convertCents(
        tx.amt,
        fromCurrency: accCur,
        toCurrency: effectiveBase,
        rates: rates,
        customRate: effRate,
      );
      final baseAmtStr = _formatCSVAmount(baseCents);

      String peerAmtStr = '';
      String peerCurStr = '';
      String xferRateStr = '';
      if (tx.xfer != null && tx.xfer!.isNotEmpty) {
        final peers = xferIndex[tx.xfer!] ?? const [];
        Transaction? peerTx;
        for (final p in peers) {
          if (p.id != tx.id) {
            peerTx = p;
            break;
          }
        }
        final peerAcc = accMap[peerTx?.acc ?? tx.peer];
        peerCurStr = peerAcc?.effectiveCurrency ?? '';
        if (peerTx != null) {
          peerAmtStr = _formatCSVAmount(peerTx.amt);
          if (tx.amt != 0 && peerTx.amt != 0) {
            final ratio = peerTx.amt.abs() / tx.amt.abs();
            xferRateStr = _formatCSVRate(ratio, decimals: 6);
          }
        }
      }

      final tagsStr = _escapeCSV((tx.tags ?? const []).join(', '));
      if (tx.isSplit) {
        final splitGroupId = _escapeCSV(tx.id);
        for (final s in tx.splits!) {
          final sCatStr = _escapeCSV(s.cat);
          final sAmtStr = _formatCSVAmount(s.amt);
          final sBaseCents = convertCents(
            s.amt,
            fromCurrency: accCur,
            toCurrency: effectiveBase,
            rates: rates,
            customRate: effRate,
          );
          final sBaseAmtStr = _formatCSVAmount(sBaseCents);
          final sMemoStr = _escapeCSV(s.memo ?? '');
          lines.add(
            '"$dateStr";"$accName";"$payeeStr";"$sCatStr";"$memoStr";"$sAmtStr";"$recStr";"${_escapeCSV(invoiceStr)}";"$accFav";"$accAtiva";"$accCur";"$effectiveBase";"$sBaseAmtStr";"$fxRateStr";"$peerAmtStr";"$peerCurStr";"$xferRateStr";"$tagsStr";"$splitGroupId";"$sMemoStr"',
          );
        }
      } else {
        lines.add(
          '"$dateStr";"$accName";"$payeeStr";"$catStr";"$memoStr";"$amtStr";"$recStr";"${_escapeCSV(invoiceStr)}";"$accFav";"$accAtiva";"$accCur";"$effectiveBase";"$baseAmtStr";"$fxRateStr";"$peerAmtStr";"$peerCurStr";"$xferRateStr";"$tagsStr";"";""',
        );
      }
    }

    return '\uFEFF${lines.join('\r\n')}';
  }
}

class _ColumnMapping {
  int? date;
  int? account;
  int? accountStatus;
  int? accountFavorite;
  int? payee;
  int? category;
  int? memo;
  int? amount;
  int? reconciled;
  int? invoice;
  int? currency;
  int? baseCurrency;
  int? baseAmount;
  int? txRate;
  int? peerAmount;
  int? peerCurrency;
  int? transferRate;
  int? splitGroup;
  int? splitMemo;

  _ColumnMapping({
    this.date,
    this.account,
    this.accountStatus,
    this.accountFavorite,
    this.payee,
    this.category,
    this.memo,
    this.amount,
    this.reconciled,
    this.invoice,
    this.currency,
    this.baseCurrency,
    this.baseAmount,
    this.txRate,
    this.peerAmount,
    this.peerCurrency,
    this.transferRate,
  });

  int get score {
    int s = 0;
    if (date != null) s += 4;
    if (amount != null) s += 4;
    if (account != null) s += 2;
    if (payee != null) s += 2;
    if (category != null) s += 1;
    if (memo != null) s += 1;
    if (reconciled != null) s += 1;
    if (invoice != null) s += 1;
    if (currency != null) s += 1;
    if (baseAmount != null) s += 1;
    return s;
  }
}

String _normalizeImportCategoryString(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return s;
  final seps = [kCategorySep, ' › ', ' > ', ' / ', ' : ', ':', '/', '>'];
  for (final sep in seps) {
    if (s.contains(sep)) {
      final parts = s.split(sep);
      if (parts.length >= 2) {
        final p = parts.first.trim();
        final rest = parts.sublist(1).join(kCategorySep).trim();
        if (p.isNotEmpty && rest.isNotEmpty) {
          return '$p$kCategorySep$rest';
        }
      }
    }
  }
  return s;
}

class CSVImporter {
  static ({
    List<Transaction> newTxs,
    List<Account> newAccounts,
    List<CategoryItem> newCats,
    int skippedCount,
  }) parse({
    required String content,
    String? targetAccountId,
    required List<Account> existingAccounts,
    required List<CategoryItem> existingCats,
    required List<Transaction> existingTxs,
    bool allowDuplicates = false,
    String baseCurrency = 'BRL',
    Map<String, CurrencyRateInfo>? rates,
  }) {
    final rawLines = content
        .replaceAll('\uFEFF', '')
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    if (rawLines.isEmpty) {
      return (newTxs: [], newAccounts: [], newCats: [], skippedCount: 0);
    }

    final delimiter = _detectCsvDelimiter(rawLines[0]);
    final records =
        rawLines.map((line) => _parseCsvLine(line, delimiter)).toList();

    if (records.isEmpty) {
      return (newTxs: [], newAccounts: [], newCats: [], skippedCount: 0);
    }

    int bestHeaderIndex = 0;
    var bestColMap = _detectColumnMapping(records[0]);
    int bestScore = bestColMap.score;

    final scanLimit = records.length < 8 ? records.length : 8;
    for (int rIdx = 0; rIdx < scanLimit; rIdx++) {
      final map = _detectColumnMapping(records[rIdx]);
      if (map.score > bestScore) {
        bestScore = map.score;
        bestHeaderIndex = rIdx;
        bestColMap = map;
      }
    }

    var colMap = bestColMap;
    int dataStartIndex = 0;

    if (bestScore >= 3) {
      dataStartIndex = bestHeaderIndex + 1;
    } else {
      dataStartIndex = 0;
      final sampleRow = records[0];
      if (sampleRow.length >= 17) {
        colMap = _ColumnMapping(
          date: 0,
          account: 1,
          payee: 2,
          category: 3,
          memo: 4,
          amount: 5,
          reconciled: 6,
          invoice: 7,
          accountFavorite: 8,
          accountStatus: 9,
          currency: 10,
          baseCurrency: 11,
          baseAmount: 12,
          txRate: 13,
          peerAmount: 14,
          peerCurrency: 15,
          transferRate: 16,
        );
      } else if (sampleRow.length >= 10) {
        colMap = _ColumnMapping(
          date: 0,
          account: 1,
          payee: 2,
          category: 3,
          memo: 4,
          amount: 5,
          reconciled: 6,
          invoice: 7,
          accountFavorite: 8,
          accountStatus: 9,
        );
      } else if (sampleRow.length >= 8) {
        colMap = _ColumnMapping(
          date: 0,
          account: 1,
          accountStatus: 2,
          accountFavorite: 3,
          payee: 4,
          category: 5,
          memo: 6,
          amount: 7,
          reconciled: sampleRow.length > 8 ? 8 : null,
          invoice: sampleRow.length > 9 ? 9 : null,
        );
      } else if (sampleRow.length >= 6) {
        colMap = _ColumnMapping(
          date: 0,
          account: 1,
          payee: 2,
          category: 3,
          memo: 4,
          amount: 5,
          reconciled: 6,
        );
      } else if (sampleRow.length >= 3) {
        colMap = _ColumnMapping(date: 0, payee: 1, amount: 2);
      } else {
        colMap = _ColumnMapping(date: 0, amount: 1);
      }
      if (colMap.amount != null && colMap.amount! < sampleRow.length) {
        if (parseAmountCents(sampleRow[colMap.amount!]) == null) {
          dataStartIndex = 1;
        }
      }
    }

    final newTxs = <Transaction>[];
    final newAccounts = <Account>[];
    final newCats = <CategoryItem>[];
    int skipped = 0;
    final allAccounts = List<Account>.from(existingAccounts);
    final allCats = List<CategoryItem>.from(existingCats);

    final seenKeys = existingTxs
        .map((t) => '${t.acc}|${t.date}|${t.amt}|${t.payee.toLowerCase()}')
        .toSet();
    final knownCatPaths = existingCats.map((c) => c.path).toSet();

    const invalidAccountNames = {
      'conta',
      'contas',
      'account',
      'accounts',
      'nome da conta',
      'nome da conta bancaria',
      'conta bancaria',
      'banco',
      'bank',
      'tipo de conta',
      'tipo',
      'cartao',
      'cartao de credito',
      'categoria',
      'valor',
      'data',
      'data lancamento',
      'historico',
      'descricao',
    };

    if (targetAccountId == null && colMap.account != null) {
      final aIdx = colMap.account!;
      for (int rowIdx = dataStartIndex; rowIdx < records.length; rowIdx++) {
        final row = records[rowIdx];
        if (aIdx >= row.length) continue;
        final accName = row[aIdx].trim();
        final lower = removeDiacritics(accName).toLowerCase();
        if (accName.isEmpty || invalidAccountNames.contains(lower)) continue;

        if (!allAccounts.any((a) => cmpPt(a.name, accName) == 0)) {
          bool hasInvoiceColValue = false;
          if (colMap.invoice != null && colMap.invoice! < row.length) {
            hasInvoiceColValue =
                parseInvoiceKey(row[colMap.invoice!].trim()) != null;
          }
          String accType;
          if (hasInvoiceColValue ||
              lower.contains('cartao') ||
              lower.contains('card') ||
              lower.contains('credito')) {
            accType = kCardType;
          } else if (lower.contains('poupanca') || lower.contains('savings')) {
            accType = 'Poupança';
          } else if (lower.contains('invest')) {
            accType = 'Investimento';
          } else if (lower.contains('dinheiro') || lower.contains('cash')) {
            accType = 'Dinheiro';
          } else {
            accType = 'Corrente';
          }

          bool? isInactive;
          if (colMap.accountStatus != null && colMap.accountStatus! < row.length) {
            final st = removeDiacritics(row[colMap.accountStatus!].trim()).toLowerCase();
            if (st == 'nao' || st == 'no' || st.contains('desabilit') || st.contains('inativ') || st == 'false' || st == '0') {
              isInactive = true;
            } else if (st == 'sim' || st == 'yes' || st.contains('habilit') || st.contains('ativ') || st == 'true' || st == '1') {
              isInactive = null;
            }
          }

          bool? isFavorite;
          if (colMap.accountFavorite != null && colMap.accountFavorite! < row.length) {
            final fv = removeDiacritics(row[colMap.accountFavorite!].trim()).toLowerCase();
            if (fv == 'sim' || fv == 'yes' || fv == 'true' || fv == '1' || fv.contains('favorit')) {
              isFavorite = true;
            }
          }

          String? parsedAccCurrency;
          if (colMap.currency != null && colMap.currency! < row.length) {
            final curCode = _normalizeSupportedCurrencyCode(row[colMap.currency!]);
            if (curCode != null && curCode != 'BRL') {
              parsedAccCurrency = curCode;
            }
          }

          final newAcc = Account(
            id: uid(),
            name: accName,
            type: accType,
            opening: 0,
            inactive: isInactive,
            favorite: isFavorite,
            currency: parsedAccCurrency,
          );
          newAccounts.add(newAcc);
          allAccounts.add(newAcc);
        } else {
          // Atualiza status e favorita se a conta já existe e ainda não foi alterada nesta importação
          final existingAcc = allAccounts.firstWhere((a) => cmpPt(a.name, accName) == 0);
          if (colMap.accountStatus != null && colMap.accountStatus! < row.length) {
            final st = removeDiacritics(row[colMap.accountStatus!].trim()).toLowerCase();
            if (st == 'nao' || st == 'no' || st.contains('desabilit') || st.contains('inativ') || st == 'false' || st == '0') {
              existingAcc.inactive = true;
            } else if (st == 'sim' || st == 'yes' || st.contains('habilit') || st.contains('ativ') || st == 'true' || st == '1') {
              existingAcc.inactive = null;
            }
          }
          if (colMap.accountFavorite != null && colMap.accountFavorite! < row.length) {
            final fv = removeDiacritics(row[colMap.accountFavorite!].trim()).toLowerCase();
            if (fv == 'sim' || fv == 'yes' || fv == 'true' || fv == '1') {
              existingAcc.favorite = true;
            }
          }
          if (colMap.invoice != null &&
              colMap.invoice! < row.length &&
              newAccounts.contains(existingAcc) &&
              existingAcc.type != kCardType) {
            if (parseInvoiceKey(row[colMap.invoice!].trim()) != null) {
              existingAcc.type = kCardType;
            }
          }
        }
      }
    }

    if (allAccounts.isEmpty) {
      final defaultAcc = Account(
        id: targetAccountId ?? uid(),
        name: 'Conta Corrente',
        type: 'Corrente',
        opening: 0,
      );
      newAccounts.add(defaultAcc);
      allAccounts.add(defaultAcc);
    }

    final fallbackAccId = (targetAccountId != null &&
            allAccounts.any((a) => a.id == targetAccountId))
        ? targetAccountId
        : (allAccounts.isNotEmpty ? allAccounts.first.id : uid());

    final importedPeerAmounts = <int?>[];
    final splitBuffers = <String, List<({
      String accId,
      String date,
      String payee,
      String cat,
      String memo,
      String? splitMemo,
      int amt,
      bool rec,
      String? ik,
      double? rate,
    })>>{};

    for (int rowIdx = dataStartIndex; rowIdx < records.length; rowIdx++) {
      final row = records[rowIdx];
      if (row.length <= 1) continue;

      final dateIdx = colMap.date;
      if (dateIdx == null || dateIdx >= row.length) continue;
      final parsedDate = parseDateString(row[dateIdx]);
      if (parsedDate == null) continue;

      final amtIdx = colMap.amount;
      if (amtIdx == null || amtIdx >= row.length) continue;
      final parsedAmt = parseAmountCents(row[amtIdx]);
      if (parsedAmt == null) continue;

      final payee = (colMap.payee != null && colMap.payee! < row.length)
          ? row[colMap.payee!].trim()
          : 'Lançamento';

      var accId = fallbackAccId;
      if (targetAccountId != null &&
          allAccounts.any((a) => a.id == targetAccountId)) {
        accId = targetAccountId;
      } else if (colMap.account != null && colMap.account! < row.length) {
        final accName = row[colMap.account!].trim();
        final lower = removeDiacritics(accName).toLowerCase();
        if (accName.isNotEmpty && !invalidAccountNames.contains(lower)) {
          for (final a in allAccounts) {
            if (cmpPt(a.name, accName) == 0) {
              accId = a.id;
              break;
            }
          }
        }
      }

      var cat = (colMap.category != null && colMap.category! < row.length)
          ? row[colMap.category!].trim()
          : '';

      // Normaliza categorias de transferência com chevron para "Transferência: nome da conta"
      final xferChevronRegex = RegExp(
        r'^\s*transfer[eê]ncia\s*[›>]\s*(.*)$',
        caseSensitive: false,
      );
      final xferMatch = xferChevronRegex.firstMatch(cat);
      if (xferMatch != null) {
        final targetAccName = xferMatch.group(1)?.trim() ?? '';
        cat = 'Transferência: $targetAccName';
      }

      if (cat.isEmpty) {
        cat = parsedAmt < 0 ? 'Outros' : 'Outras Rendas';
      }
      if (!cat.startsWith('Transferência:')) {
        cat = _normalizeImportCategoryString(cat);
      }

      if (cat.isNotEmpty && !cat.startsWith('Transferência:')) {
        final catType = parsedAmt < 0 ? 'Despesa' : 'Receita';
        final parts = cat.split(kCategorySep);
        if (parts.length > 1) {
          final parent = parts.first.trim();
          final sub = parts.last.trim();
          if (!knownCatPaths.contains(parent)) {
            final parentCat =
                CategoryItem(name: parent, parent: null, type: catType);
            newCats.add(parentCat);
            allCats.add(parentCat);
            knownCatPaths.add(parent);
          }
          if (!knownCatPaths.contains(cat)) {
            final subCat =
                CategoryItem(name: sub, parent: parent, type: catType);
            newCats.add(subCat);
            allCats.add(subCat);
            knownCatPaths.add(cat);
          }
        } else {
          if (!knownCatPaths.contains(cat)) {
            final topCat =
                CategoryItem(name: cat, parent: null, type: catType);
            newCats.add(topCat);
            allCats.add(topCat);
            knownCatPaths.add(cat);
          }
        }
      }

      final memo = (colMap.memo != null && colMap.memo! < row.length)
          ? row[colMap.memo!].trim()
          : '';

      bool rec = false;
      if (colMap.reconciled != null && colMap.reconciled! < row.length) {
        final rStr = row[colMap.reconciled!].trim().toLowerCase();
        rec = rStr == 'sim' ||
            rStr == 'yes' ||
            rStr == 'true' ||
            rStr == '1' ||
            rStr == 'x' ||
            rStr == 'c';
      } else {
        rec = parsedDate.compareTo(todayISO()) <= 0;
      }

      final splitGroupId = (colMap.splitGroup != null &&
              colMap.splitGroup! < row.length)
          ? row[colMap.splitGroup!].trim()
          : '';
      final splitMemoVal = (colMap.splitMemo != null &&
              colMap.splitMemo! < row.length)
          ? row[colMap.splitMemo!].trim()
          : '';
      final isSplitRow =
          splitGroupId.isNotEmpty && !cat.startsWith('Transferência:');

      if (!isSplitRow) {
        final dupKey = '$accId|$parsedDate|$parsedAmt|${payee.toLowerCase()}';
        if (!allowDuplicates && seenKeys.contains(dupKey)) {
          skipped++;
          continue;
        }
        seenKeys.add(dupKey);
      }

      String? parsedIk;
      Account? accItem;
      for (final a in allAccounts) {
        if (a.id == accId) {
          accItem = a;
          break;
        }
      }

      // Ignora lançamentos de pagamento automático/histórico de fatura vindos do CSV
      // para que syncCards(settleCardInvoices: true) gere o par vinculado e conciliado
      // na conta de pagamento padrão na data de vencimento da fatura.
      final lowerPayee = removeDiacritics(payee).toLowerCase();
      final lowerMemo = removeDiacritics(memo).toLowerCase();
      final isAutoCardPayRow =
          lowerPayee.startsWith('pagamento do cartao') ||
          lowerPayee.startsWith('pagamento de fatura') ||
          (lowerMemo.startsWith('fatura ') &&
              cat.startsWith('Transferência:'));
      if (isAutoCardPayRow) {
        final targetsCard = allAccounts.any(
          (a) =>
              a.type == kCardType &&
              cat.toLowerCase() == 'transferência: ${a.name.toLowerCase()}',
        );
        if (accItem?.type == kCardType || targetsCard) {
          continue;
        }
      }

      if (accItem?.type == kCardType) {
        if (colMap.invoice != null && colMap.invoice! < row.length) {
          final rawInv = row[colMap.invoice!].trim();
          if (rawInv.isNotEmpty) {
            parsedIk = parseInvoiceKey(rawInv);
          }
        }
        if (parsedIk == null && accItem?.card != null) {
          parsedIk = invKeyFor(accItem!.card!, parsedDate);
        }
      }

      final accCur = accItem?.effectiveCurrency ?? 'BRL';
      int? peerAmt;
      if (colMap.peerAmount != null && colMap.peerAmount! < row.length) {
        peerAmt = parseAmountCents(row[colMap.peerAmount!]);
      }
      String? peerCur;
      if (colMap.peerCurrency != null && colMap.peerCurrency! < row.length) {
        peerCur = _normalizeSupportedCurrencyCode(row[colMap.peerCurrency!]);
      }

      double? parsedTxRate;
      if (accCur != 'BRL') {
        if (colMap.txRate != null && colMap.txRate! < row.length) {
          final rVal = _parseDecimalRate(row[colMap.txRate!]);
          if (rVal != null) {
            final rowBase = (colMap.baseCurrency != null &&
                    colMap.baseCurrency! < row.length)
                ? (_normalizeSupportedCurrencyCode(row[colMap.baseCurrency!]) ??
                    baseCurrency)
                : baseCurrency;
            if (rowBase == 'BRL') {
              parsedTxRate = rVal;
            } else {
              final bToBrl = exchangeRateBetween(
                fromCurrency: rowBase,
                toCurrency: 'BRL',
                rates: rates,
              );
              parsedTxRate = rVal * bToBrl;
            }
          }
        }
        if (parsedTxRate == null &&
            peerCur == 'BRL' &&
            peerAmt != null &&
            peerAmt != 0 &&
            parsedAmt != 0) {
          parsedTxRate = peerAmt.abs() / parsedAmt.abs();
        }
        if (parsedTxRate == null &&
            colMap.baseAmount != null &&
            colMap.baseAmount! < row.length &&
            parsedAmt != 0) {
          final baseAmt = parseAmountCents(row[colMap.baseAmount!]);
          final rowBase = (colMap.baseCurrency != null &&
                  colMap.baseCurrency! < row.length)
              ? (_normalizeSupportedCurrencyCode(row[colMap.baseCurrency!]) ??
                  baseCurrency)
              : baseCurrency;
          if (baseAmt != null && baseAmt != 0 && rowBase == 'BRL') {
            parsedTxRate = baseAmt.abs() / parsedAmt.abs();
          }
        }
      }

      if (isSplitRow) {
        final bufKey = '$accId|$parsedDate|$splitGroupId';
        splitBuffers.putIfAbsent(bufKey, () => []).add((
          accId: accId,
          date: parsedDate,
          payee: payee.isEmpty ? 'Lançamento' : payee,
          cat: cat,
          memo: memo,
          splitMemo: splitMemoVal.isEmpty ? null : splitMemoVal,
          amt: parsedAmt,
          rec: rec,
          ik: parsedIk,
          rate: parsedTxRate,
        ));
      } else {
        importedPeerAmounts.add(peerAmt);
        newTxs.add(
          Transaction(
            id: uid(),
            acc: accId,
            date: parsedDate,
            payee: payee.isEmpty ? 'Lançamento' : payee,
            cat: cat,
            memo: memo,
            amt: parsedAmt,
            rec: rec,
            ik: parsedIk,
            rate: parsedTxRate,
          ),
        );
      }
    }

    for (final group in splitBuffers.values) {
      if (group.isEmpty) continue;
      final first = group.first;
      final totalAmt = group.fold<int>(0, (acc, e) => acc + e.amt);
      final dupKey =
          '${first.accId}|${first.date}|$totalAmt|${first.payee.toLowerCase()}';
      if (!allowDuplicates && seenKeys.contains(dupKey)) {
        skipped++;
        continue;
      }
      seenKeys.add(dupKey);
      importedPeerAmounts.add(null);
      if (group.length == 1) {
        newTxs.add(
          Transaction(
            id: uid(),
            acc: first.accId,
            date: first.date,
            payee: first.payee,
            cat: first.cat,
            memo: first.memo.isNotEmpty ? first.memo : (first.splitMemo ?? ''),
            amt: first.amt,
            rec: first.rec,
            ik: first.ik,
            rate: first.rate,
          ),
        );
      } else {
        newTxs.add(
          Transaction(
            id: uid(),
            acc: first.accId,
            date: first.date,
            payee: first.payee,
            cat: kSplitCategoryLabel,
            memo: first.memo,
            amt: totalAmt,
            rec: first.rec,
            ik: first.ik,
            rate: first.rate,
            splits: [
              for (final item in group)
                TransactionSplit(
                  cat: item.cat,
                  amt: item.amt,
                  memo: item.splitMemo,
                ),
            ],
          ),
        );
      }
    }

    // Pareia transferências recíprocas importadas no mesmo lote preservando valores originais
    final accByIdMap = {for (final a in allAccounts) a.id: a};
    for (int i = 0; i < newTxs.length; i++) {
      final tA = newTxs[i];
      if (tA.xfer != null || !tA.cat.startsWith('Transferência: ')) continue;
      final accA = accByIdMap[tA.acc];
      if (accA == null) continue;
      final targetPeerName = tA.cat.substring('Transferência: '.length).trim();
      final accB = allAccounts.where((a) => cmpPt(a.name, targetPeerName) == 0).firstOrNull;
      if (accB == null || accB.id == accA.id) continue;

      final expectedPeerAmt = importedPeerAmounts[i];
      int? matchIdx;
      for (int j = i + 1; j < newTxs.length; j++) {
        final tB = newTxs[j];
        if (tB.xfer != null || tB.acc != accB.id || tB.date != tA.date) continue;
        if (!tB.cat.startsWith('Transferência: ')) continue;
        final backName = tB.cat.substring('Transferência: '.length).trim();
        if (cmpPt(backName, accA.name) != 0) continue;
        final oppositeSigns = (tA.amt < 0 && tB.amt > 0) || (tA.amt > 0 && tB.amt < 0);
        if (!oppositeSigns) continue;

        if (expectedPeerAmt != null) {
          if (tB.amt != expectedPeerAmt) continue;
        } else if (accA.effectiveCurrency == accB.effectiveCurrency) {
          if (tA.amt.abs() != tB.amt.abs()) continue;
        }
        matchIdx = j;
        break;
      }

      if (matchIdx != null) {
        final xid = uid();
        tA.xfer = xid;
        tA.peer = accB.id;
        newTxs[matchIdx].xfer = xid;
        newTxs[matchIdx].peer = accA.id;
      }
    }

    return (
      newTxs: newTxs,
      newAccounts: newAccounts,
      newCats: newCats,
      skippedCount: skipped,
    );
  }

  static _ColumnMapping _detectColumnMapping(List<String> header) {
    final map = _ColumnMapping();
    for (int idx = 0; idx < header.length; idx++) {
      final col = removeDiacritics(header[idx]).toLowerCase().trim();
      if (map.date == null &&
          (col.contains('data') ||
              col.contains('date') ||
              col == 'dt' ||
              col.contains('dia') ||
              col.contains('lancamento') ||
              col.contains('movimento'))) {
        map.date = idx;
      } else if (map.currency == null &&
          (col == 'moeda' || col == 'currency' || col == 'moeda da conta')) {
        map.currency = idx;
      } else if (map.baseCurrency == null &&
          (col.contains('moeda padrao') ||
              col.contains('moeda base') ||
              col.contains('base currency'))) {
        map.baseCurrency = idx;
      } else if (map.peerCurrency == null &&
          (col.contains('moeda contrapartida') ||
              col.contains('moeda transferencia') ||
              col.contains('peer currency'))) {
        map.peerCurrency = idx;
      } else if (map.baseAmount == null &&
          (col.contains('valor moeda padrao') ||
              col.contains('valor convertido') ||
              col.contains('valor base') ||
              col.contains('base amount'))) {
        map.baseAmount = idx;
      } else if (map.peerAmount == null &&
          (col.contains('valor contrapartida') ||
              col.contains('valor compra/venda') ||
              col.contains('valor transferencia') ||
              col.contains('peer amount'))) {
        map.peerAmount = idx;
      } else if (map.transferRate == null &&
          (col.contains('taxa transferencia') || col.contains('taxa xfer') || col.contains('transfer rate'))) {
        map.transferRate = idx;
      } else if (map.txRate == null &&
          (col.contains('taxa cambio') ||
              col.contains('taxa de cambio') ||
              col.contains('cotacao') ||
              col == 'taxa' ||
              col == 'rate' ||
              col == 'fx rate')) {
        map.txRate = idx;
      } else if (map.account == null &&
          (col.contains('conta') ||
              col.contains('account') ||
              col.contains('banco') ||
              col.contains('bank') ||
              col.contains('carteira'))) {
        if (col.contains('status') || col.contains('habilit') || col.contains('ativ')) {
          map.accountStatus ??= idx;
        } else if (col.contains('favorit') || col.contains('fav')) {
          map.accountFavorite ??= idx;
        } else {
          map.account = idx;
        }
      } else if (map.accountStatus == null &&
          (col.contains('status') ||
              col.contains('habilitad') ||
              col.contains('desabilitad') ||
              col.contains('inativ') ||
              col.contains('conta ativa') ||
              col == 'ativa' ||
              col == 'ativo')) {
        map.accountStatus = idx;
      } else if (map.accountFavorite == null &&
          (col.contains('favorit') || col.contains('conta favorita') || col == 'fav' || col.contains('star'))) {
        map.accountFavorite = idx;
      } else if (map.payee == null &&
          (col.contains('desc') ||
              col.contains('benef') ||
              col.contains('payee') ||
              col.contains('historico') ||
              col.contains('nome') ||
              col.contains('estabelecimento') ||
              col.contains('transacao') ||
              col.contains('favorecido'))) {
        map.payee = idx;
      } else if (map.category == null &&
          (col.contains('cat') ||
              col.contains('categoria') ||
              col.contains('category') ||
              col.contains('subcategoria') ||
              col.contains('classificacao'))) {
        map.category = idx;
      } else if (map.splitGroup == null &&
          (col == 'id rateio' ||
              col == 'grupo rateio' ||
              col == 'split id' ||
              col == 'split group')) {
        map.splitGroup = idx;
      } else if (map.splitMemo == null &&
          (col == 'nota rateio' ||
              col == 'split memo' ||
              col == 'obs rateio')) {
        map.splitMemo = idx;
      } else if (map.memo == null &&
          (col.contains('nota') ||
              col.contains('memo') ||
              col.contains('obs') ||
              col.contains('detalhe') ||
              col.contains('observacao') ||
              col.contains('info'))) {
        map.memo = idx;
      } else if (map.amount == null &&
          (col.contains('valor') ||
              col.contains('amount') ||
              col.contains('quantia') ||
              col == 'vlr' ||
              col.contains('total') ||
              col.contains('debito') ||
              col.contains('credito') ||
              col.contains('saida') ||
              col.contains('entrada') ||
              col.contains('preco'))) {
        map.amount = idx;
      } else if (map.reconciled == null &&
          (col.contains('conc') ||
              col.contains('status') ||
              col.contains('cleared') ||
              col.contains('rec'))) {
        map.reconciled = idx;
      } else if (map.invoice == null &&
          (col.contains('fatura') ||
              col.contains('invoice') ||
              col.contains('competencia') ||
              col.contains('ciclo'))) {
        map.invoice = idx;
      }
    }
    return map;
  }
}

class CategoryCSVExporter {
  static ({String icon, String color}) _resolveVisual(
    CategoryItem cat, {
    CategoryItem? parentCategory,
  }) {
    final resolved = CategoryIconRegistry.resolve(
      category: cat,
      parentCategory: parentCategory,
      fallbackType: cat.type,
    );
    final explicitIcon = cat.icon?.trim();
    final explicitColor = cat.color?.trim();
    return (
      icon: (explicitIcon != null && explicitIcon.isNotEmpty)
          ? explicitIcon
          : (resolved.iconId ?? ''),
      color: (explicitColor != null && explicitColor.isNotEmpty)
          ? explicitColor
          : (resolved.colorKey ?? ''),
    );
  }

  static String generateCSV(List<CategoryItem> categories) {
    final lines = <String>[
      '"Tipo";"Categoria Principal";"Subcategoria";"Categoria Completa";"Ícone";"Cor"',
    ];

    final extraTypes = categories
        .map((c) => c.type)
        .where((t) => t != 'Despesa' && t != 'Receita')
        .toSet()
        .toList()
      ..sort();
    final distinctTypes = ['Despesa', 'Receita', ...extraTypes];
    final processedPaths = <String>{};

    for (final type in distinctTypes) {
      final typeCats = categories.where((c) => c.type == type).toList();
      final topCats = typeCats
          .where((c) => c.parent == null || c.parent!.isEmpty)
          .toList()
        ..sort((a, b) => cmpPt(a.name, b.name));

      for (final top in topCats) {
        final topEsc = _escapeCSV(top.name);
        final typeEsc = _escapeCSV(type);
        final topVisual = _resolveVisual(top);
        final topIconEsc = _escapeCSV(topVisual.icon);
        final topColorEsc = _escapeCSV(topVisual.color);
        lines.add('"$typeEsc";"$topEsc";"";"$topEsc";"$topIconEsc";"$topColorEsc"');
        processedPaths.add(top.path);

        final subCats = typeCats.where((c) => c.parent == top.name).toList()
          ..sort((a, b) => cmpPt(a.name, b.name));
        for (final sub in subCats) {
          final subEsc = _escapeCSV(sub.name);
          final fullEsc = _escapeCSV(sub.path);
          final subVisual = _resolveVisual(sub, parentCategory: top);
          final subIconEsc = _escapeCSV(subVisual.icon);
          final subColorEsc = _escapeCSV(subVisual.color);
          lines.add('"$typeEsc";"$topEsc";"$subEsc";"$fullEsc";"$subIconEsc";"$subColorEsc"');
          processedPaths.add(sub.path);
        }
      }

      for (final rem in typeCats.where((c) => !processedPaths.contains(c.path))) {
        final typeEsc = _escapeCSV(rem.type);
        CategoryItem? parentCat;
        if (rem.parent != null && rem.parent!.isNotEmpty) {
          for (final top in topCats) {
            if (top.name == rem.parent) {
              parentCat = top;
              break;
            }
          }
        }
        final remVisual = _resolveVisual(rem, parentCategory: parentCat);
        final iconEsc = _escapeCSV(remVisual.icon);
        final colorEsc = _escapeCSV(remVisual.color);
        if (rem.parent != null && rem.parent!.isNotEmpty) {
          lines.add(
            '"$typeEsc";"${_escapeCSV(rem.parent!)}";"${_escapeCSV(rem.name)}";"${_escapeCSV(rem.path)}";"$iconEsc";"$colorEsc"',
          );
        } else {
          lines.add(
            '"$typeEsc";"${_escapeCSV(rem.name)}";"";"${_escapeCSV(rem.path)}";"$iconEsc";"$colorEsc"',
          );
        }
        processedPaths.add(rem.path);
      }
    }

    return '\uFEFF${lines.join('\r\n')}';
  }
}

class CategoryCSVImporter {
  static ({List<CategoryItem> newCats, int skippedCount}) parse({
    required String content,
    required List<CategoryItem> existingCats,
  }) {
    final rawLines = content
        .replaceAll('\uFEFF', '')
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    if (rawLines.isEmpty) {
      return (newCats: [], skippedCount: 0);
    }

    final delimiter = _detectCsvDelimiter(rawLines[0]);
    final records =
        rawLines.map((line) => _parseCsvLine(line, delimiter)).toList();

    if (records.isEmpty) {
      return (newCats: [], skippedCount: 0);
    }

    int? colType;
    int? colParent;
    int? colSub;
    int? colFull;
    int? colIcon;
    int? colColor;

    final firstRow = records[0];
    for (int idx = 0; idx < firstRow.length; idx++) {
      final col = removeDiacritics(firstRow[idx]).toLowerCase();
      if (colType == null && (col == 'tipo' || col == 'type' || col.contains('tipo'))) {
        colType = idx;
      } else if (colFull == null &&
          (col.contains('completa') ||
              col.contains('caminho') ||
              col.contains('path'))) {
        colFull = idx;
      } else if (colParent == null &&
          (col.contains('principal') ||
              col.contains('parent') ||
              col.contains('pai'))) {
        colParent = idx;
      } else if (colSub == null &&
          (col.contains('sub') ||
              col.contains('subcategoria') ||
              col.contains('subcategory'))) {
        colSub = idx;
      } else if (colParent == null &&
          (col == 'categoria' || col == 'category')) {
        colParent = idx;
      } else if (colIcon == null && (col == 'icone' || col == 'icon')) {
        colIcon = idx;
      } else if (colColor == null && (col == 'cor' || col == 'color')) {
        colColor = idx;
      }
    }

    final hasHeader = colType != null ||
        colParent != null ||
        colSub != null ||
        colFull != null;
    final dataStartIndex = hasHeader ? 1 : 0;

    final newCats = <CategoryItem>[];
    final existingPaths =
        existingCats.map((c) => c.path.toLowerCase()).toSet();
    int skippedCount = 0;

    for (int rIdx = dataStartIndex; rIdx < records.length; rIdx++) {
      final row = records[rIdx];
      if (row.isEmpty || (row.length == 1 && row[0].isEmpty)) continue;

      String catType = 'Despesa';
      String rawParent = '';
      String rawSub = '';
      String rawFull = '';
      String? rawIcon;
      String? rawColor;

      if (hasHeader) {
        if (colType != null && colType < row.length) {
          catType = _parseCatType(row[colType]);
        }
        if (colParent != null && colParent < row.length) {
          rawParent = row[colParent].trim();
        }
        if (colSub != null && colSub < row.length) {
          rawSub = row[colSub].trim();
        }
        if (colFull != null && colFull < row.length) {
          rawFull = row[colFull].trim();
        }
        if (colIcon != null && colIcon < row.length) {
          final v = row[colIcon].trim();
          if (v.isNotEmpty) rawIcon = v;
        }
        if (colColor != null && colColor < row.length) {
          final v = row[colColor].trim();
          if (v.isNotEmpty) rawColor = v;
        }
      } else {
        if (row.length >= 4) {
          catType = _parseCatType(row[0]);
          rawParent = row[1];
          rawSub = row[2];
          rawFull = row[3];
        } else if (row.length == 3) {
          if (_isCatType(row[0])) {
            catType = _parseCatType(row[0]);
            rawParent = row[1];
            rawSub = row[2];
          } else {
            rawParent = row[0];
            rawSub = row[1];
            rawFull = row[2];
          }
        } else if (row.length == 2) {
          if (_isCatType(row[0])) {
            catType = _parseCatType(row[0]);
            rawFull = row[1];
          } else {
            rawParent = row[0];
            rawSub = row[1];
          }
        } else if (row.length == 1) {
          rawFull = row[0];
        }
      }

      String? parentName;
      String subcategoryName = '';

      if (rawParent.isNotEmpty && rawSub.isNotEmpty) {
        parentName = rawParent;
        subcategoryName = rawSub;
      } else if (rawParent.isNotEmpty && rawSub.isEmpty) {
        final split = _splitCategoryPath(rawParent);
        if (split != null) {
          parentName = split.parent;
          subcategoryName = split.sub;
        } else {
          subcategoryName = rawParent;
        }
      } else if (rawParent.isEmpty && rawSub.isNotEmpty) {
        final split = _splitCategoryPath(rawSub);
        if (split != null) {
          parentName = split.parent;
          subcategoryName = split.sub;
        } else {
          subcategoryName = rawSub;
        }
      } else if (rawFull.isNotEmpty) {
        final split = _splitCategoryPath(rawFull);
        if (split != null) {
          parentName = split.parent;
          subcategoryName = split.sub;
        } else {
          subcategoryName = rawFull;
        }
      }

      final cleanSub = subcategoryName.replaceAll('"', '').trim();
      final cleanParent = parentName?.replaceAll('"', '').trim();
      if (cleanSub.isEmpty) continue;

      if (cleanParent != null && cleanParent.isNotEmpty) {
        final parentLower = cleanParent.toLowerCase();
        if (!existingPaths.contains(parentLower)) {
          newCats.add(CategoryItem(name: cleanParent, parent: null, type: catType));
          existingPaths.add(parentLower);
        }
        final subItem = CategoryItem(
          name: cleanSub,
          parent: cleanParent,
          type: catType,
          icon: rawIcon,
          color: rawColor,
        );
        final subLower = subItem.path.toLowerCase();
        if (!existingPaths.contains(subLower)) {
          newCats.add(subItem);
          existingPaths.add(subLower);
        } else {
          skippedCount++;
        }
      } else {
        final topItem = CategoryItem(
          name: cleanSub,
          parent: null,
          type: catType,
          icon: rawIcon,
          color: rawColor,
        );
        final topLower = topItem.path.toLowerCase();
        if (!existingPaths.contains(topLower)) {
          newCats.add(topItem);
          existingPaths.add(topLower);
        } else {
          skippedCount++;
        }
      }
    }

    return (newCats: newCats, skippedCount: skippedCount);
  }

  static ({String parent, String sub})? _splitCategoryPath(String text) {
    const seps = [kCategorySep, ' › ', ' > ', ' / ', ' : ', ':', '/', '>'];
    for (final sep in seps) {
      if (text.contains(sep)) {
        final parts = text.split(sep);
        if (parts.length >= 2) {
          final p = parts.first.trim();
          final s = parts.sublist(1).join(kCategorySep).trim();
          if (p.isNotEmpty && s.isNotEmpty) {
            return (parent: p, sub: s);
          }
        }
      }
    }
    return null;
  }

  static String _parseCatType(String text) {
    final lower = removeDiacritics(text.trim()).toLowerCase();
    if (lower.contains('rec') ||
        lower.contains('inc') ||
        lower.contains('cred') ||
        lower == 'c' ||
        lower == 'r' ||
        lower == '+') {
      return 'Receita';
    }
    return 'Despesa';
  }

  static bool _isCatType(String text) {
    final lower = removeDiacritics(text.trim()).toLowerCase();
    return lower == 'despesa' ||
        lower == 'receita' ||
        lower == 'expense' ||
        lower == 'income' ||
        lower == 'd' ||
        lower == 'r';
  }
}

class AccountCSVExporter {
  static String generateCSV(List<Account> accounts) {
    final lines = <String>[
      '"ID";"Nome";"Tipo";"Saldo Inicial";"Moeda";"Favorita";"Inativa";"Entidade";"Código Banco";"Agência";"Número Conta";"Observações";"Saldo Mínimo";"Logo";"Dia Fechamento";"Dia Vencimento";"Conta Pagamento Fatura";"Atalhos Carteira"',
    ];

    for (final acc in accounts) {
      final idEsc = _escapeCSV(acc.id);
      final nameEsc = _escapeCSV(acc.name);
      final typeEsc = _escapeCSV(acc.type);
      final openingEsc = _formatCSVAmount(acc.opening);
      final currencyEsc = _escapeCSV(acc.effectiveCurrency);
      final favEsc = acc.favorite == true ? 'Sim' : 'Não';
      final inactEsc = acc.inactive == true ? 'Sim' : 'Não';
      final businessEsc = _escapeCSV(acc.business ?? '');
      final bankCodeEsc = _escapeCSV(acc.bankCode ?? '');
      final agencyEsc = _escapeCSV(acc.agency ?? '');
      final accNumEsc = _escapeCSV(acc.accountNumber ?? '');
      final commentsEsc = _escapeCSV(acc.comments ?? '');
      final minBalEsc = acc.minBalance != null ? _formatCSVAmount(acc.minBalance!) : '';
      final logoEsc = _escapeCSV(acc.logo ?? '');
      final closeDayEsc = acc.card?.closeDay != null ? acc.card!.closeDay.toString() : '';
      final dueDayEsc = acc.card?.dueDay != null ? acc.card!.dueDay.toString() : '';
      final payEsc = _escapeCSV(acc.card?.pay ?? '');
      final aliasesEsc = _escapeCSV((acc.walletAliases ?? const []).join(', '));

      lines.add(
        '"$idEsc";"$nameEsc";"$typeEsc";"$openingEsc";"$currencyEsc";"$favEsc";"$inactEsc";"$businessEsc";"$bankCodeEsc";"$agencyEsc";"$accNumEsc";"$commentsEsc";"$minBalEsc";"$logoEsc";"$closeDayEsc";"$dueDayEsc";"$payEsc";"$aliasesEsc"',
      );
    }

    return '\uFEFF${lines.join('\r\n')}';
  }
}

class AccountCSVImporter {
  static ({
    List<Account> newAccounts,
    List<Account> updatedAccounts,
    int skippedCount,
  }) parse({
    required String content,
    required List<Account> existingAccounts,
  }) {
    final rawLines = content
        .replaceAll('\uFEFF', '')
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    if (rawLines.isEmpty) {
      return (newAccounts: [], updatedAccounts: [], skippedCount: 0);
    }

    final delimiter = _detectCsvDelimiter(rawLines[0]);
    final records = rawLines.map((line) => _parseCsvLine(line, delimiter)).toList();
    if (records.isEmpty) {
      return (newAccounts: [], updatedAccounts: [], skippedCount: 0);
    }

    final headers = records[0].map((h) => removeDiacritics(h.trim().toLowerCase())).toList();
    int? findCol(List<String> candidates) {
      for (final c in candidates) {
        final idx = headers.indexOf(c);
        if (idx != -1) return idx;
      }
      return null;
    }

    final idCol = findCol(['id', 'codigo', 'cod']);
    final nameCol = findCol(['nome', 'conta', 'name', 'descricao', 'titulo']);
    final typeCol = findCol(['tipo', 'type']);
    final openingCol = findCol(['saldo inicial', 'opening', 'saldo']);
    final currencyCol = findCol(['moeda', 'currency']);
    final favCol = findCol(['favorita', 'favorito', 'favorite']);
    final inactCol = findCol(['inativa', 'inativo', 'inactive']);
    final businessCol = findCol(['entidade', 'business', 'empresa']);
    final bankCodeCol = findCol(['codigo banco', 'banco', 'bankcode']);
    final agencyCol = findCol(['agencia', 'agency']);
    final accNumCol = findCol(['numero conta', 'num conta', 'conta corrente', 'accountnumber']);
    final commentsCol = findCol(['observacoes', 'observacao', 'nota', 'notas', 'comments', 'obs']);
    final minBalCol = findCol(['saldo minimo', 'minbalance']);
    final logoCol = findCol(['logo', 'icone']);
    final closeDayCol = findCol(['dia fechamento', 'fechamento', 'closeday']);
    final dueDayCol = findCol(['dia vencimento', 'vencimento', 'dueday']);
    final payCol = findCol(['conta pagamento fatura', 'conta pagamento', 'pagamento fatura', 'pay']);
    final aliasesCol = findCol(['atalhos carteira', 'atalhos', 'walletaliases', 'aliases']);

    final newAccounts = <Account>[];
    final updatedAccounts = <Account>[];
    int skippedCount = 0;

    final existingMapById = {for (final a in existingAccounts) a.id: a};
    final existingMapByName = {for (final a in existingAccounts) a.name.trim().toLowerCase(): a};

    String getVal(List<String> row, int? col) {
      if (col == null || col < 0 || col >= row.length) return '';
      return row[col].trim();
    }

    for (int i = 1; i < records.length; i++) {
      final row = records[i];
      if (row.isEmpty || row.every((c) => c.trim().isEmpty)) {
        continue;
      }

      final rawName = getVal(row, nameCol);
      if (rawName.isEmpty) {
        skippedCount++;
        continue;
      }

      final rawId = getVal(row, idCol);
      final rawType = getVal(row, typeCol);
      final rawOpening = getVal(row, openingCol);
      final rawCurrency = getVal(row, currencyCol);
      final rawFav = getVal(row, favCol);
      final rawInact = getVal(row, inactCol);
      final rawBusiness = getVal(row, businessCol);
      final rawBankCode = getVal(row, bankCodeCol);
      final rawAgency = getVal(row, agencyCol);
      final rawAccNum = getVal(row, accNumCol);
      final rawComments = getVal(row, commentsCol);
      final rawMinBal = getVal(row, minBalCol);
      final rawLogo = getVal(row, logoCol);
      final rawCloseDay = getVal(row, closeDayCol);
      final rawDueDay = getVal(row, dueDayCol);
      final rawPay = getVal(row, payCol);
      final rawAliases = getVal(row, aliasesCol);

      final effectiveType = rawType.isNotEmpty ? rawType : 'Corrente';
      final effectiveOpening = parseAmountCents(rawOpening) ?? 0;
      final effectiveCurrency = _normalizeSupportedCurrencyCode(rawCurrency) ?? 'BRL';
      final isFav = rawFav.toLowerCase() == 'sim' || rawFav.toLowerCase() == 'true' || rawFav == '1';
      final isInact = rawInact.toLowerCase() == 'sim' || rawInact.toLowerCase() == 'true' || rawInact == '1';
      final minBal = rawMinBal.isNotEmpty ? parseAmountCents(rawMinBal) : null;

      CardConfig? cardConfig;
      final closeDayInt = int.tryParse(rawCloseDay);
      final dueDayInt = int.tryParse(rawDueDay);
      if (effectiveType == kCardType || closeDayInt != null || dueDayInt != null || rawPay.isNotEmpty) {
        cardConfig = CardConfig(
          closeDay: closeDayInt ?? 1,
          dueDay: dueDayInt ?? 10,
          pay: rawPay,
        );
      }

      List<String>? aliases;
      if (rawAliases.isNotEmpty) {
        aliases = rawAliases.split(',').map((a) => a.trim()).where((a) => a.isNotEmpty).toList();
      }

      // Check if updating existing or creating new
      Account? existing;
      if (rawId.isNotEmpty && existingMapById.containsKey(rawId)) {
        existing = existingMapById[rawId];
      } else if (existingMapByName.containsKey(rawName.toLowerCase())) {
        existing = existingMapByName[rawName.toLowerCase()];
      }

      if (existing != null) {
        final updated = Account(
          id: existing.id,
          name: rawName,
          type: effectiveType,
          opening: effectiveOpening,
          currency: effectiveCurrency,
          favorite: isFav,
          inactive: isInact,
          business: rawBusiness.isNotEmpty ? rawBusiness : existing.business,
          bankCode: rawBankCode.isNotEmpty ? rawBankCode : existing.bankCode,
          agency: rawAgency.isNotEmpty ? rawAgency : existing.agency,
          accountNumber: rawAccNum.isNotEmpty ? rawAccNum : existing.accountNumber,
          comments: rawComments.isNotEmpty ? rawComments : existing.comments,
          minBalance: minBal ?? existing.minBalance,
          logo: rawLogo.isNotEmpty ? rawLogo : existing.logo,
          card: cardConfig ?? existing.card,
          invoices: existing.invoices,
          walletAliases: aliases ?? existing.walletAliases,
        );
        updatedAccounts.add(updated);
      } else {
        final newId = rawId.isNotEmpty ? rawId : uid();
        final created = Account(
          id: newId,
          name: rawName,
          type: effectiveType,
          opening: effectiveOpening,
          currency: effectiveCurrency,
          favorite: isFav,
          inactive: isInact,
          business: rawBusiness.isNotEmpty ? rawBusiness : null,
          bankCode: rawBankCode.isNotEmpty ? rawBankCode : null,
          agency: rawAgency.isNotEmpty ? rawAgency : null,
          accountNumber: rawAccNum.isNotEmpty ? rawAccNum : null,
          comments: rawComments.isNotEmpty ? rawComments : null,
          minBalance: minBal,
          logo: rawLogo.isNotEmpty ? rawLogo : null,
          card: cardConfig,
          walletAliases: aliases,
        );
        newAccounts.add(created);
        existingMapById[newId] = created;
        existingMapByName[rawName.toLowerCase()] = created;
      }
    }

    return (
      newAccounts: newAccounts,
      updatedAccounts: updatedAccounts,
      skippedCount: skippedCount,
    );
  }
}

class QIFImporter {
  static ({
    List<Transaction> newTxs,
    List<Account> newAccounts,
    List<CategoryItem> newCats,
    int skippedCount,
  }) parse({
    required String content,
    String? targetAccountId,
    required List<Account> existingAccounts,
    required List<CategoryItem> existingCats,
    required List<Transaction> existingTxs,
  }) {
    final lines = content.split(RegExp(r'\r?\n'));
    final newTxs = <Transaction>[];
    final newAccounts = <Account>[];
    final newCats = <CategoryItem>[];
    final allAccounts = List<Account>.from(existingAccounts);
    final allCats = List<CategoryItem>.from(existingCats);
    int skipped = 0;

    final seenKeys = existingTxs
        .map((t) => '${t.acc}|${t.date}|${t.amt}|${t.payee.toLowerCase()}')
        .toSet();
    final knownCatPaths = existingCats.map((c) => c.path).toSet();

    var preScanSection = '';
    var preAccName = '';
    var preAccType = 'Corrente';
    var detectedQIFType = '';

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('!')) {
        preScanSection = line;
        final uSec = line.toUpperCase();
        if (uSec.startsWith('!TYPE:')) {
          detectedQIFType = uSec.substring(6).trim();
        }
        continue;
      }
      final prefix = line[0];
      final value = line.substring(1).trim();
      if (prefix == '^') {
        if (preScanSection.toUpperCase().startsWith('!ACCOUNT') &&
            preAccName.isNotEmpty) {
          if (!allAccounts.any((a) => cmpPt(a.name, preAccName) == 0)) {
            final newAcc = Account(
              id: uid(),
              name: preAccName,
              type: preAccType,
              opening: 0,
            );
            newAccounts.add(newAcc);
            allAccounts.add(newAcc);
          }
        }
        preAccName = '';
        preAccType = 'Corrente';
      } else if (preScanSection.toUpperCase().startsWith('!ACCOUNT')) {
        if (prefix == 'N') {
          preAccName = value;
        } else if (prefix == 'T') {
          final uType = value.toUpperCase();
          if (uType.contains('CCARD')) {
            preAccType = kCardType;
          } else if (uType.contains('CASH')) {
            preAccType = 'Dinheiro';
          } else if (uType.contains('INVST')) {
            preAccType = 'Investimento';
          } else {
            preAccType = 'Corrente';
          }
        }
      } else if (prefix == 'L') {
        if (value.startsWith('[') && value.endsWith(']')) {
          final peerName = value.substring(1, value.length - 1).trim();
          if (peerName.isNotEmpty &&
              !allAccounts.any((a) => cmpPt(a.name, peerName) == 0)) {
            final lower = removeDiacritics(peerName).toLowerCase();
            String accType = 'Corrente';
            if (lower.contains('cartao') ||
                lower.contains('card') ||
                lower.contains('credito')) {
              accType = kCardType;
            } else if (lower.contains('poupanca')) {
              accType = 'Poupança';
            } else if (lower.contains('invest')) {
              accType = 'Investimento';
            } else if (lower.contains('dinheiro')) {
              accType = 'Dinheiro';
            }
            final newAcc = Account(
              id: uid(),
              name: peerName,
              type: accType,
              opening: 0,
            );
            newAccounts.add(newAcc);
            allAccounts.add(newAcc);
          }
        }
      }
    }

    if (allAccounts.isEmpty) {
      String defaultName = 'Conta Corrente';
      String defaultType = 'Corrente';
      if (detectedQIFType.contains('CCARD')) {
        defaultName = 'Cartão de Crédito';
        defaultType = kCardType;
      } else if (detectedQIFType.contains('CASH')) {
        defaultName = 'Dinheiro';
        defaultType = 'Dinheiro';
      }
      final defaultAcc = Account(
        id: targetAccountId ?? uid(),
        name: defaultName,
        type: defaultType,
        opening: 0,
      );
      newAccounts.add(defaultAcc);
      allAccounts.add(defaultAcc);
    }

    var currentAccId = (targetAccountId != null &&
            allAccounts.any((a) => a.id == targetAccountId))
        ? targetAccountId
        : (allAccounts.isNotEmpty ? allAccounts.first.id : uid());

    var currentSection = '';
    var qDate = '';
    var qAmt = 0;
    var qAmtSet = false;
    var qPayee = '';
    var qMemo = '';
    var qCat = '';
    var qRec = false;
    var qAccName = '';
    var qAccType = 'Corrente';
    final qSplits = <({String cat, int? amt, String memo})>[];
    var qCurSplitCat = '';
    var qCurSplitMemo = '';
    int? qCurSplitAmt;

    void flushCurrentQifSplit() {
      if (qCurSplitCat.isNotEmpty ||
          qCurSplitMemo.isNotEmpty ||
          qCurSplitAmt != null) {
        qSplits.add((
          cat: qCurSplitCat,
          amt: qCurSplitAmt,
          memo: qCurSplitMemo,
        ));
        qCurSplitCat = '';
        qCurSplitMemo = '';
        qCurSplitAmt = null;
      }
    }

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('!')) {
        currentSection = line;
        continue;
      }
      final prefix = line[0];
      final value = line.substring(1).trim();

      if (prefix == '^') {
        if (currentSection.toUpperCase().startsWith('!ACCOUNT')) {
          if (qAccName.isNotEmpty) {
            Account? matched;
            for (final a in allAccounts) {
              if (cmpPt(a.name, qAccName) == 0) {
                matched = a;
                break;
              }
            }
            if (matched != null) {
              currentAccId = matched.id;
            } else {
              final newId = uid();
              final newAcc = Account(
                id: newId,
                name: qAccName,
                type: qAccType,
                opening: 0,
              );
              newAccounts.add(newAcc);
              allAccounts.add(newAcc);
              currentAccId = newId;
            }
          }
          qAccName = '';
          qAccType = 'Corrente';
        } else {
          flushCurrentQifSplit();
          final validQifSplits = qSplits.where((s) => s.amt != null).toList();
          if (!qAmtSet && validQifSplits.length >= 2) {
            qAmt = validQifSplits.fold<int>(0, (acc, s) => acc + (s.amt ?? 0));
            qAmtSet = true;
          }
          if (qDate.isNotEmpty && qAmtSet) {
            final finalPayee = qPayee.isEmpty ? 'Lançamento QIF' : qPayee;
            var finalCat = qCat;

            bool isTransfer = false;
            String? transferPeerId;
            if (finalCat.startsWith('[') && finalCat.endsWith(']')) {
              final peerName =
                  finalCat.substring(1, finalCat.length - 1).trim();
              for (final a in allAccounts) {
                if (cmpPt(a.name, peerName) == 0) {
                  isTransfer = true;
                  transferPeerId = a.id;
                  finalCat = 'Transferência: ${a.name}';
                  break;
                }
              }
            }

            List<TransactionSplit>? builtSplits;
            if (!isTransfer && validQifSplits.length >= 2) {
              final splitSum =
                  validQifSplits.fold<int>(0, (acc, s) => acc + (s.amt ?? 0));
              if (splitSum == qAmt) {
                builtSplits = [
                  for (final vs in validQifSplits)
                    TransactionSplit(
                      cat: vs.cat.isEmpty
                          ? ((vs.amt ?? 0) < 0 ? 'Outros' : 'Outras Rendas')
                          : _normalizeImportCategoryString(vs.cat),
                      amt: vs.amt!,
                      memo: vs.memo,
                    ),
                ];
                finalCat = kSplitCategoryLabel;
              }
            }

            if (finalCat.isEmpty) {
              finalCat = qAmt < 0 ? 'Outros' : 'Outras Rendas';
            }
            if (!isTransfer && builtSplits == null) {
              finalCat = _normalizeImportCategoryString(finalCat);
            }

            void ensureCatRegistered(String catPath, int amtSign) {
              if (catPath.isEmpty || catPath == kSplitCategoryLabel) return;
              final catType = amtSign < 0 ? 'Despesa' : 'Receita';
              final parts = catPath.split(kCategorySep);
              if (parts.length > 1) {
                final parent = parts.first.trim();
                final sub = parts.last.trim();
                if (!knownCatPaths.contains(parent)) {
                  final parentCat =
                      CategoryItem(name: parent, parent: null, type: catType);
                  newCats.add(parentCat);
                  allCats.add(parentCat);
                  knownCatPaths.add(parent);
                }
                if (!knownCatPaths.contains(catPath)) {
                  final subCat =
                      CategoryItem(name: sub, parent: parent, type: catType);
                  newCats.add(subCat);
                  allCats.add(subCat);
                  knownCatPaths.add(catPath);
                }
              } else {
                if (!knownCatPaths.contains(catPath)) {
                  final topCat =
                      CategoryItem(name: catPath, parent: null, type: catType);
                  newCats.add(topCat);
                  allCats.add(topCat);
                  knownCatPaths.add(catPath);
                }
              }
            }

            if (!isTransfer) {
              if (builtSplits != null) {
                for (final bs in builtSplits) {
                  ensureCatRegistered(bs.cat, bs.amt);
                }
              } else if (finalCat.isNotEmpty) {
                ensureCatRegistered(finalCat, qAmt);
              }
            }

            final dupKey =
                '$currentAccId|$qDate|$qAmt|${finalPayee.toLowerCase()}';
            if (seenKeys.contains(dupKey)) {
              skipped++;
            } else {
              seenKeys.add(dupKey);
              newTxs.add(
                Transaction(
                  id: uid(),
                  acc: currentAccId,
                  peer: transferPeerId,
                  date: qDate,
                  payee: finalPayee,
                  cat: finalCat,
                  memo: qMemo,
                  amt: qAmt,
                  rec: qRec,
                  xfer: isTransfer ? 'xfer' : null,
                  splits: builtSplits,
                ),
              );
            }
          }
          qDate = '';
          qAmt = 0;
          qAmtSet = false;
          qPayee = '';
          qMemo = '';
          qCat = '';
          qRec = false;
          qSplits.clear();
          qCurSplitCat = '';
          qCurSplitMemo = '';
          qCurSplitAmt = null;
        }
        continue;
      }

      if (currentSection.toUpperCase().startsWith('!ACCOUNT')) {
        if (prefix == 'N') {
          qAccName = value;
        } else if (prefix == 'T') {
          final uType = value.toUpperCase();
          if (uType.contains('CCARD')) {
            qAccType = kCardType;
          } else if (uType.contains('CASH')) {
            qAccType = 'Dinheiro';
          } else if (uType.contains('INVST')) {
            qAccType = 'Investimento';
          } else {
            qAccType = 'Corrente';
          }
        }
      } else {
        switch (prefix) {
          case 'D':
            final parsed = parseDateString(value);
            if (parsed != null) qDate = parsed;
            break;
          case 'T':
          case 'U':
            final cents = parseAmountCents(value);
            if (cents != null) {
              qAmt = cents;
              qAmtSet = true;
            }
            break;
          case 'P':
            qPayee = value;
            break;
          case 'M':
            qMemo = value;
            break;
          case 'L':
            qCat = _normalizeImportCategoryString(value);
            break;
          case 'S':
            flushCurrentQifSplit();
            qCurSplitCat = _normalizeImportCategoryString(value);
            break;
          case 'E':
            qCurSplitMemo = value;
            break;
          case r'$':
            qCurSplitAmt = parseAmountCents(value);
            break;
          case 'C':
            final uVal = value.toUpperCase();
            qRec = uVal == 'X' || uVal == 'C' || uVal == '*' || uVal == 'R';
            break;
        }
      }
    }

    return (
      newTxs: newTxs,
      newAccounts: newAccounts,
      newCats: newCats,
      skippedCount: skipped,
    );
  }
}

// MARK: - Mobile Inbox Importer (OpenMoney Coletor .json)

class MobileInboxImportItem {
  final String txId;
  final String accountName;
  final String currency;
  final String date;
  final String payee;
  final String cat;
  final String memo;
  final int amt;
  final bool rec;

  const MobileInboxImportItem({
    required this.txId,
    required this.accountName,
    this.currency = 'BRL',
    required this.date,
    required this.payee,
    required this.cat,
    required this.memo,
    required this.amt,
    required this.rec,
  });
}

class MobileInboxImportResult {
  final List<MobileInboxImportItem> items;
  final int skippedCount;
  final int newCatsCount;
  final String source;

  const MobileInboxImportResult({
    required this.items,
    this.skippedCount = 0,
    this.newCatsCount = 0,
    this.source = 'OpenMoney Coletor Mobile',
  });
}

class MobileInboxItem {
  final String? id;
  final String acc;
  final String? peer;
  final String date;
  final String payee;
  final String cat;
  final String? memo;
  final int amt;
  final bool? rec;
  final String? xfer;
  final String? receiptThumb;

  const MobileInboxItem({
    this.id,
    required this.acc,
    this.peer,
    required this.date,
    required this.payee,
    required this.cat,
    this.memo,
    required this.amt,
    this.rec,
    this.xfer,
    this.receiptThumb,
  });

  factory MobileInboxItem.fromJson(Map<String, dynamic> json) {
    int parsedAmt = 0;
    final rawAmt = json['amt'];
    if (rawAmt is int) {
      parsedAmt = rawAmt;
    } else if (rawAmt is num) {
      parsedAmt = rawAmt.round();
    } else if (rawAmt is String) {
      parsedAmt = int.tryParse(rawAmt) ?? (parseAmountCents(rawAmt) ?? 0);
    }

    return MobileInboxItem(
      id: json['id']?.toString(),
      acc: (json['acc'] ?? '').toString(),
      peer: json['peer']?.toString(),
      date: (json['date'] ?? todayISO()).toString(),
      payee: (json['payee'] ?? 'Lançamento').toString(),
      cat: (json['cat'] ?? '').toString(),
      memo: json['memo']?.toString(),
      amt: parsedAmt,
      rec: json['rec'] is bool ? json['rec'] as bool : null,
      xfer: json['xfer']?.toString(),
      receiptThumb: json['receiptThumb']?.toString(),
    );
  }
}

class MobileInboxImporter {
  static ({
    List<Transaction> newTxs,
    List<CategoryItem> newCats,
    int skippedCount,
  }) parse({
    required Uint8List bytes,
    required List<Account> existingAccounts,
    required List<CategoryItem> existingCats,
    required List<Transaction> existingTxs,
  }) {
    final content = readTextBytesWithEncoding(bytes).replaceAll('\uFEFF', '').trim();
    final items = <MobileInboxItem>[];

    try {
      final decoded = jsonDecode(content);
      if (decoded is Map<String, dynamic>) {
        final rawTxs = decoded['txs'];
        if (rawTxs is List) {
          for (final el in rawTxs) {
            if (el is Map<String, dynamic>) {
              items.add(MobileInboxItem.fromJson(el));
            }
          }
        }
      } else if (decoded is List) {
        for (final el in decoded) {
          if (el is Map<String, dynamic>) {
            items.add(MobileInboxItem.fromJson(el));
          }
        }
      }
    } catch (_) {
      return (newTxs: [], newCats: [], skippedCount: 0);
    }

    final newTxs = <Transaction>[];
    final newCats = <CategoryItem>[];
    final knownCatPaths = existingCats.map((c) => c.path.toLowerCase()).toSet();
    int skippedCount = 0;

    final existingIdSet = existingTxs.map((t) => t.id).toSet();

    for (final item in items) {
      final txId = (item.id != null && item.id!.isNotEmpty) ? item.id! : uid();

      if (existingIdSet.contains(txId)) {
        skippedCount++;
        continue;
      }

      final cleanPayeeLower = item.payee.trim().toLowerCase();
      final isDuplicate = existingTxs.any((existing) =>
          existing.acc == item.acc &&
          existing.date == item.date &&
          existing.payee.trim().toLowerCase() == cleanPayeeLower &&
          existing.amt == item.amt &&
          existing.cat == item.cat);
      if (isDuplicate) {
        skippedCount++;
        continue;
      }

      Account? targetAcc;
      for (final a in existingAccounts) {
        if (a.id == item.acc) {
          targetAcc = a;
          break;
        }
      }
      if (targetAcc == null) {
        for (final a in existingAccounts) {
          if (cmpPt(a.name, item.acc) == 0) {
            targetAcc = a;
            break;
          }
        }
      }
      if (targetAcc == null) {
        for (final a in existingAccounts) {
          if (!a.isInactive) {
            targetAcc = a;
            break;
          }
        }
      }

      final finalAccId = targetAcc?.id ?? item.acc;

      var catPath = item.cat.trim();
      if (!catPath.startsWith('Transferência:')) {
        catPath = _normalizeImportCategoryString(catPath);
      }

      if (catPath.isNotEmpty && !knownCatPaths.contains(catPath.toLowerCase())) {
        final catType = item.amt >= 0 ? 'Receita' : 'Despesa';
        final parts = catPath.split(kCategorySep);
        final CategoryItem createdCat;
        if (parts.length > 1) {
          final parent = parts.first.trim();
          final sub = parts.last.trim();
          if (!knownCatPaths.contains(parent.toLowerCase())) {
            final parentCat =
                CategoryItem(name: parent, parent: null, type: catType);
            newCats.add(parentCat);
            knownCatPaths.add(parent.toLowerCase());
          }
          createdCat = CategoryItem(name: sub, parent: parent, type: catType);
        } else {
          createdCat = CategoryItem(name: catPath, parent: null, type: catType);
        }
        newCats.add(createdCat);
        knownCatPaths.add(createdCat.path.toLowerCase());
      }

      String? ik;
      if (targetAcc != null &&
          targetAcc.type == kCardType &&
          targetAcc.card != null) {
        ik = invKeyFor(targetAcc.card!, item.date);
      }

      var memo = item.memo ?? '';
      if (item.receiptThumb != null && item.receiptThumb!.isNotEmpty) {
        if (!memo.contains('Comprovante')) {
          memo = memo.isEmpty
              ? '[Comprovante Digitalizado]'
              : '$memo [Comprovante Digitalizado]';
        }
      }

      final rec = item.rec ?? (item.date.compareTo(todayISO()) <= 0);

      final tx = Transaction(
        id: txId,
        acc: finalAccId,
        peer: item.peer,
        date: item.date,
        payee: item.payee,
        cat: catPath,
        memo: memo,
        amt: item.amt,
        rec: rec,
        xfer: item.xfer,
        ik: ik,
      );

      newTxs.add(tx);
      existingIdSet.add(txId);
    }

    return (
      newTxs: newTxs,
      newCats: newCats,
      skippedCount: skippedCount,
    );
  }
}
