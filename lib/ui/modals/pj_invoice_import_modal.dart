import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../models/openmoney_models.dart';
import '../../services/native_file_picker.dart';
import '../../services/pj_invoice_import_service.dart';
import '../../services/platform_io.dart';
import '../../store/money_store.dart';
import '../theme/liquid_glass.dart';

Future<void> showPjInvoiceImportModal(
  BuildContext context,
  MoneyStore store,
) async {
  final sourceChoice = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Importar Notas Fiscais (PJ)'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Importe XMLs de NFS-e (Padrão Nacional, ABRASF), NF-e, pacotes .zip ou planilhas .csv. Na conferência, você escolhe se deseja vincular a lançamentos já existentes no caixa, não gerar financeiro (apenas DAS/RBT12) ou criar o lançamento a receber.',
              style: TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              icon: const Icon(Icons.upload_file_rounded, size: 18),
              label: const Text('Selecionar Arquivo (.xml, .zip ou .csv)'),
              onPressed: () => Navigator.of(ctx).pop('file'),
            ),
            if (!kIsWeb) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.folder_open_rounded, size: 18),
                label: const Text('Selecionar Pasta de XMLs (Lote)'),
                onPressed: () => Navigator.of(ctx).pop('folder'),
              ),
            ],
            const SizedBox(height: 8),
            TextButton.icon(
              icon: const Icon(Icons.download_outlined, size: 18),
              label: const Text('Baixar Modelo CSV de Exemplo'),
              onPressed: () => Navigator.of(ctx).pop('template'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Cancelar'),
        ),
      ],
    ),
  );

  if (sourceChoice == null || !context.mounted) return;

  if (sourceChoice == 'template') {
    final csvBytes =
        Uint8List.fromList(utf8.encode(PjInvoiceImportService.sampleCsvTemplate()));
    if (kIsWeb) {
      triggerBrowserDownloadBytes(
        bytes: csvBytes,
        filename: 'modelo_importacao_nfs.csv',
        mimeType: 'text/csv;charset=utf-8',
      );
      return;
    }
    final savePath = await NativeFilePicker.saveFile(
      title: 'Salvar Modelo CSV de Notas Fiscais',
      defaultName: 'modelo_importacao_nfs.csv',
      allowedExtensions: const ['csv'],
    );
    if (savePath != null && savePath.isNotEmpty) {
      final f = File(savePath);
      f.parent.createSync(recursive: true);
      f.writeAsBytesSync(csvBytes, flush: true);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('✓ Modelo salvo em:\n$savePath')),
        );
      }
    }
    return;
  }

  final defaultAnnex = store.pjProfile.defaultAnnexMode;
  final rawDrafts = <PjInvoiceImportDraft>[];

  if (sourceChoice == 'file') {
    final path = await NativeFilePicker.pickFile(
      title: 'Selecionar Arquivo de Notas Fiscais (.xml, .zip, .csv)',
      allowedExtensions: const ['xml', 'zip', 'csv'],
    );
    if (path == null || path.trim().isEmpty) return;
    final cleanPath = path.trim();
    final fileName = cleanPath.split(RegExp(r'[/\\]')).last;
    try {
      final bytes = await File(cleanPath).readAsBytes();
      rawDrafts.addAll(
        PjInvoiceImportService.parseBytes(
          bytes: bytes,
          fileName: fileName,
          defaultAnnexMode: defaultAnnex,
        ),
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Não foi possível ler o arquivo: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
      return;
    }
  } else if (sourceChoice == 'folder' && !kIsWeb) {
    final folderPath = await NativeFilePicker.pickFolder(
      title: 'Selecionar Pasta com XMLs / ZIPs de Notas Fiscais',
    );
    if (folderPath == null || folderPath.trim().isEmpty) return;
    try {
      final dir = Directory(folderPath.trim());
      if (dir.existsSync()) {
        final entities = dir.listSync(recursive: false, followLinks: false);
        for (final ent in entities) {
          if (ent is! File) continue;
          final name = ent.path.split(RegExp(r'[/\\]')).last;
          final lower = name.toLowerCase();
          if (name.startsWith('.')) continue;
          if (!lower.endsWith('.xml') &&
              !lower.endsWith('.zip') &&
              !lower.endsWith('.csv')) {
            continue;
          }
          final bytes = ent.readAsBytesSync();
          rawDrafts.addAll(
            PjInvoiceImportService.parseBytes(
              bytes: bytes,
              fileName: name,
              defaultAnnexMode: defaultAnnex,
            ),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro ao ler pasta: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
      return;
    }
  }

  if (rawDrafts.isEmpty) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Nenhuma Nota Fiscal válida foi encontrada no(s) arquivo(s) selecionado(s).',
          ),
          backgroundColor: Colors.orange,
        ),
      );
    }
    return;
  }

  PjInvoiceImportService.prepareDrafts(
    drafts: rawDrafts,
    db: store.db,
    defaultUnmatchedAction: PjImportCashAction.none,
  );

  if (context.mounted) {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PjInvoiceImportReviewDialog(
        store: store,
        drafts: rawDrafts,
      ),
    );
  }
}

