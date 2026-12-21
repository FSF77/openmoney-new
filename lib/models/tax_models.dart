import 'dart:math';
import 'investment_models.dart';

String _genTaxUid() {
  final ts = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final r = Random().nextInt(0xFFFFFF).toRadixString(36);
  return 'tax_${ts}_$r';
}

enum IrpfCategoryTag {
  none,
  taxableIncome,
  exemptIncome,
  health,
  education,
  alimony,
  inss,
  pgbl,
  donation;

  String get label {
    switch (this) {
      case IrpfCategoryTag.none:
        return 'Não classificada';
      case IrpfCategoryTag.taxableIncome:
        return 'Renda Tributável (Salário/Pró-labore)';
      case IrpfCategoryTag.exemptIncome:
        return 'Renda Isenta (Distribuição de Lucros)';
      case IrpfCategoryTag.health:
        return 'Saúde (Dedutível)';
      case IrpfCategoryTag.education:
        return 'Educação (Dedutível)';
      case IrpfCategoryTag.alimony:
        return 'Pensão Alimentícia (Dedutível)';
      case IrpfCategoryTag.inss:
        return 'INSS / Previdência Oficial';
      case IrpfCategoryTag.pgbl:
        return 'Previdência Privada PGBL';
      case IrpfCategoryTag.donation:
        return 'Doações Efetuadas (Cód. 80)';
    }
  }

  String get shortLabel {
    switch (this) {
      case IrpfCategoryTag.none:
        return 'Nenhuma';
      case IrpfCategoryTag.taxableIncome:
        return 'Renda Trib.';
      case IrpfCategoryTag.exemptIncome:
        return 'Renda Isenta';
      case IrpfCategoryTag.health:
        return 'Saúde';
      case IrpfCategoryTag.education:
        return 'Educação';
      case IrpfCategoryTag.alimony:
        return 'Pensão';
      case IrpfCategoryTag.inss:
        return 'INSS';
      case IrpfCategoryTag.pgbl:
        return 'PGBL';
      case IrpfCategoryTag.donation:
        return 'Doações';
    }
  }

  String get rfbCode {
    switch (this) {
      case IrpfCategoryTag.health:
        return '26';
      case IrpfCategoryTag.education:
        return '01';
      case IrpfCategoryTag.alimony:
        return '30';
      case IrpfCategoryTag.inss:
        return '00';
      case IrpfCategoryTag.pgbl:
        return '36';
      case IrpfCategoryTag.donation:
        return '80';
      case IrpfCategoryTag.exemptIncome:
        return '09';
      case IrpfCategoryTag.taxableIncome:
      case IrpfCategoryTag.none:
        return '';
    }
  }

  bool get isDeductibleExpense =>
      this == health || this == education || this == alimony || this == inss;

  static IrpfCategoryTag fromString(String? raw) {
    final s = (raw ?? '').trim().toLowerCase();
    for (final v in IrpfCategoryTag.values) {
      if (v.name.toLowerCase() == s) return v;
    }
    return IrpfCategoryTag.none;
  }
}

enum TaxPoolKind {
  commonSwing,
  dayTrade,
  fii,
  cryptoNational,
  foreign;

  String get label {
    switch (this) {
      case TaxPoolKind.commonSwing:
        return 'Operações Comuns (Ações/ETF/BDR)';
      case TaxPoolKind.dayTrade:
        return 'Day Trade';
      case TaxPoolKind.fii:
        return 'FIIs / FIAGROs';
      case TaxPoolKind.cryptoNational:
        return 'Criptomoedas (Brasil)';
      case TaxPoolKind.foreign:
        return 'Exterior (Lei 14.754)';
    }
  }

  String get shortLabel {
    switch (this) {
      case TaxPoolKind.commonSwing:
        return 'Swing Trade';
      case TaxPoolKind.dayTrade:
        return 'Day Trade';
      case TaxPoolKind.fii:
        return 'FIIs';
      case TaxPoolKind.cryptoNational:
        return 'Cripto BR';
      case TaxPoolKind.foreign:
        return 'Exterior';
    }
  }

  String get darfCode {
    switch (this) {
      case TaxPoolKind.commonSwing:
      case TaxPoolKind.dayTrade:
      case TaxPoolKind.fii:
        return '6015';
      case TaxPoolKind.cryptoNational:
        return '4600';
      case TaxPoolKind.foreign:
        return 'DAA';
    }
  }
}

enum MonthlyTaxStatus {
  exempt,
  loss,
  accumulated,
  due,
  paid;

