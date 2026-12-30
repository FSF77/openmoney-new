import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openmoney/models/openmoney_models.dart';
import 'package:openmoney/services/pj_invoice_import_service.dart';
import 'package:openmoney/store/money_store.dart';
import 'package:openmoney/ui/modals/pj_invoice_import_modal.dart';
import 'package:openmoney/ui/modals/transaction_modal.dart';
import 'package:openmoney/ui/views/pj_simples_view.dart';

void main() {
  group('PjInvoiceImportService — Parsers XML, ZIP e CSV', () {
    test('Parse XML NFS-e Padrão Nacional', () {
      const xml = '''
<?xml version="1.0" encoding="UTF-8"?>
<NFSe xmlns="http://www.sped.fazenda.gov.br/nfse">
  <infNFSe>
    <nNFSe>142</nNFSe>
    <dhProc>2026-11-28T10:15:00-03:00</dhProc>
    <DPS>
      <infDPS>
        <dhEmi>2026-11-28T10:14:00-03:00</dhEmi>
        <dCompet>2026-11-01</dCompet>
        <toma>
          <xNome>Empresa Tomadora LTDA</xNome>
        </toma>
        <serv>
          <cServ><xDescServ>Consultoria em Tecnologia</xDescServ></cServ>
        </serv>
        <valores>
          <vServPrest><vServ>15000.00</vServ></vServPrest>
        </valores>
      </infDPS>
    </DPS>
  </infNFSe>
</NFSe>
''';
      final drafts = PjInvoiceImportService.parseXmlString(
        xml,
        sourceFileName: 'nfse_142.xml',
        defaultAnnexMode: SimplesAnnexMode.anexo5FatorR,
      );
      expect(drafts.length, 1);
      final d = drafts.first;
      expect(d.number, '142');
      expect(d.issueDate, '2026-11-28');
      expect(d.competenceYM, '2026-11');
      expect(d.clientName, 'Empresa Tomadora LTDA');
      expect(d.description, 'Consultoria em Tecnologia');
      expect(d.amountCents, 1500000);
      expect(d.annexMode, SimplesAnnexMode.anexo5FatorR);
      expect(d.canceled, isFalse);
    });

    test('Parse XML ABRASF em lote incluindo NF cancelada', () {
      const xml = '''
<ConsultarNfseResposta>
  <ListaNfse>
    <CompNfse>
      <Nfse>
        <InfNfse>
          <Numero>101</Numero>
          <DataEmissao>2026-10-05T09:00:00</DataEmissao>
          <Competencia>2026-10-01</Competencia>
          <ValoresNfse><ValorLiquidoNfse>8500.50</ValorLiquidoNfse></ValoresNfse>
          <Servico>
            <Valores><ValorServicos>8500.50</ValorServicos></Valores>
            <Discriminacao>Desenvolvimento mensal</Discriminacao>
          </Servico>
          <TomadorServico><RazaoSocial>Cliente Alfa SA</RazaoSocial></TomadorServico>
        </InfNfse>
      </Nfse>
    </CompNfse>
    <CompNfse>
      <Nfse>
        <InfNfse>
          <Numero>102</Numero>
          <DataEmissao>2026-10-06T09:00:00</DataEmissao>
          <ValoresNfse><ValorLiquidoNfse>1200.00</ValorLiquidoNfse></ValoresNfse>
          <TomadorServico><RazaoSocial>Cliente Beta</RazaoSocial></TomadorServico>
        </InfNfse>
      </Nfse>
      <NfseCancelamento><Confirmacao/></NfseCancelamento>
    </CompNfse>
  </ListaNfse>
</ConsultarNfseResposta>
''';
      final drafts = PjInvoiceImportService.parseXmlString(
        xml,
        sourceFileName: 'lote_abrasf.xml',
        defaultAnnexMode: SimplesAnnexMode.anexo3,
      );
      expect(drafts.length, 2);
      expect(drafts[0].number, '101');
      expect(drafts[0].amountCents, 850050);
      expect(drafts[0].canceled, isFalse);
      expect(drafts[1].number, '102');
      expect(drafts[1].canceled, isTrue);
    });

    test('Parse XML NF-e (<nfeProc>)', () {
      const xml = '''
<nfeProc>
  <NFe>
    <infNFe>
      <ide><nNF>5501</nNF><dhEmi>2026-09-12T14:20:00-03:00</dhEmi></ide>
      <dest><xNome>Comprador NFe LTDA</xNome></dest>
      <total><ICMSTot><vNF>3200.00</vNF></ICMSTot></total>
    </infNFe>
  </NFe>
</nfeProc>
''';
      final drafts = PjInvoiceImportService.parseXmlString(
        xml,
        sourceFileName: 'nfe_5501.xml',
        defaultAnnexMode: SimplesAnnexMode.anexo3,
      );
      expect(drafts.length, 1);
      expect(drafts.first.number, '5501');
      expect(drafts.first.issueDate, '2026-09-12');
      expect(drafts.first.clientName, 'Comprador NFe LTDA');
      expect(drafts.first.amountCents, 320000);
    });

    test('Parse pacote ZIP com múltiplos XMLs e CSV', () {
      const xml1 = '<NFSe><infNFSe><nNFSe>1</nNFSe><dhEmi>2026-08-01</dhEmi><toma><xNome>A</xNome></toma><vServ>1000.00</vServ></infNFSe></NFSe>';
      const xml2 = '<NFSe><infNFSe><nNFSe>2</nNFSe><dhEmi>2026-08-02</dhEmi><toma><xNome>B</xNome></toma><vServ>2000.00</vServ></infNFSe></NFSe>';
      final archive = Archive()
        ..addFile(ArchiveFile.string('nf1.xml', xml1))
        ..addFile(ArchiveFile.string('nf2.xml', xml2));
      final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive));

      final drafts = PjInvoiceImportService.parseBytes(
        bytes: zipBytes,
        fileName: 'nfs_agosto.zip',
        defaultAnnexMode: SimplesAnnexMode.anexo3,
      );
      expect(drafts.length, 2);
      expect(drafts[0].amountCents, 100000);
      expect(drafts[1].amountCents, 200000);
    });

    test('Parse CSV com separador ; e formato brasileiro', () {
      final csv = PjInvoiceImportService.sampleCsvTemplate();
      final drafts = PjInvoiceImportService.parseBytes(
        bytes: Uint8List.fromList(utf8.encode(csv)),
        fileName: 'modelo.csv',
        defaultAnnexMode: SimplesAnnexMode.anexo3,
      );
      expect(drafts.length, 2);
      expect(drafts[0].number, '142');
      expect(drafts[0].amountCents, 1500000);
      expect(drafts[0].annexMode, SimplesAnnexMode.anexo5FatorR);
      expect(drafts[1].number, '143');
      expect(drafts[1].amountCents, 850000);
      expect(drafts[1].annexMode, SimplesAnnexMode.anexo3);
    });
  });

  group('PjInvoiceImportService — Conciliação Automática, Duplicidade e Batch', () {
    test('Auto-matching vincula NFs antigas sem duplicar o mesmo lançamento do caixa', () {
      final db = Database(
        pjProfile: PjSimplesProfile(enabled: true),
        txs: [
          Transaction(
            id: 'tx_1',
            acc: 'a1',
            date: '2026-12-10',
            payee: 'Cliente Alfa',
            cat: 'Outras Rendas',
            memo: 'Recebimento NF 201',
            amt: 1000000,
            rec: true,
          ),
          Transaction(
            id: 'tx_2',
            acc: 'a1',
            date: '2026-12-18',
            payee: 'Cliente Beta',
            cat: 'Outras Rendas',
            amt: 1000000,
            rec: true,
          ),
        ],
        pjInvoices: [
          PjInvoiceRecord(
            id: 'nf_existing',
            number: '200',
            issueDate: '2026-11-01',
            competenceYM: '2026-11',
            clientName: 'Cliente Antigo',
            amountCents: 500000,
          ),
        ],
      );

      final drafts = [
        PjInvoiceImportDraft(
          tempId: 'd_dup',
          sourceFileName: 'a.xml',
          number: '200',
          issueDate: '2026-11-01',
          competenceYM: '2026-11',
          clientName: 'Cliente Antigo',
          amountCents: 500000,
        ),
        PjInvoiceImportDraft(
          tempId: 'd_1',
          sourceFileName: 'b.xml',
          number: '201',
          issueDate: '2026-11-28',
          competenceYM: '2026-11',
          clientName: 'Cliente Alfa LTDA',
          amountCents: 1000000,
        ),
        PjInvoiceImportDraft(
          tempId: 'd_2',
          sourceFileName: 'c.xml',
          number: '202',
          issueDate: '2026-11-29',
          competenceYM: '2026-11',
          clientName: 'Cliente Beta SA',
          amountCents: 1000000,
        ),
        PjInvoiceImportDraft(
          tempId: 'd_3',
          sourceFileName: 'd.xml',
          number: '203',
          issueDate: '2026-12-20',
          competenceYM: '2026-12',
          clientName: 'Cliente Novo',
          amountCents: 750000,
        ),
      ];

      PjInvoiceImportService.prepareDrafts(
        drafts: drafts,
        db: db,
        defaultUnmatchedAction: PjImportCashAction.none,
      );

      expect(drafts[0].isDuplicate, isTrue);
      expect(drafts[0].selected, isFalse);

      expect(drafts[1].cashAction, PjImportCashAction.linkExisting);
      expect(drafts[1].matchedTxId, 'tx_1');

      expect(drafts[2].cashAction, PjImportCashAction.linkExisting);
      expect(drafts[2].matchedTxId, 'tx_2');

      expect(drafts[3].cashAction, PjImportCashAction.none);
      expect(drafts[3].matchedTxId, isNull);
    });

    test('MoneyStore.importPjInvoicesBatch executa os 3 modos corretamente', () {
      final store = MoneyStore();
      store.setPjSimplesEnabled(true);
      store.db.txs.add(
        Transaction(
          id: 'tx_old_1',
          acc: 'a1',
          date: '2026-11-20',
          payee: 'Cliente Vinculado',
          cat: 'Outras Rendas',
          amt: 1200000,
          rec: true,
        ),
      );

      final drafts = [
        PjInvoiceImportDraft(
          tempId: 'i1',
          sourceFileName: '1.xml',
          number: '301',
          issueDate: '2026-11-10',
          clientName: 'Cliente Vinculado',
          amountCents: 1200000,
          cashAction: PjImportCashAction.linkExisting,
          matchedTxId: 'tx_old_1',
        ),
        PjInvoiceImportDraft(
          tempId: 'i2',
          sourceFileName: '2.xml',
          number: '302',
          issueDate: '2026-11-12',
          clientName: 'Cliente Sem Financeiro',
          amountCents: 500000,
          cashAction: PjImportCashAction.none,
        ),
        PjInvoiceImportDraft(
          tempId: 'i3',
          sourceFileName: '3.xml',
          number: '303',
          issueDate: '2026-12-05',
          clientName: 'Cliente Novo Caixa',
          amountCents: 900000,
          cashAction: PjImportCashAction.createReceivable,
        ),
      ];

      final res = store.importPjInvoicesBatch(
        drafts: drafts,
        targetAccountId: 'a1',
        targetCategory: 'Outras Rendas › Prestação de Serviços',
      );

      expect(res.importedCount, 3);
      expect(res.linkedCount, 1);
      expect(res.createdTxCount, 1);
      expect(store.pjInvoices.length, 3);
      expect(store.pjInvoices[0].linkedTxIds, ['tx_old_1']);
      expect(store.pjInvoices[1].linkedTxIds, isEmpty);
      expect(store.pjInvoices[2].linkedTxIds.length, 1);
      // tx_old_1 + receita NF 303 + DAS agendado de 2026-12 no dia 2027-01-20
      expect(store.db.txs.length, 3);
      final recTx = store.db.txs.firstWhere((t) => t.amt == 900000);
      expect(recTx.rec, isFalse);
      final dasTx = store.db.txs.firstWhere(
        (t) =>
            t.payee == 'Receita Federal — DAS Simples Nacional' &&
            t.memo.contains('2026-12'),
      );
      expect(dasTx.date, '2027-01-20');
      expect(dasTx.amt, -54000);
    });

    testWidgets(
      'Regressão: >65 lançamentos em múltiplas contas correntes não quebra DropdownButton e exibe nome da conta',
      (tester) async {
        final store = MoneyStore();
        store.setPjSimplesEnabled(true);
        store.db.accounts = [
          Account(id: 'a1', name: 'Conta Itaú PJ', type: 'Corrente', opening: 0),
          Account(id: 'a2', name: 'Conta Inter PJ', type: 'Corrente', opening: 0),
        ];

        // Lançamento antigo (fora dos 60 mais recentes) na Conta Inter PJ
        store.db.txs.add(
          Transaction(
            id: 'tx_old_inter',
            acc: 'a2',
            date: '2026-01-15',
            payee: 'Cliente Antigo Inter',
            cat: 'Outras Rendas',
            memo: 'NF 10',
            amt: 450000,
            rec: true,
          ),
        );

        // 70 lançamentos mais recentes na Conta Itaú PJ
        for (int i = 1; i <= 70; i++) {
          final month = ((i - 1) % 10) + 2; // 02..11
          final day = ((i - 1) % 28) + 1;
          store.db.txs.add(
            Transaction(
              id: 'tx_recent_$i',
              acc: 'a1',
              date: '2026-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}',
              payee: 'Outro Cliente $i',
              cat: 'Outras Rendas',
              amt: 100000 + i * 100,
              rec: true,
            ),
          );
        }

        final drafts = [
          PjInvoiceImportDraft(
            tempId: 'd_old',
            sourceFileName: 'nf10.xml',
            number: '10',
            issueDate: '2026-01-10',
            competenceYM: '2026-01',
            clientName: 'Cliente Antigo Inter',
            amountCents: 450000,
          ),
        ];

        PjInvoiceImportService.prepareDrafts(
          drafts: drafts,
          db: store.db,
          defaultUnmatchedAction: PjImportCashAction.none,
        );

        expect(drafts.first.cashAction, PjImportCashAction.linkExisting);
        expect(drafts.first.matchedTxId, 'tx_old_inter');
        expect(drafts.first.matchReason, contains('Conta Inter PJ'));

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: PjInvoiceImportReviewDialog(
                store: store,
                drafts: drafts,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.textContaining('Conta Inter PJ'), findsWidgets);
      },
    );

    testWidgets(
      'Auto-matching usa "NF: 1 // ..." na observação sem confundir NF 1 com NF 12 e exibe Obs',
      (tester) async {
        final store = MoneyStore();
        store.setPjSimplesEnabled(true);
        store.db.accounts = [
          Account(id: 'a1', name: 'Conta Itaú PJ', type: 'Corrente', opening: 0),
        ];

        store.db.txs.addAll([
          Transaction(
            id: 'tx_nf_12',
            acc: 'a1',
            date: '2026-10-05',
            payee: 'Cliente Único',
            cat: 'Outras Rendas',
            memo: 'NF: 12 // Mensalidade',
            amt: 500000,
            rec: true,
          ),
          Transaction(
            id: 'tx_nf_1',
            acc: 'a1',
            date: '2026-10-20',
            payee: 'Cliente Único',
            cat: 'Outras Rendas',
            memo: 'NF: 1 // Mensalidade',
            amt: 500000,
            rec: true,
          ),
        ]);

        final drafts = [
          PjInvoiceImportDraft(
            tempId: 'd_nf1',
            sourceFileName: 'nf00001.xml',
            number: '00001',
            issueDate: '2026-10-01',
            competenceYM: '2026-10',
            clientName: 'Cliente Único',
            amountCents: 500000,
          ),
        ];

        PjInvoiceImportService.prepareDrafts(
          drafts: drafts,
          db: store.db,
          defaultUnmatchedAction: PjImportCashAction.none,
        );

        expect(drafts.first.cashAction, PjImportCashAction.linkExisting);
        expect(drafts.first.matchedTxId, 'tx_nf_1');
        expect(drafts.first.matchReason, contains('Obs: NF: 1 // Mensalidade'));

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: PjInvoiceImportReviewDialog(
                store: store,
                drafts: drafts,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.textContaining('Obs: NF: 1 // Mensalidade'), findsWidgets);
      },
    );

    testWidgets(
      'Regressão: editar lançamento vinculado a NF fora das 30 primeiras não quebra DropdownButton',
      (tester) async {
        final store = MoneyStore();
        store.setPjSimplesEnabled(true);
        for (int i = 1; i <= 40; i++) {
          store.db.pjInvoices.add(
            PjInvoiceRecord(
              id: 'nf_old_$i',
              number: '$i',
              issueDate: '2026-01-${((i - 1) % 28 + 1).toString().padLeft(2, '0')}',
              competenceYM: '2026-01',
              clientName: 'Cliente $i',
              amountCents: 100000,
              linkedTxIds: i == 1 ? ['tx_linked_1'] : const [],
            ),
          );
        }
        final tx = Transaction(
          id: 'tx_linked_1',
          acc: 'a1',
          date: '2026-01-20',
          payee: 'Cliente 1',
          cat: 'Outras Rendas',
          amt: 100000,
          rec: true,
        );
        store.db.txs.add(tx);

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => showTransactionEditModal(ctx, store, tx),
                  child: const Text('Abrir'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Abrir'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.textContaining('NF 1 · Cliente 1'), findsWidgets);
      },
    );

    test(
      'filterLinkableCashTransactions limita até 6 meses após emissão, exclui já vinculados e ordena crescente',
      () {
        final txs = [
          Transaction(
            id: 'tx_old',
            acc: 'a1',
            date: '2026-12-01',
            payee: 'Cliente Antigo',
            cat: 'Outras Rendas',
            amt: 100000,
          ),
          Transaction(
            id: 'tx_jan',
            acc: 'a1',
            date: '2027-01-05',
            payee: 'Cliente Jan',
            cat: 'Outras Rendas',
            amt: 500000,
          ),
          Transaction(
            id: 'tx_linked_other',
            acc: 'a1',
            date: '2027-03-10',
            payee: 'Cliente Outra NF',
            cat: 'Outras Rendas',
            amt: 500000,
          ),
          Transaction(
            id: 'tx_jun',
            acc: 'a1',
            date: '2027-06-30',
            payee: 'Cliente Jun',
            cat: 'Outras Rendas',
            amt: 500000,
          ),
          Transaction(
            id: 'tx_jul_over',
            acc: 'a1',
            date: '2027-07-02',
            payee: 'Cliente Julho Fora',
            cat: 'Outras Rendas',
            amt: 500000,
          ),
          Transaction(
            id: 'tx_2028',
            acc: 'a1',
            date: '2028-12-15',
            payee: 'Cliente Recorrente 2028',
            cat: 'Outras Rendas',
            amt: 500000,
          ),
        ];

        final invoices = [
          PjInvoiceRecord(
            id: 'nf_other',
            number: '10',
            issueDate: '2027-03-01',
            competenceYM: '2027-03',
            clientName: 'Outra Empresa',
            amountCents: 500000,
            linkedTxIds: const ['tx_linked_other'],
          ),
          PjInvoiceRecord(
            id: 'nf_editing',
            number: '11',
            issueDate: '2027-01-01',
            competenceYM: '2027-01',
            clientName: 'Empresa Atual',
            amountCents: 500000,
            linkedTxIds: const ['tx_old'],
          ),
        ];

        final filtered = PjInvoiceImportService.filterLinkableCashTransactions(
          transactions: txs,
          existingInvoices: invoices,
          issueDateIso: '2027-01-01',
          editingInvoiceId: 'nf_editing',
        );
        expect(filtered.map((t) => t.id).toList(), ['tx_jan', 'tx_jun']);

        final withKept = PjInvoiceImportService.filterLinkableCashTransactions(
          transactions: txs,
          existingInvoices: invoices,
          issueDateIso: '2027-01-01',
          editingInvoiceId: 'nf_editing',
          keepTxIds: const {'tx_old'},
        );
        expect(
          withKept.map((t) => t.id).toList(),
          ['tx_old', 'tx_jan', 'tx_jun'],
        );

        final byClient = PjInvoiceImportService.filterLinkableCashTransactions(
          transactions: txs,
          existingInvoices: invoices,
          issueDateIso: '2027-01-01',
          editingInvoiceId: 'nf_editing',
          clientName: 'Jun LTDA',
          keepTxIds: const {'tx_old'},
        );
        expect(
          byClient.map((t) => t.id).toList(),
          ['tx_old', 'tx_jun'],
        );
      },
    );

    testWidgets(
      'showTransactionEditModal exibe vínculo PJ ao editar lançamento de DAS ou INSS',
      (tester) async {
        final store = MoneyStore();
        store.setPjSimplesEnabled(true);
        store.upsertPjInvoice(
          PjInvoiceRecord(
            number: '50',
            issueDate: '2027-01-10',
            competenceYM: '2027-01',
            clientName: 'Cliente ABC',
            amountCents: 1000000,
          ),
        );
        final dasTx = store.db.txs.firstWhere(
          (t) => t.payee == 'Receita Federal — DAS Simples Nacional',
        );

        store.upsertPjPayroll(
          PjPayrollRecord(
            monthYM: '2027-01',
            proLaboreGrossCents: 170000,
            inssCents: 18700,
            irrfCents: 0,
            proLaborePayee: 'Sócio',
          ),
          syncCashTransactions: true,
          accountId: 'a1',
        );
        final inssTx = store.db.txs.firstWhere(
          (t) => t.payee == 'Receita Federal — INSS Pró-labore',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Column(
                  children: [
                    ElevatedButton(
                      onPressed: () =>
                          showTransactionEditModal(ctx, store, dasTx),
                      child: const Text('Editar DAS'),
                    ),
                    ElevatedButton(
                      onPressed: () =>
                          showTransactionEditModal(ctx, store, inssTx),
                      child: const Text('Editar INSS'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Editar DAS'));
        await tester.pumpAndSettle();
        expect(
          find.text('Vinculado ao módulo Empresa & Simples Nacional'),
          findsOneWidget,
        );
        expect(find.textContaining('DAS Simples Nacional'), findsWidgets);

        await tester.tap(find.text('Cancelar'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Editar INSS'));
        await tester.pumpAndSettle();
        expect(
          find.text('Vinculado ao módulo Empresa & Simples Nacional'),
          findsOneWidget,
        );
        expect(
          find.textContaining('INSS sobre Pró-labore (11%)'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'showPjInvoiceAmountMismatchDialog retorna false ao manter diferentes e true ao atualizar lançamento',
      (tester) async {
        bool? result;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    result = await showPjInvoiceAmountMismatchDialog(
                      ctx,
                      invoiceNumber: '15',
                      invoiceAmountCents: 100000,
                      txAmountCents: 95000,
                      txDateIso: '2027-02-10',
                      txPayee: 'Cliente Teste',
                    );
                  },
                  child: const Text('Abrir'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Abrir'));
        await tester.pumpAndSettle();
        expect(find.text('Valores diferentes ao vincular NF'), findsOneWidget);
        await tester.tap(find.text('Manter diferentes'));
        await tester.pumpAndSettle();
        expect(result, isFalse);

        await tester.tap(find.text('Abrir'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Atualizar lançamento'));
        await tester.pumpAndSettle();
        expect(result, isTrue);
      },
    );

    test(
      'filterLinkableProfitCashTransactions filtra apenas mesmo favorecido e categoria configurada',
      () {
        final txs = [
          Transaction(
            id: 'tx_match',
            acc: 'a1',
            date: '2026-03-20',
            payee: 'Fabiano',
            cat: 'Distribuição de Lucros',
            amt: -2000000,
          ),
          Transaction(
            id: 'tx_other_payee',
            acc: 'a1',
            date: '2026-03-20',
            payee: 'Outro Sócio',
            cat: 'Distribuição de Lucros',
            amt: -1000000,
          ),
          Transaction(
            id: 'tx_other_cat',
            acc: 'a1',
            date: '2026-03-20',
            payee: 'Fabiano',
            cat: 'Pró-labore',
            amt: -500000,
          ),
          Transaction(
            id: 'tx_already_linked',
            acc: 'a1',
            date: '2026-03-21',
            payee: 'Fabiano',
            cat: 'Distribuição de Lucros',
            amt: -1500000,
          ),
        ];

        final existing = [
          PjProfitDistributionRecord(
            id: 'luc_old',
            paymentDate: '2026-03-21',
            partnerName: 'Fabiano',
            amountCents: 1500000,
            linkedTxId: 'tx_already_linked',
          ),
        ];

        final filtered =
            PjInvoiceImportService.filterLinkableProfitCashTransactions(
          transactions: txs,
          existingDistributions: existing,
          paymentDateIso: '2026-03-25',
          partnerName: 'Fabiano',
          profitCategory: 'Distribuição de Lucros',
        );
        expect(filtered.map((t) => t.id).toList(), ['tx_match']);
      },
    );

    testWidgets(
      'showPjProLaboreAmountMismatchDialog retorna false ao manter diferentes e true ao atualizar lançamento',
      (tester) async {
        bool? result;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    result = await showPjProLaboreAmountMismatchDialog(
                      ctx,
                      monthYM: '2026-12',
                      netProLaboreCents: 151300,
                      txAmountCents: 140000,
                      txDateIso: '2027-01-01',
                      txPayee: 'Fabiano',
                    );
                  },
                  child: const Text('Abrir'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Abrir'));
        await tester.pumpAndSettle();
        expect(find.text('Valores diferentes no Pró-labore'), findsOneWidget);
        await tester.tap(find.text('Manter diferentes'));
        await tester.pumpAndSettle();
        expect(result, isFalse);

        await tester.tap(find.text('Abrir'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Atualizar lançamento'));
        await tester.pumpAndSettle();
        expect(result, isTrue);
      },
    );

    testWidgets(
      'showPjProLaboreFromTxMismatchDialog retorna false ao manter diferentes e true ao atualizar Pró-labore',
      (tester) async {
        bool? result;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    result = await showPjProLaboreFromTxMismatchDialog(
                      ctx,
                      monthYM: '2026-12',
                      currentGrossCents: 170000,
                      currentNetCents: 151300,
                      newNetCents: 267000,
                      suggestedGrossCents: 300000,
                      suggestedInssCents: 33000,
                      suggestedIrrfCents: 0,
                    );
                  },
                  child: const Text('Abrir'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Abrir'));
        await tester.pumpAndSettle();
        expect(find.text('Atualizar Pró-labore no painel PJ?'), findsOneWidget);
        await tester.tap(find.text('Manter diferentes'));
        await tester.pumpAndSettle();
        expect(result, isFalse);

        await tester.tap(find.text('Abrir'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Atualizar Pró-labore'));
        await tester.pumpAndSettle();
        expect(result, isTrue);
      },
    );

    testWidgets(
      'showPjProfitAmountMismatchDialog e showPjProfitFromTxMismatchDialog retornam false/true corretamente',
      (tester) async {
        bool? res1;
        bool? res2;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Column(
                  children: [
                    ElevatedButton(
                      onPressed: () async {
                        res1 = await showPjProfitAmountMismatchDialog(
                          ctx,
                          partnerName: 'Fabiano',
                          competenceYM: '2026-12',
                          profitAmountCents: 1250000,
                          txAmountCents: 1000000,
                          txDateIso: '2026-12-20',
                          txPayee: 'Fabiano',
                        );
                      },
                      child: const Text('Abrir1'),
                    ),
                    ElevatedButton(
                      onPressed: () async {
                        res2 = await showPjProfitFromTxMismatchDialog(
                          ctx,
                          partnerName: 'Fabiano',
                          competenceYM: '2026-12',
                          currentProfitAmountCents: 1250000,
                          newTxAmountCents: 1400000,
                        );
                      },
                      child: const Text('Abrir2'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Abrir1'));
        await tester.pumpAndSettle();
        expect(
          find.text('Valores diferentes na Distribuição de Lucros'),
          findsOneWidget,
        );
        await tester.tap(find.text('Manter diferentes'));
        await tester.pumpAndSettle();
        expect(res1, isFalse);

        await tester.tap(find.text('Abrir1'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Atualizar lançamento'));
        await tester.pumpAndSettle();
        expect(res1, isTrue);

        await tester.tap(find.text('Abrir2'));
        await tester.pumpAndSettle();
        expect(
          find.text('Atualizar Distribuição de Lucros?'),
          findsOneWidget,
        );
        await tester.tap(find.text('Manter diferentes'));
        await tester.pumpAndSettle();
        expect(res2, isFalse);

        await tester.tap(find.text('Abrir2'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Atualizar Distribuição'));
        await tester.pumpAndSettle();
        expect(res2, isTrue);
      },
    );
  });
}
