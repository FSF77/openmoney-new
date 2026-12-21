import 'dart:math';

enum InvestAssetClass {
  stock,
  fii,
  etf,
  bdr,
  fixedIncome,
  tesouro,
  pension,
  fund,
  crypto,
  other;

  String get label {
    switch (this) {
      case InvestAssetClass.stock:
        return 'Ações';
      case InvestAssetClass.fii:
        return 'FIIs';
      case InvestAssetClass.etf:
        return 'ETFs';
      case InvestAssetClass.bdr:
        return 'BDRs';
      case InvestAssetClass.fixedIncome:
        return 'Renda Fixa';
      case InvestAssetClass.tesouro:
        return 'Tesouro Direto';
      case InvestAssetClass.pension:
        return 'Previdência';
      case InvestAssetClass.fund:
        return 'Fundos';
      case InvestAssetClass.crypto:
        return 'Criptomoedas';
      case InvestAssetClass.other:
        return 'Outros';
    }
  }

  String get shortLabel {
    switch (this) {
      case InvestAssetClass.stock:
        return 'Ação';
      case InvestAssetClass.fii:
        return 'FII';
      case InvestAssetClass.etf:
        return 'ETF';
      case InvestAssetClass.bdr:
        return 'BDR';
      case InvestAssetClass.fixedIncome:
        return 'RF';
      case InvestAssetClass.tesouro:
        return 'Tesouro';
      case InvestAssetClass.pension:
        return 'Prev';
      case InvestAssetClass.fund:
        return 'Fundo';
      case InvestAssetClass.crypto:
        return 'Cripto';
      case InvestAssetClass.other:
        return 'Outro';
    }
  }

  bool get isVariableIncome =>
      this == stock ||
      this == fii ||
      this == etf ||
      this == bdr ||
      this == crypto;

  bool get isFixedIncome => this == fixedIncome || this == tesouro;

  bool get isPension => this == pension;

  bool get isFund => this == fund;

  int get maxQtyDecimals {
    switch (this) {
      case InvestAssetClass.crypto:
        return 8;
      case InvestAssetClass.fund:
        return 6;
      case InvestAssetClass.tesouro:
      case InvestAssetClass.other:
        return 4;
      case InvestAssetClass.fixedIncome:
      case InvestAssetClass.pension:
        return 2;
      case InvestAssetClass.stock:
      case InvestAssetClass.fii:
      case InvestAssetClass.etf:
      case InvestAssetClass.bdr:
        return 2;
    }
  }

  static InvestAssetClass fromString(String? raw) {
    final s = (raw ?? '').trim().toLowerCase();
    for (final v in InvestAssetClass.values) {
      if (v.name.toLowerCase() == s) return v;
    }
    if (s.contains('acao') || s.contains('ações') || s == 'stock') {
      return InvestAssetClass.stock;
    }
    if (s.contains('fii') || s.contains('imobili')) return InvestAssetClass.fii;
    if (s.contains('etf')) return InvestAssetClass.etf;
    if (s.contains('bdr')) return InvestAssetClass.bdr;
    if (s.contains('tesouro')) return InvestAssetClass.tesouro;
    if (s.contains('previd') ||
        s.contains('pgbl') ||
        s.contains('vgbl') ||
        s == 'pension') {
      return InvestAssetClass.pension;
    }
    if (s.contains('fundo') ||
        s == 'fund' ||
        s == 'fif' ||
        s == 'fim' ||
        s == 'fic') {
      return InvestAssetClass.fund;
    }
    if (s.contains('renda fixa') ||
        s.contains('cdb') ||
        s.contains('lci') ||
        s.contains('lca') ||
        s == 'rf') {
      return InvestAssetClass.fixedIncome;
    }
    if (s.contains('cripto') || s.contains('crypto')) {
      return InvestAssetClass.crypto;
    }
    return InvestAssetClass.other;
  }
}

enum InvestFixedIncomeIndexer {
  cdi,
  selic,
  ipca,
  prefixado,
  other;

  String get label {
    switch (this) {
      case InvestFixedIncomeIndexer.cdi:
        return '% do CDI';
      case InvestFixedIncomeIndexer.selic:
        return 'Selic +';
      case InvestFixedIncomeIndexer.ipca:
        return 'IPCA +';
      case InvestFixedIncomeIndexer.prefixado:
        return 'Prefixado';
      case InvestFixedIncomeIndexer.other:
        return 'Outro';
    }
  }