  String get label {
    switch (this) {
      case MonthlyTaxStatus.exempt:
        return 'ISENTO';
      case MonthlyTaxStatus.loss:
        return 'PREJUÍZO';
      case MonthlyTaxStatus.accumulated:
        return 'ACUMULADO (< R\$ 10)';
      case MonthlyTaxStatus.due:
        return 'DARF A PAGAR';
      case MonthlyTaxStatus.paid:
        return 'PAGO';
    }
  }
}

enum TaxAlertSeverity { info, positive, warning, critical }

enum TaxAlertKind {
  exemption20k,
  exemption35k,
  taxLossHarvesting,
  stepUp,
  pgbl,
  rateDrop,
}

class TaxProfile {
  String? taxpayerName;
  int initialLossCommonCents;
  int initialLossDayTradeCents;
  int initialLossFiiCents;
  int initialLossForeignCents;
  int? annualTaxableIncomeOverrideCents;
  double marginalIrRatePct;
  String businessScope; // 'PF' | 'ALL'

  TaxProfile({
    this.taxpayerName,
    this.initialLossCommonCents = 0,
    this.initialLossDayTradeCents = 0,
    this.initialLossFiiCents = 0,
    this.initialLossForeignCents = 0,
    this.annualTaxableIncomeOverrideCents,
    double? marginalIrRatePct,
    String? businessScope,
  })  : marginalIrRatePct = (marginalIrRatePct ?? 27.5).clamp(0.0, 27.5),
        businessScope =
            (businessScope != null && businessScope.toUpperCase() == 'PF')
                ? 'PF'
                : 'ALL';

