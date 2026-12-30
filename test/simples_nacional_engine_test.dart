import 'package:flutter_test/flutter_test.dart';
import 'package:openmoney/models/openmoney_models.dart';
import 'package:openmoney/services/pdf_report_generator.dart';
import 'package:openmoney/services/simples_nacional_engine.dart';
import 'package:openmoney/services/sync_engine.dart';
import 'package:openmoney/store/money_store.dart';

void main() {
  group('SimplesNacionalEngine — Cálculo Oficial & Fator R', () {
    test('Anexo III Faixa 2 (180k–360k): B=11,20%, C=R\$ 9.360,00', () {
      // RBT12 = R$ 240.000,00 (R$ 20.000/mês nos 12 meses anteriores)
      final hist = <String, PjMonthlyHistoryEntry>{};
      for (int m = 1; m <= 12; m++) {
        final ym = '2025-${m.toString().padLeft(2, '0')}';
        hist[ym] = PjMonthlyHistoryEntry(
          monthYM: ym,
          grossRevenueCents: 2000000, // R$ 20.000,00
        );
      }

      final db = Database(
        pjProfile: PjSimplesProfile(
          enabled: true,
          companyName: 'Minha Empresa LTDA',
          monthlyHistory: hist,
        ),
        pjInvoices: [
          PjInvoiceRecord(
            id: 'nf_1',
            number: '101',
            issueDate: '2026-01-10',
            competenceYM: '2026-01',
            clientName: 'Cliente A',
            amountCents: 2000000, // R$ 20.000,00
            annexMode: SimplesAnnexMode.anexo3,
          ),
        ],
      );

      final summary = SimplesNacionalEngine.computeMonth(
        db,
        '2026-01',
        todayIso: '2026-01-15',
      );

      // A = 240.000 -> ((240.000 * 11,20%) - 9.360) / 240.000 = 7,30%
      // DAS = 20.000 * 7,30% = R$ 1.460,00 (146000 centavos)
      expect(summary.effectiveRbt12Cents, 24000000);
      expect(summary.anexo3Bracket.bracket, 2);
      expect(summary.anexo3EffectiveRate, closeTo(0.073, 1e-6));
      expect(summary.totalMonthRevenueCents, 2000000);
      expect(summary.totalDasCents, 146000);
    });

    test('Anexo III Faixa 3 (360k–720k): B=13,50%, C=R\$ 17.640,00', () {
      // RBT12 = R$ 480.000,00 (R$ 40.000/mês nos 12 meses anteriores)
      final hist = <String, PjMonthlyHistoryEntry>{};
      for (int m = 1; m <= 12; m++) {
        final ym = '2025-${m.toString().padLeft(2, '0')}';
        hist[ym] = PjMonthlyHistoryEntry(
          monthYM: ym,
          grossRevenueCents: 4000000, // R$ 40.000,00
        );
      }

      final db = Database(
        pjProfile: PjSimplesProfile(
          enabled: true,
          monthlyHistory: hist,
        ),
        pjInvoices: [
          PjInvoiceRecord(
            id: 'nf_2',
            number: '201',
            issueDate: '2026-01-20',
            competenceYM: '2026-01',
            clientName: 'Cliente B',
            amountCents: 4000000, // R$ 40.000,00
            annexMode: SimplesAnnexMode.anexo3,
          ),
        ],
      );

      final summary = SimplesNacionalEngine.computeMonth(
        db,
        '2026-01',
        todayIso: '2026-01-25',
      );

      // A = 480.000 -> ((480.000 * 13,50%) - 17.640) / 480.000 = 9,825%
      // DAS = 40.000 * 9,825% = R$ 3.930,00 (393000 centavos)
      expect(summary.effectiveRbt12Cents, 48000000);
      expect(summary.anexo3Bracket.bracket, 3);
      expect(summary.anexo3EffectiveRate, closeTo(0.09825, 1e-6));
      expect(summary.totalDasCents, 393000);
    });

    test('Anexo V com e sem Fator R no limiar exato de 28,00%', () {
      // RBT12 = R$ 300.000,00 (25.000/mês)
      // FS12 = R$ 84.000,00 (7.000/mês) => Fator R = 28,00% exato
      final hist = <String, PjMonthlyHistoryEntry>{};
      for (int m = 1; m <= 12; m++) {
        final ym = '2025-${m.toString().padLeft(2, '0')}';
        hist[ym] = PjMonthlyHistoryEntry(
          monthYM: ym,
          grossRevenueCents: 2500000,
          payrollGrossCents: 700000,
        );
      }

      final dbQualifies = Database(
        pjProfile: PjSimplesProfile(enabled: true, monthlyHistory: hist),
        pjInvoices: [
          PjInvoiceRecord(
            id: 'nf_fr',
            number: '301',
            issueDate: '2026-01-12',
            clientName: 'Cliente Fator R',
            amountCents: 1000000, // R$ 10.000,00
            annexMode: SimplesAnnexMode.anexo5FatorR,
          ),
          PjInvoiceRecord(
            id: 'nf_pure',
            number: '302',
            issueDate: '2026-01-14',
            clientName: 'Cliente Puro',
            amountCents: 1000000, // R$ 10.000,00
            annexMode: SimplesAnnexMode.anexo5Pure,
          ),
        ],
      );

      final s1 = SimplesNacionalEngine.computeMonth(
        dbQualifies,
        '2026-01',
        todayIso: '2026-01-15',
      );
      // Anexo III em 300k: ((300.000 * 11,20%) - 9.360) / 300.000 = 8,08% -> 80.800 cents
      // Anexo V em 300k: ((300.000 * 18,00%) - 4.500) / 300.000 = 16,50% -> 165.000 cents
      expect(s1.qualifiesFatorR, isTrue);
      expect(s1.fatorR, closeTo(0.28, 1e-6));
      expect(s1.dasAnexo5FatorRCents, 80800);
      expect(s1.dasAnexo5PureCents, 165000);
      expect(s1.totalDasCents, 80800 + 165000);

      // Reduzindo 100 centavos (R$ 1,00) no FS12 -> 27,9996% < 28%
      hist['2025-12'] = hist['2025-12']!.copyWith(payrollGrossCents: 699900);
      final dbBelow = Database(
        pjProfile: PjSimplesProfile(enabled: true, monthlyHistory: hist),
        pjInvoices: [
          PjInvoiceRecord(
            id: 'nf_fr',
            number: '301',
            issueDate: '2026-01-12',
            clientName: 'Cliente Fator R',
            amountCents: 1000000,
            annexMode: SimplesAnnexMode.anexo5FatorR,
          ),
        ],
      );

      final s2 = SimplesNacionalEngine.computeMonth(
        dbBelow,
        '2026-01',
        todayIso: '2026-01-15',
      );
      expect(s2.qualifiesFatorR, isFalse);
      expect(s2.dasAnexo5FatorRCents, 165000);
    });

    test('Competência vs. Caixa: NF emitida em Nov/26 e paga em Dez/26 + NF cancelada', () {
      final db = Database(
        pjProfile: PjSimplesProfile(enabled: true),
        txs: [
          Transaction(
            id: 'tx_dec_receipt',
            acc: 'a1',
            date: '2026-12-15',
            payee: 'Cliente X',
            cat: 'Outras Rendas › Prestação de Serviços',
            amt: 1500000,
            rec: true,
          ),
        ],
        pjInvoices: [
          PjInvoiceRecord(
            id: 'nf_nov',
            number: '401',
            issueDate: '2026-11-28',
            competenceYM: '2026-11',
            clientName: 'Cliente X',
            amountCents: 1500000,
            annexMode: SimplesAnnexMode.anexo3,
            linkedTxIds: ['tx_dec_receipt'],
          ),
          PjInvoiceRecord(
            id: 'nf_canc',
            number: '402',
            issueDate: '2026-11-29',
            competenceYM: '2026-11',
            clientName: 'Cliente Y',
            amountCents: 900000,
            canceled: true,
          ),
        ],
      );

      final nov = SimplesNacionalEngine.computeMonth(
        db,
        '2026-11',
        todayIso: '2026-12-16',
      );
      final dec = SimplesNacionalEngine.computeMonth(
        db,
        '2026-12',
        todayIso: '2026-12-16',
      );

      expect(nov.totalMonthRevenueCents, 1500000);
      expect(nov.totalDasCents, 90000); // 6% de R$ 15.000
      expect(nov.cashReceivedForInvoicesCents, 1500000);
      expect(nov.invoices.first.status, PjInvoiceReceiptStatus.received);
      expect(nov.invoices[1].status, PjInvoiceReceiptStatus.canceled);

      // Dezembro não foi faturado (recebimento no caixa não gera DAS duplicado)
      expect(dec.totalMonthRevenueCents, 0);
      expect(dec.totalDasCents, 0);
    });

    test('Vencimento do DAS avança para próximo dia útil ANBIMA', () {
      // 2026-11 -> vencimento dia 20/12/2026 (domingo) -> segunda 21/12/2026
      expect(SimplesNacionalEngine.dasDueDateForMonth('2026-11'), '2026-12-21');
      // 2026-10 -> vencimento dia 20/11/2026 (feriado nacional Consciência Negra) -> segunda 23/11/2026
      expect(SimplesNacionalEngine.dasDueDateForMonth('2026-10'), '2026-11-23');
      // 2026-03 -> vencimento dia 20/04/2026 (segunda útil)
      expect(SimplesNacionalEngine.dasDueDateForMonth('2026-03'), '2026-04-20');
    });

    test('Simulador preventivo do Fator R calcula Pró-labore mínimo para próximo ciclo', () {
      final hist = <String, PjMonthlyHistoryEntry>{};
      for (int m = 1; m <= 12; m++) {
        final ym = '2025-${m.toString().padLeft(2, '0')}';
        hist[ym] = PjMonthlyHistoryEntry(
          monthYM: ym,
          grossRevenueCents: 2000000, // 20k/mês
          payrollGrossCents: 500000, // 5k/mês
        );
      }
      final db = Database(
        pjProfile: PjSimplesProfile(enabled: true, monthlyHistory: hist),
        pjInvoices: [
          PjInvoiceRecord(
            id: 'nf_jan',
            number: '501',
            issueDate: '2026-01-10',
            clientName: 'Cliente',
            amountCents: 2000000,
            annexMode: SimplesAnnexMode.anexo5FatorR,
          ),
        ],
      );

      final jan = SimplesNacionalEngine.computeMonth(db, '2026-01');
      // Próximo RBT12 (fev/26) = 11*20k + 20k = 240k -> 28% = 67.200
      // Folha nos 11 meses anteriores (fev/25..dez/25) = 11 * 5k = 55k
      // Mínimo em jan/26 = 67.200 - 55.000 = R$ 12.200,00
      expect(jan.nextMonthSimulation.nextRbt12Cents, 24000000);
      expect(jan.nextMonthSimulation.requiredTotalFs12Cents, 6720000);
      expect(
        jan.nextMonthSimulation.recommendedPayrollInCurrentMonthCents,
        1220000,
      );
    });

    test('Pró-labore: INSS 11%, isenção IR <= R\$ 5.000 e IRRF > R\$ 5.000', () {
      // R$ 1.700,00 -> INSS R$ 187,00, IRRF R$ 0,00, Líquido R$ 1.513,00
      final t1700 = SimplesNacionalEngine.computeProLaboreTaxes(170000);
      expect(t1700.inssCents, 18700);
      expect(t1700.irrfCents, 0);
      expect(t1700.netCents, 151300);

      // R$ 5.000,00 -> isento de IRRF, INSS 11% = R$ 550,00
      final t5000 = SimplesNacionalEngine.computeProLaboreTaxes(500000);
      expect(t5000.inssCents, 55000);
      expect(t5000.irrfCents, 0);
      expect(t5000.netCents, 445000);

      // R$ 6.000,00 -> INSS 11% = R$ 660,00, IRRF > 0
      final t6000 = SimplesNacionalEngine.computeProLaboreTaxes(600000);
      expect(t6000.inssCents, 66000);
      expect(t6000.irrfCents, greaterThan(0));

      // R$ 10.000,00 -> INSS limitado ao teto e IRRF > 0
      final t10000 = SimplesNacionalEngine.computeProLaboreTaxes(1000000);
      expect(t10000.inssCents, (847555 * 0.11).round());
      expect(t10000.irrfCents, greaterThan(0));
    });

    test('Agendamento automático do DAS no dia 20 seguinte e baixa sem duplicar', () {
      final store = MoneyStore();
      store.updatePjProfile(
        PjSimplesProfile(
          enabled: true,
          defaultDasAccountId: 'a1',
          defaultDasCategory: 'Impostos e Taxas',
          autoScheduleDasInCash: true,
        ),
      );

      // Emite 1ª NF em dez/26 de R$ 10.000,00 (6% -> DAS R$ 600,00)
      store.upsertPjInvoice(
        PjInvoiceRecord(
          id: 'nf_d1',
          number: '1',
          issueDate: '2026-12-05',
          competenceYM: '2026-12',
          clientName: 'Cliente 1',
          amountCents: 1000000,
          annexMode: SimplesAnnexMode.anexo3,
        ),
      );

      final dasTxs1 = store.db.txs
          .where((t) =>
              t.payee == 'Receita Federal — DAS Simples Nacional' &&
              t.memo.contains('2026-12'))
          .toList();
      expect(dasTxs1.length, 1);
      expect(dasTxs1.first.date, '2027-01-20');
      expect(dasTxs1.first.amt, -60000);
      expect(dasTxs1.first.rec, isFalse);

      // Emite 2ª NF no mesmo mês de R$ 5.000,00 -> atualiza o DAS agendado in-place para -90000
      store.upsertPjInvoice(
        PjInvoiceRecord(
          id: 'nf_d2',
          number: '2',
          issueDate: '2026-12-15',
          competenceYM: '2026-12',
          clientName: 'Cliente 2',
          amountCents: 500000,
          annexMode: SimplesAnnexMode.anexo3,
        ),
      );

      final dasTxs2 = store.db.txs
          .where((t) =>
              t.payee == 'Receita Federal — DAS Simples Nacional' &&
              t.memo.contains('2026-12'))
          .toList();
      expect(dasTxs2.length, 1);
      expect(dasTxs2.first.amt, -90000);

      // Marca como pago com valor diferente (R$ 910,00) -> concilia in-place sem duplicar
      store.markPjDasAsPaid(
        monthYM: '2026-12',
        paidAmountCents: 91000,
        paidDate: '2027-01-20',
        payFromAccountId: 'a1',
      );
      final dasTxs3 = store.db.txs
          .where((t) =>
              t.payee == 'Receita Federal — DAS Simples Nacional' &&
              t.memo.contains('2026-12'))
          .toList();
      expect(dasTxs3.length, 1);
      expect(dasTxs3.first.amt, -91000);
      expect(dasTxs3.first.rec, isTrue);
      expect(store.pjDasRecords.first.paidAmountCents, 91000);
    });

    test('Pró-labore gera líquido dia 01 e INSS/IRRF dia 20 do mês seguinte no caixa', () {
      final store = MoneyStore();
      store.updatePjProfile(
        PjSimplesProfile(
          enabled: true,
          defaultDasAccountId: 'a1',
          defaultProLaboreCategory: 'Pró-labore',
          defaultInssCategory: 'Impostos e Taxas',
          defaultProLaborePayee: 'Fabiano',
        ),
      );

      // Dez/26: R$ 1.700,00 -> Jan/27 dia 01: -151300 (Fabiano), dia 20: -18700 (INSS)
      final taxes = SimplesNacionalEngine.computeProLaboreTaxes(170000);
      store.upsertPjPayroll(
        PjPayrollRecord(
          monthYM: '2026-12',
          proLaboreGrossCents: 170000,
          inssCents: taxes.inssCents,
          irrfCents: taxes.irrfCents,
          proLaborePayee: 'Fabiano',
        ),
        syncCashTransactions: true,
        accountId: 'a1',
        payeeName: 'Fabiano',
      );

      final netTx = store.db.txs.firstWhere((t) => t.payee == 'Fabiano');
      final inssTx = store.db.txs
          .firstWhere((t) => t.payee == 'Receita Federal — INSS Pró-labore');
      expect(netTx.date, '2027-01-01');
      expect(netTx.amt, -151300);
      expect(inssTx.date, '2027-01-20');
      expect(inssTx.amt, -18700);
      expect(inssTx.memo, contains('2026-12'));
      expect(
        store.db.txs.any((t) => t.payee == 'Receita Federal — IRRF Pró-labore'),
        isFalse,
      );

      // Atualiza para R$ 10.000,00 -> também cria IRRF no dia 20
      final taxes10k = SimplesNacionalEngine.computeProLaboreTaxes(1000000);
      store.upsertPjPayroll(
        PjPayrollRecord(
          monthYM: '2026-12',
          proLaboreGrossCents: 1000000,
          inssCents: taxes10k.inssCents,
          irrfCents: taxes10k.irrfCents,
          proLaborePayee: 'Fabiano',
        ),
        syncCashTransactions: true,
        accountId: 'a1',
        payeeName: 'Fabiano',
      );
      final irrfTx = store.db.txs
          .firstWhere((t) => t.payee == 'Receita Federal — IRRF Pró-labore');
      expect(irrfTx.date, '2027-01-20');
      expect(irrfTx.amt, -taxes10k.irrfCents);
      expect(irrfTx.memo, contains('2026-12'));
    });

    test('Exclusão de NF com opção de manter ou excluir lançamento vinculado', () {
      final store = MoneyStore();
      store.updatePjProfile(
        PjSimplesProfile(
          enabled: true,
          defaultDasAccountId: 'a1',
          autoScheduleDasInCash: true,
        ),
      );

      // Caso 1: NF vinculada a lançamento existente -> excluir só a NF mantém o lançamento
      store.db.txs.add(
        Transaction(
          id: 'tx_keep',
          acc: 'a1',
          date: '2026-11-10',
          payee: 'Cliente Keep',
          cat: 'Outras Rendas',
          amt: 1000000,
          rec: true,
        ),
      );
      store.upsertPjInvoice(
        PjInvoiceRecord(
          id: 'nf_keep',
          number: '10',
          issueDate: '2026-11-05',
          competenceYM: '2026-11',
          clientName: 'Cliente Keep',
          amountCents: 1000000,
          linkedTxIds: ['tx_keep'],
        ),
      );
      store.deletePjInvoice('nf_keep', deleteLinkedTransactions: false);
      expect(store.pjInvoices.any((i) => i.id == 'nf_keep'), isFalse);
      expect(store.db.txs.any((t) => t.id == 'tx_keep'), isTrue);

      // Caso 2: NF criada gerando lançamento a receber -> excluir NF + lançamento remove ambos
      store.upsertPjInvoice(
        PjInvoiceRecord(
          id: 'nf_del_both',
          number: '11',
          issueDate: '2026-12-05',
          competenceYM: '2026-12',
          clientName: 'Cliente Del',
          amountCents: 800000,
        ),
        createReceivableTx: true,
        receivableAccountId: 'a1',
      );
      final createdTxId = store.pjInvoices
          .firstWhere((i) => i.id == 'nf_del_both')
          .linkedTxIds
          .single;
      store.deletePjInvoice('nf_del_both', deleteLinkedTransactions: true);
      expect(store.pjInvoices.any((i) => i.id == 'nf_del_both'), isFalse);
      expect(store.db.txs.any((t) => t.id == createdTxId), isFalse);
    });
  });

  group('Isolamento Estrito PF vs. PJ & Sync v2', () {
    test('Base PF padrão não serializa campos PJ e mantém zero impacto', () {
      final pfDb = Database();
      final json = pfDb.toJson();

      expect(json.containsKey('pjProfile'), isFalse);
      expect(json.containsKey('pjInvoices'), isFalse);
      expect(json.containsKey('pjPayrolls'), isFalse);
      expect(json.containsKey('pjDasRecords'), isFalse);

      final storePf = MoneyStore();
      final storePj = MoneyStore();
      storePj.setPjSimplesEnabled(true);

      expect(storePf.isPjSimplesEnabled, isFalse);
      expect(storePj.isPjSimplesEnabled, isTrue);
    });

    test('SyncEngine.computeDiff e applyChangesToDatabase sincronizam registros PJ', () {
      final dbA = Database(
        pjProfile: PjSimplesProfile(
          enabled: true,
          companyName: 'Empresa Sync LTDA',
        ),
        pjInvoices: [
          PjInvoiceRecord(
            id: 'nf_sync_1',
            number: '77',
            issueDate: '2026-05-05',
            clientName: 'Cliente Sync',
            amountCents: 1200000,
            annexMode: SimplesAnnexMode.anexo5FatorR,
          ),
        ],
        pjPayrolls: [
          PjPayrollRecord(
            monthYM: '2026-05',
            proLaboreGrossCents: 400000,
          ),
        ],
        pjDasRecords: [
          PjDasRecord(
            monthYM: '2026-05',
            calculatedAmountCents: 72000,
            paidAmountCents: 72000,
            dueDate: '2026-06-22',
            paidDate: '2026-06-19',
          ),
        ],
      );

      final baseline = <String, String>{};
      final changes = SyncEngine.computeDiff(
        baseline: baseline,
        db: dbA,
        prefs: const {},
      );

      final dbB = Database();
      final baselineB = <String, String>{};
      final modified = SyncEngine.applyChangesToDatabase(
        db: dbB,
        prefs: <String, dynamic>{},
        changes: changes,
        baseline: baselineB,
      );

      expect(modified, isTrue);
      expect(dbB.pjProfile?.enabled, isTrue);
      expect(dbB.pjProfile?.companyName, 'Empresa Sync LTDA');
      expect(dbB.pjInvoices.length, 1);
      expect(dbB.pjInvoices.first.number, '77');
      expect(dbB.pjPayrolls.length, 1);
      expect(dbB.pjPayrolls.first.proLaboreGrossCents, 400000);
      expect(dbB.pjDasRecords.length, 1);
      expect(dbB.pjDasRecords.first.isPaid, isTrue);

      // Tombstone de exclusão da NF
      dbA.pjInvoices.clear();
      final delChanges = SyncEngine.computeDiff(
        baseline: baseline,
        db: dbA,
        prefs: const {},
      );
      SyncEngine.applyChangesToDatabase(
        db: dbB,
        prefs: <String, dynamic>{},
        changes: delChanges,
        baseline: baselineB,
      );
      expect(dbB.pjInvoices, isEmpty);
    });

    test(
      'setPjSimplesEnabled(true) redireciona de Fiscal & IRPF e CSV exibe valor pago da DAS',
      () {
        final store = MoneyStore();
        store.navigateTo(NavModule.taxIrpf);
        expect(store.activeModule, NavModule.taxIrpf);

        store.setPjSimplesEnabled(true);
        expect(store.activeModule, NavModule.pjSimples);

        store.upsertPjInvoice(
          PjInvoiceRecord(
            number: '1',
            issueDate: '2026-01-10',
            competenceYM: '2026-01',
            clientName: 'Cliente 1',
            amountCents: 1000000,
          ),
        );
        store.upsertPjInvoice(
          PjInvoiceRecord(
            number: '2',
            issueDate: '2026-02-10',
            competenceYM: '2026-02',
            clientName: 'Cliente 2',
            amountCents: 1000000,
          ),
        );

        // DAS de Jan/2026 foi pago com valor ajustado (R$ 650,00) diferente do calculado (R$ 600,00)
        store.markPjDasAsPaid(
          monthYM: '2026-01',
          paidAmountCents: 65000,
          paidDate: '2026-02-20',
          calculatedAmountCents: 60000,
          payFromAccountId: 'a1',
        );

        final dasTx = store.db.txs.firstWhere(
          (t) => t.payee == 'Receita Federal — DAS Simples Nacional',
        );
        expect(dasTx.memo, contains('2026-01'));

        final summary = store.computePjYearSummary(2026);
        final csv = PdfReportGenerator.buildPjSimplesAnnualCsv(summary);
        final lines = csv.trim().split('\n');
        final janLine = lines.firstWhere((l) => l.startsWith('2026-01;'));
        final febLine = lines.firstWhere((l) => l.startsWith('2026-02;'));

        // Em Jan/2026 (pago), Valor_DAS mostra 650,00 (valor pago)
        expect(janLine, contains(';650,00;'));
        expect(janLine, isNot(contains(';600,00;')));
        // Em Fev/2026 (em aberto), Valor_DAS mostra 600,00 (valor calculado)
        expect(febLine, contains(';600,00;'));
      },
    );

    test(
      'nextInvoiceNumber, computeDefaultReceiptDateIso e copyPjInvoiceToMonths funcionam em conjunto',
      () {
        expect(SimplesNacionalEngine.nextInvoiceNumber(const []), '1');
        expect(
          SimplesNacionalEngine.nextInvoiceNumber([
            PjInvoiceRecord(
                number: '10',
                issueDate: '2026-01-01',
                clientName: 'A',
                amountCents: 100),
            PjInvoiceRecord(
                number: '25',
                issueDate: '2026-02-01',
                clientName: 'B',
                amountCents: 100),
            PjInvoiceRecord(
                number: 'NF-12',
                issueDate: '2026-03-01',
                clientName: 'C',
                amountCents: 100),
          ]),
          '13',
        );

        expect(
          SimplesNacionalEngine.computeDefaultReceiptDateIso(
            issueDateIso: '2027-01-05',
            defaultReceiptDay: 25,
            defaultReceiptMonthOffset: 0,
          ),
          '2027-01-25',
        );
        expect(
          SimplesNacionalEngine.computeDefaultReceiptDateIso(
            issueDateIso: '2027-01-05',
            defaultReceiptDay: 25,
            defaultReceiptMonthOffset: 1,
          ),
          '2027-02-25',
        );
        expect(
          SimplesNacionalEngine.computeDefaultReceiptDateIso(
            issueDateIso: '2027-01-31',
            defaultReceiptDay: 31,
            defaultReceiptMonthOffset: 1,
          ),
          '2027-02-28',
        );

        final profile = PjSimplesProfile(
          enabled: true,
          defaultReceiptDay: 25,
          defaultReceiptMonthOffset: 1,
        );
        final decodedProfile = PjSimplesProfile.fromJson(profile.toJson());
        expect(decodedProfile.defaultReceiptDay, 25);
        expect(decodedProfile.defaultReceiptMonthOffset, 1);

        final store = MoneyStore();
        store.updatePjProfile(
          PjSimplesProfile(
            enabled: true,
            defaultDasAccountId: 'a1',
            defaultReceiptDay: 25,
            defaultReceiptMonthOffset: 0,
            autoScheduleDasInCash: true,
          ),
        );
        final source = PjInvoiceRecord(
          number: '10',
          issueDate: '2027-01-05',
          competenceYM: '2027-01',
          clientName: 'Cliente Recorrente',
          description: 'Mensalidade',
          amountCents: 1000000,
          linkedTxIds: const ['tx_antiga'],
        );
        store.upsertPjInvoice(source);
        store.upsertPjInvoice(
          PjInvoiceRecord(
            number: '25',
            issueDate: '2027-01-10',
            competenceYM: '2027-01',
            clientName: 'Outro',
            amountCents: 200000,
          ),
        );

        final copied = store.copyPjInvoiceToMonths(
          source: source,
          startMonthYM: '2027-02',
          monthCount: 3,
        );
        expect(copied.length, 3);
        expect(copied.map((n) => n.number).toList(), ['26', '27', '28']);
        expect(copied.map((n) => n.issueDate).toList(), [
          '2027-02-05',
          '2027-03-05',
          '2027-04-05',
        ]);
        expect(copied.map((n) => n.expectedReceiptDate).toList(), [
          '2027-02-25',
          '2027-03-25',
          '2027-04-25',
        ]);
        expect(copied.every((n) => n.linkedTxIds.isEmpty), isTrue);
        expect(store.pjDasRecords.any((d) => d.monthYM == '2027-02'), isTrue);
        expect(store.pjDasRecords.any((d) => d.monthYM == '2027-03'), isTrue);
        expect(store.pjDasRecords.any((d) => d.monthYM == '2027-04'), isTrue);
      },
    );

    test(
      'nextInvoiceNumber considera maior número do mês mais recente após reinício de série',
      () {
        final invoices = [
          PjInvoiceRecord(
            number: '142',
            issueDate: '2026-10-20',
            competenceYM: '2026-10',
            clientName: 'Cliente A',
            amountCents: 100000,
          ),
          PjInvoiceRecord(
            number: '1',
            issueDate: '2026-11-05',
            competenceYM: '2026-11',
            clientName: 'Cliente A',
            amountCents: 100000,
          ),
          PjInvoiceRecord(
            number: '3',
            issueDate: '2026-11-18',
            competenceYM: '2026-11',
            clientName: 'Cliente B',
            amountCents: 100000,
          ),
        ];

        // Em dez/26 ainda sem NFs: usa o maior número do mês anterior (nov/26 = 3 -> sugere 4)
        expect(
          SimplesNacionalEngine.nextInvoiceNumber(
            invoices,
            referenceMonthYM: '2026-12',
          ),
          '4',
        );

        // Após emitir a NF 4 em dez/26: sugere 5 para dez/26 e jan/27
        invoices.add(
          PjInvoiceRecord(
            number: '4',
            issueDate: '2026-12-05',
            competenceYM: '2026-12',
            clientName: 'Cliente A',
            amountCents: 100000,
          ),
        );
        expect(
          SimplesNacionalEngine.nextInvoiceNumber(
            invoices,
            referenceMonthYM: '2026-12',
          ),
          '5',
        );
        expect(
          SimplesNacionalEngine.nextInvoiceNumber(
            invoices,
            referenceMonthYM: '2027-01',
          ),
          '5',
        );

        // Cópia a partir de jan/27 continua a partir de 5 (ignorando o 142 de out/26)
        final store = MoneyStore();
        store.setPjSimplesEnabled(true);
        for (final inv in invoices) {
          store.upsertPjInvoice(inv);
        }
        final copied = store.copyPjInvoiceToMonths(
          source: invoices.first,
          startMonthYM: '2027-01',
          monthCount: 2,
        );
        expect(copied.map((n) => n.number).toList(), ['5', '6']);
      },
    );

    test(
      'Vincular NF ao lançamento inclui "NF: <numero>" na observação sem duplicar',
      () {
        final store = MoneyStore();
        store.setPjSimplesEnabled(true);
        store.db.txs.addAll([
          Transaction(
            id: 'tx_empty_memo',
            acc: 'a1',
            date: '2027-01-10',
            payee: 'Cliente 1',
            cat: 'Outras Rendas',
            amt: 100000,
            memo: '',
          ),
          Transaction(
            id: 'tx_with_memo',
            acc: 'a1',
            date: '2027-01-15',
            payee: 'Cliente 2',
            cat: 'Outras Rendas',
            amt: 200000,
            memo: 'Pagamento PIX',
          ),
          Transaction(
            id: 'tx_already_nf',
            acc: 'a1',
            date: '2027-01-20',
            payee: 'Cliente 3',
            cat: 'Outras Rendas',
            amt: 300000,
            memo: 'NF: 1 // Pagamento PIX',
          ),
        ]);

        // 1. Via upsertPjInvoice com memo vazio -> "NF: 1"
        store.upsertPjInvoice(
          PjInvoiceRecord(
            id: 'nf_1',
            number: '1',
            issueDate: '2027-01-05',
            competenceYM: '2027-01',
            clientName: 'Cliente 1',
            amountCents: 100000,
            linkedTxIds: const ['tx_empty_memo'],
          ),
        );
        expect(
          store.db.txs.firstWhere((t) => t.id == 'tx_empty_memo').memo,
          'NF: 1',
        );

        // 2. Via linkPjInvoiceTransactions com memo existente -> "NF: 2 // Pagamento PIX"
        store.upsertPjInvoice(
          PjInvoiceRecord(
            id: 'nf_2',
            number: '2',
            issueDate: '2027-01-06',
            competenceYM: '2027-01',
            clientName: 'Cliente 2',
            amountCents: 200000,
          ),
        );
        store.linkPjInvoiceTransactions('nf_2', const ['tx_with_memo']);
        expect(
          store.db.txs.firstWhere((t) => t.id == 'tx_with_memo').memo,
          'NF: 2 // Pagamento PIX',
        );

        // 3. Via attachTxToPjInvoice quando já tem "NF: 1" -> não duplica
        store.attachTxToPjInvoice('tx_already_nf', 'nf_1');
        expect(
          store.db.txs.firstWhere((t) => t.id == 'tx_already_nf').memo,
          'NF: 1 // Pagamento PIX',
        );
      },
    );

    test(
      'syncLinkedTxAmount mantém valores diferentes quando false e atualiza lançamento quando true',
      () {
        final store = MoneyStore();
        store.setPjSimplesEnabled(true);
        store.db.txs.addAll([
          Transaction(
            id: 'tx_diff_1',
            acc: 'a1',
            date: '2027-02-10',
            payee: 'Cliente X',
            cat: 'Outras Rendas',
            amt: 95000,
          ),
          Transaction(
            id: 'tx_diff_2',
            acc: 'a1',
            date: '2027-02-12',
            payee: 'Cliente Y',
            cat: 'Outras Rendas',
            amt: 180000,
          ),
        ]);

        // 1. Mantém diferentes quando syncLinkedTxAmount = false
        store.upsertPjInvoice(
          PjInvoiceRecord(
            id: 'nf_diff_1',
            number: '10',
            issueDate: '2027-02-05',
            competenceYM: '2027-02',
            clientName: 'Cliente X',
            amountCents: 100000,
            linkedTxIds: const ['tx_diff_1'],
          ),
          syncLinkedTxAmount: false,
        );
        expect(
          store.db.txs.firstWhere((t) => t.id == 'tx_diff_1').amt,
          95000,
        );

        // 2. Atualiza lançamento para o valor da NF quando syncLinkedTxAmount = true
        store.upsertPjInvoice(
          PjInvoiceRecord(
            id: 'nf_diff_1',
            number: '10',
            issueDate: '2027-02-05',
            competenceYM: '2027-02',
            clientName: 'Cliente X',
            amountCents: 100000,
            linkedTxIds: const ['tx_diff_1'],
          ),
          syncLinkedTxAmount: true,
        );
        expect(
          store.db.txs.firstWhere((t) => t.id == 'tx_diff_1').amt,
          100000,
        );

        // 3. linkPjInvoiceTransactions também respeita syncLinkedTxAmount = true
        store.upsertPjInvoice(
          PjInvoiceRecord(
            id: 'nf_diff_2',
            number: '11',
            issueDate: '2027-02-06',
            competenceYM: '2027-02',
            clientName: 'Cliente Y',
            amountCents: 200000,
          ),
        );
        store.linkPjInvoiceTransactions(
          'nf_diff_2',
          const ['tx_diff_2'],
          syncLinkedTxAmount: true,
        );
        expect(
          store.db.txs.firstWhere((t) => t.id == 'tx_diff_2').amt,
          200000,
        );
      },
    );

    test(
      'Regra 2027 (LC 214/2025 · CGSN 190/2026): janela [PA-13..PA-2], simulador PA+2 e abertura com Fator R 28%',
      () {
        final hist = <String, PjMonthlyHistoryEntry>{};
        // 2025-12 a 2026-11: R$ 20k faturamento / R$ 6k folha (30% -> Anexo III)
        for (int i = 0; i < 12; i++) {
          final ym = SimplesNacionalEngine.addMonthsYM('2025-12', i);
          hist[ym] = PjMonthlyHistoryEntry(
            monthYM: ym,
            grossRevenueCents: 2000000,
            payrollGrossCents: 600000,
          );
        }
        // 2026-12: queda forte na folha e aumento no faturamento (R$ 60k / R$ 0)
        hist['2026-12'] = PjMonthlyHistoryEntry(
          monthYM: '2026-12',
          grossRevenueCents: 6000000,
          payrollGrossCents: 0,
        );

        final db = Database(
          pjProfile: PjSimplesProfile(enabled: true, monthlyHistory: hist),
          pjInvoices: [
            PjInvoiceRecord(
              id: 'nf_27_01',
              number: '1',
              issueDate: '2027-01-10',
              competenceYM: '2027-01',
              clientName: 'Cliente 2027',
              amountCents: 2000000,
              annexMode: SimplesAnnexMode.anexo5FatorR,
            ),
          ],
        );

        // Dez/2026: regra até 2026 -> janela [2025-12..2026-11], simulador aponta para 2027-02
        final dec26 = SimplesNacionalEngine.computeMonth(db, '2026-12');
        expect(dec26.usesLag2027Window, isFalse);
        expect(dec26.window12Months.first.monthYM, '2025-12');
        expect(dec26.window12Months.last.monthYM, '2026-11');
        expect(dec26.nextMonthSimulation.nextMonthYM, '2027-02');
        expect(dec26.qualifiesFatorR, isTrue);

        // Jan/2027: regra 2027 -> janela CONTINUA [2025-12..2026-11] (exclui 2026-12!)
        final jan27 = SimplesNacionalEngine.computeMonth(db, '2027-01');
        expect(jan27.usesLag2027Window, isTrue);
        expect(jan27.window12Months.first.monthYM, '2025-12');
        expect(jan27.window12Months.last.monthYM, '2026-11');
        expect(jan27.effectiveRbt12Cents, 24000000);
        expect(jan27.fs12Cents, 7200000);
        expect(jan27.qualifiesFatorR, isTrue);
        expect(jan27.nextMonthSimulation.nextMonthYM, '2027-03');
        // Simulador de Jan/2027 projeta Mar/2027 = [2026-02..2026-12] + 2027-01
        // 10*20k + 60k + 20k = 280k (28000000)
        expect(jan27.nextMonthSimulation.nextRbt12Cents, 28000000);
        // Folha dos 11 meses anteriores a Jan/2027 (2026-02..2026-12) = 10*6k + 0 = 60k
        expect(jan27.nextMonthSimulation.prior11PayrollCents, 6000000);

        // Fev/2027: agora a janela é [2026-01..2026-12], incluindo 2026-12!
        final fev27 = SimplesNacionalEngine.computeMonth(db, '2027-02');
        expect(fev27.usesLag2027Window, isTrue);
        expect(fev27.window12Months.first.monthYM, '2026-01');
        expect(fev27.window12Months.last.monthYM, '2026-12');
        // 11*20k + 60k = 280k RBT12; 11*6k + 0 = 66k FS12 -> 23,57% < 28%
        expect(fev27.effectiveRbt12Cents, 28000000);
        expect(fev27.fs12Cents, 6600000);
        expect(fev27.qualifiesFatorR, isFalse);

        // Empresa aberta em 2027-01: Fator R fixo em 28% nos 2 primeiros meses
        final startupDb = Database(
          pjProfile: PjSimplesProfile(
            enabled: true,
            openingDate: '2027-01-05',
          ),
          pjInvoices: [
            PjInvoiceRecord(
              id: 'nf_start_1',
              number: '1',
              issueDate: '2027-01-15',
              competenceYM: '2027-01',
              clientName: 'Cliente Inicial',
              amountCents: 1000000,
              annexMode: SimplesAnnexMode.anexo5FatorR,
            ),
          ],
        );
        final m1 = SimplesNacionalEngine.computeMonth(startupDb, '2027-01');
        final m2 = SimplesNacionalEngine.computeMonth(startupDb, '2027-02');
        expect(m1.fatorR, closeTo(0.28, 1e-6));
        expect(m1.qualifiesFatorR, isTrue);
        expect(m2.fatorR, closeTo(0.28, 1e-6));
        expect(m2.qualifiesFatorR, isTrue);
        expect(m2.effectiveRbt12Cents, 12000000);
      },
    );

    test(
      'Lucros & Sócios: antecipação de lucros, alerta > R\$ 50k/mês, margem estimada, Sync v2 e isolamento PF',
      () {
        final pfJson = Database().toJson();
        expect(pfJson.containsKey('pjProfitDistributions'), isFalse);

        final store = MoneyStore();
        store.setPjSimplesEnabled(true);
        // Faturamento em 2026-03: R$ 100.000,00 (DAS 6% = R$ 6.000,00)
        store.upsertPjInvoice(
          PjInvoiceRecord(
            number: '10',
            issueDate: '2026-03-05',
            competenceYM: '2026-03',
            clientName: 'Cliente Grande',
            amountCents: 10000000,
          ),
        );
        // Despesa operacional de R$ 10.000,00 + rendimento financeiro de R$ 298,31
        // + lançamentos históricos de DAS/Pró-labore/INSS no caixa (não devem contar em dobro!)
        store.db.txs.addAll([
          Transaction(
            id: 'tx_op_1',
            acc: 'a1',
            date: '2026-03-10',
            payee: 'Aluguel',
            cat: 'Despesas Gerais',
            amt: -1000000,
            rec: true,
          ),
          Transaction(
            id: 'tx_rend_1',
            acc: 'a1',
            date: '2026-03-15',
            payee: 'Rendimento CDB',
            cat: 'Rendimentos Financeiros',
            amt: 29831,
            rec: true,
          ),
          Transaction(
            id: 'tx_hist_das',
            acc: 'a1',
            date: '2026-01-20',
            payee: 'Receita Federal — DAS Simples Nacional',
            cat: 'Impostos e Taxas',
            amt: -500000,
            rec: true,
          ),
          Transaction(
            id: 'tx_hist_pro',
            acc: 'a1',
            date: '2026-01-02',
            payee: 'Fabiano',
            cat: 'Pró-labore',
            amt: -200000,
            rec: true,
          ),
          Transaction(
            id: 'tx_inv_buy',
            acc: 'a1',
            date: '2026-10-09',
            payee: 'Aplicação CDB',
            cat: 'Transferência (-)',
            memo: 'Carteira: Compra de RDB CAIXINHA PJ',
            amt: -100000,
            rec: true,
          ),
          Transaction(
            id: 'tx_inv_sell',
            acc: 'a1',
            date: '2026-10-20',
            payee: 'Resgate CDB',
            cat: 'Transferência (+)',
            memo: 'Carteira: Resgate de RDB CAIXINHA PJ',
            amt: 50000,
            rec: true,
          ),
        ]);

        // Antecipação de lucros de R$ 55.000,00 (> teto de R$ 50k/mês) criando saída no caixa
        store.upsertPjProfitDistribution(
          PjProfitDistributionRecord(
            id: 'luc_1',
            paymentDate: '2026-03-25',
            competenceYM: '2026-03',
            partnerName: 'Fabiano',
            amountCents: 5500000,
            isAnticipation: true,
            memo: 'Retirada mensal',
          ),
          createCashTx: true,
          accountId: 'a1',
        );

        expect(store.pjProfitDistributions.length, 1);
        final linkedTxId = store.pjProfitDistributions.single.linkedTxId!;
        final cashTx = store.db.txs.firstWhere((t) => t.id == linkedTxId);
        expect(cashTx.amt, -5500000);
        expect(cashTx.payee, 'Fabiano');
        expect(store.linkedPjObligationForTx(linkedTxId)?.type, 'profit');

        final profitSummary = store.computePjProfitDistributionSummary(
          2026,
          selectedMonthYM: '2026-03',
        );
        expect(profitSummary.monthTotalDistributedCents, 5500000);
        expect(profitSummary.yearTotalDistributedCents, 5500000);
        expect(profitSummary.exceededMonthly50kPartners, ['Fabiano']);
        // Lucro líquido estimado: 100k + 298,31 (rend.) - 6k (DAS) - 10k (desp. operacionais; históricos DAS/Pró-labore, transferências/aplicações e distribuição não duplicam) = 84.298,31
        expect(profitSummary.estimatedOperatingExpensesCents, 1000000);
        expect(profitSummary.estimatedNetProfitCents, 8429831);
        expect(profitSummary.estimatedAvailableMarginCents, 2929831);
        expect(profitSummary.presumed32ProfitLimitCents, 2600000);

        // Sync v2 round-trip
        final changes = SyncEngine.computeDiff(
          baseline: <String, String>{},
          db: store.db,
          prefs: const {},
        );
        final dbRemote = Database();
        SyncEngine.applyChangesToDatabase(
          db: dbRemote,
          prefs: <String, dynamic>{},
          changes: changes,
          baseline: <String, String>{},
        );
        expect(dbRemote.pjProfitDistributions.length, 1);
        expect(dbRemote.pjProfitDistributions.first.partnerName, 'Fabiano');

        // Exclusão com remoção do lançamento vinculado
        store.deletePjProfitDistribution('luc_1', deleteLinkedTransaction: true);
        expect(store.pjProfitDistributions, isEmpty);
        expect(store.db.txs.any((t) => t.id == linkedTxId), isFalse);
      },
    );

    test(
      'upsertPjPayroll respeita updateProLaboreTxAmount e forceUpdateReconciledProLabore quando há divergência',
      () {
        final store = MoneyStore();
        store.updatePjProfile(
          PjSimplesProfile(
            enabled: true,
            defaultDasAccountId: 'a1',
            defaultProLaborePayee: 'Fabiano',
          ),
        );
        store.db.txs.add(
          Transaction(
            id: 'tx_pro_rec',
            acc: 'a1',
            date: '2027-01-01',
            payee: 'Fabiano',
            cat: 'Pró-labore',
            amt: -140000, // R$ 1.400,00 já conciliado no caixa
            rec: true,
          ),
        );

        // 1. Mantém valor diferente quando updateProLaboreTxAmount = false
        store.upsertPjPayroll(
          PjPayrollRecord(
            monthYM: '2026-12',
            proLaboreGrossCents: 170000,
            inssCents: 18700,
            irrfCents: 0,
            proLaborePayee: 'Fabiano',
            proLaboreTxId: 'tx_pro_rec',
          ),
          syncCashTransactions: true,
          accountId: 'a1',
          payeeName: 'Fabiano',
          updateProLaboreTxAmount: false,
        );
        expect(
          store.db.txs.firstWhere((t) => t.id == 'tx_pro_rec').amt,
          -140000,
        );

        // 2. Atualiza lançamento conciliado para o líquido (R$ 1.513,00) quando autorizado
        store.upsertPjPayroll(
          PjPayrollRecord(
            monthYM: '2026-12',
            proLaboreGrossCents: 170000,
            inssCents: 18700,
            irrfCents: 0,
            proLaborePayee: 'Fabiano',
            proLaboreTxId: 'tx_pro_rec',
          ),
          syncCashTransactions: true,
          accountId: 'a1',
          payeeName: 'Fabiano',
          updateProLaboreTxAmount: true,
          forceUpdateReconciledProLabore: true,
        );
        expect(
          store.db.txs.firstWhere((t) => t.id == 'tx_pro_rec').amt,
          -151300,
        );
      },
    );

    test(
      'consolidatedTransactions exibe Transferência (-)/(+) e categorias fora do Fluxo de Caixa na lista mas exclui dos totais de Receitas/Despesas',
      () {
        final store = MoneyStore();
        store.db.cats.add(
          CategoryItem(
            name: 'Distribuição de Lucros',
            type: 'Despesa',
            includeInCashFlow: false,
          ),
        );
        store.rebuildIndexes();
        store.db.txs.addAll([
          Transaction(
            id: 'tx_rec',
            acc: 'a1',
            date: '2026-05-10',
            payee: 'Cliente X',
            cat: 'Serviços',
            amt: 1500000,
            rec: true,
          ),
          Transaction(
            id: 'tx_desp',
            acc: 'a1',
            date: '2026-05-12',
            payee: 'Aluguel',
            cat: 'Despesas Gerais',
            amt: -200000,
            rec: true,
          ),
          Transaction(
            id: 'tx_lucro_fora_fluxo',
            acc: 'a1',
            date: '2026-05-20',
            payee: 'Fabiano',
            cat: 'Distribuição de Lucros',
            amt: -500000,
            rec: true,
          ),
          Transaction(
            id: 'tx_inv_out',
            acc: 'a1',
            date: '2026-10-09',
            payee: 'Aplicação CDB',
            cat: 'Transferência (-)',
            memo: 'Carteira: Compra de RDB CAIXINHA PJ',
            amt: -100000,
            rec: true,
          ),
          Transaction(
            id: 'tx_inv_in',
            acc: 'a1',
            date: '2026-10-20',
            payee: 'Resgate CDB',
            cat: 'Transferência (+)',
            memo: 'Carteira: Resgate de RDB CAIXINHA PJ',
            amt: 50000,
            rec: true,
          ),
        ]);

        final allRes = store.consolidatedTransactions(year: 2026);
        expect(allRes.transactions.length, 5);
        expect(allRes.incomeCents, 1500000);
        expect(allRes.expenseCents, 200000);
        expect(allRes.netCents, 1300000);

        final xferRes = store.consolidatedTransactions(
          year: 2026,
          typeFilter: 'transfer',
        );
        expect(
          xferRes.transactions.map((t) => t.id).toSet(),
          {'tx_inv_out', 'tx_inv_in'},
        );
      },
    );

    test(
      'computeProLaboreFromNet e syncPayrollFromProLaboreTx recalculam bruto/INSS/IRRF a partir do líquido editado no caixa',
      () {
        final c1 = SimplesNacionalEngine.computeProLaboreFromNet(151300);
        expect(c1.grossCents, 170000);
        expect(c1.inssCents, 18700);
        expect(c1.irrfCents, 0);
        expect(c1.netCents, 151300);

        final c2 = SimplesNacionalEngine.computeProLaboreFromNet(267000);
        expect(c2.grossCents, 300000);
        expect(c2.inssCents, 33000);
        expect(c2.irrfCents, 0);
        expect(c2.netCents, 267000);

        final store = MoneyStore();
        store.updatePjProfile(
          PjSimplesProfile(
            enabled: true,
            defaultDasAccountId: 'a1',
            defaultProLaborePayee: 'Fabiano',
          ),
        );
        store.upsertPjPayroll(
          PjPayrollRecord(
            monthYM: '2026-12',
            proLaboreGrossCents: 170000,
            inssCents: 18700,
            irrfCents: 0,
            proLaborePayee: 'Fabiano',
          ),
          syncCashTransactions: true,
          accountId: 'a1',
          payeeName: 'Fabiano',
        );

        final payBefore = store.pjPayrolls.firstWhere((p) => p.monthYM == '2026-12');
        final proTxId = payBefore.proLaboreTxId!;
        final inssTxId = payBefore.inssTxId!;

        store.syncPayrollFromProLaboreTx(proTxId, newNetCents: 267000);

        final payAfter = store.pjPayrolls.firstWhere((p) => p.monthYM == '2026-12');
        expect(payAfter.proLaboreGrossCents, 300000);
        expect(payAfter.inssCents, 33000);
        expect(payAfter.netProLaboreCents, 267000);
        expect(
          store.db.txs.firstWhere((t) => t.id == inssTxId).amt,
          -33000,
        );
      },
    );

    test(
      'upsertPjProfitDistribution(updateLinkedTxAmount: true) e syncProfitDistributionFromTx sincronizam valores bidirecionalmente',
      () {
        final store = MoneyStore();
        store.updatePjProfile(
          PjSimplesProfile(
            enabled: true,
            defaultDasAccountId: 'a1',
          ),
        );
        store.upsertPjProfitDistribution(
          PjProfitDistributionRecord(
            id: 'luc_bi_1',
            paymentDate: '2026-12-20',
            competenceYM: '2026-12',
            partnerName: 'Fabiano',
            amountCents: 1000000,
            isAnticipation: true,
          ),
          createCashTx: true,
          accountId: 'a1',
        );

        final linkedTxId = store.pjProfitDistributions.single.linkedTxId!;
        expect(
          store.db.txs.firstWhere((t) => t.id == linkedTxId).amt,
          -1000000,
        );

        // 1. Painel PJ -> Caixa (atualiza inclusive lançamento conciliado)
        final txIdx = store.db.txs.indexWhere((t) => t.id == linkedTxId);
        store.db.txs[txIdx] = store.db.txs[txIdx].copyWith(rec: true);
        store.upsertPjProfitDistribution(
          store.pjProfitDistributions.single.copyWith(amountCents: 1250000),
          updateLinkedTxAmount: true,
        );
        expect(
          store.db.txs.firstWhere((t) => t.id == linkedTxId).amt,
          -1250000,
        );

        // 2. Caixa -> Painel PJ
        store.syncProfitDistributionFromTx(
          linkedTxId,
          newAmountCents: 1400000,
        );
        expect(store.pjProfitDistributions.single.amountCents, 1400000);
      },
    );

    test(
      'PjSimplesProfile separa defaultInssCategory e defaultIrrfCategory (com fallback legado) e aplica em upsertPjPayroll',
      () {
        // 1. Fallback legado: JSON antigo sem defaultIrrfCategory herda defaultInssCategory
        final legacy = PjSimplesProfile.fromJson({
          'enabled': true,
          'defaultInssCategory': 'Impostos › INSS',
        });
        expect(legacy.defaultInssCategory, 'Impostos › INSS');
        expect(legacy.defaultIrrfCategory, 'Impostos › INSS');

        // 2. Categorias distintas no perfil e na folha > R$ 5.000,00
        final store = MoneyStore();
        store.db.cats.addAll([
          CategoryItem(name: 'Impostos › INSS', type: 'Despesa'),
          CategoryItem(name: 'Impostos › IRRF', type: 'Despesa'),
        ]);
        store.updatePjProfile(
          PjSimplesProfile(
            enabled: true,
            defaultDasAccountId: 'a1',
            defaultProLaborePayee: 'Fabiano',
            defaultInssCategory: 'Impostos › INSS',
            defaultIrrfCategory: 'Impostos › IRRF',
          ),
        );
        final jsonRoundTrip =
            PjSimplesProfile.fromJson(store.pjProfile.toJson());
        expect(jsonRoundTrip.defaultInssCategory, 'Impostos › INSS');
        expect(jsonRoundTrip.defaultIrrfCategory, 'Impostos › IRRF');

        final taxes = SimplesNacionalEngine.computeProLaboreTaxes(800000);
        store.upsertPjPayroll(
          PjPayrollRecord(
            monthYM: '2026-12',
            proLaboreGrossCents: 800000,
            inssCents: taxes.inssCents,
            irrfCents: taxes.irrfCents,
            proLaborePayee: 'Fabiano',
          ),
          syncCashTransactions: true,
          accountId: 'a1',
          payeeName: 'Fabiano',
        );

        final rec =
            store.pjPayrolls.firstWhere((p) => p.monthYM == '2026-12');
        final inssTx =
            store.db.txs.firstWhere((t) => t.id == rec.inssTxId);
        final irrfTx =
            store.db.txs.firstWhere((t) => t.id == rec.irrfTxId);
        expect(inssTx.cat, 'Impostos › INSS');
        expect(irrfTx.cat, 'Impostos › IRRF');
      },
    );

    test(
      'Alterar Pró-labore futuro de 2027 recalcula automaticamente DAS provisionado de meses impactados sem precisar re-editar a NF',
      () {
        final store = MoneyStore();
        store.updatePjProfile(
          PjSimplesProfile(
            enabled: true,
            defaultDasAccountId: 'a1',
            autoScheduleDasInCash: true,
          ),
        );

        // Faturamento de 2026-10 (entra na janela [2026-02..2027-01] de 2027-03)
        store.upsertPjInvoice(
          PjInvoiceRecord(
            id: 'nf_2026_10',
            number: '1',
            issueDate: '2026-10-10',
            competenceYM: '2026-10',
            clientName: 'Cliente',
            amountCents: 10000000, // R$ 100.000,00
            annexMode: SimplesAnnexMode.anexo3,
          ),
        );

        // NF provisionada em 2027-03 no Anexo V com Fator R (sem pró-labore suficiente ainda -> 15,5%)
        store.upsertPjInvoice(
          PjInvoiceRecord(
            id: 'nf_2027_03',
            number: '2',
            issueDate: '2027-03-05',
            competenceYM: '2027-03',
            clientName: 'Cliente',
            amountCents: 1000000, // R$ 10.000,00
            annexMode: SimplesAnnexMode.anexo5FatorR,
          ),
        );

        // Também marca 2026-10 como pago para garantir que guia paga não seja alterada
        store.markPjDasAsPaid(
          monthYM: '2026-10',
          paidAmountCents: 600000,
          paidDate: '2026-11-20',
          calculatedAmountCents: 600000,
        );

        final dasBefore = store.pjDasRecords
            .firstWhere((d) => d.monthYM == '2027-03');
        expect(dasBefore.calculatedAmountCents, 155000); // 15,5% Anexo V
        expect(
          store.db.txs.firstWhere((t) => t.id == dasBefore.linkedTxId).amt,
          -155000,
        );

        // Agora altera Pró-labore de 2027-01 (entra na janela [PA-13..PA-2] de 2027-03)
        // para atingir Fator R >= 28% (28% de 100k = 28k -> 30k)
        store.upsertPjPayroll(
          PjPayrollRecord(
            monthYM: '2027-01',
            proLaboreGrossCents: 3000000,
            inssCents: 93231,
          ),
        );

        // Sem editar a NF de 2027-03, o DAS agendado e o lançamento no caixa mudam para Anexo III (6% = R$ 600,00)
        final dasAfter = store.pjDasRecords
            .firstWhere((d) => d.monthYM == '2027-03');
        expect(dasAfter.calculatedAmountCents, 60000);
        expect(
          store.db.txs.firstWhere((t) => t.id == dasAfter.linkedTxId).amt,
          -60000,
        );

        // Guia já paga de 2026-10 permanece intacta
        final dasPaid = store.pjDasRecords
            .firstWhere((d) => d.monthYM == '2026-10');
        expect(dasPaid.paidAmountCents, 600000);
      },
    );
  });
}
