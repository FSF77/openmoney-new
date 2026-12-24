import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import '../models/openmoney_models.dart';

enum PjImportCashAction {
  linkExisting,
  none,
  createReceivable;

  String get label {
    switch (this) {
      case PjImportCashAction.linkExisting:
        return 'Vincular ao Caixa';
      case PjImportCashAction.none:
        return 'Não gerar financeiro';
      case PjImportCashAction.createReceivable:
        return 'Gerar no Caixa';
    }
  }
}

class PjInvoiceImportDraft {
  final String tempId;
  final String sourceFileName;
  String number;
  String issueDate; // YYYY-MM-DD
  String competenceYM; // YYYY-MM
  String clientName;
  String description;
  int amountCents;
  SimplesAnnexMode annexMode;
  String? expectedReceiptDate;
  bool canceled;
  bool isDuplicate;
  bool selected;
  PjImportCashAction cashAction;
  String? matchedTxId;
  int matchScore;
  String? matchReason;

  PjInvoiceImportDraft({
    required this.tempId,
    required this.sourceFileName,
    required this.number,
    required this.issueDate,
    String? competenceYM,
    required this.clientName,
    this.description = '',
    required this.amountCents,
    this.annexMode = SimplesAnnexMode.anexo3,
    this.expectedReceiptDate,
    this.canceled = false,
    this.isDuplicate = false,
    bool? selected,
    this.cashAction = PjImportCashAction.none,
    this.matchedTxId,
    this.matchScore = 0,
    this.matchReason,
  })  : competenceYM = (competenceYM != null && competenceYM.trim().length >= 7)
            ? competenceYM.trim().substring(0, 7)
            : (issueDate.length >= 7 ? issueDate.substring(0, 7) : ''),
        selected = selected ?? !isDuplicate;
}

class PjInvoiceImportService {
  static int _draftSeq = 0;

  static String _nextTempId() {
    _draftSeq++;
    return 'imp_nf_${DateTime.now().microsecondsSinceEpoch}_$_draftSeq';
  }

  static String decodeBytes(Uint8List bytes) {
    try {
      return utf8.decode(bytes);
    } catch (_) {
      return latin1.decode(bytes, allowInvalid: true);
    }
  }

  static String sampleCsvTemplate() {
    return 'Numero;Emissao;Competencia;Cliente;Valor;Anexo;Descricao;Previsao_Recebimento;Cancelada\n'
        '142;2026-11-28;2026-11;Cliente Exemplo LTDA;15000,00;anexo5FatorR;Servicos de consultoria;2026-12-15;Nao\n'
        '143;2026-12-05;2026-12;Outro Cliente SA;8500,00;anexo3;Desenvolvimento mensal;2026-12-20;Nao\n';
  }

  static List<PjInvoiceImportDraft> parseBytes({
    required Uint8List bytes,
    required String fileName,
    required SimplesAnnexMode defaultAnnexMode,
  }) {
    final lower = fileName.trim().toLowerCase();
    if (lower.endsWith('.zip')) {
      final results = <PjInvoiceImportDraft>[];
      try {
        final archive = ZipDecoder().decodeBytes(bytes);
        for (final file in archive) {
          if (!file.isFile) continue;
          final entryName = file.name.split('/').last;
          final entryLower = entryName.toLowerCase();
          if (entryName.startsWith('._') || entryName.startsWith('.')) continue;
          if (!entryLower.endsWith('.xml') && !entryLower.endsWith('.csv')) {
            continue;
          }
          final content = file.content as List<int>;
          final subBytes =
              content is Uint8List ? content : Uint8List.fromList(content);
          results.addAll(
            parseBytes(
              bytes: subBytes,
              fileName: entryName,
              defaultAnnexMode: defaultAnnexMode,
            ),
          );
        }
      } catch (_) {}
      return results;
    }

    final text = decodeBytes(bytes);
    final trimmed = text.trimLeft();
    if (lower.endsWith('.xml') || trimmed.startsWith('<')) {
      return parseXmlString(
        text,
        sourceFileName: fileName,
        defaultAnnexMode: defaultAnnexMode,
      );
    }
    return parseCsvString(
      text,
      sourceFileName: fileName,
      defaultAnnexMode: defaultAnnexMode,
    );
  }

