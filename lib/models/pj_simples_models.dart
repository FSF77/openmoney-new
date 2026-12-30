import 'dart:math';

String _genPjUid(String prefix) {
  final ts = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final r = Random().nextInt(0xFFFFFF).toRadixString(36);
  return '${prefix}_${ts}_$r';
}

enum SimplesAnnexMode {
  anexo3,
  anexo5FatorR,
  anexo5Pure;

  String get label {
    switch (this) {
      case SimplesAnnexMode.anexo3:
        return 'Anexo III';
      case SimplesAnnexMode.anexo5FatorR:
        return 'Anexo V com Fator R (Anexo III se >= 28%)';
      case SimplesAnnexMode.anexo5Pure:
        return 'Anexo V sem Fator R';
    }
  }

  String get shortLabel {
    switch (this) {
      case SimplesAnnexMode.anexo3:
        return 'Anexo III';
      case SimplesAnnexMode.anexo5FatorR:
        return 'Anexo V (Fator R)';
      case SimplesAnnexMode.anexo5Pure:
        return 'Anexo V (Puro)';
    }
  }

  static SimplesAnnexMode fromString(String? raw) {
    final s = (raw ?? '').trim().toLowerCase();
    for (final v in SimplesAnnexMode.values) {
      if (v.name.toLowerCase() == s) return v;
    }
    return SimplesAnnexMode.anexo3;
  }
}

enum PjInvoiceReceiptStatus {
  pending,
  partial,
  received,
  overdue,
  canceled;

  String get label {
    switch (this) {
      case PjInvoiceReceiptStatus.pending:
        return 'A RECEBER';
      case PjInvoiceReceiptStatus.partial:
        return 'PARCIAL';
      case PjInvoiceReceiptStatus.received:
        return 'RECEBIDA';
      case PjInvoiceReceiptStatus.overdue:
        return 'ATRASADA';
      case PjInvoiceReceiptStatus.canceled:
        return 'CANCELADA';
    }
  }
}

enum PjDasStatus {
  noRevenue,
  pending,
  overdue,
  paid;

  String get label {
    switch (this) {
      case PjDasStatus.noRevenue:
        return 'SEM FATURAMENTO';
      case PjDasStatus.pending:
        return 'A VENCER';
      case PjDasStatus.overdue:
        return 'VENCIDO';
      case PjDasStatus.paid:
        return 'PAGO';
    }
  }
}

class PjMonthlyHistoryEntry {
  final String monthYM; // YYYY-MM
  final int grossRevenueCents;
  final int payrollGrossCents;
  final String memo;

  const PjMonthlyHistoryEntry({
    required this.monthYM,
    this.grossRevenueCents = 0,
    this.payrollGrossCents = 0,
    this.memo = '',
  });

  bool get isEmpty =>
      grossRevenueCents <= 0 && payrollGrossCents <= 0 && memo.trim().isEmpty;