  factory TaxProfile.fromJson(Map<String, dynamic> json) {
    final rawName = (json['taxpayerName'] as String?)?.trim();
    return TaxProfile(
      taxpayerName:
          (rawName != null && rawName.isNotEmpty) ? rawName : null,
      initialLossCommonCents:
          max(0, (json['initialLossCommonCents'] as num?)?.toInt() ?? 0),
      initialLossDayTradeCents:
          max(0, (json['initialLossDayTradeCents'] as num?)?.toInt() ?? 0),
      initialLossFiiCents:
          max(0, (json['initialLossFiiCents'] as num?)?.toInt() ?? 0),
      initialLossForeignCents:
          max(0, (json['initialLossForeignCents'] as num?)?.toInt() ?? 0),
      annualTaxableIncomeOverrideCents:
          (json['annualTaxableIncomeOverrideCents'] as num?)?.toInt(),
      marginalIrRatePct:
          (json['marginalIrRatePct'] as num?)?.toDouble() ?? 27.5,
      businessScope: json['businessScope'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        if (taxpayerName != null && taxpayerName!.trim().isNotEmpty)
          'taxpayerName': taxpayerName!.trim(),
        if (initialLossCommonCents > 0)
          'initialLossCommonCents': initialLossCommonCents,
        if (initialLossDayTradeCents > 0)
          'initialLossDayTradeCents': initialLossDayTradeCents,
        if (initialLossFiiCents > 0)
          'initialLossFiiCents': initialLossFiiCents,
        if (initialLossForeignCents > 0)
          'initialLossForeignCents': initialLossForeignCents,
        if (annualTaxableIncomeOverrideCents != null)
          'annualTaxableIncomeOverrideCents': annualTaxableIncomeOverrideCents,
        if (marginalIrRatePct != 27.5) 'marginalIrRatePct': marginalIrRatePct,
        if (businessScope != 'ALL') 'businessScope': businessScope,
      };

  TaxProfile copyWith({
    String? taxpayerName,
    bool clearTaxpayerName = false,
    int? initialLossCommonCents,
    int? initialLossDayTradeCents,
    int? initialLossFiiCents,
    int? initialLossForeignCents,
    int? annualTaxableIncomeOverrideCents,
    bool clearIncomeOverride = false,
    double? marginalIrRatePct,
    String? businessScope,
  }) {
    return TaxProfile(
      taxpayerName:
          clearTaxpayerName ? null : (taxpayerName ?? this.taxpayerName),
      initialLossCommonCents:
          initialLossCommonCents ?? this.initialLossCommonCents,
      initialLossDayTradeCents:
          initialLossDayTradeCents ?? this.initialLossDayTradeCents,
      initialLossFiiCents: initialLossFiiCents ?? this.initialLossFiiCents,
      initialLossForeignCents:
          initialLossForeignCents ?? this.initialLossForeignCents,
      annualTaxableIncomeOverrideCents: clearIncomeOverride
          ? null
          : (annualTaxableIncomeOverrideCents ??
              this.annualTaxableIncomeOverrideCents),
      marginalIrRatePct: marginalIrRatePct ?? this.marginalIrRatePct,
      businessScope: businessScope ?? this.businessScope,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TaxProfile &&
          taxpayerName == other.taxpayerName &&
          initialLossCommonCents == other.initialLossCommonCents &&
          initialLossDayTradeCents == other.initialLossDayTradeCents &&
          initialLossFiiCents == other.initialLossFiiCents &&
          initialLossForeignCents == other.initialLossForeignCents &&
          annualTaxableIncomeOverrideCents ==
              other.annualTaxableIncomeOverrideCents &&
          marginalIrRatePct == other.marginalIrRatePct &&
          businessScope == other.businessScope;

  @override
  int get hashCode => Object.hash(
        taxpayerName,
        initialLossCommonCents,
        initialLossDayTradeCents,
        initialLossFiiCents,
        initialLossForeignCents,
        annualTaxableIncomeOverrideCents,
        marginalIrRatePct,
        businessScope,
      );
}

class TaxDarfRecord {
  String id;
  String monthYM; // YYYY-MM
  String code; // '6015' | '4600'
  int amountCents;
  String? paidDate; // YYYY-MM-DD
  String? linkedTxId;
  String memo;

  TaxDarfRecord({
    String? id,
    required this.monthYM,
    required this.code,
    required this.amountCents,
    this.paidDate,
    this.linkedTxId,
    this.memo = '',
  }) : id = (id != null && id.trim().isNotEmpty) ? id.trim() : _genTaxUid();

  factory TaxDarfRecord.fromJson(Map<String, dynamic> json) {
    return TaxDarfRecord(
      id: json['id'] as String?,
      monthYM: (json['monthYM'] as String? ?? '').trim(),
      code: (json['code'] as String? ?? '6015').trim(),
      amountCents: (json['amountCents'] as num?)?.toInt() ?? 0,
      paidDate: (json['paidDate'] as String?)?.trim().isNotEmpty == true
          ? (json['paidDate'] as String).trim()
          : null,
      linkedTxId: (json['linkedTxId'] as String?)?.trim().isNotEmpty == true
          ? (json['linkedTxId'] as String).trim()
          : null,
      memo: (json['memo'] as String? ?? '').trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'monthYM': monthYM,
        'code': code,
        'amountCents': amountCents,
        if (paidDate != null && paidDate!.isNotEmpty) 'paidDate': paidDate,
        if (linkedTxId != null && linkedTxId!.isNotEmpty)
          'linkedTxId': linkedTxId,
        if (memo.isNotEmpty) 'memo': memo,
      };

  TaxDarfRecord copyWith({
    String? id,
    String? monthYM,
    String? code,
    int? amountCents,
    String? paidDate,
    String? linkedTxId,
    String? memo,
  }) {
    return TaxDarfRecord(
      id: id ?? this.id,
      monthYM: monthYM ?? this.monthYM,
      code: code ?? this.code,
      amountCents: amountCents ?? this.amountCents,
      paidDate: paidDate ?? this.paidDate,
      linkedTxId: linkedTxId ?? this.linkedTxId,
      memo: memo ?? this.memo,
    );
  }
}

class TaxSaleDetail {
  final String opId;
  final String date;
  final String assetId;
  final String ticker;
  final String assetName;
  final InvestAssetClass assetClass;
  final String accountId;
  final TaxPoolKind pool;
  final double quantity;
  final int grossProceedsCents;
  final int netProceedsCents;
  final int costBasisCents;
  final int pnlCents;
  final int irrfCents;
  final bool isDayTrade;
  final bool isExempt;

  const TaxSaleDetail({
    required this.opId,
    required this.date,
    required this.assetId,
    required this.ticker,
    required this.assetName,
    required this.assetClass,
    required this.accountId,
    required this.pool,
    required this.quantity,
    required this.grossProceedsCents,
    required this.netProceedsCents,
    required this.costBasisCents,
    required this.pnlCents,
    required this.irrfCents,
    required this.isDayTrade,
    required this.isExempt,
  });
}

class TaxPoolMonthResult {
  final TaxPoolKind pool;
  final int grossSalesCents;
  final int realizedPnlCents;
  final int exemptProfitCents;
  final int lossCarryInCents;
  final int lossCompensatedCents;
  final int taxableBaseCents;
  final double irRatePct;
  final int grossTaxCents;
  final int irrfCents;
  final int netTaxCents;
  final int lossCarryOutCents;
  final bool isExemptMonth;
  final int exemptionLimitCents;

  const TaxPoolMonthResult({
    required this.pool,
    required this.grossSalesCents,
    required this.realizedPnlCents,
    required this.exemptProfitCents,
    required this.lossCarryInCents,
    required this.lossCompensatedCents,
    required this.taxableBaseCents,
    required this.irRatePct,
    required this.grossTaxCents,
    required this.irrfCents,
    required this.netTaxCents,
    required this.lossCarryOutCents,
    required this.isExemptMonth,
    required this.exemptionLimitCents,
  });
}

class MonthlyTaxSummary {
  final String monthYM;
  final Map<TaxPoolKind, TaxPoolMonthResult> pools;
  final List<TaxSaleDetail> sales;
  final int darf6015ComputedCents;
  final int darf6015CarryInCents;
  final int darf6015PayableCents;
  final int darf6015CarryOutCents;
  final String darf6015DueDateIso;
  final int darf4600ComputedCents;
  final int darf4600CarryInCents;
  final int darf4600PayableCents;
  final int darf4600CarryOutCents;
  final String darf4600DueDateIso;
  final List<TaxDarfRecord> paidRecords;
  final MonthlyTaxStatus status;

  const MonthlyTaxSummary({
    required this.monthYM,
    required this.pools,
    required this.sales,
    required this.darf6015ComputedCents,
    required this.darf6015CarryInCents,
    required this.darf6015PayableCents,
    required this.darf6015CarryOutCents,
    required this.darf6015DueDateIso,
    required this.darf4600ComputedCents,
    required this.darf4600CarryInCents,
    required this.darf4600PayableCents,
    required this.darf4600CarryOutCents,
    required this.darf4600DueDateIso,
    required this.paidRecords,
    required this.status,
  });

  int get totalDarfPayableCents => darf6015PayableCents + darf4600PayableCents;

  int get totalPaidCents =>
      paidRecords.fold<int>(0, (s, r) => s + r.amountCents);

  int get remainingToPayCents =>
      max(0, totalDarfPayableCents - totalPaidCents);
}

class TaxOptimizationAlert {
  final String id;
  final TaxAlertSeverity severity;
  final TaxAlertKind kind;
  final String title;
  final String detail;
  final int estimatedSavingsCents;
  final String aiPrompt;

  const TaxOptimizationAlert({
    required this.id,
    required this.severity,
    required this.kind,
    required this.title,
    required this.detail,
    this.estimatedSavingsCents = 0,
    required this.aiPrompt,
  });
}

class PgblOptimizationSummary {
  final int year;
  final int taxableIncomeCents;
  final bool isManualIncome;
  final int maxDeductible12PctCents;
  final int pgblContributedOwnCents;
  final int pgblContributedCorpCents;
  final int remainingGapCents;
  final int estimatedTaxSavingsCents;
  final double marginalIrRatePct;

  const PgblOptimizationSummary({
    required this.year,
    required this.taxableIncomeCents,
    required this.isManualIncome,
    required this.maxDeductible12PctCents,
    required this.pgblContributedOwnCents,
    required this.pgblContributedCorpCents,
    required this.remainingGapCents,
    required this.estimatedTaxSavingsCents,
    required this.marginalIrRatePct,
  });
}

class TaxOptimizationReport {
  final String asOfDateIso;
  final String monthYM;
  final int stocksSoldMonthCents;
  final int stocksExemptionRemainingCents;
  final int cryptoSoldMonthCents;
  final int cryptoExemptionRemainingCents;
  final PgblOptimizationSummary pgbl;
  final List<TaxOptimizationAlert> alerts;

  const TaxOptimizationReport({
    required this.asOfDateIso,
    required this.monthYM,
    required this.stocksSoldMonthCents,
    required this.stocksExemptionRemainingCents,
    required this.cryptoSoldMonthCents,
    required this.cryptoExemptionRemainingCents,
    required this.pgbl,
    required this.alerts,
  });
}

class IrpfAccountEntry {
  final String accountId;
  final String name;
  final String type;
  final String rfbGroup;
  final String rfbCode;
  final String bankCode;
  final String agency;
  final String accountNumber;
  final int balancePrevYearCents;
  final int balanceYearCents;
  final String discrimination;
  final bool aboveReportingThreshold;

  const IrpfAccountEntry({
    required this.accountId,
    required this.name,
    required this.type,
    required this.rfbGroup,
    required this.rfbCode,
    required this.bankCode,
    required this.agency,
    required this.accountNumber,
    required this.balancePrevYearCents,
    required this.balanceYearCents,
    required this.discrimination,
    required this.aboveReportingThreshold,
  });
}

class IrpfAssetEntry {
  final String assetId;
  final String ticker;
  final String name;
  final InvestAssetClass assetClass;
  final String accountName;
  final String cnpj;
  final String rfbGroup;
  final String rfbCode;
  final double qtyPrevYear;
  final int costPrevYearCents;
  final double qtyYear;
  final int costYearCents;
  final int avgPriceYearCents;
  final String discrimination;
  final bool isForeign;

  const IrpfAssetEntry({
    required this.assetId,
    required this.ticker,
    required this.name,
    required this.assetClass,
    required this.accountName,
    required this.cnpj,
    required this.rfbGroup,
    required this.rfbCode,
    required this.qtyPrevYear,
    required this.costPrevYearCents,
    required this.qtyYear,
    required this.costYearCents,
    required this.avgPriceYearCents,
    required this.discrimination,
    required this.isForeign,
  });
}

class IrpfIncomeEntry {
  final String rfbCode;
  final String categoryLabel;
  final String sourceName;
  final String cnpj;
  final int totalCents;
  final int taxWithheldCents;
  final int count;

  const IrpfIncomeEntry({
    required this.rfbCode,
    required this.categoryLabel,
    required this.sourceName,
    required this.cnpj,
    required this.totalCents,
    required this.taxWithheldCents,
    required this.count,
  });
}

class IrpfDeductiblePaymentEntry {
  final IrpfCategoryTag tag;
  final String rfbCode;
  final String categoryPath;
  final String payee;
  final String cnpj;
  final int totalCents;
  final int count;
  final int? annualLimitCents;
  final bool exceedsLimit;

  const IrpfDeductiblePaymentEntry({
    required this.tag,
    required this.rfbCode,
    required this.categoryPath,
    required this.payee,
    required this.cnpj,
    required this.totalCents,
    required this.count,
    this.annualLimitCents,
    required this.exceedsLimit,
  });
}

class IrpfForeignAnnualSummary {
  final int year;
  final int totalGainsCents;
  final int totalLossesCents;
  final int dividendsCents;
  final int foreignTaxPaidCents;
  final int lossCarryInCents;
  final int taxableBaseCents;
  final int taxDue15PctCents;
  final int lossCarryOutCents;

  const IrpfForeignAnnualSummary({
    required this.year,
    required this.totalGainsCents,
    required this.totalLossesCents,
    required this.dividendsCents,
    required this.foreignTaxPaidCents,
    required this.lossCarryInCents,
    required this.taxableBaseCents,
    required this.taxDue15PctCents,
    required this.lossCarryOutCents,
  });
}

class IrpfAnnualReport {
  final int year;
  final String businessScope;
  final List<IrpfAccountEntry> accounts;
  final List<IrpfAssetEntry> assets;
  final List<IrpfIncomeEntry> taxableIncomes;
  final List<IrpfIncomeEntry> exemptIncomes;
  final List<IrpfIncomeEntry> exclusiveIncomes;
  final List<IrpfDeductiblePaymentEntry> deductiblePayments;
  final List<IrpfDeductiblePaymentEntry> donations;
  final List<MonthlyTaxSummary> monthlyVariableIncome;
  final IrpfForeignAnnualSummary foreignSummary;
  final List<String> warnings;

  const IrpfAnnualReport({
    required this.year,
    required this.businessScope,
    required this.accounts,
    required this.assets,
    required this.taxableIncomes,
    required this.exemptIncomes,
    required this.exclusiveIncomes,
    required this.deductiblePayments,
    this.donations = const [],
    required this.monthlyVariableIncome,
    required this.foreignSummary,
    required this.warnings,
  });

  int get totalAccountsYearCents =>
      accounts.fold<int>(0, (s, a) => s + a.balanceYearCents);

  int get totalAssetsCostYearCents =>
      assets.fold<int>(0, (s, a) => s + a.costYearCents);

  int get totalTaxableIncomeCents =>
      taxableIncomes.fold<int>(0, (s, i) => s + i.totalCents);

  int get totalExemptIncomeCents =>
      exemptIncomes.fold<int>(0, (s, i) => s + i.totalCents);

  int get totalExclusiveIncomeCents =>
      exclusiveIncomes.fold<int>(0, (s, i) => s + i.totalCents);

  int get totalDeductiblePaymentsCents =>
      deductiblePayments.fold<int>(0, (s, p) => s + p.totalCents);

  int get totalDonationsCents =>
      donations.fold<int>(0, (s, d) => s + d.totalCents);
}