  static String _stripCdataAndDecode(String raw) {
    var s = raw.trim();
    if (s.startsWith('<![CDATA[') && s.endsWith(']]>')) {
      s = s.substring(9, s.length - 3).trim();
    }
    return s
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String? _tagValue(String block, List<String> tagNames) {
    for (final tag in tagNames) {
      final re = RegExp(
        '<(?:[A-Za-z0-9_]+:)?$tag(?:\\s[^>]*)?>([\\s\\S]*?)</(?:[A-Za-z0-9_]+:)?$tag>',
        caseSensitive: false,
      );
      final m = re.firstMatch(block);
      if (m != null) {
        final inner = m.group(1) ?? '';
        // Ignore nested XML elements if we matched a wrapper accidentally
        if (!inner.trimLeft().startsWith('<') ||
            inner.trimLeft().startsWith('<![CDATA[')) {
          final clean = _stripCdataAndDecode(inner);
          if (clean.isNotEmpty) return clean;
        }
      }
    }
    return null;
  }

  static String? _sectionBlock(String block, List<String> sectionTags) {
    for (final tag in sectionTags) {
      final re = RegExp(
        '<(?:[A-Za-z0-9_]+:)?$tag(?:\\s[^>]*)?>([\\s\\S]*?)</(?:[A-Za-z0-9_]+:)?$tag>',
        caseSensitive: false,
      );
      final m = re.firstMatch(block);
      if (m != null) return m.group(1);
    }
    return null;
  }

  static String? _normalizeDateIso(String? raw) {
    if (raw == null) return null;
    final s = raw.trim();
    if (s.isEmpty) return null;
    final isoMatch = RegExp(r'^(\d{4}-\d{2}-\d{2})').firstMatch(s);
    if (isoMatch != null) return isoMatch.group(1);
    final brMatch = RegExp(r'^(\d{2})/(\d{2})/(\d{4})').firstMatch(s);
    if (brMatch != null) {
      return '${brMatch.group(3)}-${brMatch.group(2)}-${brMatch.group(1)}';
    }
    return null;
  }

  static String? _normalizeCompetence(String? raw, String? issueDateIso) {
    if (raw != null && raw.trim().isNotEmpty) {
      final s = raw.trim();
      final ymMatch = RegExp(r'^(\d{4}-\d{2})').firstMatch(s);
      if (ymMatch != null) return ymMatch.group(1);
      final brMatch = RegExp(r'^(\d{2})/(\d{4})$').firstMatch(s);
      if (brMatch != null) return '${brMatch.group(2)}-${brMatch.group(1)}';
    }
    if (issueDateIso != null && issueDateIso.length >= 7) {
      return issueDateIso.substring(0, 7);
    }
    return null;
  }

  static int _parseFlexibleCents(String? raw) {
    if (raw == null) return 0;
    var s = raw.trim().replaceAll(RegExp(r'[^\d.,\-]'), '');
    if (s.isEmpty) return 0;
    final hasComma = s.contains(',');
    final hasDot = s.contains('.');
    if (hasComma && hasDot) {
      if (s.lastIndexOf(',') > s.lastIndexOf('.')) {
        // 1.234,56
        s = s.replaceAll('.', '').replaceAll(',', '.');
      } else {
        // 1,234.56
        s = s.replaceAll(',', '');
      }
    } else if (hasComma) {
      s = s.replaceAll(',', '.');
    }
    final parsed = double.tryParse(s);
    if (parsed == null || parsed.isNaN || parsed.isInfinite) return 0;
    return max(0, (parsed * 100).round());
  }

  static List<String> _splitXmlInvoiceBlocks(String xml) {
    for (final tag in ['CompNfse', 'NFSe', 'Nfse', 'nfeProc', 'NFe']) {
      final re = RegExp(
        '<(?:[A-Za-z0-9_]+:)?$tag(?:\\s[^>]*)?>[\\s\\S]*?</(?:[A-Za-z0-9_]+:)?$tag>',
        caseSensitive: false,
      );
      final matches = re.allMatches(xml).map((m) => m.group(0)!).toList();
      if (matches.isNotEmpty) return matches;
    }
    return [xml];
  }

  static List<PjInvoiceImportDraft> parseXmlString(
    String xml, {
    required String sourceFileName,
    required SimplesAnnexMode defaultAnnexMode,
  }) {
    final blocks = _splitXmlInvoiceBlocks(xml);
    final drafts = <PjInvoiceImportDraft>[];

    for (final block in blocks) {
      final number = _tagValue(
            block,
            ['nNFSe', 'Numero', 'nNF', 'NumeroNfse', 'nDF'],
          ) ??
          '';
      final rawIssue = _tagValue(
        block,
        ['dhEmi', 'DataEmissao', 'dEmi', 'dhProc', 'DataEmissaoRps'],
      );
      final issueDate = _normalizeDateIso(rawIssue) ?? todayISO();
      final rawComp = _tagValue(block, ['dCompet', 'Competencia']);
      final competenceYM = _normalizeCompetence(rawComp, issueDate);

      final takerBlock = _sectionBlock(
            block,
            ['TomadorServico', 'Tomador', 'toma', 'dest'],
          ) ??
          block;
      final clientName = _tagValue(
            takerBlock,
            ['RazaoSocial', 'xNome', 'NomeFantasia', 'Nome'],
          ) ??
          'Cliente';

      final amountStr = _tagValue(
        block,
        [
          'vServ',
          'ValorServicos',
          'vNF',
          'ValorLiquidoNfse',
          'vLiq',
          'ValorTotal',
        ],
      );
      final amountCents = _parseFlexibleCents(amountStr);
      if (number.isEmpty && amountCents <= 0) continue;

      var desc = _tagValue(
            block,
            ['xDescServ', 'Discriminacao', 'xProd', 'infCpl'],
          ) ??
          '';
      if (desc.length > 180) {
        desc = '${desc.substring(0, 177)}...';
      }

      final canceled = RegExp(
            r'<(?:[A-Za-z0-9_]+:)?(?:NfseCancelamento|Cancelamento|Cancelada)\b',
            caseSensitive: false,
          ).hasMatch(block) ||
          _tagValue(block, ['cStat']) == '101' ||
          _tagValue(block, ['Situacao']) == '2';

      drafts.add(
        PjInvoiceImportDraft(
          tempId: _nextTempId(),
          sourceFileName: sourceFileName,
          number: number,
          issueDate: issueDate,
          competenceYM: competenceYM,
          clientName: clientName,
          description: desc,
          amountCents: amountCents,
          annexMode: defaultAnnexMode,
          canceled: canceled,
        ),
      );
    }

    return drafts;
  }

  static List<String> _splitCsvLine(String line, String sep) {
    final result = <String>[];
    final buf = StringBuffer();
    bool inQuotes = false;
    for (int i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          buf.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (ch == sep && !inQuotes) {
        result.add(buf.toString().trim());
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    result.add(buf.toString().trim());
    return result;
  }

  static SimplesAnnexMode _parseAnnexCell(
    String? raw,
    SimplesAnnexMode fallback,
  ) {
    final s = removeDiacritics((raw ?? '').trim().toLowerCase());
    if (s.isEmpty) return fallback;
    if (s.contains('puro') || s.contains('pure') || s.contains('sem fator')) {
      return SimplesAnnexMode.anexo5Pure;
    }
    if (s.contains('5') || s.contains('v') || s.contains('fator')) {
      return SimplesAnnexMode.anexo5FatorR;
    }
    if (s.contains('3') || s.contains('iii')) {
      return SimplesAnnexMode.anexo3;
    }
    return fallback;
  }

  static List<PjInvoiceImportDraft> parseCsvString(
    String csv, {
    required String sourceFileName,
    required SimplesAnnexMode defaultAnnexMode,
  }) {
    final cleaned = csv.replaceFirst('\uFEFF', '');
    final lines = cleaned
        .split(RegExp(r'\r?\n'))
        .where((l) => l.trim().isNotEmpty)
        .toList();
    if (lines.length < 2) return [];

    final headerLine = lines.first;
    final semiCount = ';'.allMatches(headerLine).length;
    final commaCount = ','.allMatches(headerLine).length;
    final tabCount = '\t'.allMatches(headerLine).length;
    final sep = tabCount > semiCount && tabCount > commaCount
        ? '\t'
        : (semiCount >= commaCount ? ';' : ',');

    final headers = _splitCsvLine(headerLine, sep)
        .map((h) => removeDiacritics(h.toLowerCase()))
        .toList();

    int colIndex(List<String> keys) {
      for (int i = 0; i < headers.length; i++) {
        for (final k in keys) {
          if (headers[i].contains(k)) return i;
        }
      }
      return -1;
    }

    final idxNum = colIndex(['numero', 'nf', 'nota']);
    final idxDate = colIndex(['emissao', 'data']);
    final idxComp = colIndex(['competencia', 'comp']);
    final idxClient = colIndex(['cliente', 'tomador', 'favorecido', 'razao']);
    final idxAmt = colIndex(['valor', 'bruto', 'total']);
    final idxAnnex = colIndex(['anexo']);
    final idxDesc = colIndex(['descricao', 'servico', 'memo']);
    final idxExp = colIndex(['previsao', 'vencimento', 'recebimento']);
    final idxCanc = colIndex(['cancelad', 'status', 'situacao']);

    if (idxAmt < 0 && idxNum < 0) return [];

    final drafts = <PjInvoiceImportDraft>[];
    for (int i = 1; i < lines.length; i++) {
      final cols = _splitCsvLine(lines[i], sep);
      String cell(int idx) => (idx >= 0 && idx < cols.length) ? cols[idx] : '';

      final number = cell(idxNum);
      final issueDate = _normalizeDateIso(cell(idxDate)) ?? todayISO();
      final competenceYM = _normalizeCompetence(cell(idxComp), issueDate);
      final clientName =
          cell(idxClient).isNotEmpty ? cell(idxClient) : 'Cliente';
      final amountCents = _parseFlexibleCents(cell(idxAmt));
      if (number.isEmpty && amountCents <= 0) continue;

      final annex = _parseAnnexCell(cell(idxAnnex), defaultAnnexMode);
      final desc = cell(idxDesc);
      final expDate = _normalizeDateIso(cell(idxExp));
      final cancStr = removeDiacritics(cell(idxCanc).toLowerCase());
      final canceled = cancStr == 'sim' ||
          cancStr == 'true' ||
          cancStr == '1' ||
          cancStr.contains('cancel');

      drafts.add(
        PjInvoiceImportDraft(
          tempId: _nextTempId(),
          sourceFileName: sourceFileName,
          number: number,
          issueDate: issueDate,
          competenceYM: competenceYM,
          clientName: clientName,
          description: desc,
          amountCents: amountCents,
          annexMode: annex,
          expectedReceiptDate: expDate,
          canceled: canceled,
        ),
      );
    }
    return drafts;
  }

  static String _normTokenText(String raw) {
    return removeDiacritics(raw.toLowerCase())
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String normalizeInvoiceNumber(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return '';
    final digitsMatch = RegExp(r'^(?:nf[se\-]*\s*[:#\-º°n.]*\s*)?0*(\d+)$',
            caseSensitive: false)
        .firstMatch(s);
    if (digitsMatch != null) {
      return digitsMatch.group(1) ?? s;
    }
    return s.toLowerCase();
  }

  static Set<String> extractNfNumbersFromText(String text) {
    final result = <String>{};
    final re = RegExp(
      r'\b(?:nf|nfs-?e|nf-?e|nota\s*fiscal)\s*[:#\-º°n.]*\s*0*(\d+)\b',
      caseSensitive: false,
    );
    for (final m in re.allMatches(text)) {
      final numPart = m.group(1);
      if (numPart != null && numPart.isNotEmpty) {
        result.add(numPart);
      }
    }
    return result;
  }

  static void prepareDrafts({
    required List<PjInvoiceImportDraft> drafts,
    required Database db,
    PjImportCashAction defaultUnmatchedAction = PjImportCashAction.none,
  }) {
    final alreadyLinkedTxIds = <String>{
      for (final inv in db.pjInvoices) ...inv.linkedTxIds,
    };
    final accNameById = <String, String>{
      for (final a in db.accounts) a.id: a.name,
    };
    final claimedInBatch = <String>{};

    final candidateTxs = db.txs
        .where((t) => t.auto != true && t.xfer == null && t.amt > 0)
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));

    for (final draft in drafts) {
      final normNum = draft.number.trim().toLowerCase();
      final draftNumNorm = normalizeInvoiceNumber(draft.number);
      final normClient = _normTokenText(draft.clientName);

      final isDup = db.pjInvoices.any((existing) {
        if (normNum.isNotEmpty && existing.number.trim().isNotEmpty) {
          return existing.number.trim().toLowerCase() == normNum &&
              existing.competenceYM == draft.competenceYM;
        }
        return existing.issueDate == draft.issueDate &&
            _normTokenText(existing.clientName) == normClient &&
            existing.amountCents == draft.amountCents;
      });

      draft.isDuplicate = isDup;
      draft.selected = !isDup;

      if (isDup || draft.canceled || draft.amountCents <= 0) {
        draft.cashAction = PjImportCashAction.none;
        draft.matchedTxId = null;
        draft.matchScore = 0;
        draft.matchReason = null;
        continue;
      }

      Transaction? bestTx;
      int bestScore = 0;
      String? bestReason;

      final clientTokens = normClient
          .split(' ')
          .where((t) => t.length >= 3 && !const {'ltda', 'eireli', 'me', 'epp', 'sa'}.contains(t))
          .toList();

      for (final tx in candidateTxs) {
        if (alreadyLinkedTxIds.contains(tx.id) ||
            claimedInBatch.contains(tx.id)) {
          continue;
        }
        if (tx.amt != draft.amountCents) continue;

        final txNfNums = extractNfNumbersFromText('${tx.memo} ${tx.payee}');
        final exactNfInMemo =
            draftNumNorm.isNotEmpty && txNfNums.contains(draftNumNorm);
        final conflictingNfInMemo =
            draftNumNorm.isNotEmpty && txNfNums.isNotEmpty && !exactNfInMemo;
        if (conflictingNfInMemo) continue;

        final deltaDays = daysBetween(draft.issueDate, tx.date);
        final minDelta = exactNfInMemo ? -15 : -5;
        final maxDelta = exactNfInMemo ? 120 : 65;
        if (deltaDays < minDelta || deltaDays > maxDelta) continue;

        int score = (deltaDays >= 0 && deltaDays <= 35) ? 50 : 30;
        final txText = _normTokenText('${tx.payee} ${tx.memo}');

        if (exactNfInMemo) {
          score += 120;
        } else if (normNum.isNotEmpty && txText.contains(normNum)) {
          score += 35;
        }
        if (clientTokens.any((tok) => txText.contains(tok))) {
          score += 30;
        }
        if (tx.rec) {
          score += 10;
        }

        if (score > bestScore) {
          bestScore = score;
          bestTx = tx;
          final accName = accNameById[tx.acc] ?? tx.acc;
          final memoPreview = tx.memo.trim().length > 40
              ? '${tx.memo.trim().substring(0, 37)}...'
              : tx.memo.trim();
          final memoPart =
              memoPreview.isNotEmpty ? ' • Obs: $memoPreview' : '';
          bestReason =
              'Valor exato • $accName • ${fmtDate(tx.date)} • ${tx.payee}$memoPart${tx.rec ? " (Conciliado)" : ""}';
        }
      }

      if (bestTx != null && bestScore >= 50) {
        draft.cashAction = PjImportCashAction.linkExisting;
        draft.matchedTxId = bestTx.id;
        draft.matchScore = bestScore;
        draft.matchReason = bestReason;
        claimedInBatch.add(bestTx.id);
      } else {
        draft.cashAction = defaultUnmatchedAction;
        draft.matchedTxId = null;
        draft.matchScore = 0;
        draft.matchReason = null;
      }
    }
  }

  /// Filtra lançamentos de receita do caixa elegíveis para vínculo com uma NF:
  /// - apenas entradas reais (`auto != true`, `xfer == null`, `amt > 0`);
  /// - exclui lançamentos já vinculados a outras NFs (`inv.id != editingInvoiceId`);
  /// - limita à janela de `[issueDate - maxDaysBefore, issueDate + maxMonthsAfter]`;
  /// - preserva `keepTxIds` (ex.: vínculo já selecionado) para manter integridade da UI;
  /// - ordena cronologicamente crescente para que recebimentos próximos à emissão apareçam primeiro.
  static List<Transaction> filterLinkableCashTransactions({
    required List<Transaction> transactions,
    required List<PjInvoiceRecord> existingInvoices,
    required String issueDateIso,
    String? editingInvoiceId,
    String? clientName,
    Set<String> keepTxIds = const {},
    int maxMonthsAfter = 6,
    int maxDaysBefore = 15,
  }) {
    final alreadyLinkedElsewhere = <String>{
      for (final inv in existingInvoices)
        if (inv.id != editingInvoiceId) ...inv.linkedTxIds,
    };

    String? minIso;
    String? maxIso;
    final parsedIssue = DateTime.tryParse(issueDateIso.trim());
    if (parsedIssue != null) {
      final base = DateTime(parsedIssue.year, parsedIssue.month, parsedIssue.day);
      final minDate = base.subtract(Duration(days: maxDaysBefore));
      final maxDate = DateTime(base.year, base.month + maxMonthsAfter, base.day);
      String fmtIso(DateTime d) =>
          '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      minIso = fmtIso(minDate);
      maxIso = fmtIso(maxDate);
    }

    final normClient = _normTokenText(clientName ?? '');
    final clientTokens = normClient.isEmpty
        ? const <String>[]
        : () {
            final filtered = normClient
                .split(' ')
                .where((tok) =>
                    tok.length >= 2 &&
                    !const {
                      'ltda',
                      'eireli',
                      'me',
                      'epp',
                      'sa',
                      'de',
                      'da',
                      'do',
                      'dos',
                      'das',
                    }.contains(tok))
                .toList();
            return filtered.isNotEmpty ? filtered : [normClient];
          }();

    final seenIds = <String>{};
    final result = <Transaction>[];
    for (final t in transactions) {
      if (t.auto == true || t.xfer != null || t.amt <= 0) continue;
      if (!seenIds.add(t.id)) continue;

      if (keepTxIds.contains(t.id)) {
        result.add(t);
        continue;
      }

      if (alreadyLinkedElsewhere.contains(t.id)) continue;
      if (minIso != null && maxIso != null) {
        if (t.date.compareTo(minIso) < 0 || t.date.compareTo(maxIso) > 0) {
          continue;
        }
      }
      if (clientTokens.isNotEmpty) {
        final txText = _normTokenText('${t.payee} ${t.memo}');
        final matchesClient = txText.contains(normClient) ||
            clientTokens.any((tok) => txText.contains(tok));
        if (!matchesClient) continue;
      }
      result.add(t);
    }

    result.sort((a, b) {
      final cmp = a.date.compareTo(b.date);
      return cmp != 0 ? cmp : a.id.compareTo(b.id);
    });
    return result;
  }

  /// Filtra lançamentos de saída do caixa elegíveis para vínculo com uma
  /// distribuição/antecipação de lucros:
  /// - apenas saídas reais (`auto != true`, `xfer == null`, `amt < 0`);
  /// - exclui lançamentos já vinculados a outra distribuição (`r.id != editingRecordId`);
  /// - exige mesma categoria configurada em `profitCategory`;
  /// - exige mesmo favorecido (`partnerName`, normalizado sem acento/caixa);
  /// - limita à janela `[paymentDate - 15 dias .. paymentDate + 60 dias]`;
  /// - preserva `keepTxId` e ordena cronologicamente crescente.
  static List<Transaction> filterLinkableProfitCashTransactions({
    required List<Transaction> transactions,
    required List<PjProfitDistributionRecord> existingDistributions,
    required String paymentDateIso,
    required String partnerName,
    required String profitCategory,
    String? editingRecordId,
    String? keepTxId,
  }) {
    final alreadyLinkedElsewhere = <String>{
      for (final other in existingDistributions)
        if (other.id != editingRecordId &&
            other.linkedTxId != null &&
            other.linkedTxId!.isNotEmpty)
          other.linkedTxId!,
    };

    String? minIso;
    String? maxIso;
    final parsedPay = DateTime.tryParse(paymentDateIso.trim());
    if (parsedPay != null) {
      final base = DateTime(parsedPay.year, parsedPay.month, parsedPay.day);
      String fmtIso(DateTime d) =>
          '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      minIso = fmtIso(base.subtract(const Duration(days: 15)));
      maxIso = fmtIso(base.add(const Duration(days: 60)));
    }

    final normPartner = _normTokenText(partnerName);
    final normCat = profitCategory.trim().toLowerCase();

    final seenIds = <String>{};
    final result = <Transaction>[];
    for (final t in transactions) {
      if (t.auto == true || t.xfer != null || t.amt >= 0) continue;
      if (!seenIds.add(t.id)) continue;

      if (keepTxId != null && keepTxId.isNotEmpty && t.id == keepTxId) {
        result.add(t);
        continue;
      }

      if (alreadyLinkedElsewhere.contains(t.id)) continue;
      if (normCat.isNotEmpty && t.cat.trim().toLowerCase() != normCat) {
        continue;
      }
      if (normPartner.isNotEmpty && _normTokenText(t.payee) != normPartner) {
        continue;
      }
      if (minIso != null && maxIso != null) {
        if (t.date.compareTo(minIso) < 0 || t.date.compareTo(maxIso) > 0) {
          continue;
        }
      }
      result.add(t);
    }

    result.sort((a, b) {
      final cmp = a.date.compareTo(b.date);
      return cmp != 0 ? cmp : a.id.compareTo(b.id);
    });
    return result;
  }
}