  factory PjMonthlyHistoryEntry.fromJson(
    String monthYM,
    Map<String, dynamic> json,
  ) {
    return PjMonthlyHistoryEntry(
      monthYM: (json['monthYM'] as String? ?? monthYM).trim(),
      grossRevenueCents:
          max(0, (json['grossRevenueCents'] as num?)?.toInt() ?? 0),
      payrollGrossCents:
          max(0, (json['payrollGrossCents'] as num?)?.toInt() ?? 0),
      memo: (json['memo'] as String? ?? '').trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'monthYM': monthYM,
        if (grossRevenueCents > 0) 'grossRevenueCents': grossRevenueCents,
        if (payrollGrossCents > 0) 'payrollGrossCents': payrollGrossCents,
        if (memo.trim().isNotEmpty) 'memo': memo.trim(),
      };

  PjMonthlyHistoryEntry copyWith({
    String? monthYM,
    int? grossRevenueCents,
    int? payrollGrossCents,
    String? memo,
  }) {
    return PjMonthlyHistoryEntry(
      monthYM: monthYM ?? this.monthYM,
      grossRevenueCents: grossRevenueCents ?? this.grossRevenueCents,
      payrollGrossCents: payrollGrossCents ?? this.payrollGrossCents,
      memo: memo ?? this.memo,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PjMonthlyHistoryEntry &&
          monthYM == other.monthYM &&
          grossRevenueCents == other.grossRevenueCents &&
          payrollGrossCents == other.payrollGrossCents &&
          memo == other.memo;

  @override
  int get hashCode =>
      Object.hash(monthYM, grossRevenueCents, payrollGrossCents, memo);
}

class PjSimplesProfile {
  bool enabled;
  String? companyName;
  String? cnpj;
  String? openingDate; // YYYY-MM-DD (opcional)
  SimplesAnnexMode defaultAnnexMode;
  int defaultProLaboreGrossCents;
  String defaultBillingCategory;
  String defaultDasCategory;
  String defaultProLaboreCategory;
  String defaultInssCategory;
  String defaultIrrfCategory;
  String defaultProfitDistributionCategory;
  String? defaultProLaborePayee;
  String? defaultDasAccountId;
  int? defaultReceiptDay; // 1..31 (opcional)
  int defaultReceiptMonthOffset; // 0 = mesmo mês, 1 = mês seguinte, etc.
  bool autoScheduleDasInCash;
  Map<String, PjMonthlyHistoryEntry> monthlyHistory;

  PjSimplesProfile({
    this.enabled = false,
    String? companyName,
    String? cnpj,
    String? openingDate,
    this.defaultAnnexMode = SimplesAnnexMode.anexo3,
    int? defaultProLaboreGrossCents,
    String? defaultBillingCategory,
    String? defaultDasCategory,
    String? defaultProLaboreCategory,
    String? defaultInssCategory,
    String? defaultIrrfCategory,
    String? defaultProfitDistributionCategory,
    String? defaultProLaborePayee,
    String? defaultDasAccountId,
    int? defaultReceiptDay,
    int? defaultReceiptMonthOffset,
    this.autoScheduleDasInCash = true,
    Map<String, PjMonthlyHistoryEntry>? monthlyHistory,
  })  : companyName = (companyName != null && companyName.trim().isNotEmpty)
            ? companyName.trim()
            : null,
        cnpj = (cnpj != null && cnpj.trim().isNotEmpty) ? cnpj.trim() : null,
        openingDate = (openingDate != null && openingDate.trim().isNotEmpty)
            ? openingDate.trim()
            : null,
        defaultProLaboreGrossCents = max(0, defaultProLaboreGrossCents ?? 0),
        defaultBillingCategory = (defaultBillingCategory != null &&
                defaultBillingCategory.trim().isNotEmpty)
            ? defaultBillingCategory.trim()
            : 'Outras Rendas › Prestação de Serviços',
        defaultDasCategory =
            (defaultDasCategory != null && defaultDasCategory.trim().isNotEmpty)
                ? defaultDasCategory.trim()
                : 'Impostos e Taxas',
        defaultProLaboreCategory = (defaultProLaboreCategory != null &&
                defaultProLaboreCategory.trim().isNotEmpty)
            ? defaultProLaboreCategory.trim()
            : 'Pró-labore',
        defaultInssCategory = (defaultInssCategory != null &&
                defaultInssCategory.trim().isNotEmpty)
            ? defaultInssCategory.trim()
            : 'Impostos e Taxas',
        defaultIrrfCategory = (defaultIrrfCategory != null &&
                defaultIrrfCategory.trim().isNotEmpty)
            ? defaultIrrfCategory.trim()
            : ((defaultInssCategory != null &&
                    defaultInssCategory.trim().isNotEmpty)
                ? defaultInssCategory.trim()
                : 'Impostos e Taxas'),
        defaultProfitDistributionCategory =
            (defaultProfitDistributionCategory != null &&
                    defaultProfitDistributionCategory.trim().isNotEmpty)
                ? defaultProfitDistributionCategory.trim()
                : 'Distribuição de Lucros',
        defaultProLaborePayee = (defaultProLaborePayee != null &&
                defaultProLaborePayee.trim().isNotEmpty)
            ? defaultProLaborePayee.trim()
            : null,
        defaultDasAccountId = (defaultDasAccountId != null &&
                defaultDasAccountId.trim().isNotEmpty)
            ? defaultDasAccountId.trim()
            : null,
        defaultReceiptDay = (defaultReceiptDay != null &&
                defaultReceiptDay >= 1 &&
                defaultReceiptDay <= 31)
            ? defaultReceiptDay
            : null,
        defaultReceiptMonthOffset =
            (defaultReceiptMonthOffset ?? 0).clamp(0, 12),
        monthlyHistory = monthlyHistory ?? {};

  bool get hasPersistedData =>
      enabled ||
      (companyName != null && companyName!.isNotEmpty) ||
      (cnpj != null && cnpj!.isNotEmpty) ||
      (openingDate != null && openingDate!.isNotEmpty) ||
      defaultProLaboreGrossCents > 0 ||
      defaultAnnexMode != SimplesAnnexMode.anexo3 ||
      defaultBillingCategory != 'Outras Rendas › Prestação de Serviços' ||
      defaultDasCategory != 'Impostos e Taxas' ||
      defaultProLaboreCategory != 'Pró-labore' ||
      defaultInssCategory != 'Impostos e Taxas' ||
      defaultIrrfCategory != 'Impostos e Taxas' ||
      defaultProfitDistributionCategory != 'Distribuição de Lucros' ||
      (defaultProLaborePayee != null && defaultProLaborePayee!.isNotEmpty) ||
      (defaultDasAccountId != null && defaultDasAccountId!.isNotEmpty) ||
      defaultReceiptDay != null ||
      defaultReceiptMonthOffset != 0 ||
      !autoScheduleDasInCash ||
      monthlyHistory.values.any((e) => !e.isEmpty);

  factory PjSimplesProfile.fromJson(Map<String, dynamic> json) {
    final hist = <String, PjMonthlyHistoryEntry>{};
    if (json['monthlyHistory'] is Map) {
      (json['monthlyHistory'] as Map).forEach((k, v) {
        if (v is Map) {
          final ym = k.toString().trim();
          final entry = PjMonthlyHistoryEntry.fromJson(
            ym,
            Map<String, dynamic>.from(v),
          );
          if (!entry.isEmpty && ym.isNotEmpty) {
            hist[ym] = entry;
          }
        }
      });
    }
    return PjSimplesProfile(
      enabled: json['enabled'] == true,
      companyName: json['companyName'] as String?,
      cnpj: json['cnpj'] as String?,
      openingDate: json['openingDate'] as String?,
      defaultAnnexMode:
          SimplesAnnexMode.fromString(json['defaultAnnexMode'] as String?),
      defaultProLaboreGrossCents:
          (json['defaultProLaboreGrossCents'] as num?)?.toInt() ?? 0,
      defaultBillingCategory: json['defaultBillingCategory'] as String?,
      defaultDasCategory: json['defaultDasCategory'] as String?,
      defaultProLaboreCategory: json['defaultProLaboreCategory'] as String?,
      defaultInssCategory: json['defaultInssCategory'] as String?,
      defaultIrrfCategory: json['defaultIrrfCategory'] as String?,
      defaultProfitDistributionCategory:
          json['defaultProfitDistributionCategory'] as String?,
      defaultProLaborePayee: json['defaultProLaborePayee'] as String?,
      defaultDasAccountId: json['defaultDasAccountId'] as String?,
      defaultReceiptDay: (json['defaultReceiptDay'] as num?)?.toInt(),
      defaultReceiptMonthOffset:
          (json['defaultReceiptMonthOffset'] as num?)?.toInt() ?? 0,
      autoScheduleDasInCash: json['autoScheduleDasInCash'] is bool
          ? json['autoScheduleDasInCash'] as bool
          : true,
      monthlyHistory: hist,
    );
  }

  Map<String, dynamic> toJson() {
    final nonEmptyHist = <String, dynamic>{};
    final keys = monthlyHistory.keys.toList()..sort();
    for (final k in keys) {
      final e = monthlyHistory[k];
      if (e != null && !e.isEmpty) {
        nonEmptyHist[k] = e.toJson();
      }
    }
    return {
      if (enabled) 'enabled': true,
      if (companyName != null && companyName!.isNotEmpty)
        'companyName': companyName,
      if (cnpj != null && cnpj!.isNotEmpty) 'cnpj': cnpj,
      if (openingDate != null && openingDate!.isNotEmpty)
        'openingDate': openingDate,
      if (defaultAnnexMode != SimplesAnnexMode.anexo3)
        'defaultAnnexMode': defaultAnnexMode.name,
      if (defaultProLaboreGrossCents > 0)
        'defaultProLaboreGrossCents': defaultProLaboreGrossCents,
      if (defaultBillingCategory != 'Outras Rendas › Prestação de Serviços')
        'defaultBillingCategory': defaultBillingCategory,
      if (defaultDasCategory != 'Impostos e Taxas')
        'defaultDasCategory': defaultDasCategory,
      if (defaultProLaboreCategory != 'Pró-labore')
        'defaultProLaboreCategory': defaultProLaboreCategory,
      if (defaultInssCategory != 'Impostos e Taxas')
        'defaultInssCategory': defaultInssCategory,
      if (defaultIrrfCategory != 'Impostos e Taxas')
        'defaultIrrfCategory': defaultIrrfCategory,
      if (defaultProfitDistributionCategory != 'Distribuição de Lucros')
        'defaultProfitDistributionCategory': defaultProfitDistributionCategory,
      if (defaultProLaborePayee != null && defaultProLaborePayee!.isNotEmpty)
        'defaultProLaborePayee': defaultProLaborePayee,
      if (defaultDasAccountId != null && defaultDasAccountId!.isNotEmpty)
        'defaultDasAccountId': defaultDasAccountId,
      if (defaultReceiptDay != null) 'defaultReceiptDay': defaultReceiptDay,
      if (defaultReceiptMonthOffset != 0)
        'defaultReceiptMonthOffset': defaultReceiptMonthOffset,
      if (!autoScheduleDasInCash) 'autoScheduleDasInCash': false,
      if (nonEmptyHist.isNotEmpty) 'monthlyHistory': nonEmptyHist,
    };
  }

  PjSimplesProfile copyWith({
    bool? enabled,
    String? companyName,
    bool clearCompanyName = false,
    String? cnpj,
    bool clearCnpj = false,
    String? openingDate,
    bool clearOpeningDate = false,
    SimplesAnnexMode? defaultAnnexMode,
    int? defaultProLaboreGrossCents,
    String? defaultBillingCategory,
    String? defaultDasCategory,
    String? defaultProLaboreCategory,
    String? defaultInssCategory,
    String? defaultIrrfCategory,
    String? defaultProfitDistributionCategory,
    String? defaultProLaborePayee,
    bool clearDefaultProLaborePayee = false,
    String? defaultDasAccountId,
    bool clearDefaultDasAccountId = false,
    int? defaultReceiptDay,
    bool clearDefaultReceiptDay = false,
    int? defaultReceiptMonthOffset,
    bool? autoScheduleDasInCash,
    Map<String, PjMonthlyHistoryEntry>? monthlyHistory,
  }) {
    return PjSimplesProfile(
      enabled: enabled ?? this.enabled,
      companyName:
          clearCompanyName ? null : (companyName ?? this.companyName),
      cnpj: clearCnpj ? null : (cnpj ?? this.cnpj),
      openingDate:
          clearOpeningDate ? null : (openingDate ?? this.openingDate),
      defaultAnnexMode: defaultAnnexMode ?? this.defaultAnnexMode,
      defaultProLaboreGrossCents:
          defaultProLaboreGrossCents ?? this.defaultProLaboreGrossCents,
      defaultBillingCategory:
          defaultBillingCategory ?? this.defaultBillingCategory,
      defaultDasCategory: defaultDasCategory ?? this.defaultDasCategory,
      defaultProLaboreCategory:
          defaultProLaboreCategory ?? this.defaultProLaboreCategory,
      defaultInssCategory: defaultInssCategory ?? this.defaultInssCategory,
      defaultIrrfCategory: defaultIrrfCategory ?? this.defaultIrrfCategory,
      defaultProfitDistributionCategory: defaultProfitDistributionCategory ??
          this.defaultProfitDistributionCategory,
      defaultProLaborePayee: clearDefaultProLaborePayee
          ? null
          : (defaultProLaborePayee ?? this.defaultProLaborePayee),
      defaultDasAccountId: clearDefaultDasAccountId
          ? null
          : (defaultDasAccountId ?? this.defaultDasAccountId),
      defaultReceiptDay: clearDefaultReceiptDay
          ? null
          : (defaultReceiptDay ?? this.defaultReceiptDay),
      defaultReceiptMonthOffset:
          defaultReceiptMonthOffset ?? this.defaultReceiptMonthOffset,
      autoScheduleDasInCash:
          autoScheduleDasInCash ?? this.autoScheduleDasInCash,
      monthlyHistory: monthlyHistory ??
          this.monthlyHistory.map((k, v) => MapEntry(k, v.copyWith())),
    );
  }
}

class PjInvoiceRecord {
  String id;
  String number;
  String issueDate; // YYYY-MM-DD
  String competenceYM; // YYYY-MM
  String clientName;
  String description;
  int amountCents;
  SimplesAnnexMode annexMode;
  String? expectedReceiptDate; // YYYY-MM-DD
  bool canceled;
  List<String> linkedTxIds;
  double createdAt;

  PjInvoiceRecord({
    String? id,
    required this.number,
    required this.issueDate,
    String? competenceYM,
    required this.clientName,
    this.description = '',
    required this.amountCents,
    this.annexMode = SimplesAnnexMode.anexo3,
    String? expectedReceiptDate,
    this.canceled = false,
    List<String>? linkedTxIds,
    double? createdAt,
  })  : id = (id != null && id.trim().isNotEmpty)
            ? id.trim()
            : _genPjUid('nf'),
        competenceYM = (competenceYM != null && competenceYM.trim().length >= 7)
            ? competenceYM.trim().substring(0, 7)
            : (issueDate.length >= 7 ? issueDate.substring(0, 7) : ''),
        expectedReceiptDate = (expectedReceiptDate != null &&
                expectedReceiptDate.trim().isNotEmpty)
            ? expectedReceiptDate.trim()
            : null,
        linkedTxIds = (linkedTxIds ?? [])
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toSet()
            .toList(),
        createdAt =
            createdAt ?? (DateTime.now().millisecondsSinceEpoch / 1000.0);

  factory PjInvoiceRecord.fromJson(Map<String, dynamic> json) {
    final rawIssue = (json['issueDate'] as String? ?? '').trim();
    final rawComp = (json['competenceYM'] as String? ?? '').trim();
    final amt = (json['amountCents'] as num?)?.toInt() ??
        (json['grossAmountCents'] as num?)?.toInt() ??
        0;
    final linked = <String>[];
    if (json['linkedTxIds'] is List) {
      for (final item in (json['linkedTxIds'] as List)) {
        final s = item.toString().trim();
        if (s.isNotEmpty) linked.add(s);
      }
    }
    return PjInvoiceRecord(
      id: json['id'] as String?,
      number: (json['number'] as String? ?? '').trim(),
      issueDate: rawIssue,
      competenceYM: rawComp.isNotEmpty ? rawComp : null,
      clientName: (json['clientName'] as String? ?? '').trim(),
      description: (json['description'] as String? ?? '').trim(),
      amountCents: max(0, amt),
      annexMode: SimplesAnnexMode.fromString(json['annexMode'] as String?),
      expectedReceiptDate: json['expectedReceiptDate'] as String?,
      canceled: json['canceled'] == true,
      linkedTxIds: linked,
      createdAt: (json['createdAt'] as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'number': number,
        'issueDate': issueDate,
        'competenceYM': competenceYM,
        'clientName': clientName,
        if (description.trim().isNotEmpty) 'description': description.trim(),
        'amountCents': amountCents,
        'annexMode': annexMode.name,
        if (expectedReceiptDate != null && expectedReceiptDate!.isNotEmpty)
          'expectedReceiptDate': expectedReceiptDate,
        if (canceled) 'canceled': true,
        if (linkedTxIds.isNotEmpty) 'linkedTxIds': linkedTxIds,
        'createdAt': createdAt,
      };

  PjInvoiceRecord copyWith({
    String? id,
    String? number,
    String? issueDate,
    String? competenceYM,
    String? clientName,
    String? description,
    int? amountCents,
    SimplesAnnexMode? annexMode,
    String? expectedReceiptDate,
    bool clearExpectedReceiptDate = false,
    bool? canceled,
    List<String>? linkedTxIds,
    double? createdAt,
  }) {
    return PjInvoiceRecord(
      id: id ?? this.id,
      number: number ?? this.number,
      issueDate: issueDate ?? this.issueDate,
      competenceYM: competenceYM ?? this.competenceYM,
      clientName: clientName ?? this.clientName,
      description: description ?? this.description,
      amountCents: amountCents ?? this.amountCents,
      annexMode: annexMode ?? this.annexMode,
      expectedReceiptDate: clearExpectedReceiptDate
          ? null
          : (expectedReceiptDate ?? this.expectedReceiptDate),
      canceled: canceled ?? this.canceled,
      linkedTxIds: linkedTxIds ?? List<String>.from(this.linkedTxIds),
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

class PjPayrollRecord {
  String id;
  String monthYM; // YYYY-MM
  int proLaboreGrossCents;
  int salariesGrossCents;
  int fgtsAndCppCents;
  int inssCents;
  int irrfCents;
  String? proLaborePayee;
  String? proLaboreTxId;
  String? inssTxId;
  String? irrfTxId;
  List<String> linkedTxIds;
  String memo;

  PjPayrollRecord({
    String? id,
    required this.monthYM,
    int? proLaboreGrossCents,
    int? salariesGrossCents,
    int? fgtsAndCppCents,
    int? inssCents,
    int? irrfCents,
    String? proLaborePayee,
    String? proLaboreTxId,
    String? inssTxId,
    String? irrfTxId,
    List<String>? linkedTxIds,
    this.memo = '',
  })  : id = (id != null && id.trim().isNotEmpty)
            ? id.trim()
            : 'pay_${monthYM.trim()}',
        proLaboreGrossCents = max(0, proLaboreGrossCents ?? 0),
        salariesGrossCents = max(0, salariesGrossCents ?? 0),
        fgtsAndCppCents = max(0, fgtsAndCppCents ?? 0),
        inssCents = max(0, inssCents ?? 0),
        irrfCents = max(0, irrfCents ?? 0),
        proLaborePayee = (proLaborePayee != null &&
                proLaborePayee.trim().isNotEmpty)
            ? proLaborePayee.trim()
            : null,
        proLaboreTxId =
            (proLaboreTxId != null && proLaboreTxId.trim().isNotEmpty)
                ? proLaboreTxId.trim()
                : null,
        inssTxId = (inssTxId != null && inssTxId.trim().isNotEmpty)
            ? inssTxId.trim()
            : null,
        irrfTxId = (irrfTxId != null && irrfTxId.trim().isNotEmpty)
            ? irrfTxId.trim()
            : null,
        linkedTxIds = (linkedTxIds ?? [])
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toSet()
            .toList();

  int get netProLaboreCents =>
      max(0, proLaboreGrossCents - inssCents - irrfCents);

  int get totalFatorRPayrollCents =>
      proLaboreGrossCents + salariesGrossCents + fgtsAndCppCents;

  factory PjPayrollRecord.fromJson(Map<String, dynamic> json) {
    final linked = <String>[];
    if (json['linkedTxIds'] is List) {
      for (final item in (json['linkedTxIds'] as List)) {
        final s = item.toString().trim();
        if (s.isNotEmpty) linked.add(s);
      }
    }
    return PjPayrollRecord(
      id: json['id'] as String?,
      monthYM: (json['monthYM'] as String? ?? '').trim(),
      proLaboreGrossCents:
          (json['proLaboreGrossCents'] as num?)?.toInt() ?? 0,
      salariesGrossCents: (json['salariesGrossCents'] as num?)?.toInt() ?? 0,
      fgtsAndCppCents: (json['fgtsAndCppCents'] as num?)?.toInt() ?? 0,
      inssCents: (json['inssCents'] as num?)?.toInt() ?? 0,
      irrfCents: (json['irrfCents'] as num?)?.toInt() ?? 0,
      proLaborePayee: json['proLaborePayee'] as String?,
      proLaboreTxId: json['proLaboreTxId'] as String?,
      inssTxId: json['inssTxId'] as String?,
      irrfTxId: json['irrfTxId'] as String?,
      linkedTxIds: linked,
      memo: (json['memo'] as String? ?? '').trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'monthYM': monthYM,
        'proLaboreGrossCents': proLaboreGrossCents,
        if (salariesGrossCents > 0) 'salariesGrossCents': salariesGrossCents,
        if (fgtsAndCppCents > 0) 'fgtsAndCppCents': fgtsAndCppCents,
        if (inssCents > 0) 'inssCents': inssCents,
        if (irrfCents > 0) 'irrfCents': irrfCents,
        if (proLaborePayee != null && proLaborePayee!.isNotEmpty)
          'proLaborePayee': proLaborePayee,
        if (proLaboreTxId != null && proLaboreTxId!.isNotEmpty)
          'proLaboreTxId': proLaboreTxId,
        if (inssTxId != null && inssTxId!.isNotEmpty) 'inssTxId': inssTxId,
        if (irrfTxId != null && irrfTxId!.isNotEmpty) 'irrfTxId': irrfTxId,
        if (linkedTxIds.isNotEmpty) 'linkedTxIds': linkedTxIds,
        if (memo.trim().isNotEmpty) 'memo': memo.trim(),
      };

  PjPayrollRecord copyWith({
    String? id,
    String? monthYM,
    int? proLaboreGrossCents,
    int? salariesGrossCents,
    int? fgtsAndCppCents,
    int? inssCents,
    int? irrfCents,
    String? proLaborePayee,
    bool clearProLaborePayee = false,
    String? proLaboreTxId,
    bool clearProLaboreTxId = false,
    String? inssTxId,
    bool clearInssTxId = false,
    String? irrfTxId,
    bool clearIrrfTxId = false,
    List<String>? linkedTxIds,
    String? memo,
  }) {
    return PjPayrollRecord(
      id: id ?? this.id,
      monthYM: monthYM ?? this.monthYM,
      proLaboreGrossCents: proLaboreGrossCents ?? this.proLaboreGrossCents,
      salariesGrossCents: salariesGrossCents ?? this.salariesGrossCents,
      fgtsAndCppCents: fgtsAndCppCents ?? this.fgtsAndCppCents,
      inssCents: inssCents ?? this.inssCents,
      irrfCents: irrfCents ?? this.irrfCents,
      proLaborePayee: clearProLaborePayee
          ? null
          : (proLaborePayee ?? this.proLaborePayee),
      proLaboreTxId:
          clearProLaboreTxId ? null : (proLaboreTxId ?? this.proLaboreTxId),
      inssTxId: clearInssTxId ? null : (inssTxId ?? this.inssTxId),
      irrfTxId: clearIrrfTxId ? null : (irrfTxId ?? this.irrfTxId),
      linkedTxIds: linkedTxIds ?? List<String>.from(this.linkedTxIds),
      memo: memo ?? this.memo,
    );
  }
}

class PjDasRecord {
  String id;
  String monthYM; // YYYY-MM
  int calculatedAmountCents;
  int paidAmountCents;
  String dueDate; // YYYY-MM-DD
  String? paidDate; // YYYY-MM-DD
  String? linkedTxId;
  String memo;

  PjDasRecord({
    String? id,
    required this.monthYM,
    int? calculatedAmountCents,
    int? paidAmountCents,
    required this.dueDate,
    String? paidDate,
    String? linkedTxId,
    this.memo = '',
  })  : id = (id != null && id.trim().isNotEmpty)
            ? id.trim()
            : 'das_${monthYM.trim()}',
        calculatedAmountCents = max(0, calculatedAmountCents ?? 0),
        paidAmountCents = max(0, paidAmountCents ?? 0),
        paidDate = (paidDate != null && paidDate.trim().isNotEmpty)
            ? paidDate.trim()
            : null,
        linkedTxId = (linkedTxId != null && linkedTxId.trim().isNotEmpty)
            ? linkedTxId.trim()
            : null;

  bool get isPaid => paidDate != null && paidDate!.isNotEmpty;

  factory PjDasRecord.fromJson(Map<String, dynamic> json) {
    return PjDasRecord(
      id: json['id'] as String?,
      monthYM: (json['monthYM'] as String? ?? '').trim(),
      calculatedAmountCents:
          (json['calculatedAmountCents'] as num?)?.toInt() ?? 0,
      paidAmountCents: (json['paidAmountCents'] as num?)?.toInt() ?? 0,
      dueDate: (json['dueDate'] as String? ?? '').trim(),
      paidDate: json['paidDate'] as String?,
      linkedTxId: json['linkedTxId'] as String?,
      memo: (json['memo'] as String? ?? '').trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'monthYM': monthYM,
        'calculatedAmountCents': calculatedAmountCents,
        'paidAmountCents': paidAmountCents,
        'dueDate': dueDate,
        if (paidDate != null && paidDate!.isNotEmpty) 'paidDate': paidDate,
        if (linkedTxId != null && linkedTxId!.isNotEmpty)
          'linkedTxId': linkedTxId,
        if (memo.trim().isNotEmpty) 'memo': memo.trim(),
      };

  PjDasRecord copyWith({
    String? id,
    String? monthYM,
    int? calculatedAmountCents,
    int? paidAmountCents,
    String? dueDate,
    String? paidDate,
    bool clearPaidDate = false,
    String? linkedTxId,
    bool clearLinkedTxId = false,
    String? memo,
  }) {
    return PjDasRecord(
      id: id ?? this.id,
      monthYM: monthYM ?? this.monthYM,
      calculatedAmountCents:
          calculatedAmountCents ?? this.calculatedAmountCents,
      paidAmountCents: paidAmountCents ?? this.paidAmountCents,
      dueDate: dueDate ?? this.dueDate,
      paidDate: clearPaidDate ? null : (paidDate ?? this.paidDate),
      linkedTxId: clearLinkedTxId ? null : (linkedTxId ?? this.linkedTxId),
      memo: memo ?? this.memo,
    );
  }
}

class SimplesBracketInfo {
  final int bracket; // 1..6
  final int minRbt12Cents;
  final int maxRbt12Cents;
  final double nominalRatePct;
  final int deductionCents;

  const SimplesBracketInfo({
    required this.bracket,
    required this.minRbt12Cents,
    required this.maxRbt12Cents,
    required this.nominalRatePct,
    required this.deductionCents,
  });
}

class PjMonthWindowEntry {
  final String monthYM;
  final int revenueCents;
  final int payrollCents;
  final bool revenueFromInvoices;
  final bool payrollFromRecords;

  const PjMonthWindowEntry({
    required this.monthYM,
    required this.revenueCents,
    required this.payrollCents,
    required this.revenueFromInvoices,
    required this.payrollFromRecords,
  });
}

class PjInvoiceWithStatus {
  final PjInvoiceRecord invoice;
  final PjInvoiceReceiptStatus status;
  final int receivedCents;
  final int reconciledCents;
  final int remainingCents;

  const PjInvoiceWithStatus({
    required this.invoice,
    required this.status,
    required this.receivedCents,
    required this.reconciledCents,
    required this.remainingCents,
  });
}

class PjFatorRSimulation {
  final String nextMonthYM;
  final int nextRbt12Cents;
  final int prior11PayrollCents;
  final int currentMonthPayrollCents;
  final int requiredTotalFs12Cents;
  final int recommendedPayrollInCurrentMonthCents;
  final int additionalPayrollNeededCents;
  final double projectedNextFatorR;
  final bool willQualifyWithCurrentPayroll;

  const PjFatorRSimulation({
    required this.nextMonthYM,
    required this.nextRbt12Cents,
    required this.prior11PayrollCents,
    required this.currentMonthPayrollCents,
    required this.requiredTotalFs12Cents,
    required this.recommendedPayrollInCurrentMonthCents,
    required this.additionalPayrollNeededCents,
    required this.projectedNextFatorR,
    required this.willQualifyWithCurrentPayroll,
  });
}

class PjSimplesMonthSummary {
  final String monthYM;
  final List<PjMonthWindowEntry> window12Months;
  final int rawRbt12Cents;
  final int effectiveRbt12Cents;
  final bool isProportionalized;
  final int fs12Cents;
  final double fatorR;
  final bool qualifiesFatorR;
  final SimplesBracketInfo anexo3Bracket;
  final SimplesBracketInfo anexo5Bracket;
  final double anexo3EffectiveRate; // 0.0..1.0
  final double anexo5EffectiveRate; // 0.0..1.0
  final int revenueAnexo3Cents;
  final int revenueAnexo5FatorRCents;
  final int revenueAnexo5PureCents;
  final int totalMonthRevenueCents;
  final int currentMonthPayrollCents;
  final int dasAnexo3Cents;
  final int dasAnexo5FatorRCents;
  final int dasAnexo5PureCents;
  final int totalDasCents;
  final int dasIfAllAnexo3Cents;
  final int dasIfAllAnexo5Cents;
  final int fatorRSavingsCents;
  final String dueDate; // YYYY-MM-DD
  final PjDasRecord? dasRecord;
  final PjDasStatus dasStatus;
  final List<PjInvoiceWithStatus> invoices;
  final int cashReceivedForInvoicesCents;
  final int pendingReceivablesCents;
  final bool exceededSublimit;
  final bool exceededSimplesLimit;
  final PjFatorRSimulation nextMonthSimulation;

  const PjSimplesMonthSummary({
    required this.monthYM,
    required this.window12Months,
    required this.rawRbt12Cents,
    required this.effectiveRbt12Cents,
    required this.isProportionalized,
    required this.fs12Cents,
    required this.fatorR,
    required this.qualifiesFatorR,
    required this.anexo3Bracket,
    required this.anexo5Bracket,
    required this.anexo3EffectiveRate,
    required this.anexo5EffectiveRate,
    required this.revenueAnexo3Cents,
    required this.revenueAnexo5FatorRCents,
    required this.revenueAnexo5PureCents,
    required this.totalMonthRevenueCents,
    required this.currentMonthPayrollCents,
    required this.dasAnexo3Cents,
    required this.dasAnexo5FatorRCents,
    required this.dasAnexo5PureCents,
    required this.totalDasCents,
    required this.dasIfAllAnexo3Cents,
    required this.dasIfAllAnexo5Cents,
    required this.fatorRSavingsCents,
    required this.dueDate,
    this.dasRecord,
    required this.dasStatus,
    required this.invoices,
    required this.cashReceivedForInvoicesCents,
    required this.pendingReceivablesCents,
    required this.exceededSublimit,
    required this.exceededSimplesLimit,
    required this.nextMonthSimulation,
  });

  double get effectiveCompositeRate =>
      totalMonthRevenueCents > 0 ? totalDasCents / totalMonthRevenueCents : 0.0;

  bool get isDasPaid => dasRecord?.isPaid == true;

  int get effectiveDasCents =>
      isDasPaid ? dasRecord!.paidAmountCents : totalDasCents;

  bool get usesLag2027Window => monthYM.compareTo('2027-01') >= 0;
}

class PjProfitDistributionRecord {
  String id;
  String paymentDate; // YYYY-MM-DD
  String competenceYM; // YYYY-MM
  String partnerName;
  int amountCents;
  bool isAnticipation;
  String? linkedTxId;
  String memo;
  double createdAt;

  PjProfitDistributionRecord({
    String? id,
    required this.paymentDate,
    String? competenceYM,
    required this.partnerName,
    required int amountCents,
    this.isAnticipation = true,
    this.linkedTxId,
    this.memo = '',
    double? createdAt,
  })  : id = (id != null && id.trim().isNotEmpty)
            ? id.trim()
            : 'luc_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}',
        competenceYM = (competenceYM != null && competenceYM.trim().length >= 7)
            ? competenceYM.trim().substring(0, 7)
            : (paymentDate.trim().length >= 7
                ? paymentDate.trim().substring(0, 7)
                : ''),
        amountCents = max(0, amountCents),
        createdAt = createdAt ?? DateTime.now().millisecondsSinceEpoch / 1000.0;

  factory PjProfitDistributionRecord.fromJson(Map<String, dynamic> json) {
    final pDate = (json['paymentDate'] ?? '').toString().trim();
    return PjProfitDistributionRecord(
      id: json['id'] as String?,
      paymentDate: pDate,
      competenceYM: json['competenceYM'] as String?,
      partnerName: (json['partnerName'] ?? '').toString(),
      amountCents: (json['amountCents'] as num?)?.toInt() ?? 0,
      isAnticipation: json['isAnticipation'] is bool
          ? json['isAnticipation'] as bool
          : true,
      linkedTxId: json['linkedTxId'] as String?,
      memo: (json['memo'] ?? '').toString(),
      createdAt: (json['createdAt'] as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'paymentDate': paymentDate,
        'competenceYM': competenceYM,
        'partnerName': partnerName,
        'amountCents': amountCents,
        if (!isAnticipation) 'isAnticipation': false,
        if (linkedTxId != null && linkedTxId!.isNotEmpty)
          'linkedTxId': linkedTxId,
        if (memo.isNotEmpty) 'memo': memo,
        'createdAt': createdAt,
      };

  PjProfitDistributionRecord copyWith({
    String? id,
    String? paymentDate,
    String? competenceYM,
    String? partnerName,
    int? amountCents,
    bool? isAnticipation,
    String? linkedTxId,
    bool clearLinkedTxId = false,
    String? memo,
    double? createdAt,
  }) {
    return PjProfitDistributionRecord(
      id: id ?? this.id,
      paymentDate: paymentDate ?? this.paymentDate,
      competenceYM: competenceYM ?? this.competenceYM,
      partnerName: partnerName ?? this.partnerName,
      amountCents: amountCents ?? this.amountCents,
      isAnticipation: isAnticipation ?? this.isAnticipation,
      linkedTxId: clearLinkedTxId ? null : (linkedTxId ?? this.linkedTxId),
      memo: memo ?? this.memo,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

class PjProfitDistributionSummary {
  final int year;
  final String selectedMonthYM;
  final int monthTotalDistributedCents;
  final int yearTotalDistributedCents;
  final int yearAnticipationsCents;
  final int yearClosedProfitsCents;
  final Map<String, int> monthByPartnerCents;
  final Map<String, int> yearByPartnerCents;
  final List<String> exceededMonthly50kPartners;
  final int estimatedOperatingExpensesCents;
  final int estimatedNetProfitCents;
  final int estimatedAvailableMarginCents;
  final int presumed32ProfitLimitCents;
  final Map<String, int> monthlyDistributedCents;

  const PjProfitDistributionSummary({
    required this.year,
    required this.selectedMonthYM,
    required this.monthTotalDistributedCents,
    required this.yearTotalDistributedCents,
    required this.yearAnticipationsCents,
    required this.yearClosedProfitsCents,
    required this.monthByPartnerCents,
    required this.yearByPartnerCents,
    required this.exceededMonthly50kPartners,
    required this.estimatedOperatingExpensesCents,
    required this.estimatedNetProfitCents,
    required this.estimatedAvailableMarginCents,
    required this.presumed32ProfitLimitCents,
    required this.monthlyDistributedCents,
  });
}

class PjSimplesYearSummary {
  final int year;
  final List<PjSimplesMonthSummary> months;
  final int annualGrossRevenueCents;
  final int annualCashReceivedFromInvoicesCents;
  final int annualPayrollCents;
  final int annualDasCalculatedCents;
  final int annualDasPaidCents;

  const PjSimplesYearSummary({
    required this.year,
    required this.months,
    required this.annualGrossRevenueCents,
    required this.annualCashReceivedFromInvoicesCents,
    required this.annualPayrollCents,
    required this.annualDasCalculatedCents,
    required this.annualDasPaidCents,
  });

  int get annualDasEffectiveCents =>
      months.fold(0, (s, m) => s + m.effectiveDasCents);
}