  static InvestFixedIncomeIndexer fromString(String? raw) {
    final s = (raw ?? '').trim().toLowerCase();
    for (final v in InvestFixedIncomeIndexer.values) {
      if (v.name.toLowerCase() == s) return v;
    }
    if (s.contains('cdi')) return InvestFixedIncomeIndexer.cdi;
    if (s.contains('selic')) return InvestFixedIncomeIndexer.selic;
    if (s.contains('ipca')) return InvestFixedIncomeIndexer.ipca;
    if (s.contains('pre')) return InvestFixedIncomeIndexer.prefixado;
    return InvestFixedIncomeIndexer.other;
  }
}

enum InvestOpType {
  buy,
  sell,
  dividend,
  jcp,
  fiiYield,
  amortization,
  split,
  inplit,
  bonus,
  initialPosition,
  comeCotas;

  String get label {
    switch (this) {
      case InvestOpType.buy:
        return 'Compra';
      case InvestOpType.sell:
        return 'Venda';
      case InvestOpType.dividend:
        return 'Dividendo';
      case InvestOpType.jcp:
        return 'JCP';
      case InvestOpType.fiiYield:
        return 'Rendimento';
      case InvestOpType.amortization:
        return 'Amortização';
      case InvestOpType.split:
        return 'Desdobramento';
      case InvestOpType.inplit:
        return 'Grupamento';
      case InvestOpType.bonus:
        return 'Bonificação';
      case InvestOpType.initialPosition:
        return 'Posição Inicial';
      case InvestOpType.comeCotas:
        return 'Come-cotas';
    }
  }

  bool get isCashOut => this == buy;

  bool get isCashIn =>
      this == sell ||
      this == dividend ||
      this == jcp ||
      this == fiiYield ||
      this == amortization;

  bool get isIncome =>
      this == dividend || this == jcp || this == fiiYield;

  static InvestOpType fromString(String? raw) {
    final s = (raw ?? '').trim().toLowerCase();
    for (final v in InvestOpType.values) {
      if (v.name.toLowerCase() == s) return v;
    }
    if (s.contains('compra')) return InvestOpType.buy;
    if (s.contains('venda')) return InvestOpType.sell;
    if (s.contains('dividendo')) return InvestOpType.dividend;
    if (s.contains('jcp')) return InvestOpType.jcp;
    if (s.contains('rendimento')) return InvestOpType.fiiYield;
    if (s.contains('amortiza')) return InvestOpType.amortization;
    if (s.contains('desdobramento') || s == 'split') return InvestOpType.split;
    if (s.contains('grupamento') || s == 'inplit') return InvestOpType.inplit;
    if (s.contains('bonifica')) return InvestOpType.bonus;
    if (s.contains('inicial')) return InvestOpType.initialPosition;
    if (s.contains('come') || s == 'come_cotas' || s == 'comecotas') {
      return InvestOpType.comeCotas;
    }
    return InvestOpType.buy;
  }
}

String _genInvestUid() {
  final ts = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final r = Random().nextInt(0xFFFFFF).toRadixString(36);
  return 'inv_${ts}_$r';
}

/// Formata quantidade respeitando precisão do tipo de ativo (até 8 casas para cripto).
String formatInvestQty(double qty, InvestAssetClass cls) {
  final decimals = cls.maxQtyDecimals;
  if ((qty - qty.roundToDouble()).abs() < 1e-9) {
    return qty.round().toString();
  }
  final fixed = qty.toStringAsFixed(decimals);
  var trimmed = fixed.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
  return trimmed.replaceAll('.', ',');
}

class InvestAsset {
  String id;
  String ticker;
  String name;
  InvestAssetClass assetClass;
  String? subType;
  String accountId;
  String currency;

  // Renda Fixa & Tesouro
  InvestFixedIncomeIndexer? indexer;
  double? ratePct;
  String? maturityDate; // YYYY-MM-DD
  String? liquidity; // 'daily' | 'maturity'
  bool taxExempt;

  // Previdência Privada (PGBL / VGBL)
  String? pensionType; // 'VGBL' | 'PGBL'
  String? pensionTaxRegime; // 'regressivo' | 'progressivo'
  String? cnpj;
  bool isCorporatePension;