class PjInvoiceImportReviewDialog extends StatefulWidget {
  final MoneyStore store;
  final List<PjInvoiceImportDraft> drafts;

  const PjInvoiceImportReviewDialog({
    super.key,
    required this.store,
    required this.drafts,
  });

  @override
  State<PjInvoiceImportReviewDialog> createState() =>
      _PjInvoiceImportReviewDialogState();
}

class _PjInvoiceImportReviewDialogState
    extends State<PjInvoiceImportReviewDialog> {
  late String _targetAccountId;
  late String _targetCategory;
  bool _markCreatedAsReconciled = false;

  @override
  void initState() {
    super.initState();
    final activeAccs = widget.store.activeAccounts
        .where((a) => a.type != kCardType)
        .toList();
    _targetAccountId = widget.store.pjProfile.defaultDasAccountId ??
        (activeAccs.isNotEmpty ? activeAccs.first.id : 'a1');
    if (activeAccs.isNotEmpty &&
        !activeAccs.any((a) => a.id == _targetAccountId)) {
      _targetAccountId = activeAccs.first.id;
    }

    final incomeCats = widget.store.allCategoryPaths('Receita');
    final defBilling = widget.store.pjProfile.defaultBillingCategory;
    _targetCategory = incomeCats.contains(defBilling)
        ? defBilling
        : (incomeCats.contains('Outras Rendas › Prestação de Serviços')
            ? 'Outras Rendas › Prestação de Serviços'
            : (incomeCats.isNotEmpty
                ? incomeCats.first
                : defBilling));
  }

  List<Transaction> _candidateIncomeTxs() {
    final linkedSet = <String>{
      for (final inv in widget.store.pjInvoices) ...inv.linkedTxIds,
    };
    final list = widget.store.db.txs
        .where((t) =>
            t.auto != true &&
            t.xfer == null &&
            t.amt > 0 &&
            !linkedSet.contains(t.id))
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  List<Transaction> _rowCandidateTxs(
    PjInvoiceImportDraft d,
    List<Transaction> allCandidates,
    Map<String, Transaction> candidateMap,
  ) {
    final result = <Transaction>[];
    final seen = <String>{};

    void addTx(Transaction t) {
      if (seen.add(t.id)) {
        result.add(t);
      }
    }

    if (d.matchedTxId != null && candidateMap.containsKey(d.matchedTxId)) {
      addTx(candidateMap[d.matchedTxId]!);
    }

    final draftNumNorm =
        PjInvoiceImportService.normalizeInvoiceNumber(d.number);
    final exactNfAndAmt = <Transaction>[];
    final exactNear = <Transaction>[];
    final exactOther = <Transaction>[];
    final rest = <Transaction>[];

    for (final t in allCandidates) {
      if (seen.contains(t.id)) continue;
      if (t.amt == d.amountCents) {
        final txNfNums =
            PjInvoiceImportService.extractNfNumbersFromText('${t.memo} ${t.payee}');
        if (draftNumNorm.isNotEmpty && txNfNums.contains(draftNumNorm)) {
          exactNfAndAmt.add(t);
          continue;
        }
        final delta = daysBetween(d.issueDate, t.date);
        if (delta >= -15 && delta <= 90) {
          exactNear.add(t);
        } else {
          exactOther.add(t);
        }
      } else {
        rest.add(t);
      }
    }

    for (final t in exactNfAndAmt) {
      if (result.length >= 60) break;
      addTx(t);
    }
    for (final t in exactNear) {
      if (result.length >= 60) break;
      addTx(t);
    }
    for (final t in exactOther) {
      if (result.length >= 60) break;
      addTx(t);
    }
    for (final t in rest) {
      if (result.length >= 60) break;
      addTx(t);
    }

    return result;
  }

  void _applyBatchAction(PjImportCashAction action) {
    setState(() {
      if (action == PjImportCashAction.linkExisting) {
        PjInvoiceImportService.prepareDrafts(
          drafts: widget.drafts,
          db: widget.store.db,
          defaultUnmatchedAction: PjImportCashAction.none,
        );
      } else {
        for (final d in widget.drafts) {
          if (!d.isDuplicate && !d.canceled) {
            d.cashAction = action;
          }
        }
      }
    });
  }

  void _applyBatchAnnex(SimplesAnnexMode mode) {
    setState(() {
      for (final d in widget.drafts) {
        d.annexMode = mode;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = OpenMoneyColors(isDark);
    final activeAccs = widget.store.activeAccounts
        .where((a) => a.type != kCardType)
        .toList();
    final incomeCats = widget.store.allCategoryPaths('Receita');
    final candidates = _candidateIncomeTxs();
    final candidateMap = {for (final t in candidates) t.id: t};
    final accNameById = {
      for (final a in widget.store.db.accounts) a.id: a.name,
    };

    final selected = widget.drafts.where((d) => d.selected).toList();
    final linkedCount = selected
        .where((d) =>
            d.cashAction == PjImportCashAction.linkExisting &&
            d.matchedTxId != null)
        .length;
    final createCount = selected
        .where((d) => d.cashAction == PjImportCashAction.createReceivable)
        .length;
    final noneCount = selected
        .where((d) => d.cashAction == PjImportCashAction.none)
        .length;
    final dupCount = widget.drafts.where((d) => d.isDuplicate).length;
    final totalGross = selected.fold<int>(0, (s, d) => s + d.amountCents);

    return AlertDialog(
      title: const Text('Conferência de Importação de NFs (PJ)'),
      content: SizedBox(
        width: 820,
        height: 540,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _chip(colors, 'Lidas: ${widget.drafts.length}', colors.accent),
                _chip(colors, 'Selecionadas: ${selected.length}', colors.income),
                _chip(colors, 'Vincular ao Caixa: $linkedCount', colors.income),
                _chip(colors, 'Não gerar financeiro: $noneCount',
                    colors.textSecondary),
                _chip(colors, 'Gerar no Caixa: $createCount', colors.warning),
                if (dupCount > 0)
                  _chip(colors, 'Duplicadas: $dupCount', colors.expense),
                _chip(colors, 'Total Bruto: ${brl(totalGross)}', colors.accent),
              ],
            ),
            const SizedBox(height: 10),
            GlassCard(
              padding: const EdgeInsets.all(10),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text(
                    'Ação em lote:',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  OutlinedButton(
                    onPressed: () =>
                        _applyBatchAction(PjImportCashAction.linkExisting),
                    child: const Text('Auto (Vincular se existir)',
                        style: TextStyle(fontSize: 11.5)),
                  ),
                  OutlinedButton(
                    onPressed: () =>
                        _applyBatchAction(PjImportCashAction.none),
                    child: const Text('Não gerar financeiro (todas)',
                        style: TextStyle(fontSize: 11.5)),
                  ),
                  OutlinedButton(
                    onPressed: () =>
                        _applyBatchAction(PjImportCashAction.createReceivable),
                    child: const Text('Gerar no Caixa (todas)',
                        style: TextStyle(fontSize: 11.5)),
                  ),
                  SizedBox(
                    width: 220,
                    child: DropdownButtonFormField<SimplesAnnexMode>(
                      initialValue: widget.store.pjProfile.defaultAnnexMode,
                      isDense: true,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Aplicar Anexo a todas',
                        border: OutlineInputBorder(),
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      ),
                      items: SimplesAnnexMode.values
                          .map((m) => DropdownMenuItem(
                                value: m,
                                child: Text(m.shortLabel,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12)),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) _applyBatchAnnex(v);
                      },
                    ),
                  ),
                ],
              ),
            ),
            if (createCount > 0 && activeAccs.isNotEmpty) ...[
              const SizedBox(height: 8),
              GlassCard(
                padding: const EdgeInsets.all(10),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 210,
                      child: DropdownButtonFormField<String>(
                        initialValue: _targetAccountId,
                        isDense: true,
                        decoration: const InputDecoration(
                          labelText: 'Conta p/ NFs que geram caixa',
                          border: OutlineInputBorder(),
                        ),
                        items: activeAccs
                            .map((a) => DropdownMenuItem(
                                  value: a.id,
                                  child: Text(a.name,
                                      style: const TextStyle(fontSize: 12)),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _targetAccountId = v);
                        },
                      ),
                    ),
                    SizedBox(
                      width: 240,
                      child: DropdownButtonFormField<String>(
                        initialValue: incomeCats.contains(_targetCategory)
                            ? _targetCategory
                            : (incomeCats.isNotEmpty ? incomeCats.first : null),
                        isDense: true,
                        decoration: const InputDecoration(
                          labelText: 'Categoria de Receita',
                          border: OutlineInputBorder(),
                        ),
                        items: incomeCats
                            .map((c) => DropdownMenuItem(
                                  value: c,
                                  child: Text(c,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12)),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _targetCategory = v);
                        },
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Checkbox(
                          value: _markCreatedAsReconciled,
                          onChanged: (v) => setState(
                              () => _markCreatedAsReconciled = v ?? false),
                        ),
                        const Text('Já conciliado',
                            style: TextStyle(fontSize: 12)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),
            Expanded(
              child: ListView.separated(
                itemCount: widget.drafts.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (ctx, idx) {
                  final d = widget.drafts[idx];
                  final rowCandidates =
                      _rowCandidateTxs(d, candidates, candidateMap);
                  final hasValidMatch = d.matchedTxId != null &&
                      rowCandidates.any((t) => t.id == d.matchedTxId);
                  return Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colors.surfaceGlass,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: d.selected
                            ? colors.accent.withValues(alpha: 0.45)
                            : colors.borderGlass,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Checkbox(
                              value: d.selected,
                              onChanged: (v) =>
                                  setState(() => d.selected = v ?? false),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 6,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        'NF ${d.number.isEmpty ? "(s/n)" : d.number} · ${d.clientName}',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w800,
                                          color: colors.textPrimary,
                                        ),
                                      ),
                                      if (d.isDuplicate)
                                        _chip(colors, 'DUPLICADA',
                                            colors.expense),
                                      if (d.canceled)
                                        _chip(colors, 'CANCELADA',
                                            colors.expense),
                                    ],
                                  ),
                                  Text(
                                    'Emissão: ${fmtDate(d.issueDate)} · Comp.: ${fmtMonth(d.competenceYM)} · Arquivo: ${d.sourceFileName}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: colors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              brl(d.amountCents),
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: colors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            SizedBox(
                              width: 170,
                              child: DropdownButtonFormField<SimplesAnnexMode>(
                                key: ValueKey(
                                    'annex_${d.tempId}_${d.annexMode.name}'),
                                initialValue: d.annexMode,
                                isDense: true,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Anexo',
                                  border: OutlineInputBorder(),
                                  contentPadding: EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 6),
                                ),
                                items: SimplesAnnexMode.values
                                    .map((m) => DropdownMenuItem(
                                          value: m,
                                          child: Text(m.shortLabel,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                  fontSize: 11.5)),
                                        ))
                                    .toList(),
                                onChanged: (v) {
                                  if (v != null) {
                                    setState(() => d.annexMode = v);
                                  }
                                },
                              ),
                            ),
                            SizedBox(
                              width: 185,
                              child:
                                  DropdownButtonFormField<PjImportCashAction>(
                                key: ValueKey(
                                    'action_${d.tempId}_${d.cashAction.name}'),
                                initialValue: d.cashAction,
                                isDense: true,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Financeiro no Caixa',
                                  border: OutlineInputBorder(),
                                  contentPadding: EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 6),
                                ),
                                items: PjImportCashAction.values
                                    .map((a) => DropdownMenuItem(
                                          value: a,
                                          child: Text(a.label,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                  fontSize: 11.5)),
                                        ))
                                    .toList(),
                                onChanged: (v) {
                                  if (v != null) {
                                    setState(() {
                                      d.cashAction = v;
                                      if (v ==
                                              PjImportCashAction
                                                  .linkExisting &&
                                          d.matchedTxId == null &&
                                          candidates.isNotEmpty) {
                                        d.matchedTxId = candidates.first.id;
                                      }
                                    });
                                  }
                                },
                              ),
                            ),
                            if (d.cashAction ==
                                PjImportCashAction.linkExisting)
                              ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 420),
                                child: DropdownButtonFormField<String?>(
                                  key: ValueKey(
                                      'match_${d.tempId}_${d.matchedTxId ?? "none"}'),
                                  initialValue:
                                      hasValidMatch ? d.matchedTxId : null,
                                  isDense: true,
                                  isExpanded: true,
                                  decoration: InputDecoration(
                                    labelText: d.matchReason != null
                                        ? 'Sugerido automaticamente'
                                        : 'Escolher lançamento no caixa',
                                    helperText: (hasValidMatch &&
                                            candidateMap[d.matchedTxId!]!
                                                .memo
                                                .trim()
                                                .isNotEmpty)
                                        ? 'Obs: ${candidateMap[d.matchedTxId!]!.memo.trim()}'
                                        : null,
                                    helperMaxLines: 1,
                                    border: const OutlineInputBorder(),
                                    contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 6),
                                  ),
                                  items: [
                                    const DropdownMenuItem<String?>(
                                      value: null,
                                      child: Text(
                                          'Selecione o recebimento no caixa...',
                                          style: TextStyle(fontSize: 11.5)),
                                    ),
                                    ...rowCandidates.map(
                                          (t) {
                                            final accName =
                                                accNameById[t.acc] ?? t.acc;
                                            final obsPart =
                                                t.memo.trim().isNotEmpty
                                                    ? ' · Obs: ${t.memo.trim()}'
                                                    : '';
                                            return DropdownMenuItem<String?>(
                                              value: t.id,
                                              child: Text(
                                                '${fmtDate(t.date)} · $accName · ${t.payee}$obsPart · ${brl(t.amt)}',
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                    fontSize: 11.5),
                                              ),
                                            );
                                          },
                                        ),
                                  ],
                                  onChanged: (v) {
                                    setState(() {
                                      d.matchedTxId = v;
                                      d.matchReason = null;
                                    });
                                  },
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          icon: const Icon(Icons.check_rounded, size: 18),
          label: Text('Importar ${selected.length} NF(s)'),
          onPressed: selected.isEmpty
              ? null
              : () {
                  final res = widget.store.importPjInvoicesBatch(
                    drafts: widget.drafts,
                    targetAccountId: _targetAccountId,
                    targetCategory: _targetCategory,
                    markCreatedTxAsReconciled: _markCreatedAsReconciled,
                  );
                  Navigator.of(context).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        '✓ ${res.importedCount} NF(s) importada(s): ${res.linkedCount} vinculada(s) ao caixa, ${res.createdTxCount} lançamento(s) gerado(s).',
                      ),
                    ),
                  );
                },
        ),
      ],
    );
  }

  Widget _chip(OpenMoneyColors colors, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
