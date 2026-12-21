part of 'money_store.dart';

extension MoneyStoreTaxExt on MoneyStore {
  TaxProfile get taxProfile => db.taxProfile ?? TaxProfile();

  List<TaxDarfRecord> get taxDarfs => db.taxDarfs;

  MonthlyTaxSummary computeMonthlyTax(
    String monthYM, {
    String? businessScope,
  }) {
    return TaxDarfEngine.computeMonth(
      db: db,
      monthYM: monthYM,
      businessScope: businessScope ?? taxProfile.businessScope,
    );
  }

  ({
    List<MonthlyTaxSummary> months,
    IrpfForeignAnnualSummary foreign,
  }) computeAnnualTax(
    int year, {
    String? businessScope,
  }) {
    return TaxDarfEngine.computeYear(
      db: db,
      year: year,
      businessScope: businessScope ?? taxProfile.businessScope,
    );
  }

  TaxOptimizationReport computeTaxOptimization({
    String? asOfDateIso,
    String? businessScope,
  }) {
    return TaxOptimizerEngine.analyze(
      db: db,
      asOfDateIso: asOfDateIso,
      businessScope: businessScope ?? taxProfile.businessScope,
    );
  }

  IrpfAnnualReport computeIrpfAnnualReport(
    int year, {
    String? businessScope,
  }) {
    return IrpfAnnualReportEngine.generate(
      db: db,
      year: year,
      businessScope: businessScope ?? taxProfile.businessScope,
    );
  }

  void updateTaxProfile(TaxProfile profile) {
    db.taxProfile = profile;
    save();
    _notify();
  }

  void markDarfAsPaid({
    required String monthYM,
    required String code,
    required int amountCents,
    required String paidDate,
    String? payFromAccountId,
    String memo = '',
  }) {
    String? linkedTxId;
    if (payFromAccountId != null && payFromAccountId.trim().isNotEmpty) {
      final acc = accById(payFromAccountId);
      if (acc != null) {
        final txId = uid();
        final catName = db.cats
                .any((c) => c.path == 'Impostos e Taxas')
            ? 'Impostos e Taxas'
            : (db.cats.firstWhere(
                (c) => c.type == 'Despesa',
                orElse: () => CategoryItem(name: 'Impostos e Taxas'),
              )).path;
        db.txs.add(
          Transaction(
            id: txId,
            acc: acc.id,
            date: paidDate,
            payee: 'Receita Federal — DARF $code ($monthYM)',
            cat: catName,
            memo: memo.isNotEmpty
                ? memo
                : 'Pagamento DARF $code competência $monthYM',
            amt: -amountCents.abs(),
            rec: true,
          ),
        );
        linkedTxId = txId;
      }
    }

    // Substitui eventual registro anterior para o mesmo mês+código
    db.taxDarfs.removeWhere((d) => d.monthYM == monthYM && d.code == code);
    db.taxDarfs.add(
      TaxDarfRecord(
        monthYM: monthYM,
        code: code,
        amountCents: amountCents.abs(),
        paidDate: paidDate,
        linkedTxId: linkedTxId,
        memo: memo,
      ),
    );
    save();
    rebuildIndexes();
    _notify();
  }

  void deleteDarfRecord(String id) {
    db.taxDarfs.removeWhere((d) => d.id == id);
    save();
    _notify();
  }

  void setCategoryIrpfTag(String categoryPath, IrpfCategoryTag tag) {
    final idx = db.cats.indexWhere((c) => c.path == categoryPath);
    if (idx < 0) return;
    db.cats[idx] = db.cats[idx].copyWith(
      irpfTag: tag.name,
    );
    save();
    _notify();
  }
}