  // Fundos de Investimento (CVM)
  String? fundClassification; // 'Renda Fixa' | 'Multimercado' | 'Ações' | 'Cambial'
  String? fundTaxRegime; // 'longoPrazo' | 'curtoPrazo' | 'acoes' | 'isento'
  double? quotaValue; // valor exato da cota (até 8 casas decimais)
  String? quotaDate; // YYYY-MM-DD

  // Cotação Atualizada (em centavos inteiros; em Previdência representa o Saldo Bruto Total)
  int? currentPriceCents;
  String? priceUpdatedAt;
  bool manualPrice;
  String? priceSource;
  String? memo;
  bool inactive;
  bool isForeignCustody;

  InvestAsset({
    String? id,
    required this.ticker,
    required this.name,
    required this.assetClass,
    this.subType,
    required this.accountId,
    String? currency,
    this.indexer,
    this.ratePct,
    this.maturityDate,
    this.liquidity,
    this.taxExempt = false,
    this.pensionType,
    this.pensionTaxRegime,
    this.cnpj,
    this.isCorporatePension = false,
    this.fundClassification,
    this.fundTaxRegime,
    this.quotaValue,
    this.quotaDate,
    this.currentPriceCents,
    this.priceUpdatedAt,
    this.manualPrice = false,
    this.priceSource,
    this.memo,
    this.inactive = false,
    this.isForeignCustody = false,
  }) : id = (id != null && id.trim().isNotEmpty) ? id.trim() : _genInvestUid(),
        currency = (currency != null && currency.trim().isNotEmpty)
            ? currency.trim().toUpperCase()
            : 'BRL';

  bool get isFixedIncome => assetClass.isFixedIncome;

  bool get isPension => assetClass.isPension;

  bool get isFund => assetClass.isFund;

  bool effectiveIsForeignCustody({bool accountIsForeign = false}) =>
      isForeignCustody ||
      accountIsForeign ||
      (currency != 'BRL' && assetClass != InvestAssetClass.bdr);

  String get fundBadgeSummary {
    if (!isFund) return '';
    final cls = (fundClassification ?? subType ?? '').trim();
    final regLabel = switch ((fundTaxRegime ?? 'longoPrazo').trim()) {
      'curtoPrazo' => 'Curto Prazo',
      'acoes' => 'Ações 15%',
      'isento' => 'Isento',
      _ => 'Longo Prazo',
    };
    return cls.isNotEmpty ? '$cls · $regLabel' : regLabel;
  }

  String get pensionBadgeSummary {
    if (!isPension) return '';
    final mod = (pensionType ?? 'VGBL').trim().toUpperCase();
    final reg = (pensionTaxRegime ?? 'regressivo').toLowerCase() == 'progressivo'
        ? 'Progressivo'
        : 'Regressivo';
    final corp = isCorporatePension ? ' · Corp.' : '';
    return '$mod · $reg$corp';
  }

  String get displayCode =>
      ticker.trim().isNotEmpty ? ticker.trim().toUpperCase() : name.trim();

  String get indexerSummary {
    if (!isFixedIncome || indexer == null) return '';
    final r = ratePct;
    switch (indexer!) {
      case InvestFixedIncomeIndexer.cdi:
        return '${r != null ? _fmtPctNum(r) : "100"}% CDI';
      case InvestFixedIncomeIndexer.selic:
        return r != null && r != 0 ? 'Selic + ${_fmtPctNum(r)}%' : 'Selic';
      case InvestFixedIncomeIndexer.ipca:
        return r != null ? 'IPCA + ${_fmtPctNum(r)}%' : 'IPCA';
      case InvestFixedIncomeIndexer.prefixado:
        return r != null ? '${_fmtPctNum(r)}% a.a.' : 'Prefixado';
      case InvestFixedIncomeIndexer.other:
        return subType ?? 'Renda Fixa';
    }
  }

