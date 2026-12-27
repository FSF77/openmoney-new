import 'dart:math';
import 'investment_models.dart';
import 'pj_simples_models.dart';
import 'tax_models.dart';
export 'investment_models.dart';
export 'pj_simples_models.dart';
export 'tax_models.dart';

const String kCardType = 'Cartão de crédito';
const String kCategorySep = ' › ';
const String kSplitCategoryLabel = 'Múltiplas categorias';
const List<String> kAccountTypes = [
  'Corrente',
  'Poupança',
  'Caixinha',
  'Cofrinhos',
  'Cartão de crédito',
  'Investimento',
  'Dinheiro',
];

bool isSavingsOrReserveAccountType(String type) =>
    type == 'Poupança' || type == 'Caixinha' || type == 'Cofrinhos';

class CurrencyMeta {
  final String code;
  final String symbol;
  final String name;
  final String flag;
  final int decimals;

  const CurrencyMeta({
    required this.code,
    required this.symbol,
    required this.name,
    required this.flag,
    this.decimals = 2,
  });
}

const List<CurrencyMeta> kSupportedCurrencies = [
  CurrencyMeta(code: 'BRL', symbol: 'R\$', name: 'Real Brasileiro', flag: '🇧🇷', decimals: 2),
  CurrencyMeta(code: 'USD', symbol: 'US\$', name: 'Dólar Americano', flag: '🇺🇸', decimals: 2),
  CurrencyMeta(code: 'EUR', symbol: '€', name: 'Euro', flag: '🇪🇺', decimals: 2),
  CurrencyMeta(code: 'CAD', symbol: 'C\$', name: 'Dólar Canadense', flag: '🇨🇦', decimals: 2),
  CurrencyMeta(code: 'AUD', symbol: 'A\$', name: 'Dólar Australiano', flag: '🇦🇺', decimals: 2),
  CurrencyMeta(code: 'GBP', symbol: '£', name: 'Libra Esterlina', flag: '🇬🇧', decimals: 2),
  CurrencyMeta(code: 'PYG', symbol: '₲', name: 'Guarani Paraguaio', flag: '🇵🇾', decimals: 0),
  CurrencyMeta(code: 'ARS', symbol: 'ARS\$', name: 'Peso Argentino', flag: '🇦🇷', decimals: 2),
  CurrencyMeta(code: 'UYU', symbol: '\$U', name: 'Peso Uruguaio', flag: '🇺🇾', decimals: 2),
  CurrencyMeta(code: 'CHF', symbol: 'CHF', name: 'Franco Suíço', flag: '🇨🇭', decimals: 2),
  CurrencyMeta(code: 'CLP', symbol: 'CLP\$', name: 'Peso Chileno', flag: '🇨🇱', decimals: 0),
];

CurrencyMeta currencyMetaFor(String? code) {
  if (code == null || code.trim().isEmpty) {
    return kSupportedCurrencies[0]; // BRL
  }
  final upper = code.trim().toUpperCase();
  for (final c in kSupportedCurrencies) {
    if (c.code == upper) return c;
  }
  return CurrencyMeta(
    code: upper,
    symbol: upper,
    name: upper,
    flag: '🌐',
    decimals: 2,
  );
}

const Map<String, double> kFallbackRatesBrl = {
  'BRL': 1.0,
  'USD': 5.7512,
  'EUR': 6.2130,
  'CAD': 4.1205,
  'AUD': 3.7840,
  'GBP': 7.4210,
  'PYG': 0.000735,
  'ARS': 0.005820,
  'UYU': 0.134500,
  'CHF': 6.5510,
  'CLP': 0.005950,
};

class CurrencyRateInfo {
  final double rate;
  final bool manual;
  final String updatedAt;
  final String source;

  const CurrencyRateInfo({
    required this.rate,
    this.manual = false,
    required this.updatedAt,
    this.source = 'AwesomeAPI',
  });

  factory CurrencyRateInfo.fromJson(Map<String, dynamic> json) {
    return CurrencyRateInfo(
      rate: (json['rate'] as num?)?.toDouble() ?? 1.0,
      manual: json['manual'] as bool? ?? false,
      updatedAt: json['updatedAt'] as String? ?? '',
      source: json['source'] as String? ?? 'AwesomeAPI',
    );
  }

  Map<String, dynamic> toJson() => {
        'rate': rate,
        if (manual) 'manual': manual,
        'updatedAt': updatedAt,
        'source': source,
      };