  static String _fmtPctNum(double v) {
    if ((v - v.roundToDouble()).abs() < 1e-6) {
      return v.round().toString();
    }
    return v.toStringAsFixed(2).replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '').replaceAll('.', ',');
  }

  factory InvestAsset.fromJson(Map<String, dynamic> json) {
    final cls = InvestAssetClass.fromString(json['assetClass'] as String?);
    final rawSub = (json['subType'] as String?)?.trim();
    final rawTaxExempt = json['taxExempt'] as bool?;
    final autoExempt = rawSub != null &&
        (rawSub.toUpperCase().contains('LCI') ||
            rawSub.toUpperCase().contains('LCA') ||
            rawSub.toUpperCase().contains('CRI') ||
            rawSub.toUpperCase().contains('CRA'));
    return InvestAsset(
      id: json['id'] as String?,
      ticker: (json['ticker'] as String? ?? '').trim(),
      name: (json['name'] as String? ?? '').trim(),
      assetClass: cls,
      subType: (rawSub != null && rawSub.isNotEmpty) ? rawSub : null,
      accountId: json['accountId'] as String? ?? '',
      currency: json['currency'] as String? ?? 'BRL',
      indexer: json['indexer'] != null
          ? InvestFixedIncomeIndexer.fromString(json['indexer'] as String?)
          : null,
      ratePct: (json['ratePct'] as num?)?.toDouble(),
      maturityDate: (json['maturityDate'] as String?)?.trim().isNotEmpty == true
          ? (json['maturityDate'] as String).trim()
          : null,
      liquidity: (json['liquidity'] as String?)?.trim().isNotEmpty == true
          ? (json['liquidity'] as String).trim()
          : null,
      taxExempt: rawTaxExempt ?? autoExempt,
      pensionType: (json['pensionType'] as String?)?.trim().isNotEmpty == true
          ? (json['pensionType'] as String).trim().toUpperCase()
          : null,
      pensionTaxRegime:
          (json['pensionTaxRegime'] as String?)?.trim().isNotEmpty == true
              ? (json['pensionTaxRegime'] as String).trim().toLowerCase()
              : null,
      cnpj: (json['cnpj'] as String?)?.trim().isNotEmpty == true
          ? (json['cnpj'] as String).trim()
          : null,
      isCorporatePension: json['isCorporatePension'] as bool? ?? false,
      fundClassification:
          (json['fundClassification'] as String?)?.trim().isNotEmpty == true
              ? (json['fundClassification'] as String).trim()
              : null,
      fundTaxRegime:
          (json['fundTaxRegime'] as String?)?.trim().isNotEmpty == true
              ? (json['fundTaxRegime'] as String).trim()
              : null,
      quotaValue: (json['quotaValue'] as num?)?.toDouble(),
      quotaDate: (json['quotaDate'] as String?)?.trim().isNotEmpty == true
          ? (json['quotaDate'] as String).trim()
          : null,
      currentPriceCents: (json['currentPriceCents'] as num?)?.toInt(),
      priceUpdatedAt: json['priceUpdatedAt'] as String?,
      manualPrice: json['manualPrice'] as bool? ?? false,
      priceSource: json['priceSource'] as String?,
      memo: json['memo'] as String?,
      inactive: json['inactive'] as bool? ?? false,
      isForeignCustody: json['isForeignCustody'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'ticker': ticker,
        'name': name,
        'assetClass': assetClass.name,
        if (subType != null && subType!.trim().isNotEmpty) 'subType': subType,
        'accountId': accountId,
        if (currency != 'BRL') 'currency': currency,
        if (indexer != null) 'indexer': indexer!.name,
        if (ratePct != null) 'ratePct': ratePct,
        if (maturityDate != null) 'maturityDate': maturityDate,
        if (liquidity != null) 'liquidity': liquidity,
        if (taxExempt) 'taxExempt': taxExempt,
        if (pensionType != null && pensionType!.trim().isNotEmpty)
          'pensionType': pensionType,
        if (pensionTaxRegime != null && pensionTaxRegime!.trim().isNotEmpty)
          'pensionTaxRegime': pensionTaxRegime,
        if (cnpj != null && cnpj!.trim().isNotEmpty) 'cnpj': cnpj,
        if (isCorporatePension) 'isCorporatePension': isCorporatePension,
        if (fundClassification != null && fundClassification!.trim().isNotEmpty)
          'fundClassification': fundClassification,
        if (fundTaxRegime != null && fundTaxRegime!.trim().isNotEmpty)
          'fundTaxRegime': fundTaxRegime,
        if (quotaValue != null) 'quotaValue': quotaValue,
        if (quotaDate != null && quotaDate!.trim().isNotEmpty)
          'quotaDate': quotaDate,
        if (currentPriceCents != null) 'currentPriceCents': currentPriceCents,
        if (priceUpdatedAt != null) 'priceUpdatedAt': priceUpdatedAt,
        if (manualPrice) 'manualPrice': manualPrice,
        if (priceSource != null) 'priceSource': priceSource,
        if (memo != null && memo!.trim().isNotEmpty) 'memo': memo,
        if (inactive) 'inactive': inactive,
        if (isForeignCustody) 'isForeignCustody': true,
      };

  InvestAsset copyWith({
    String? id,
    String? ticker,
    String? name,
    InvestAssetClass? assetClass,
    String? subType,
    String? accountId,
    String? currency,
    InvestFixedIncomeIndexer? indexer,
    double? ratePct,
    String? maturityDate,
    String? liquidity,
    bool? taxExempt,
    String? pensionType,
    String? pensionTaxRegime,
    String? cnpj,
    bool? isCorporatePension,
    String? fundClassification,
    String? fundTaxRegime,
    double? quotaValue,
    String? quotaDate,
    bool clearQuota = false,
    int? currentPriceCents,
    bool clearCurrentPrice = false,
    String? priceUpdatedAt,
    bool? manualPrice,
    String? priceSource,
    String? memo,
    bool? inactive,
    bool? isForeignCustody,
  }) {
    return InvestAsset(
      id: id ?? this.id,
      ticker: ticker ?? this.ticker,
      name: name ?? this.name,
      assetClass: assetClass ?? this.assetClass,
      subType: subType ?? this.subType,
      accountId: accountId ?? this.accountId,
      currency: currency ?? this.currency,
      indexer: indexer ?? this.indexer,
      ratePct: ratePct ?? this.ratePct,
      maturityDate: maturityDate ?? this.maturityDate,
      liquidity: liquidity ?? this.liquidity,
      taxExempt: taxExempt ?? this.taxExempt,
      pensionType: pensionType ?? this.pensionType,
      pensionTaxRegime: pensionTaxRegime ?? this.pensionTaxRegime,
      cnpj: cnpj ?? this.cnpj,
      isCorporatePension: isCorporatePension ?? this.isCorporatePension,
      fundClassification: fundClassification ?? this.fundClassification,
      fundTaxRegime: fundTaxRegime ?? this.fundTaxRegime,
      quotaValue: (clearQuota || clearCurrentPrice)
          ? null
          : (quotaValue ?? this.quotaValue),
      quotaDate: (clearQuota || clearCurrentPrice)
          ? null
          : (quotaDate ?? this.quotaDate),
      currentPriceCents:
          clearCurrentPrice ? null : (currentPriceCents ?? this.currentPriceCents),
      priceUpdatedAt:
          clearCurrentPrice ? null : (priceUpdatedAt ?? this.priceUpdatedAt),
      manualPrice: manualPrice ?? this.manualPrice,
      priceSource:
          clearCurrentPrice ? null : (priceSource ?? this.priceSource),
      memo: memo ?? this.memo,
      inactive: inactive ?? this.inactive,
      isForeignCustody: isForeignCustody ?? this.isForeignCustody,
    );
  }
}

class InvestOperation {
  String id;
  String assetId;
  String accountId;
  InvestOpType type;
  String date; // YYYY-MM-DD
  double quantity;
  int unitPriceCents;
  int feesCents;
  int taxCents;
  int totalCents;
  String? linkedTxId;
  String? linkedTaxTxId;
  String memo;
  double createdAt;
  bool isEstimated;
  double? estimatedRatePerQuota;
  bool isDayTrade;
  int irrfCents;

  InvestOperation({
    String? id,
    required this.assetId,
    required this.accountId,
    required this.type,
    required this.date,
    required this.quantity,
    required this.unitPriceCents,
    this.feesCents = 0,
    this.taxCents = 0,
    int? totalCents,
    this.linkedTxId,
    this.linkedTaxTxId,
    this.memo = '',
    double? createdAt,
    this.isEstimated = false,
    this.estimatedRatePerQuota,
    this.isDayTrade = false,
    this.irrfCents = 0,
  }) : id = (id != null && id.trim().isNotEmpty) ? id.trim() : _genInvestUid(),
        totalCents = totalCents ??
            ((type == InvestOpType.buy || type == InvestOpType.initialPosition)
                ? ((quantity * unitPriceCents).round() + feesCents)
                : (type == InvestOpType.sell
                    ? max(0, (quantity * unitPriceCents).round() - feesCents)
                    : (quantity * unitPriceCents).round())),
        createdAt =
            createdAt ?? (DateTime.now().millisecondsSinceEpoch / 1000.0);

  factory InvestOperation.fromJson(Map<String, dynamic> json) {
    return InvestOperation(
      id: json['id'] as String?,
      assetId: json['assetId'] as String? ?? '',
      accountId: json['accountId'] as String? ?? '',
      type: InvestOpType.fromString(json['type'] as String?),
      date: json['date'] as String? ?? '',
      quantity: (json['quantity'] as num?)?.toDouble() ?? 0.0,
      unitPriceCents: (json['unitPriceCents'] as num?)?.toInt() ?? 0,
      feesCents: (json['feesCents'] as num?)?.toInt() ?? 0,
      taxCents: (json['taxCents'] as num?)?.toInt() ?? 0,
      totalCents: (json['totalCents'] as num?)?.toInt(),
      linkedTxId: json['linkedTxId'] as String?,
      linkedTaxTxId: json['linkedTaxTxId'] as String?,
      memo: json['memo'] as String? ?? '',
      createdAt: (json['createdAt'] as num?)?.toDouble(),
      isEstimated: json['isEstimated'] == true,
      estimatedRatePerQuota:
          (json['estimatedRatePerQuota'] as num?)?.toDouble(),
      isDayTrade: json['isDayTrade'] == true,
      irrfCents: (json['irrfCents'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'assetId': assetId,
        'accountId': accountId,
        'type': type.name,
        'date': date,
        'quantity': quantity,
        'unitPriceCents': unitPriceCents,
        if (feesCents != 0) 'feesCents': feesCents,
        if (taxCents != 0) 'taxCents': taxCents,
        'totalCents': totalCents,
        if (linkedTxId != null) 'linkedTxId': linkedTxId,
        if (linkedTaxTxId != null) 'linkedTaxTxId': linkedTaxTxId,
        if (memo.isNotEmpty) 'memo': memo,
        'createdAt': createdAt,
        if (isEstimated) 'isEstimated': true,
        if (isEstimated && estimatedRatePerQuota != null)
          'estimatedRatePerQuota': estimatedRatePerQuota,
        if (isDayTrade) 'isDayTrade': true,
        if (irrfCents != 0) 'irrfCents': irrfCents,
      };

  InvestOperation copyWith({
    String? id,
    String? assetId,
    String? accountId,
    InvestOpType? type,
    String? date,
    double? quantity,
    int? unitPriceCents,
    int? feesCents,
    int? taxCents,
    int? totalCents,
    String? linkedTxId,
    bool clearLinkedTx = false,
    String? linkedTaxTxId,
    bool clearLinkedTaxTx = false,
    String? memo,
    double? createdAt,
    bool? isEstimated,
    double? estimatedRatePerQuota,
    bool clearEstimatedRate = false,
    bool? isDayTrade,
    int? irrfCents,
  }) {
    return InvestOperation(
      id: id ?? this.id,
      assetId: assetId ?? this.assetId,
      accountId: accountId ?? this.accountId,
      type: type ?? this.type,
      date: date ?? this.date,
      quantity: quantity ?? this.quantity,
      unitPriceCents: unitPriceCents ?? this.unitPriceCents,
      feesCents: feesCents ?? this.feesCents,
      taxCents: taxCents ?? this.taxCents,
      totalCents: totalCents ?? this.totalCents,
      linkedTxId: clearLinkedTx ? null : (linkedTxId ?? this.linkedTxId),
      linkedTaxTxId:
          clearLinkedTaxTx ? null : (linkedTaxTxId ?? this.linkedTaxTxId),
      memo: memo ?? this.memo,
      createdAt: createdAt ?? this.createdAt,
      isEstimated: isEstimated ?? this.isEstimated,
      estimatedRatePerQuota: clearEstimatedRate
          ? null
          : (estimatedRatePerQuota ?? this.estimatedRatePerQuota),
      isDayTrade: isDayTrade ?? this.isDayTrade,
      irrfCents: irrfCents ?? this.irrfCents,
    );
  }
}

class MarketIndicators {
  double cdiAnnual;
  double selicAnnual;
  double ipca12m;
  String updatedAt;
  bool manual;
  Map<String, double> cdiDailySeries;

  MarketIndicators({
    this.cdiAnnual = 11.15,
    this.selicAnnual = 11.25,
    this.ipca12m = 4.50,
    this.updatedAt = '',
    this.manual = false,
    Map<String, double>? cdiDailySeries,
  }) : cdiDailySeries = cdiDailySeries ?? const {};

  factory MarketIndicators.fromJson(Map<String, dynamic> json) {
    final rawSeries = json['cdiDailySeries'];
    final parsedSeries = <String, double>{};
    if (rawSeries is Map) {
      for (final e in rawSeries.entries) {
        final v = (e.value as num?)?.toDouble();
        if (v != null && e.key != null) {
          parsedSeries[e.key.toString()] = v;
        }
      }
    }
    return MarketIndicators(
      cdiAnnual: (json['cdiAnnual'] as num?)?.toDouble() ?? 11.15,
      selicAnnual: (json['selicAnnual'] as num?)?.toDouble() ?? 11.25,
      ipca12m: (json['ipca12m'] as num?)?.toDouble() ?? 4.50,
      updatedAt: json['updatedAt'] as String? ?? '',
      manual: json['manual'] as bool? ?? false,
      cdiDailySeries: parsedSeries,
    );
  }

  Map<String, dynamic> toJson() => {
        'cdiAnnual': cdiAnnual,
        'selicAnnual': selicAnnual,
        'ipca12m': ipca12m,
        'updatedAt': updatedAt,
        if (manual) 'manual': manual,
        if (cdiDailySeries.isNotEmpty) 'cdiDailySeries': cdiDailySeries,
      };

  MarketIndicators copyWith({
    double? cdiAnnual,
    double? selicAnnual,
    double? ipca12m,
    String? updatedAt,
    bool? manual,
    Map<String, double>? cdiDailySeries,
  }) {
    return MarketIndicators(
      cdiAnnual: cdiAnnual ?? this.cdiAnnual,
      selicAnnual: selicAnnual ?? this.selicAnnual,
      ipca12m: ipca12m ?? this.ipca12m,
      updatedAt: updatedAt ?? this.updatedAt,
      manual: manual ?? this.manual,
      cdiDailySeries: cdiDailySeries ?? this.cdiDailySeries,
    );
  }
}

enum InvestPlanAllocationMode {
  percent,
  fixed;

  String get label =>
      this == InvestPlanAllocationMode.percent ? 'Percentual (%)' : 'Valor Fixo (R\$)';

  static InvestPlanAllocationMode fromStr(String? raw) {
    if (raw == 'fixed') return InvestPlanAllocationMode.fixed;
    return InvestPlanAllocationMode.percent;
  }
}

class InvestPlanAllocation {
  String assetId;
  double percent;
  int fixedAmountCents;

  InvestPlanAllocation({
    required this.assetId,
    this.percent = 0,
    this.fixedAmountCents = 0,
  });

  factory InvestPlanAllocation.fromJson(Map<String, dynamic> json) =>
      InvestPlanAllocation(
        assetId: json['assetId'] as String? ?? '',
        percent: (json['percent'] as num?)?.toDouble() ?? 0.0,
        fixedAmountCents: (json['fixedAmountCents'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'assetId': assetId,
        if (percent != 0) 'percent': percent,
        if (fixedAmountCents != 0) 'fixedAmountCents': fixedAmountCents,
      };

  InvestPlanAllocation copyWith({
    String? assetId,
    double? percent,
    int? fixedAmountCents,
  }) =>
      InvestPlanAllocation(
        assetId: assetId ?? this.assetId,
        percent: percent ?? this.percent,
        fixedAmountCents: fixedAmountCents ?? this.fixedAmountCents,
      );
}

class InvestContributionPlan {
  String id;
  String name;
  String sourceAccountId;
  String destAccountId;
  int dayOfMonth; // 1..28
  int amountCents;
  InvestPlanAllocationMode allocationMode;
  bool provisionTransfer;
  String? recurrenceRuleId;
  bool active;
  List<InvestPlanAllocation> allocations;
  List<String> executedMonths; // YYYY-MM
  String? startMonth; // YYYY-MM
  String? memo;

  InvestContributionPlan({
    String? id,
    required this.name,
    required this.sourceAccountId,
    required this.destAccountId,
    int dayOfMonth = 5,
    required this.amountCents,
    this.allocationMode = InvestPlanAllocationMode.percent,
    this.provisionTransfer = true,
    this.recurrenceRuleId,
    this.active = true,
    List<InvestPlanAllocation>? allocations,
    List<String>? executedMonths,
    String? startMonth,
    this.memo,
  })  : id = (id != null && id.trim().isNotEmpty) ? id.trim() : _genInvestUid(),
        dayOfMonth = dayOfMonth.clamp(1, 28),
        allocations = allocations ?? [],
        executedMonths = executedMonths ?? [],
        startMonth = (startMonth != null && startMonth.trim().length >= 7)
            ? startMonth.trim().substring(0, 7)
            : null;

  bool isExecutedForMonth(String ym) => executedMonths.contains(ym);

  int allocatedCentsFor(InvestPlanAllocation item) {
    if (allocationMode == InvestPlanAllocationMode.fixed) {
      return item.fixedAmountCents;
    }
    return (amountCents * (item.percent / 100.0)).round();
  }

  factory InvestContributionPlan.fromJson(Map<String, dynamic> json) {
    final rawAllocs = json['allocations'];
    final parsedAllocs = <InvestPlanAllocation>[];
    if (rawAllocs is List) {
      for (final a in rawAllocs) {
        if (a is Map) {
          parsedAllocs.add(
              InvestPlanAllocation.fromJson(Map<String, dynamic>.from(a)));
        }
      }
    }
    final rawExec = json['executedMonths'];
    final parsedExec = <String>[];
    if (rawExec is List) {
      for (final e in rawExec) {
        final s = e?.toString().trim() ?? '';
        if (s.isNotEmpty && !parsedExec.contains(s)) parsedExec.add(s);
      }
    }
    return InvestContributionPlan(
      id: json['id'] as String?,
      name: json['name'] as String? ?? 'Aporte Mensal',
      sourceAccountId: json['sourceAccountId'] as String? ?? '',
      destAccountId: json['destAccountId'] as String? ?? '',
      dayOfMonth: (json['dayOfMonth'] as num?)?.toInt() ?? 5,
      amountCents: (json['amountCents'] as num?)?.toInt() ?? 0,
      allocationMode: InvestPlanAllocationMode.fromStr(
          json['allocationMode'] as String?),
      provisionTransfer: json['provisionTransfer'] as bool? ?? true,
      recurrenceRuleId: (json['recurrenceRuleId'] as String?)?.trim().isNotEmpty == true
          ? (json['recurrenceRuleId'] as String).trim()
          : null,
      active: json['active'] as bool? ?? true,
      allocations: parsedAllocs,
      executedMonths: parsedExec,
      startMonth: json['startMonth'] as String?,
      memo: (json['memo'] as String?)?.trim().isNotEmpty == true
          ? (json['memo'] as String).trim()
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'sourceAccountId': sourceAccountId,
        'destAccountId': destAccountId,
        'dayOfMonth': dayOfMonth,
        'amountCents': amountCents,
        if (allocationMode != InvestPlanAllocationMode.percent)
          'allocationMode': allocationMode.name,
        if (!provisionTransfer) 'provisionTransfer': false,
        if (recurrenceRuleId != null) 'recurrenceRuleId': recurrenceRuleId,
        if (!active) 'active': false,
        if (allocations.isNotEmpty)
          'allocations': allocations.map((a) => a.toJson()).toList(),
        if (executedMonths.isNotEmpty) 'executedMonths': executedMonths,
        if (startMonth != null) 'startMonth': startMonth,
        if (memo != null && memo!.isNotEmpty) 'memo': memo,
      };

  InvestContributionPlan copyWith({
    String? id,
    String? name,
    String? sourceAccountId,
    String? destAccountId,
    int? dayOfMonth,
    int? amountCents,
    InvestPlanAllocationMode? allocationMode,
    bool? provisionTransfer,
    String? recurrenceRuleId,
    bool clearRecurrenceRuleId = false,
    bool? active,
    List<InvestPlanAllocation>? allocations,
    List<String>? executedMonths,
    String? startMonth,
    String? memo,
  }) =>
      InvestContributionPlan(
        id: id ?? this.id,
        name: name ?? this.name,
        sourceAccountId: sourceAccountId ?? this.sourceAccountId,
        destAccountId: destAccountId ?? this.destAccountId,
        dayOfMonth: dayOfMonth ?? this.dayOfMonth,
        amountCents: amountCents ?? this.amountCents,
        allocationMode: allocationMode ?? this.allocationMode,
        provisionTransfer: provisionTransfer ?? this.provisionTransfer,
        recurrenceRuleId: clearRecurrenceRuleId
            ? null
            : (recurrenceRuleId ?? this.recurrenceRuleId),
        active: active ?? this.active,
        allocations: allocations ??
            this.allocations.map((a) => a.copyWith()).toList(),
        executedMonths: executedMonths ?? List<String>.from(this.executedMonths),
        startMonth: startMonth ?? this.startMonth,
        memo: memo ?? this.memo,
      );
}