  CurrencyRateInfo copyWith({
    double? rate,
    bool? manual,
    String? updatedAt,
    String? source,
  }) {
    return CurrencyRateInfo(
      rate: rate ?? this.rate,
      manual: manual ?? this.manual,
      updatedAt: updatedAt ?? this.updatedAt,
      source: source ?? this.source,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CurrencyRateInfo &&
          rate == other.rate &&
          manual == other.manual &&
          updatedAt == other.updatedAt &&
          source == other.source;

  @override
  int get hashCode => Object.hash(rate, manual, updatedAt, source);
}

class CardConfig {
  int closeDay;
  int dueDay;
  String pay;

  CardConfig({
    required this.closeDay,
    required this.dueDay,
    required this.pay,
  });

  factory CardConfig.fromJson(Map<String, dynamic> json) {
    return CardConfig(
      closeDay: (json['closeDay'] as num?)?.toInt() ?? 1,
      dueDay: (json['dueDay'] as num?)?.toInt() ?? 10,
      pay: json['pay'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'closeDay': closeDay,
        'dueDay': dueDay,
        'pay': pay,
      };

  CardConfig copyWith({int? closeDay, int? dueDay, String? pay}) {
    return CardConfig(
      closeDay: closeDay ?? this.closeDay,
      dueDay: dueDay ?? this.dueDay,
      pay: pay ?? this.pay,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CardConfig &&
          closeDay == other.closeDay &&
          dueDay == other.dueDay &&
          pay == other.pay;

  @override
  int get hashCode => Object.hash(closeDay, dueDay, pay);
}

class InvoiceInfo {
  String close;
  String due;
  String pay;
  bool? manual;

  InvoiceInfo({
    required this.close,
    required this.due,
    required this.pay,
    this.manual,
  });

  factory InvoiceInfo.fromJson(Map<String, dynamic> json) {
    return InvoiceInfo(
      close: json['close'] as String? ?? '',
      due: json['due'] as String? ?? '',
      pay: json['pay'] as String? ?? '',
      manual: json['manual'] as bool?,
    );
  }

  Map<String, dynamic> toJson() => {
        'close': close,
        'due': due,
        'pay': pay,
        if (manual != null) 'manual': manual,
      };

  InvoiceInfo copyWith({
    String? close,
    String? due,
    String? pay,
    bool? manual,
  }) {
    return InvoiceInfo(
      close: close ?? this.close,
      due: due ?? this.due,
      pay: pay ?? this.pay,
      manual: manual ?? this.manual,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is InvoiceInfo &&
          close == other.close &&
          due == other.due &&
          pay == other.pay &&
          manual == other.manual;

  @override
  int get hashCode => Object.hash(close, due, pay, manual);
}

class Account {
  String id;
  String name;
  String type;
  int opening;
  CardConfig? card;
  Map<String, InvoiceInfo>? invoices;
  bool? inactive;
  bool? favorite;
  String? business;
  String? bankCode;
  String? agency;
  String? accountNumber;
  String? comments;
  int? minBalance;
  String? logo;
  List<String>? walletAliases;
  String? currency;
  bool? isForeignCustody;

  Account({
    required this.id,
    required this.name,
    required this.type,
    required this.opening,
    this.card,
    this.invoices,
    this.inactive,
    this.favorite,
    this.business,
    this.bankCode,
    this.agency,
    this.accountNumber,
    this.comments,
    this.minBalance,
    this.logo,
    this.walletAliases,
    this.currency,
    this.isForeignCustody,
  });

  bool get isInactive => inactive == true;
  bool get isActive => !isInactive;
  bool get isFavorite => favorite == true;
  bool get isPjAccount =>
      business != null &&
      business!.trim().isNotEmpty &&
      business!.trim().toUpperCase() != 'PF';
  String get effectiveCurrency =>
      (currency != null && currency!.trim().isNotEmpty)
          ? currency!.trim().toUpperCase()
          : 'BRL';

  factory Account.fromJson(Map<String, dynamic> json) {
    Map<String, InvoiceInfo>? parsedInvoices;
    if (json['invoices'] is Map) {
      parsedInvoices = {};
      (json['invoices'] as Map).forEach((k, v) {
        if (v is Map<String, dynamic>) {
          parsedInvoices![k.toString()] = InvoiceInfo.fromJson(v);
        } else if (v is Map) {
          parsedInvoices![k.toString()] =
              InvoiceInfo.fromJson(Map<String, dynamic>.from(v));
        }
      });
    }

    CardConfig? parsedCard;
    if (json['card'] is Map<String, dynamic>) {
      parsedCard = CardConfig.fromJson(json['card'] as Map<String, dynamic>);
    } else if (json['card'] is Map) {
      parsedCard =
          CardConfig.fromJson(Map<String, dynamic>.from(json['card'] as Map));
    }

    final rawBiz = json['business'] as String?;
    final trimmedBiz = rawBiz?.trim();

    List<String>? parsedAliases;
    if (json['walletAliases'] is List) {
      final list = (json['walletAliases'] as List)
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (list.isNotEmpty) parsedAliases = list;
    }

    final rawCur = json['currency'] as String?;
    final trimmedCur = rawCur?.trim().toUpperCase();

    return Account(
      id: json['id'] as String? ?? uid(),
      name: json['name'] as String? ?? 'Conta',
      type: json['type'] as String? ?? 'Corrente',
      opening: (json['opening'] as num?)?.toInt() ?? 0,
      card: parsedCard,
      invoices: parsedInvoices,
      inactive: json['inactive'] as bool?,
      favorite: json['favorite'] as bool?,
      business:
          (trimmedBiz != null && trimmedBiz.isNotEmpty) ? trimmedBiz : null,
      bankCode: json['bankCode'] as String?,
      agency: json['agency'] as String?,
      accountNumber: json['accountNumber'] as String?,
      comments: json['comments'] as String?,
      minBalance: (json['minBalance'] as num?)?.toInt(),
      logo: json['logo'] as String?,
      walletAliases: parsedAliases,
      currency: (trimmedCur != null && trimmedCur.isNotEmpty) ? trimmedCur : null,
      isForeignCustody: json['isForeignCustody'] == true ? true : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': type,
        'opening': opening,
        if (card != null) 'card': card!.toJson(),
        if (invoices != null)
          'invoices': invoices!.map((k, v) => MapEntry(k, v.toJson())),
        if (inactive != null) 'inactive': inactive,
        if (favorite != null) 'favorite': favorite,
        if (business != null && business!.trim().isNotEmpty)
          'business': business!.trim(),
        if (bankCode != null && bankCode!.trim().isNotEmpty)
          'bankCode': bankCode!.trim(),
        if (agency != null && agency!.trim().isNotEmpty)
          'agency': agency!.trim(),
        if (accountNumber != null && accountNumber!.trim().isNotEmpty)
          'accountNumber': accountNumber!.trim(),
        if (comments != null && comments!.trim().isNotEmpty)
          'comments': comments!.trim(),
        if (minBalance != null) 'minBalance': minBalance,
        if (logo != null && logo!.trim().isNotEmpty) 'logo': logo!.trim(),
        if (walletAliases != null && walletAliases!.isNotEmpty)
          'walletAliases': walletAliases!
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toList(),
        if (currency != null && currency!.trim().isNotEmpty)
          'currency': currency!.trim().toUpperCase(),
        if (isForeignCustody == true) 'isForeignCustody': true,
      };

  Account copyWith({
    String? id,
    String? name,
    String? type,
    int? opening,
    CardConfig? card,
    Map<String, InvoiceInfo>? invoices,
    bool? inactive,
    bool? favorite,
    String? business,
    String? bankCode,
    String? agency,
    String? accountNumber,
    String? comments,
    int? minBalance,
    String? logo,
    List<String>? walletAliases,
    String? currency,
    bool? isForeignCustody,
  }) {
    return Account(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      opening: opening ?? this.opening,
      card: card ?? this.card?.copyWith(),
      invoices: invoices ??
          this.invoices?.map((k, v) => MapEntry(k, v.copyWith())),
      inactive: inactive ?? this.inactive,
      favorite: favorite ?? this.favorite,
      business: business ?? this.business,
      bankCode: bankCode ?? this.bankCode,
      agency: agency ?? this.agency,
      accountNumber: accountNumber ?? this.accountNumber,
      comments: comments ?? this.comments,
      minBalance: minBalance ?? this.minBalance,
      logo: logo ?? this.logo,
      walletAliases: walletAliases ??
          (this.walletAliases != null ? List<String>.from(this.walletAliases!) : null),
      currency: currency ?? this.currency,
      isForeignCustody: isForeignCustody ?? this.isForeignCustody,
    );
  }
}

class PayeeSuggestion {
  final String name;
  final String category;
  final bool isExpense;
  final int count;
  final String lastDate;
  final String accountId;

  String get id => name.toLowerCase();

  const PayeeSuggestion({
    required this.name,
    required this.category,
    required this.isExpense,
    this.count = 1,
    this.lastDate = '',
    this.accountId = '',
  });
}

class CategoryItem {
  String name;
  String? parent;
  String type;
  bool? includeInReports;
  bool? includeInCashFlow;
  bool? blocked;
  String? icon;
  String? color;
  String? irpfTag;

  CategoryItem({
    required this.name,
    String? parent,
    this.type = 'Despesa',
    this.includeInReports,
    this.includeInCashFlow,
    this.blocked,
    String? icon,
    String? color,
    String? irpfTag,
  })  : parent = (parent != null && parent.isEmpty) ? null : parent,
        icon = (icon != null && icon.trim().isEmpty) ? null : icon?.trim(),
        color = (color != null && color.trim().isEmpty) ? null : color?.trim(),
        irpfTag =
            (irpfTag != null && irpfTag.trim().isEmpty) ? null : irpfTag?.trim();

  String get id => path;

  bool get isBlocked => blocked == true;

  String get path {
    if (parent != null && parent!.isNotEmpty) {
      return '$parent$kCategorySep$name';
    }
    return name;
  }

  bool get effectiveIncludeInReports {
    if (includeInReports != null) {
      return includeInReports!;
    }
    final norm = removeDiacritics(path).toLowerCase();
    if (norm.contains('transferencia') || norm.contains('transferencias')) {
      return false;
    }
    return true;
  }

  bool get effectiveIncludeInCashFlow => includeInCashFlow ?? true;

  IrpfCategoryTag get effectiveIrpfTag {
    if (irpfTag != null && irpfTag!.trim().isNotEmpty) {
      return IrpfCategoryTag.fromString(irpfTag);
    }
    final norm = removeDiacritics(path).toLowerCase();
    if (type == 'Receita') {
      if (norm.contains('pro-labore') ||
          norm.contains('prolabore') ||
          norm.contains('salario')) {
        return IrpfCategoryTag.taxableIncome;
      }
      if (norm.contains('distribuicao de lucros') ||
          norm.contains('dividendo')) {
        return IrpfCategoryTag.exemptIncome;
      }
      return IrpfCategoryTag.none;
    }
    if (norm.contains('plano de saude') ||
        norm.contains('medicos') ||
        norm.contains('medico') ||
        norm.contains('terapeutas') ||
        norm.contains('terapeuta') ||
        norm.contains('dentista') ||
        norm.contains('hospital') ||
        norm.contains('exame')) {
      return IrpfCategoryTag.health;
    }
    if (norm.contains('educacao') ||
        norm.contains('faculdade') ||
        norm.contains('escola') ||
        norm.contains('pos-graduacao')) {
      return IrpfCategoryTag.education;
    }
    if (norm.contains('pensao alimenticia')) {
      return IrpfCategoryTag.alimony;
    }
    if (norm.contains('inss') || norm.contains('previdencia oficial')) {
      return IrpfCategoryTag.inss;
    }
    if (norm.contains('doacao') || norm.contains('doacoes')) {
      return IrpfCategoryTag.donation;
    }
    return IrpfCategoryTag.none;
  }

  factory CategoryItem.fromJson(dynamic json) {
    if (json is String) {
      final lower = json.toLowerCase();
      return CategoryItem(
        name: json,
        parent: null,
        type: (lower == 'salário' || lower == 'salario') ? 'Receita' : 'Despesa',
        includeInReports: null,
        includeInCashFlow: null,
        blocked: null,
      );
    }
    if (json is Map) {
      final map = Map<String, dynamic>.from(json);
      final p = map['parent'] as String?;
      return CategoryItem(
        name: map['name'] as String? ?? '',
        parent: (p != null && p.isEmpty) ? null : p,
        type: map['type'] as String? ?? 'Despesa',
        includeInReports: map['includeInReports'] as bool?,
        includeInCashFlow: map['includeInCashFlow'] as bool?,
        blocked: map['blocked'] as bool?,
        icon: map['icon'] as String?,
        color: map['color'] as String?,
        irpfTag: map['irpfTag'] as String?,
      );
    }
    return CategoryItem(name: 'Outros');
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        if (parent != null) 'parent': parent,
        'type': type,
        if (includeInReports != null) 'includeInReports': includeInReports,
        if (includeInCashFlow != null) 'includeInCashFlow': includeInCashFlow,
        if (blocked == true) 'blocked': true,
        if (icon != null && icon!.isNotEmpty) 'icon': icon,
        if (color != null && color!.isNotEmpty) 'color': color,
        if (irpfTag != null && irpfTag!.isNotEmpty) 'irpfTag': irpfTag,
      };

  CategoryItem copyWith({
    String? name,
    String? parent,
    String? type,
    bool? includeInReports,
    bool? includeInCashFlow,
    bool? blocked,
    String? icon,
    String? color,
    String? irpfTag,
  }) {
    return CategoryItem(
      name: name ?? this.name,
      parent: parent ?? this.parent,
      type: type ?? this.type,
      includeInReports: includeInReports ?? this.includeInReports,
      includeInCashFlow: includeInCashFlow ?? this.includeInCashFlow,
      blocked: blocked ?? this.blocked,
      icon: icon ?? this.icon,
      color: color ?? this.color,
      irpfTag: irpfTag ?? this.irpfTag,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CategoryItem &&
          name == other.name &&
          parent == other.parent &&
          type == other.type &&
          includeInReports == other.includeInReports &&
          includeInCashFlow == other.includeInCashFlow &&
          blocked == other.blocked &&
          icon == other.icon &&
          color == other.color &&
          irpfTag == other.irpfTag;

  @override
  int get hashCode => Object.hash(name, parent, type, includeInReports,
      includeInCashFlow, blocked, icon, color, irpfTag);
}

class TransactionSplit {
  String cat;
  int amt; // In cents with sign (negative = expense, positive = income)
  String? memo;

  TransactionSplit({
    required this.cat,
    required this.amt,
    String? memo,
  }) : memo = (memo != null && memo.trim().isNotEmpty) ? memo.trim() : null;

  factory TransactionSplit.fromJson(Map<String, dynamic> json) {
    final rawMemo = json['memo'] as String?;
    return TransactionSplit(
      cat: (json['cat'] as String? ?? '').trim(),
      amt: (json['amt'] as num?)?.toInt() ?? 0,
      memo: rawMemo,
    );
  }

  Map<String, dynamic> toJson() => {
        'cat': cat,
        'amt': amt,
        if (memo != null && memo!.isNotEmpty) 'memo': memo,
      };

  TransactionSplit copyWith({
    String? cat,
    int? amt,
    String? memo,
    bool clearMemo = false,
  }) {
    return TransactionSplit(
      cat: cat ?? this.cat,
      amt: amt ?? this.amt,
      memo: clearMemo ? null : (memo ?? this.memo),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TransactionSplit &&
          cat == other.cat &&
          amt == other.amt &&
          memo == other.memo;

  @override
  int get hashCode => Object.hash(cat, amt, memo);
}

class Transaction {
  String id;
  String acc;
  String? peer;
  String date; // ISO "YYYY-MM-DD"
  String payee;
  String cat;
  String memo;
  int amt; // In cents (negative = expense, positive = income)
  bool rec;
  String? xfer;
  bool? auto;
  String? card;
  String? ik;
  String? inv;
  String? plan;
  int? pn;
  int? pt;
  String? recId;
  String? recFreq;
  int? recSeq;
  double? createdAt;
  double? rate;
  List<String>? tags;
  String? fitid;
  String? investOpId;
  List<TransactionSplit>? splits;

  bool get isSplit => splits != null && splits!.isNotEmpty;

  List<TransactionSplit> get effectiveSplits => isSplit
      ? splits!
      : [TransactionSplit(cat: cat, amt: amt, memo: memo)];

  static bool _categoryMatches(
    String candidateCat,
    String targetPath, {
    bool includeChildren = false,
  }) {
    if (candidateCat == targetPath) return true;
    if (!includeChildren) return false;
    return candidateCat.startsWith('$targetPath$kCategorySep') ||
        candidateCat.startsWith('$targetPath > ');
  }

  bool matchesCategoryPath(String categoryPath, {bool includeChildren = false}) {
    for (final s in effectiveSplits) {
      if (_categoryMatches(s.cat, categoryPath, includeChildren: includeChildren)) {
        return true;
      }
    }
    return false;
  }

  int amountForCategoryPath(String categoryPath, {bool includeChildren = false}) {
    int sum = 0;
    for (final s in effectiveSplits) {
      if (_categoryMatches(s.cat, categoryPath, includeChildren: includeChildren)) {
        sum += s.amt;
      }
    }
    return sum;
  }

  String get displayCategorySummary {
    if (!isSplit) return cat;
    return 'Rateio (${splits!.length})';
  }

  Transaction({
    String? id,
    required this.acc,
    this.peer,
    required this.date,
    required this.payee,
    required this.cat,
    this.memo = '',
    required this.amt,
    this.rec = false,
    this.xfer,
    this.auto,
    this.card,
    this.ik,
    this.inv,
    this.plan,
    this.pn,
    this.pt,
    this.recId,
    this.recFreq,
    this.recSeq,
    double? createdAt,
    this.rate,
    this.tags,
    String? fitid,
    this.investOpId,
    List<TransactionSplit>? splits,
  })  : id = id ?? uid(),
        createdAt =
            createdAt ?? (DateTime.now().millisecondsSinceEpoch / 1000.0),
        fitid = (fitid != null && fitid.trim().isNotEmpty)
            ? fitid.trim()
            : null,
        splits = (splits != null && splits.isNotEmpty)
            ? List<TransactionSplit>.from(splits)
            : null;

  factory Transaction.fromJson(Map<String, dynamic> json) {
    final dateStr = json['date'] as String? ?? todayISO();
    final autoVal = json['auto'] as bool?;
    final recVal = json['rec'] as bool? ??
        (!(autoVal ?? false) && dateStr.compareTo(todayISO()) <= 0);
    List<String>? parsedTags;
    if (json['tags'] is List) {
      final list = (json['tags'] as List)
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (list.isNotEmpty) parsedTags = list;
    }
    final rawFit = (json['fitid'] as String?)?.trim();
    List<TransactionSplit>? parsedSplits;
    if (json['splits'] is List) {
      final list = (json['splits'] as List)
          .whereType<Map>()
          .map((e) => TransactionSplit.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      if (list.isNotEmpty) parsedSplits = list;
    }

    return Transaction(
      id: json['id'] as String? ?? uid(),
      acc: json['acc'] as String? ?? '',
      peer: json['peer'] as String?,
      date: dateStr,
      payee: json['payee'] as String? ?? '',
      cat: json['cat'] as String? ?? '',
      memo: json['memo'] as String? ?? '',
      amt: (json['amt'] as num?)?.toInt() ?? 0,
      rec: recVal,
      xfer: json['xfer'] as String?,
      auto: autoVal,
      card: json['card'] as String?,
      ik: json['ik'] as String?,
      inv: json['inv'] as String?,
      plan: json['plan'] as String?,
      pn: (json['pn'] as num?)?.toInt(),
      pt: (json['pt'] as num?)?.toInt(),
      recId: json['recId'] as String?,
      recFreq: json['recFreq'] as String?,
      recSeq: (json['recSeq'] as num?)?.toInt(),
      createdAt: (json['createdAt'] as num?)?.toDouble(),
      rate: (json['rate'] as num?)?.toDouble(),
      tags: parsedTags,
      fitid: (rawFit != null && rawFit.isNotEmpty) ? rawFit : null,
      investOpId: (json['investOpId'] as String?)?.trim().isNotEmpty == true
          ? (json['investOpId'] as String).trim()
          : null,
      splits: parsedSplits,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'acc': acc,
        if (peer != null) 'peer': peer,
        'date': date,
        'payee': payee,
        'cat': cat,
        'memo': memo,
        'amt': amt,
        'rec': rec,
        if (xfer != null) 'xfer': xfer,
        if (auto != null) 'auto': auto,
        if (card != null) 'card': card,
        if (ik != null) 'ik': ik,
        if (inv != null) 'inv': inv,
        if (plan != null) 'plan': plan,
        if (pn != null) 'pn': pn,
        if (pt != null) 'pt': pt,
        if (recId != null) 'recId': recId,
        if (recFreq != null) 'recFreq': recFreq,
        if (recSeq != null) 'recSeq': recSeq,
        if (createdAt != null) 'createdAt': createdAt,
        if (rate != null) 'rate': rate,
        if (tags != null && tags!.isNotEmpty) 'tags': tags,
        if (fitid != null && fitid!.isNotEmpty) 'fitid': fitid,
        if (investOpId != null && investOpId!.isNotEmpty)
          'investOpId': investOpId,
        if (splits != null && splits!.isNotEmpty)
          'splits': splits!.map((s) => s.toJson()).toList(),
      };

  Transaction copyWith({
    String? id,
    String? acc,
    String? peer,
    String? date,
    String? payee,
    String? cat,
    String? memo,
    int? amt,
    bool? rec,
    String? xfer,
    bool? auto,
    String? card,
    String? ik,
    String? inv,
    String? plan,
    int? pn,
    int? pt,
    String? recId,
    String? recFreq,
    int? recSeq,
    double? createdAt,
    double? rate,
    List<String>? tags,
    String? fitid,
    String? investOpId,
    List<TransactionSplit>? splits,
    bool clearSplits = false,
  }) {
    return Transaction(
      id: id ?? this.id,
      acc: acc ?? this.acc,
      peer: peer ?? this.peer,
      date: date ?? this.date,
      payee: payee ?? this.payee,
      cat: cat ?? this.cat,
      memo: memo ?? this.memo,
      amt: amt ?? this.amt,
      rec: rec ?? this.rec,
      xfer: xfer ?? this.xfer,
      auto: auto ?? this.auto,
      card: card ?? this.card,
      ik: ik ?? this.ik,
      inv: inv ?? this.inv,
      plan: plan ?? this.plan,
      pn: pn ?? this.pn,
      pt: pt ?? this.pt,
      recId: recId ?? this.recId,
      recFreq: recFreq ?? this.recFreq,
      recSeq: recSeq ?? this.recSeq,
      createdAt: createdAt ?? this.createdAt,
      rate: rate ?? this.rate,
      tags: tags ?? this.tags,
      fitid: fitid ?? this.fitid,
      investOpId: investOpId ?? this.investOpId,
      splits: clearSplits
          ? null
          : (splits ?? this.splits?.map((s) => s.copyWith()).toList()),
    );
  }
}

class RecurrenceRule {
  String id;
  String acc;
  String? peer;
  String start;
  String freq; // "daily", "weekly", "biweekly", "monthly", "bimonthly", "quarterly", "semiannual", "yearly"
  String payee;
  String cat;
  String memo;
  int amt;
  int nextSeq;
  String? end;
  List<TransactionSplit>? splits;

  bool get isSplit => splits != null && splits!.isNotEmpty;

  RecurrenceRule({
    required this.id,
    required this.acc,
    this.peer,
    required this.start,
    required this.freq,
    required this.payee,
    required this.cat,
    required this.memo,
    required this.amt,
    this.nextSeq = 1,
    this.end,
    List<TransactionSplit>? splits,
  }) : splits = (splits != null && splits.isNotEmpty)
            ? List<TransactionSplit>.from(splits)
            : null;

  factory RecurrenceRule.fromJson(Map<String, dynamic> json) {
    List<TransactionSplit>? parsedSplits;
    if (json['splits'] is List) {
      final list = (json['splits'] as List)
          .whereType<Map>()
          .map((e) => TransactionSplit.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      if (list.isNotEmpty) parsedSplits = list;
    }
    return RecurrenceRule(
      id: json['id'] as String? ?? uid(),
      acc: json['acc'] as String? ?? '',
      peer: json['peer'] as String?,
      start: json['start'] as String? ?? todayISO(),
      freq: json['freq'] as String? ?? 'monthly',
      payee: json['payee'] as String? ?? '',
      cat: json['cat'] as String? ?? '',
      memo: json['memo'] as String? ?? '',
      amt: (json['amt'] as num?)?.toInt() ?? 0,
      nextSeq: (json['nextSeq'] as num?)?.toInt() ?? 1,
      end: json['end'] as String?,
      splits: parsedSplits,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'acc': acc,
        if (peer != null) 'peer': peer,
        'start': start,
        'freq': freq,
        'payee': payee,
        'cat': cat,
        'memo': memo,
        'amt': amt,
        'nextSeq': nextSeq,
        if (end != null) 'end': end,
        if (splits != null && splits!.isNotEmpty)
          'splits': splits!.map((s) => s.toJson()).toList(),
      };

  RecurrenceRule copyWith({
    String? id,
    String? acc,
    String? peer,
    String? start,
    String? freq,
    String? payee,
    String? cat,
    String? memo,
    int? amt,
    int? nextSeq,
    String? end,
    List<TransactionSplit>? splits,
    bool clearSplits = false,
  }) {
    return RecurrenceRule(
      id: id ?? this.id,
      acc: acc ?? this.acc,
      peer: peer ?? this.peer,
      start: start ?? this.start,
      freq: freq ?? this.freq,
      payee: payee ?? this.payee,
      cat: cat ?? this.cat,
      memo: memo ?? this.memo,
      amt: amt ?? this.amt,
      nextSeq: nextSeq ?? this.nextSeq,
      end: end ?? this.end,
      splits: clearSplits
          ? null
          : (splits ?? this.splits?.map((s) => s.copyWith()).toList()),
    );
  }
}

class Database {
  List<Account> accounts;
  List<CategoryItem> cats;
  List<Transaction> txs;
  List<RecurrenceRule> recs;
  Map<String, int> budgets;
  Map<String, String> comments;
  int v;

  /// Modo de abatimento de previsões: 'month' (padrão) ou 'invoice' (por fatura)
  String predMode;

  /// Quantidade de meses para abatimento de previsões (padrão 3: 1, 2, 3, 6 ou 12)
  int predMonths;

  /// Moeda base do sistema (padrão 'BRL')
  String baseCurrency;

  /// Mapa de cotações em relação ao BRL
  Map<String, CurrencyRateInfo> rates;
  List<String> tags;
  List<String> payees;

  /// Carteira de Investimentos
  List<InvestAsset> investAssets;
  List<InvestOperation> investOps;
  List<InvestContributionPlan> investPlans;
  MarketIndicators? investIndicators;

  /// Inteligência Tributária & IRPF
  TaxProfile? taxProfile;
  List<TaxDarfRecord> taxDarfs;

  /// Modo Empresa (PJ — Simples Nacional)
  PjSimplesProfile? pjProfile;
  List<PjInvoiceRecord> pjInvoices;
  List<PjPayrollRecord> pjPayrolls;
  List<PjDasRecord> pjDasRecords;
  List<PjProfitDistributionRecord> pjProfitDistributions;

  String get effectiveBaseCurrency =>
      baseCurrency.trim().isNotEmpty ? baseCurrency.trim().toUpperCase() : 'BRL';

  Database({
    List<Account>? accounts,
    List<CategoryItem>? cats,
    List<Transaction>? txs,
    List<RecurrenceRule>? recs,
    Map<String, int>? budgets,
    Map<String, String>? comments,
    this.v = 7,
    this.predMode = 'month',
    this.predMonths = 3,
    String? baseCurrency,
    Map<String, CurrencyRateInfo>? rates,
    List<String>? tags,
    List<String>? payees,
    List<InvestAsset>? investAssets,
    List<InvestOperation>? investOps,
    List<InvestContributionPlan>? investPlans,
    this.investIndicators,
    this.taxProfile,
    List<TaxDarfRecord>? taxDarfs,
    this.pjProfile,
    List<PjInvoiceRecord>? pjInvoices,
    List<PjPayrollRecord>? pjPayrolls,
    List<PjDasRecord>? pjDasRecords,
    List<PjProfitDistributionRecord>? pjProfitDistributions,
  })  : baseCurrency = (baseCurrency != null && baseCurrency.trim().isNotEmpty)
            ? baseCurrency.trim().toUpperCase()
            : 'BRL',
        rates = rates ?? {},
        tags = tags ?? [],
        payees = payees ?? [],
        investAssets = investAssets ?? [],
        investOps = investOps ?? [],
        investPlans = investPlans ?? [],
        taxDarfs = taxDarfs ?? [],
        pjInvoices = pjInvoices ?? [],
        pjPayrolls = pjPayrolls ?? [],
        pjDasRecords = pjDasRecords ?? [],
        pjProfitDistributions = pjProfitDistributions ?? [],
        accounts = accounts ??
            [
              Account(
                id: 'a1',
                name: 'Conta Corrente',
                type: 'Corrente',
                opening: 0,
              )
            ],
        cats = (cats != null && cats.isNotEmpty)
            ? cats
            : List<CategoryItem>.from(kDefaultCats),
        txs = txs ?? [],
        recs = recs ?? [],
        budgets = budgets ?? {},
        comments = comments ?? {};

  factory Database.fromJson(Map<String, dynamic> json) {
    List<Account>? parsedAccounts;
    if (json['accounts'] is List) {
      parsedAccounts = (json['accounts'] as List)
          .whereType<Map>()
          .map((m) => Account.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    }

    List<CategoryItem>? parsedCats;
    if (json['cats'] is List) {
      parsedCats =
          (json['cats'] as List).map((c) => CategoryItem.fromJson(c)).toList();
    }

    List<Transaction>? parsedTxs;
    if (json['txs'] is List) {
      parsedTxs = (json['txs'] as List)
          .whereType<Map>()
          .map((m) => Transaction.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    }

    List<RecurrenceRule>? parsedRecs;
    if (json['recs'] is List) {
      parsedRecs = (json['recs'] as List)
          .whereType<Map>()
          .map((m) => RecurrenceRule.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    }

    Map<String, int> parsedBudgets = {};
    if (json['budgets'] is Map) {
      (json['budgets'] as Map).forEach((k, v) {
        if (v is num) {
          parsedBudgets[k.toString()] = v.toInt();
        }
      });
    }

    Map<String, String> parsedComments = {};
    if (json['comments'] is Map) {
      (json['comments'] as Map).forEach((k, v) {
        if (v != null) {
          parsedComments[k.toString()] = v.toString();
        }
      });
    }

    Map<String, CurrencyRateInfo> parsedRates = {};
    if (json['rates'] is Map) {
      (json['rates'] as Map).forEach((k, v) {
        if (v is Map) {
          parsedRates[k.toString().toUpperCase()] =
              CurrencyRateInfo.fromJson(Map<String, dynamic>.from(v));
        }
      });
    }

    final rawBase = json['baseCurrency'] as String?;

    List<String> parsedTags = [];
    if (json['tags'] is List) {
      parsedTags = (json['tags'] as List)
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }

    List<String> parsedPayees = [];
    if (json['payees'] is List) {
      parsedPayees = (json['payees'] as List)
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }

    List<InvestAsset> parsedInvestAssets = [];
    if (json['investAssets'] is List) {
      parsedInvestAssets = (json['investAssets'] as List)
          .whereType<Map>()
          .map((m) => InvestAsset.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    }

    List<InvestOperation> parsedInvestOps = [];
    if (json['investOps'] is List) {
      parsedInvestOps = (json['investOps'] as List)
          .whereType<Map>()
          .map((m) => InvestOperation.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    }

    MarketIndicators? parsedIndicators;
    if (json['investIndicators'] is Map) {
      parsedIndicators = MarketIndicators.fromJson(
          Map<String, dynamic>.from(json['investIndicators'] as Map));
    }

    List<InvestContributionPlan> parsedInvestPlans = [];
    if (json['investPlans'] is List) {
      parsedInvestPlans = (json['investPlans'] as List)
          .whereType<Map>()
          .map((m) =>
              InvestContributionPlan.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    }

    TaxProfile? parsedTaxProfile;
    if (json['taxProfile'] is Map) {
      parsedTaxProfile =
          TaxProfile.fromJson(Map<String, dynamic>.from(json['taxProfile'] as Map));
    }

    List<TaxDarfRecord> parsedTaxDarfs = [];
    if (json['taxDarfs'] is List) {
      parsedTaxDarfs = (json['taxDarfs'] as List)
          .whereType<Map>()
          .map((m) => TaxDarfRecord.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    }

    PjSimplesProfile? parsedPjProfile;
    if (json['pjProfile'] is Map) {
      parsedPjProfile = PjSimplesProfile.fromJson(
          Map<String, dynamic>.from(json['pjProfile'] as Map));
    }

    List<PjInvoiceRecord> parsedPjInvoices = [];
    if (json['pjInvoices'] is List) {
      parsedPjInvoices = (json['pjInvoices'] as List)
          .whereType<Map>()
          .map((m) => PjInvoiceRecord.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    }

    List<PjPayrollRecord> parsedPjPayrolls = [];
    if (json['pjPayrolls'] is List) {
      parsedPjPayrolls = (json['pjPayrolls'] as List)
          .whereType<Map>()
          .map((m) => PjPayrollRecord.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    }

    List<PjDasRecord> parsedPjDasRecords = [];
    if (json['pjDasRecords'] is List) {
      parsedPjDasRecords = (json['pjDasRecords'] as List)
          .whereType<Map>()
          .map((m) => PjDasRecord.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    }

    List<PjProfitDistributionRecord> parsedPjProfitDistributions = [];
    if (json['pjProfitDistributions'] is List) {
      parsedPjProfitDistributions = (json['pjProfitDistributions'] as List)
          .whereType<Map>()
          .map((m) => PjProfitDistributionRecord.fromJson(
              Map<String, dynamic>.from(m)))
          .toList();
    }

    return Database(
      accounts: (parsedAccounts != null && parsedAccounts.isNotEmpty)
          ? parsedAccounts
          : [
              Account(
                id: 'a1',
                name: 'Conta Corrente',
                type: 'Corrente',
                opening: 0,
              )
            ],
      cats: (parsedCats != null && parsedCats.isNotEmpty)
          ? parsedCats
          : List<CategoryItem>.from(kDefaultCats),
      txs: parsedTxs ?? [],
      recs: parsedRecs ?? [],
      budgets: parsedBudgets,
      comments: parsedComments,
      v: (json['v'] as num?)?.toInt() ?? 7,
      predMode: json['predMode'] == 'invoice' ? 'invoice' : 'month',
      predMonths: (json['predMonths'] as num?)?.toInt() ?? 3,
      baseCurrency: rawBase,
      rates: parsedRates,
      tags: parsedTags,
      payees: parsedPayees,
      investAssets: parsedInvestAssets,
      investOps: parsedInvestOps,
      investPlans: parsedInvestPlans,
      investIndicators: parsedIndicators,
      taxProfile: parsedTaxProfile,
      taxDarfs: parsedTaxDarfs,
      pjProfile: parsedPjProfile,
      pjInvoices: parsedPjInvoices,
      pjPayrolls: parsedPjPayrolls,
      pjDasRecords: parsedPjDasRecords,
      pjProfitDistributions: parsedPjProfitDistributions,
    );
  }

  Map<String, dynamic> toJson() => {
        'accounts': accounts.map((a) => a.toJson()).toList(),
        'cats': cats.map((c) => c.toJson()).toList(),
        'txs': txs.map((t) => t.toJson()).toList(),
        'recs': recs.map((r) => r.toJson()).toList(),
        'budgets': budgets,
        if (comments.isNotEmpty) 'comments': comments,
        'v': v,
        if (predMode != 'month') 'predMode': predMode,
        if (predMonths != 3) 'predMonths': predMonths,
        if (baseCurrency != 'BRL') 'baseCurrency': baseCurrency,
        if (rates.isNotEmpty)
          'rates': rates.map((k, v) => MapEntry(k, v.toJson())),
        if (tags.isNotEmpty) 'tags': tags,
        if (payees.isNotEmpty) 'payees': payees,
        if (investAssets.isNotEmpty)
          'investAssets': investAssets.map((a) => a.toJson()).toList(),
        if (investOps.isNotEmpty)
          'investOps': investOps.map((o) => o.toJson()).toList(),
        if (investPlans.isNotEmpty)
          'investPlans': investPlans.map((p) => p.toJson()).toList(),
        if (investIndicators != null)
          'investIndicators': investIndicators!.toJson(),
        if (taxProfile != null) 'taxProfile': taxProfile!.toJson(),
        if (taxDarfs.isNotEmpty)
          'taxDarfs': taxDarfs.map((d) => d.toJson()).toList(),
        if (pjProfile != null && pjProfile!.hasPersistedData)
          'pjProfile': pjProfile!.toJson(),
        if (pjInvoices.isNotEmpty)
          'pjInvoices': pjInvoices.map((e) => e.toJson()).toList(),
        if (pjPayrolls.isNotEmpty)
          'pjPayrolls': pjPayrolls.map((e) => e.toJson()).toList(),
        if (pjDasRecords.isNotEmpty)
          'pjDasRecords': pjDasRecords.map((e) => e.toJson()).toList(),
        if (pjProfitDistributions.isNotEmpty)
          'pjProfitDistributions':
              pjProfitDistributions.map((e) => e.toJson()).toList(),
      };
}

final List<CategoryItem> kDefaultCats = [
  CategoryItem(name: 'Alimentação', parent: null, type: 'Despesa', icon: 'restaurant', color: 'orange'),
  CategoryItem(name: 'Bares e Restaurantes', parent: 'Alimentação', type: 'Despesa'),
  CategoryItem(name: 'Mercado', parent: 'Alimentação', type: 'Despesa'),
  CategoryItem(name: 'Assinaturas e Serviços', parent: null, type: 'Despesa', icon: 'subscriptions', color: 'violet'),
  CategoryItem(name: 'Apple', parent: 'Assinaturas e Serviços', type: 'Despesa'),
  CategoryItem(name: 'Games', parent: 'Assinaturas e Serviços', type: 'Despesa'),
  CategoryItem(name: 'Google', parent: 'Assinaturas e Serviços', type: 'Despesa'),
  CategoryItem(name: 'IA', parent: 'Assinaturas e Serviços', type: 'Despesa'),
  CategoryItem(name: 'Microsoft', parent: 'Assinaturas e Serviços', type: 'Despesa'),
  CategoryItem(name: 'Nintendo', parent: 'Assinaturas e Serviços', type: 'Despesa'),
  CategoryItem(name: 'Sites e Domínios', parent: 'Assinaturas e Serviços', type: 'Despesa'),
  CategoryItem(name: 'Streaming', parent: 'Assinaturas e Serviços', type: 'Despesa'),
  CategoryItem(name: 'Casa', parent: null, type: 'Despesa', icon: 'home', color: 'sky'),
  CategoryItem(name: 'Água, Esgoto', parent: 'Casa', type: 'Despesa'),
  CategoryItem(name: 'Condomínio', parent: 'Casa', type: 'Despesa'),
  CategoryItem(name: 'Despesas da casa', parent: 'Casa', type: 'Despesa'),
  CategoryItem(name: 'Eletricidade', parent: 'Casa', type: 'Despesa'),
  CategoryItem(name: 'Gás', parent: 'Casa', type: 'Despesa'),
  CategoryItem(name: 'Internet', parent: 'Casa', type: 'Despesa'),
  CategoryItem(name: 'IPTU', parent: 'Casa', type: 'Despesa'),
  CategoryItem(name: 'Telefonia', parent: 'Casa', type: 'Despesa'),
  CategoryItem(name: 'TV', parent: 'Casa', type: 'Despesa'),
  CategoryItem(name: 'Compras', parent: null, type: 'Despesa', icon: 'shopping_bag', color: 'pink'),
  CategoryItem(name: 'Automóveis', parent: 'Compras', type: 'Despesa'),
  CategoryItem(name: 'Eletrodomésticos', parent: 'Compras', type: 'Despesa'),
  CategoryItem(name: 'Eletrônicos e Informática', parent: 'Compras', type: 'Despesa'),
  CategoryItem(name: 'Móveis', parent: 'Compras', type: 'Despesa'),
  CategoryItem(name: 'Músicas & Filmes', parent: 'Compras', type: 'Despesa'),
  CategoryItem(name: 'Softwares', parent: 'Compras', type: 'Despesa'),
  CategoryItem(name: 'Videogames', parent: 'Compras', type: 'Despesa'),
  CategoryItem(name: 'Cuidados pessoais', parent: null, type: 'Despesa', icon: 'spa', color: 'rose'),
  CategoryItem(name: 'Educação', parent: null, type: 'Despesa', icon: 'school', color: 'indigo'),
  CategoryItem(name: 'Família', parent: null, type: 'Despesa', icon: 'family_restroom', color: 'amber'),
  CategoryItem(name: 'Festas', parent: null, type: 'Despesa', icon: 'celebration', color: 'purple'),
  CategoryItem(name: 'Impostos e Taxas', parent: null, type: 'Despesa', icon: 'account_balance', color: 'slate'),
  CategoryItem(name: 'Investimentos (D)', parent: null, type: 'Despesa', icon: 'savings', color: 'teal'),
  CategoryItem(name: 'Lazer e hobbies', parent: null, type: 'Despesa', icon: 'sports_esports', color: 'cyan'),
  CategoryItem(name: 'Academia', parent: 'Lazer e hobbies', type: 'Despesa'),
  CategoryItem(name: 'Cinema, Teatro', parent: 'Lazer e hobbies', type: 'Despesa'),
  CategoryItem(name: 'Diversão', parent: 'Lazer e hobbies', type: 'Despesa'),
  CategoryItem(name: 'Saúde', parent: null, type: 'Despesa', icon: 'medical_services', color: 'red'),
  CategoryItem(name: 'Medicamentos', parent: 'Saúde', type: 'Despesa'),
  CategoryItem(name: 'Médicos', parent: 'Saúde', type: 'Despesa'),
  CategoryItem(name: 'Plano de saúde', parent: 'Saúde', type: 'Despesa'),
  CategoryItem(name: 'Seguro de Vida', parent: 'Saúde', type: 'Despesa'),
  CategoryItem(name: 'Terapeutas', parent: 'Saúde', type: 'Despesa'),
  CategoryItem(name: 'Transporte', parent: null, type: 'Despesa', icon: 'directions_car', color: 'blue'),
  CategoryItem(name: 'Combustível', parent: 'Transporte', type: 'Despesa'),
  CategoryItem(name: 'Documentação', parent: 'Transporte', type: 'Despesa'),
  CategoryItem(name: 'Estacionamento, Pedágio', parent: 'Transporte', type: 'Despesa'),
  CategoryItem(name: 'Manutenção, Serviços', parent: 'Transporte', type: 'Despesa'),
  CategoryItem(name: 'Metro, Ônibus, Taxi', parent: 'Transporte', type: 'Despesa'),
  CategoryItem(name: 'Multas', parent: 'Transporte', type: 'Despesa'),
  CategoryItem(name: 'Seguro Auto', parent: 'Transporte', type: 'Despesa'),
  CategoryItem(name: 'Viagem', parent: null, type: 'Despesa', icon: 'flight', color: 'teal'),
  CategoryItem(name: 'Cashback', parent: null, type: 'Receita', icon: 'redeem', color: 'emerald'),
  CategoryItem(name: 'Investimentos (C)', parent: null, type: 'Receita', icon: 'trending_up', color: 'teal'),
  CategoryItem(name: 'Renda', parent: null, type: 'Receita', icon: 'payments', color: 'emerald'),
  CategoryItem(name: 'Distribuição de Lucros', parent: 'Renda', type: 'Receita'),
  CategoryItem(name: 'Pró-labore', parent: 'Renda', type: 'Receita'),
  CategoryItem(name: 'Outras Rendas', parent: null, type: 'Receita', icon: 'account_balance_wallet', color: 'lime'),
  CategoryItem(name: 'Benefícios', parent: 'Outras Rendas', type: 'Receita'),
  CategoryItem(name: 'Devolução de impostos', parent: 'Outras Rendas', type: 'Receita'),
  CategoryItem(name: 'Prestação de Serviços', parent: 'Outras Rendas', type: 'Receita'),
  CategoryItem(name: 'Reembolso', parent: 'Outras Rendas', type: 'Receita'),
  CategoryItem(name: 'Rendimentos', parent: null, type: 'Receita', icon: 'show_chart', color: 'emerald'),
  CategoryItem(name: 'Vendas', parent: null, type: 'Receita', icon: 'storefront', color: 'amber'),
  CategoryItem(name: 'Automóveis', parent: 'Vendas', type: 'Receita'),
  CategoryItem(name: 'Eletrodomésticos', parent: 'Vendas', type: 'Receita'),
  CategoryItem(name: 'Eletrônicos e Informática', parent: 'Vendas', type: 'Receita'),
  CategoryItem(name: 'Móveis', parent: 'Vendas', type: 'Receita'),
];

// MARK: - Auxiliary Models

enum PredictionAdjustStatus {
  adjusted,
  exhausted,
  unchanged;

  String get label {
    switch (this) {
      case PredictionAdjustStatus.adjusted:
        return 'Ajustada';
      case PredictionAdjustStatus.exhausted:
        return 'Esgotada';
      case PredictionAdjustStatus.unchanged:
        return 'Mantida';
    }
  }
}

class PredictionAdjustItem {
  final String payee;
  final String date;
  final String accountName;
  final String category;
  final int baseCents;
  final int spentCents;
  final int remainingCents;
  final PredictionAdjustStatus status;

  const PredictionAdjustItem({
    required this.payee,
    this.date = '',
    required this.accountName,
    required this.category,
    required this.baseCents,
    required this.spentCents,
    required this.remainingCents,
    required this.status,
  });
}

class PredictionsAdjustResult {
  final String title;
  final String message;
  final bool hasExhausted;
  final List<PredictionAdjustItem> items;
  final String month;
  final int totalDeductedCents;

  const PredictionsAdjustResult({
    required this.title,
    this.message = '',
    this.hasExhausted = false,
    this.items = const [],
    this.month = '',
    this.totalDeductedCents = 0,
  });
}

class RecentFileItem {
  final String path;
  final DateTime lastOpened;

  const RecentFileItem({
    required this.path,
    required this.lastOpened,
  });

  String get displayName {
    final normalized = path.replaceAll('\\', '/');
    final parts = normalized.split('/');
    return parts.isNotEmpty ? parts.last : path;
  }

  factory RecentFileItem.fromJson(Map<String, dynamic> json) {
    return RecentFileItem(
      path: json['path'] as String? ?? '',
      lastOpened: DateTime.tryParse(json['lastOpened'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'path': path,
        'lastOpened': lastOpened.toIso8601String(),
      };
}

class InvoiceSummary {
  final String key;
  final String closeDate;
  final String dueDate;
  final String payAccountId;
  final String payAccountName;
  final int chargesCents;
  final int paymentsCents;
  final int remainingCents;
  final int clearedCents;
  final bool isFullyPaid;

  const InvoiceSummary({
    required this.key,
    required this.closeDate,
    required this.dueDate,
    required this.payAccountId,
    required this.payAccountName,
    required this.chargesCents,
    required this.paymentsCents,
    required this.remainingCents,
    this.clearedCents = 0,
    required this.isFullyPaid,
  });
}

class DueBillItem {
  final Transaction tx;
  final String accountName;
  final int daysUntilDue; // < 0: atrasado/passado, 0: hoje, > 0: a vencer em N dias
  final bool isOverdue;
  final String effectiveDueDate;

  DueBillItem({
    required this.tx,
    required this.accountName,
    required this.daysUntilDue,
    bool? isOverdue,
    String? dueDate,
    String? effectiveDueDate,
  })  : isOverdue = isOverdue ?? (daysUntilDue < 0),
        effectiveDueDate = effectiveDueDate ?? dueDate ?? tx.date;

  String get id => tx.id;
  String? get dueDate => effectiveDueDate;
  bool get isDueToday => daysUntilDue == 0;
  bool get isPayable => tx.amt < 0;
  bool get isReceivable => tx.amt > 0;

  String get statusDescription {
    if (isOverdue) {
      final absDays = daysUntilDue.abs();
      return absDays == 1 ? 'Atrasado há 1 dia' : 'Atrasado há $absDays dias';
    } else if (daysUntilDue == 0) {
      return 'Vence Hoje';
    } else if (daysUntilDue == 1) {
      return 'Vence Amanhã';
    } else if (daysUntilDue < 0) {
      final absDays = daysUntilDue.abs();
      return absDays == 1 ? 'Há 1 dia' : 'Há $absDays dias';
    } else {
      return 'Vence em $daysUntilDue dias';
    }
  }
}

class SubCategoryStat {
  final String name;
  final int amount;
  final int percentage;

  const SubCategoryStat({
    required this.name,
    required this.amount,
    required this.percentage,
  });
}

class CategoryGroupStat {
  final String name;
  final int total;
  final int percentage;
  final List<SubCategoryStat> subs;

  const CategoryGroupStat({
    required this.name,
    required this.total,
    required this.percentage,
    required this.subs,
  });
}

enum ReportPeriodKind {
  monthly('Mês'),
  annual('Ano');

  final String label;
  const ReportPeriodKind(this.label);
}

class MonthlyReportData {
  final String monthYM;
  final List<CategoryGroupStat> incomeGroups;
  final List<CategoryGroupStat> expenseGroups;
  final int totalIncome;
  final int totalExpense;
  final int netTotal;
  final int savingsRate;
  final String currency;
  final int? totalIncomeInBase;
  final int? totalExpenseInBase;
  final int? netTotalInBase;

  bool get isAnnual => monthYM.length == 4;
  String get periodTitle => isAnnual ? 'Ano $monthYM' : fmtMonth(monthYM);

  const MonthlyReportData({
    required this.monthYM,
    required this.incomeGroups,
    required this.expenseGroups,
    required this.totalIncome,
    required this.totalExpense,
    required this.netTotal,
    required this.savingsRate,
    this.currency = 'BRL',
    this.totalIncomeInBase,
    this.totalExpenseInBase,
    this.netTotalInBase,
  });
}

class RecurrenceFrequencyOption {
  final String id;
  final String label;
  const RecurrenceFrequencyOption(this.id, this.label);
}

const List<RecurrenceFrequencyOption> kRecurrenceFrequencyOptions = [
  RecurrenceFrequencyOption('daily', 'Diário'),
  RecurrenceFrequencyOption('weekly', 'Semanal'),
  RecurrenceFrequencyOption('biweekly', 'Quinzenal'),
  RecurrenceFrequencyOption('monthly', 'Mensal'),
  RecurrenceFrequencyOption('bimonthly', 'Bimestral'),
  RecurrenceFrequencyOption('quarterly', 'Trimestral'),
  RecurrenceFrequencyOption('semiannual', 'Semestral'),
  RecurrenceFrequencyOption('yearly', 'Anual'),
];

String recurrenceFrequencyLabel(String? freq) {
  switch (freq) {
    case 'daily':
    case 'diario':
    case 'diário':
      return 'Diário';
    case 'weekly':
    case 'semanal':
      return 'Semanal';
    case 'biweekly':
    case 'quinzenal':
      return 'Quinzenal';
    case 'monthly':
    case 'mensal':
      return 'Mensal';
    case 'bimonthly':
    case 'bimestral':
      return 'Bimestral';
    case 'quarterly':
    case 'trimestral':
      return 'Trimestral';
    case 'semiannual':
    case 'semestral':
      return 'Semestral';
    case 'yearly':
    case 'anual':
      return 'Anual';
    default:
      return 'Mensal';
  }
}

// MARK: - Formatting, Dates & Pure Business Functions

final Random _rng = Random();
const String _uidChars = '0123456789abcdefghijklmnopqrstuvwxyz';

String uid() {
  return String.fromCharCodes(
    Iterable.generate(
      7,
      (_) => _uidChars.codeUnitAt(_rng.nextInt(_uidChars.length)),
    ),
  );
}

String pad2(int n) => n.toString().padLeft(2, '0');

String todayISO() {
  final now = DateTime.now();
  return '${now.year.toString().padLeft(4, '0')}-${pad2(now.month)}-${pad2(now.day)}';
}

DateTime dateFromISO(String s) {
  final parts = s.split('-');
  if (parts.length == 3) {
    final y = int.tryParse(parts[0]) ?? DateTime.now().year;
    final m = int.tryParse(parts[1]) ?? 1;
    final d = int.tryParse(parts[2]) ?? 1;
    return DateTime(y, m, d);
  }
  return DateTime.now();
}

String isoFromDate(DateTime d) {
  return '${d.year.toString().padLeft(4, '0')}-${pad2(d.month)}-${pad2(d.day)}';
}

int daysBetween(String fromISO, String toISO) {
  final d1 = dateFromISO(fromISO);
  final d2 = dateFromISO(toISO);
  final utc1 = DateTime.utc(d1.year, d1.month, d1.day);
  final utc2 = DateTime.utc(d2.year, d2.month, d2.day);
  return utc2.difference(utc1).inDays;
}

String formatCurrency(
  int cents,
  String currencyCode, {
  bool showSymbol = true,
}) {
  final meta = currencyMetaFor(currencyCode);
  final isNegative = cents < 0;
  final absCents = cents.abs();
  final intPart = absCents ~/ 100;
  final dec = absCents % 100;

  final intStr = intPart.toString();
  final buffer = StringBuffer();
  for (int i = 0; i < intStr.length; i++) {
    if (i > 0 && (intStr.length - i) % 3 == 0) {
      buffer.write('.');
    }
    buffer.write(intStr[i]);
  }

  final String numStr;
  if (meta.decimals == 0 && dec == 0) {
    numStr = buffer.toString();
  } else {
    final decPart = dec.toString().padLeft(2, '0');
    numStr = '${buffer.toString()},$decPart';
  }

  if (!showSymbol) {
    return isNegative ? '-$numStr' : numStr;
  }
  final formatted = '${meta.symbol} $numStr';
  return isNegative ? '-$formatted' : formatted;
}

String brl(int cents, {bool showSymbol = true}) {
  return formatCurrency(cents, 'BRL', showSymbol: showSymbol);
}

double exchangeRateBetween({
  required String fromCurrency,
  required String toCurrency,
  Map<String, CurrencyRateInfo>? rates,
}) {
  final from = fromCurrency.trim().toUpperCase();
  final to = toCurrency.trim().toUpperCase();
  if (from == to) return 1.0;

  double rateToBrl(String code) {
    if (code == 'BRL') return 1.0;
    final r = rates?[code];
    if (r != null && r.rate > 0) return r.rate;
    final fb = kFallbackRatesBrl[code];
    if (fb != null && fb > 0) return fb;
    return 1.0;
  }

  final fromBrl = rateToBrl(from);
  final toBrl = rateToBrl(to);
  if (toBrl <= 0) return 1.0;
  return fromBrl / toBrl;
}

int convertCents(
  int cents, {
  required String fromCurrency,
  required String toCurrency,
  Map<String, CurrencyRateInfo>? rates,
  double? customRate,
}) {
  final from = fromCurrency.trim().toUpperCase();
  final to = toCurrency.trim().toUpperCase();
  if (from == to) return cents;

  final rate = customRate ??
      exchangeRateBetween(
        fromCurrency: from,
        toCurrency: to,
        rates: rates,
      );
  return (cents * rate).round();
}

String formatRateDate(String? iso) {
  if (iso == null || iso.trim().isEmpty) return '';
  final trimmed = iso.trim();
  try {
    final dt = DateTime.parse(trimmed).toLocal();
    final now = DateTime.now();
    final isToday = dt.year == now.year && dt.month == now.month && dt.day == now.day;
    final timeStr = '${pad2(dt.hour)}:${pad2(dt.minute)}';
    if (isToday) {
      return 'hoje às $timeStr';
    }
    return '${pad2(dt.day)}/${pad2(dt.month)} às $timeStr';
  } catch (_) {
    return trimmed.length >= 10 ? fmtDate(trimmed.substring(0, 10)) : trimmed;
  }
}

String formatInputCents(int cents) {
  final absCents = cents.abs();
  final intPart = absCents ~/ 100;
  final decPart = (absCents % 100).toString().padLeft(2, '0');
  return '$intPart,$decPart';
}

int? parseCents(String s) {
  final trimmed = s.trim();
  if (trimmed.isEmpty) return null;
  String normalized;
  if (trimmed.contains(',')) {
    normalized = trimmed.replaceAll('.', '').replaceAll(',', '.');
  } else {
    normalized = trimmed;
  }
  normalized = normalized.replaceAll(RegExp(r'[^0-9.\-]'), '');
  final val = double.tryParse(normalized);
  if (val == null || val.isNaN) return null;
  return (val * 100.0).round();
}

String fmtDate(String iso) {
  final parts = iso.split('-');
  if (parts.length != 3) return iso;
  return '${parts[2]}/${parts[1]}/${parts[0]}';
}

String fmtDateShortYear(String iso) {
  final parts = iso.split('-');
  if (parts.length != 3) return iso;
  final year = parts[0].length >= 2 ? parts[0].substring(parts[0].length - 2) : parts[0];
  return '${parts[2]}/${parts[1]}/$year';
}

const List<String> _ptMonthsFull = [
  'janeiro',
  'fevereiro',
  'março',
  'abril',
  'maio',
  'junho',
  'julho',
  'agosto',
  'setembro',
  'outubro',
  'novembro',
  'dezembro',
];

const List<String> _ptWeekdaysShort = [
  'seg',
  'ter',
  'qua',
  'qui',
  'sex',
  'sáb',
  'dom',
];

String fmtMonth(String ym) {
  final parts = ym.split('-');
  if (parts.length < 2) return ym;
  final y = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (y == null || m == null || m < 1 || m > 12) return ym;
  final mName = _ptMonthsFull[m - 1];
  return '${mName[0].toUpperCase()}${mName.substring(1)} de $y';
}

String formatInvoiceKeyForDisplay(String ik) {
  final clean = ik.trim();
  final parts = clean.split('-');
  if (parts.length == 2) {
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (y != null && m != null) {
      return '${pad2(m)}/${y.toString().padLeft(4, '0')}';
    }
  }
  return clean;
}

String weekdayShort(String iso) {
  final d = dateFromISO(iso);
  return _ptWeekdaysShort[d.weekday - 1];
}

String removeDiacritics(String str) {
  const withDia =
      'ÀÁÂÃÄÅàáâãäåÒÓÔÕÕÖØòóôõöøÈÉÊËèéêëðÇçÐÌÍÎÏìíîïÙÚÛÜùúûüÑñŠšŸÿýŽž';
  const withoutDia =
      'AAAAAAaaaaaaOOOOOOOooooooEEEEeeeeeCcDIIIIiiiiUUUUuuuuNnSsYyyZz';
  var result = str;
  for (int i = 0; i < withDia.length; i++) {
    result = result.replaceAll(withDia[i], withoutDia[i]);
  }
  return result;
}

int cmpPt(String a, String b) {
  final na = removeDiacritics(a).toLowerCase();
  final nb = removeDiacritics(b).toLowerCase();
  return na.compareTo(nb);
}

int cmpPath(String a, String b) {
  final pa = a.split(kCategorySep);
  final pb = b.split(kCategorySep);
  final topCmp = cmpPt(pa[0], pb[0]);
  if (topCmp != 0) return topCmp;
  final sa = pa.length > 1 ? pa[1] : '';
  final sb = pb.length > 1 ? pb[1] : '';
  return cmpPt(sa, sb);
}

int byCatSort(CategoryItem a, CategoryItem b) {
  final tc = cmpPt(a.type, b.type);
  if (tc != 0) return tc;
  return cmpPath(a.path, b.path);
}

bool isPredictionPayee(String payee) {
  final norm = removeDiacritics(payee).trim().toLowerCase();
  return norm.startsWith('previsao');
}

final RegExp _installmentStripRegex = RegExp(
  r'(?:\s*[-–—•:]\s*)?(?:\(\s*(?:parc(?:ela)?\.?\s*)?(\d{1,3})\s*\/\s*(\d{1,3})\s*\)|\[\s*(?:parc(?:ela)?\.?\s*)?(\d{1,3})\s*\/\s*(\d{1,3})\s*\]|(?:parc(?:ela)?\.?\s*)?\b(\d{1,3})\s*\/\s*(\d{1,3})\b)',
  caseSensitive: false,
);

final RegExp _multiSpaceRegex = RegExp(r'\s{2,}');
final RegExp _edgePunctRegex = RegExp(r'^[-–—•:]+\s*|\s*[-–—•:]+$');

/// Remove marcações de número de parcela da descrição/favorecido
/// (ex: "Amazon 1/3", "Logitech Mouse Bluetooth 8/12", "Mercado Livre 7/24", "Loja (1/12)").
String stripInstallmentFromPayee(String payee) {
  final raw = payee.trim();
  if (raw.isEmpty) return '';
  if (!raw.contains('/')) return raw;

  var cleaned = raw.replaceAllMapped(_installmentStripRegex, (match) {
    final g1 = match.group(1) ?? match.group(3) ?? match.group(5);
    final g2 = match.group(2) ?? match.group(4) ?? match.group(6);
    final n = int.tryParse(g1 ?? '');
    final m = int.tryParse(g2 ?? '');
    if (n != null && m != null && n >= 1 && m >= 1 && n <= m && m <= 360) {
      return '';
    }
    return match.group(0) ?? '';
  });

  cleaned = cleaned.replaceAll(_multiSpaceRegex, ' ').trim();
  cleaned = cleaned.replaceAll(_edgePunctRegex, '').trim();
  return cleaned;
}

final RegExp _installmentExtractSafeRegex = RegExp(
  r'(?:\(\s*(?:parc(?:ela)?\.?\s*)?(\d{1,3})\s*\/\s*(\d{1,3})\s*\)|\[\s*(?:parc(?:ela)?\.?\s*)?(\d{1,3})\s*\/\s*(\d{1,3})\s*\]|(?:parc(?:ela)?\.?\s+)(\d{1,3})\s*\/\s*(\d{1,3})\b|\b(\d{1,3})\s*\/\s*(\d{1,3})\s*$)',
  caseSensitive: false,
);

/// Extrai número da parcela (`pn`) e total de parcelas (`pt`) de uma descrição, se válido.
/// Evita falsos positivos com datas no meio da descrição (ex.: "PIX 05/11 MARIA").
({int pn, int pt})? extractInstallmentFromPayee(String payee) {
  final raw = payee.trim();
  if (raw.isEmpty || !raw.contains('/')) return null;
  for (final match in _installmentExtractSafeRegex.allMatches(raw)) {
    final g1 =
        match.group(1) ?? match.group(3) ?? match.group(5) ?? match.group(7);
    final g2 =
        match.group(2) ?? match.group(4) ?? match.group(6) ?? match.group(8);
    final n = int.tryParse(g1 ?? '');
    final m = int.tryParse(g2 ?? '');
    if (n != null && m != null && n >= 1 && m >= 2 && n <= m && m <= 360) {
      return (pn: n, pt: m);
    }
  }
  return null;
}

/// Retorna o texto do badge de parcela (ex.: "1/3") quando o lançamento é parcelado.
String formatInstallmentBadge(Transaction tx) {
  if (tx.pn != null && tx.pt != null && tx.pt! > 1) {
    return '${tx.pn}/${tx.pt}';
  }
  return '';
}

int? parseBaseFromMemo(String memo) {
  final regex = RegExp(
    r'\[(?:Previsão base|Previsao base|Base):\s*(?:R\$\s*)?([0-9.,]+)\]',
    caseSensitive: false,
  );
  final match = regex.firstMatch(memo);
  if (match == null) return null;
  final raw = match.group(1);
  if (raw == null) return null;
  return parseCents(raw);
}

String memoWithBaseTag(String memo, int baseCents) {
  final cleanVal = brl(baseCents).replaceAll('\u00A0', ' ');
  final tag = '[Previsão base: $cleanVal]';
  final regex = RegExp(
    r'\s*\[(?:Previsão base|Previsao base|Base):[^\]]+\]',
    caseSensitive: false,
  );
  final stripped = memo.replaceAll(regex, '').trim();
  return stripped.isEmpty ? tag : '$tag $stripped';
}

int daysInMonth(int year, int month) {
  return DateTime(year, month + 1, 0).day;
}

String dayIn(int year, int month, int day) {
  final maxDay = daysInMonth(year, month);
  return pad2(day < maxDay ? day : maxDay);
}

String addMonthsYM(String key, int n) {
  final parts = key.split('-');
  if (parts.length < 2) return key;
  int y = int.tryParse(parts[0]) ?? DateTime.now().year;
  int m = (int.tryParse(parts[1]) ?? 1) + n - 1;
  y += (m / 12).floor();
  m = ((m % 12) + 12) % 12 + 1;
  return '${y.toString().padLeft(4, '0')}-${pad2(m)}';
}

String addDaysDate(String iso, int n) {
  final d = dateFromISO(iso);
  final next = DateTime(d.year, d.month, d.day + n);
  return isoFromDate(next);
}

String addMonthsDate(String iso, int n) {
  final parts = iso.split('-');
  if (parts.length != 3) return iso;
  final y = int.tryParse(parts[0]) ?? DateTime.now().year;
  final m = int.tryParse(parts[1]) ?? 1;
  final d = int.tryParse(parts[2]) ?? 1;
  final ym = addMonthsYM('${y.toString().padLeft(4, '0')}-${pad2(m)}', n);
  final ymParts = ym.split('-');
  final ny = int.tryParse(ymParts[0]) ?? y;
  final nm = int.tryParse(ymParts[1]) ?? m;
  return '$ym-${dayIn(ny, nm, d)}';
}

String addYearsDate(String iso, int n) {
  final parts = iso.split('-');
  if (parts.length != 3) return iso;
  final y = int.tryParse(parts[0]) ?? DateTime.now().year;
  final m = int.tryParse(parts[1]) ?? 1;
  final d = int.tryParse(parts[2]) ?? 1;
  final ny = y + n;
  return '${ny.toString().padLeft(4, '0')}-${pad2(m)}-${dayIn(ny, m, d)}';
}

String addFreqDate(String iso, String freq, int n) {
  switch (freq) {
    case 'daily':
    case 'diario':
    case 'diário':
      return addDaysDate(iso, n);
    case 'weekly':
    case 'semanal':
      return addDaysDate(iso, n * 7);
    case 'biweekly':
    case 'quinzenal':
      return addDaysDate(iso, n * 15);
    case 'monthly':
    case 'mensal':
      return addMonthsDate(iso, n);
    case 'bimonthly':
    case 'bimestral':
      return addMonthsDate(iso, n * 2);
    case 'quarterly':
    case 'trimestral':
      return addMonthsDate(iso, n * 3);
    case 'semiannual':
    case 'semestral':
      return addMonthsDate(iso, n * 6);
    case 'yearly':
    case 'anual':
      return addYearsDate(iso, n);
    default:
      return addMonthsDate(iso, n);
  }
}

String invKeyFor(CardConfig card, String date) {
  final parts = date.split('-');
  if (parts.length != 3) {
    return date.length >= 7 ? date.substring(0, 7) : date;
  }
  final y = int.tryParse(parts[0]) ?? DateTime.now().year;
  final m = int.tryParse(parts[1]) ?? 1;
  final d = int.tryParse(parts[2]) ?? 1;
  final k = '${y.toString().padLeft(4, '0')}-${pad2(m)}';
  final closeMonth = d > card.closeDay ? addMonthsYM(k, 1) : k;
  return card.dueDay <= card.closeDay ? addMonthsYM(closeMonth, 1) : closeMonth;
}

({String close, String due}) invDates(CardConfig card, String key) {
  final parts = key.split('-');
  if (parts.length != 2) {
    return (close: '$key-01', due: '$key-10');
  }
  final y = int.tryParse(parts[0]) ?? DateTime.now().year;
  final m = int.tryParse(parts[1]) ?? 1;
  final closeKey = card.dueDay <= card.closeDay ? addMonthsYM(key, -1) : key;
  final cParts = closeKey.split('-');
  final cy = int.tryParse(cParts[0]) ?? y;
  final cm = int.tryParse(cParts[1]) ?? m;
  return (
    close: '$closeKey-${dayIn(cy, cm, card.closeDay)}',
    due: '$key-${dayIn(y, m, card.dueDay)}',
  );
}

/// Retorna se a fatura especificada (chave 'YYYY-MM') é considerada vigente para o cartão na data de referência (hoje).
/// Para contas de cartão de crédito, a fatura vigente é:
/// 1) A fatura aberta do ciclo atual (onde caem os novos lançamentos realizados hoje: invKeyFor(card, today)); OU
/// 2) A fatura que fechou recentemente mas cujo vencimento ainda não ocorreu (closeDate <= today && dueDate >= today).
/// Faturas com vencimento já decorrido no passado (dueDate < today) são consideradas faturas anteriores/passadas e não vigentes.
bool isVigenteInvoice({
  required CardConfig cardCfg,
  required String invoiceKey,
  Account? account,
  String? today,
}) {
  final refToday = today ?? todayISO();
  final currentOpenKey = invKeyFor(cardCfg, refToday);
  if (invoiceKey == currentOpenKey) {
    return true;
  }

  final invInfo = account?.invoices?[invoiceKey];
  final dueDate = (invInfo != null && invInfo.due.isNotEmpty)
      ? invInfo.due
      : invDates(cardCfg, invoiceKey).due;
  final closeDate = (invInfo != null && invInfo.close.isNotEmpty)
      ? invInfo.close
      : invDates(cardCfg, invoiceKey).close;

  // Fatura fechada recentemente aguardando quitação até a data de vencimento
  if (closeDate.compareTo(refToday) <= 0 && dueDate.compareTo(refToday) >= 0) {
    return true;
  }

  return false;
}

List<({String key, String label})> invoiceOptions({
  required CardConfig card,
  String? aroundDate,
  List<String> existingKeys = const [],
}) {
  final baseDate = aroundDate ?? todayISO();
  final baseKey = invKeyFor(card, baseDate);
  final keys = <String>{};
  for (int i = -6; i <= 12; i++) {
    keys.add(addMonthsYM(baseKey, i));
  }
  keys.addAll(existingKeys);
  final sorted = keys.toList()..sort();
  return sorted.map((k) {
    final d = invDates(card, k);
    final mLabel = fmtMonth(k);
    return (key: k, label: '$mLabel (Vence ${fmtDate(d.due)})');
  }).toList();
}

List<int> splitAmt(int total, int count) {
  if (count <= 0) return [total];
  final b = total ~/ count;
  final r = total - b * count;
  final g = total >= 0 ? 1 : -1;
  return List<int>.generate(count, (i) => b + (i < r.abs() ? g : 0));
}

/// Resultado da verificação de teto de limite de gastos para um novo lançamento.
class BudgetCheckResult {
  final String categoryPath;
  final int budgetCents;
  final int currentSpentCents;
  final int newAmountCents;
  final String currency;
  final String month;

  BudgetCheckResult({
    required this.categoryPath,
    required this.budgetCents,
    required this.currentSpentCents,
    required this.newAmountCents,
    required this.currency,
    required this.month,
  });

  int get availableBeforeCents =>
      (budgetCents - currentSpentCents) > 0 ? (budgetCents - currentSpentCents) : 0;
  int get totalProjectedCents => currentSpentCents + newAmountCents;
  int get excessCents =>
      (totalProjectedCents - budgetCents) > 0 ? (totalProjectedCents - budgetCents) : 0;
  String get monthLabel => fmtMonth(month);
}
