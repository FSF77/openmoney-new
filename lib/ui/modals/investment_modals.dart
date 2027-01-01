import 'dart:async';
import 'package:flutter/material.dart';
import '../../models/openmoney_models.dart';
import '../../services/b3_import_service.dart';
import '../../services/cvm_fund_catalog_service.dart';
import '../../services/investment_engine.dart';
import '../../services/investment_quote_service.dart';
import '../../services/native_file_picker.dart';
import '../../services/platform_io.dart';
import '../../store/money_store.dart';
import '../theme/liquid_glass.dart';
import '../widgets/category_select_form_field.dart';
import '../widgets/date_input_formatter.dart';

/// Modal de cadastro/edição de Ativo de Investimento.
Future<InvestAsset?> showInvestmentAssetModal(
  BuildContext context,
  MoneyStore store, {
  InvestAsset? existing,
  String? defaultAccountId,
}) async {
  return showDialog<InvestAsset>(
    context: context,
    builder: (ctx) => _InvestAssetDialog(
      store: store,
      existing: existing,
      defaultAccountId: defaultAccountId,
    ),
  );
}

class _InvestAssetDialog extends StatefulWidget {
  final MoneyStore store;
  final InvestAsset? existing;
  final String? defaultAccountId;

  const _InvestAssetDialog({
    required this.store,
    this.existing,
    this.defaultAccountId,
  });

  @override
  State<_InvestAssetDialog> createState() => _InvestAssetDialogState();
}

class _InvestAssetDialogState extends State<_InvestAssetDialog> {
  late InvestAssetClass _assetClass;
  late String _accountId;
  late String _currency;
  late InvestFixedIncomeIndexer _indexer;
  late bool _taxExempt;
  late bool _manualPrice;
  late bool _inactive;
  late bool _isForeignCustody;
  late String _liquidity;

  final _tickerCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _subTypeCtrl = TextEditingController();
  final _rateCtrl = TextEditingController();
  final _maturityCtrl = TextEditingController();
  final _cnpjCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _memoCtrl = TextEditingController();

  late String _pensionType;
  late String _pensionTaxRegime;
  late bool _isCorporatePension;
  late String _fundClassification;
  late String _fundTaxRegime;
  String? _quotaDate;
  String? _pickedPriceSource;
  bool _lookingUpCnpj = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final investAccounts = widget.store.db.accounts
        .where((a) => a.isActive && a.type == 'Investimento')
        .toList();
    final fallbackAcc = investAccounts.isNotEmpty
        ? investAccounts.first.id
        : (widget.store.db.accounts.isNotEmpty
            ? widget.store.db.accounts.first.id
            : 'a1');

    _assetClass = e?.assetClass ?? InvestAssetClass.stock;
    _accountId = e?.accountId ?? widget.defaultAccountId ?? fallbackAcc;
    _currency = e?.currency ?? 'BRL';
    _indexer = e?.indexer ?? InvestFixedIncomeIndexer.cdi;
    _taxExempt = e?.taxExempt ?? false;
    _manualPrice = e?.manualPrice ?? false;
    _inactive = e?.inactive ?? false;
    _isForeignCustody = e?.isForeignCustody ?? false;
    _liquidity = e?.liquidity ?? 'daily';
    _pensionType = e?.pensionType ?? 'VGBL';
    _pensionTaxRegime = e?.pensionTaxRegime ?? 'regressivo';
    _isCorporatePension = e?.isCorporatePension ?? false;
    _fundClassification = e?.fundClassification ?? 'Multimercado';
    _fundTaxRegime = e?.fundTaxRegime ?? 'longoPrazo';
    _quotaDate = e?.quotaDate;

    if (e != null) {
      _tickerCtrl.text = e.ticker;
      _nameCtrl.text = e.name;
      _subTypeCtrl.text = e.subType ?? '';
      if (e.ratePct != null) _rateCtrl.text = e.ratePct.toString().replaceAll('.', ',');
      if (e.maturityDate != null) _maturityCtrl.text = fmtDate(e.maturityDate!);
      _cnpjCtrl.text = e.cnpj ?? '';
      if (e.isFund && e.quotaValue != null && e.quotaValue! > 0) {
        _priceCtrl.text = e.quotaValue!
            .toStringAsFixed(6)
            .replaceAll(RegExp(r'0+$'), '')
            .replaceAll(RegExp(r'\.$'), '')
            .replaceAll('.', ',');
      } else if (e.currentPriceCents != null) {
        _priceCtrl.text = formatInputCents(e.currentPriceCents!);
      }
      _memoCtrl.text = e.memo ?? '';
    } else {
      _rateCtrl.text = '100';
    }
  }

  @override
  void dispose() {
    _tickerCtrl.dispose();
    _nameCtrl.dispose();
    _subTypeCtrl.dispose();
    _rateCtrl.dispose();
    _maturityCtrl.dispose();
    _cnpjCtrl.dispose();
    _priceCtrl.dispose();
    _memoCtrl.dispose();
    super.dispose();
  }

  void _save() {
    final ticker = _tickerCtrl.text.trim().toUpperCase();
    final name = _nameCtrl.text.trim();
    if (ticker.isEmpty && name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Informe o código/ticker ou nome do ativo.')),
      );
      return;
    }

    final parsedRate =
        double.tryParse(_rateCtrl.text.trim().replaceAll(',', '.'));
    final parsedQuota = _assetClass.isFund
        ? double.tryParse(
            _priceCtrl.text.trim().replaceAll('.', '').replaceAll(',', '.'),
          )
        : null;
    final parsedPrice = _assetClass.isFund
        ? (parsedQuota != null && parsedQuota > 0
            ? (parsedQuota * 100.0).round()
            : null)
        : parseCents(_priceCtrl.text);

    String? maturityIso;
    final matRaw = _maturityCtrl.text.trim();
    if (matRaw.isNotEmpty) {
      final parts = matRaw.split('/');
      if (parts.length == 3) {
        maturityIso = '${parts[2]}-${parts[1]}-${parts[0]}';
      } else if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(matRaw)) {
        maturityIso = matRaw;
      }
    }

    final asset = InvestAsset(
      id: widget.existing?.id,
      ticker: ticker.isNotEmpty ? ticker : name.toUpperCase(),
      name: name.isNotEmpty ? name : ticker,
      assetClass: _assetClass,
      subType: _subTypeCtrl.text.trim().isNotEmpty
          ? _subTypeCtrl.text.trim()
          : null,
      accountId: _accountId,
      currency: _currency,
      indexer: _assetClass.isFixedIncome ? _indexer : null,
      ratePct: _assetClass.isFixedIncome ? parsedRate : null,
      maturityDate: _assetClass.isFixedIncome ? maturityIso : null,
      liquidity: _assetClass.isFixedIncome ? _liquidity : null,
      taxExempt: _assetClass.isFixedIncome ? _taxExempt : false,
      pensionType: _assetClass.isPension ? _pensionType : null,
      pensionTaxRegime: _assetClass.isPension ? _pensionTaxRegime : null,
      cnpj: _cnpjCtrl.text.trim().isNotEmpty
          ? CvmFundCatalogService.normalizeCnpj(_cnpjCtrl.text)
          : null,
      isCorporatePension: _assetClass.isPension ? _isCorporatePension : false,
      fundClassification: _assetClass.isFund ? _fundClassification : null,
      fundTaxRegime: _assetClass.isFund ? _fundTaxRegime : null,
      quotaValue: _assetClass.isFund
          ? (parsedQuota ?? widget.existing?.quotaValue)
          : null,
      quotaDate: _assetClass.isFund
          ? (_quotaDate ?? widget.existing?.quotaDate)
          : null,
      currentPriceCents: parsedPrice ?? widget.existing?.currentPriceCents,
      priceUpdatedAt: parsedPrice != null
          ? DateTime.now().toIso8601String()
          : widget.existing?.priceUpdatedAt,
      manualPrice: _manualPrice ||
          _assetClass.isPension ||
          (parsedPrice != null && _assetClass == InvestAssetClass.fixedIncome),
      priceSource: (_manualPrice || _assetClass.isPension)
          ? 'Manual'
          : (_pickedPriceSource ??
              (_assetClass.isFund && _quotaDate != null
                  ? 'CVM'
                  : widget.existing?.priceSource)),
      memo: _memoCtrl.text.trim().isNotEmpty ? _memoCtrl.text.trim() : null,
      inactive: _inactive,
      isForeignCustody: _isForeignCustody,
    );

    widget.store.addOrUpdateInvestAsset(asset);
    Navigator.of(context).pop(asset);
  }

  Future<void> _openCvmFundPicker({bool forPension = false}) async {
    final catalogFuture = CvmFundCatalogService.instance.getCatalog();
    final searchCtrl = TextEditingController();
    final selected = await showDialog<CvmFundEntry>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(
            forPension
                ? 'Buscar Fundo de Previdência na CVM'
                : 'Selecionar Fundo na Lista CVM',
          ),
          content: SizedBox(
            width: 520,
            height: 440,
            child: FutureBuilder<List<CvmFundEntry>>(
              future: catalogFuture,
              builder: (ctx, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 12),
                        Text('Carregando catálogo oficial CVM...'),
                      ],
                    ),
                  );
                }
                final catalog = snap.data ?? const <CvmFundEntry>[];
                if (catalog.isEmpty) {
                  return const Center(
                    child: Text(
                      'Catálogo CVM ainda não disponível.\nVocê pode preencher os dados manualmente.',
                      textAlign: TextAlign.center,
                    ),
                  );
                }
                final matches = CvmFundCatalogService.instance.search(
                  catalog,
                  searchCtrl.text,
                  limit: 50,
                  preferPension: forPension,
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: searchCtrl,
                      autofocus: true,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        labelText: 'Buscar por nome ou CNPJ',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (_) => setDlgState(() {}),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      forPension
                          ? 'Preenche Nome e CNPJ do fundo aberto · o Saldo Bruto continua manual'
                          : '${catalog.length} fundos FIF ativos na CVM · ${CvmFundCatalogService.instance.cachedUpdatedAt ?? ""}',
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(ctx).textTheme.bodySmall?.color,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: matches.isEmpty
                          ? const Center(
                              child: Text('Nenhum fundo encontrado.'),
                            )
                          : ListView.separated(
                              itemCount: matches.length,
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 1),
                              itemBuilder: (ctx, i) {
                                final f = matches[i];
                                final qStr = f.quotaValue > 0
                                    ? 'Cota ${f.quotaValue.toStringAsFixed(6).replaceAll('.', ',')}'
                                    : 'Sem cota recente';
                                return ListTile(
                                  dense: true,
                                  title: Text(
                                    f.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${f.formattedCnpj} · ${f.classification} · $qStr',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  onTap: () => Navigator.of(ctx).pop(f),
                                );
                              },
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancelar'),
            ),
          ],
        ),
      ),
    );
    searchCtrl.dispose();
    if (selected != null && mounted) {
      setState(() {
        _cnpjCtrl.text = selected.formattedCnpj;
        _nameCtrl.text = selected.name;
        if (_tickerCtrl.text.trim().isEmpty) {
          _tickerCtrl.text = selected.shortAlias;
        }
        if (forPension) {
          final upper = selected.name.toUpperCase();
          if (upper.contains('PGBL')) {
            _pensionType = 'PGBL';
          } else if (upper.contains('VGBL')) {
            _pensionType = 'VGBL';
          }
          if (_subTypeCtrl.text.trim().isEmpty) {
            _subTypeCtrl.text = selected.classification;
          }
          _manualPrice = true;
        } else {
          _fundClassification = selected.classification;
          _fundTaxRegime = selected.taxRegime;
          _quotaDate = selected.quotaDate;
          _manualPrice = false;
          _pickedPriceSource = 'CVM';
          if (selected.quotaValue > 0) {
            _priceCtrl.text = selected.quotaValue
                .toStringAsFixed(6)
                .replaceAll(RegExp(r'0+$'), '')
                .replaceAll(RegExp(r'\.$'), '')
                .replaceAll('.', ',');
          }
        }
      });
    }
  }

  Future<void> _openTesouroPicker() async {
    final catalogFuture = InvestmentQuoteService.fetchTesouroCatalog();
    final searchCtrl = TextEditingController();
    final selected = await showDialog<TesouroCatalogEntry>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Selecionar Título do Tesouro Direto'),
          content: SizedBox(
            width: 520,
            height: 440,
            child: FutureBuilder<List<TesouroCatalogEntry>>(
              future: catalogFuture,
              builder: (ctx, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 12),
                        Text('Carregando títulos vigentes do Tesouro Direto...'),
                      ],
                    ),
                  );
                }
                final catalog = snap.data ?? const <TesouroCatalogEntry>[];
                if (catalog.isEmpty) {
                  return const Center(
                    child: Text(
                      'Não foi possível carregar os títulos do Tesouro Transparente agora.\nVocê pode preencher o título manualmente.',
                      textAlign: TextAlign.center,
                    ),
                  );
                }
                final q = searchCtrl.text.trim().toLowerCase();
                final matches = q.isEmpty
                    ? catalog
                    : catalog
                        .where((b) =>
                            b.title.toLowerCase().contains(q) ||
                            b.tipo.toLowerCase().contains(q) ||
                            b.maturityDateBr.contains(q))
                        .toList();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: searchCtrl,
                      autofocus: true,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        labelText: 'Filtrar (ex: IPCA, Selic, 2029, Renda+)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (_) => setDlgState(() {}),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${catalog.length} títulos vigentes · Data-base ${catalog.first.dataBaseIso}',
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(ctx).textTheme.bodySmall?.color,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: matches.isEmpty
                          ? const Center(
                              child: Text('Nenhum título encontrado.'),
                            )
                          : ListView.separated(
                              itemCount: matches.length,
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 1),
                              itemBuilder: (ctx, i) {
                                final b = matches[i];
                                final rateStr = b.rateCompra != null
                                    ? ' · Taxa ${b.rateCompra!.toStringAsFixed(2).replaceAll('.', ',')}%'
                                    : '';
                                final puStr =
                                    'PU R\$ ${formatInputCents((b.puVenda * 100).round())}';
                                return ListTile(
                                  dense: true,
                                  title: Text(
                                    b.title,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: Text(
                                    'Venc. ${b.maturityDateBr} · ${b.indexer.label}$rateStr · $puStr',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  onTap: () => Navigator.of(ctx).pop(b),
                                );
                              },
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancelar'),
            ),
          ],
        ),
      ),
    );
    searchCtrl.dispose();
    if (selected != null && mounted) {
      setState(() {
        _nameCtrl.text = selected.title;
        _tickerCtrl.text = selected.tickerAlias;
        _subTypeCtrl.text = 'Tesouro Direto';
        _indexer = selected.indexer;
        _maturityCtrl.text = selected.maturityDateBr;
        _taxExempt = false;
        _currency = 'BRL';
        _manualPrice = false;
        _pickedPriceSource = 'Tesouro Direto';
        if (selected.rateCompra != null && selected.rateCompra! > 0) {
          _rateCtrl.text = selected.rateCompra!
              .toStringAsFixed(2)
              .replaceAll('.', ',');
        }
        _priceCtrl.text = formatInputCents((selected.puVenda * 100).round());
        if (_cnpjCtrl.text.trim().isEmpty) {
          _cnpjCtrl.text = '00.394.460/0058-87';
        }
      });
    }
  }

  Future<void> _lookupAndFillCnpj({bool silent = true}) async {
    final ticker = _tickerCtrl.text.trim();
    if (ticker.length < 4 && _assetClass != InvestAssetClass.tesouro) return;
    setState(() => _lookingUpCnpj = true);
    try {
      final found = await InvestmentQuoteService.lookupAssetCnpj(
        ticker: ticker,
        assetClass: _assetClass,
      );
      if (!mounted) return;
      if (found != null && found.isNotEmpty) {
        setState(() => _cnpjCtrl.text = found);
      } else if (!silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('CNPJ não encontrado automaticamente para este ticker.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _lookingUpCnpj = false);
    }
  }

  String _cnpjLabelForClass(InvestAssetClass cls) {
    switch (cls) {
      case InvestAssetClass.fii:
        return 'CNPJ do Fundo (FII — IRPF)';
      case InvestAssetClass.stock:
        return 'CNPJ da Empresa (IRPF)';
      case InvestAssetClass.etf:
        return 'CNPJ do ETF (IRPF)';
      case InvestAssetClass.bdr:
        return 'CNPJ da Depositária / BDR (IRPF)';
      case InvestAssetClass.fixedIncome:
        return 'CNPJ do Banco / Emissor (IRPF)';
      case InvestAssetClass.tesouro:
        return 'CNPJ do Tesouro / Corretora (IRPF)';
      case InvestAssetClass.pension:
        return 'CNPJ do Fundo / Seguradora (opcional)';
      case InvestAssetClass.fund:
        return 'CNPJ do Fundo (CVM / IRPF)';
      case InvestAssetClass.crypto:
      case InvestAssetClass.other:
        return 'CNPJ (opcional — IRPF)';
    }
  }

  bool get _supportsAutoCnpjLookup =>
      _assetClass == InvestAssetClass.fii ||
      _assetClass == InvestAssetClass.stock ||
      _assetClass == InvestAssetClass.etf ||
      _assetClass == InvestAssetClass.bdr ||
      _assetClass == InvestAssetClass.tesouro;

  Future<void> _openMarketAssetPicker() async {
    final searchCtrl = TextEditingController();
    Timer? debounce;
    int reqSeq = 0;
    bool loading = false;
    List<MarketAssetSearchResult> results = _assetClass == InvestAssetClass.crypto
        ? await InvestmentQuoteService.searchMarketAssets(
            '',
            assetClass: InvestAssetClass.crypto,
            limit: 30,
          )
        : const [];
    if (!mounted) {
      searchCtrl.dispose();
      return;
    }

    List<String> suggestionsForClass() {
      switch (_assetClass) {
        case InvestAssetClass.fii:
          return const ['HGLG11', 'MXRF11', 'XPML11', 'KNRI11'];
        case InvestAssetClass.etf:
          return const ['IVVB11', 'BOVA11', 'VOO', 'QQQ'];
        case InvestAssetClass.bdr:
          return const ['AAPL34', 'MSFT34', 'NVDC34', 'GOGL34'];
        case InvestAssetClass.crypto:
          return const ['Bitcoin', 'Ethereum', 'Solana', 'USDC'];
        default:
          return const ['Petrobras', 'Itaú', 'WEG', 'Apple'];
      }
    }

    final selected = await showDialog<MarketAssetSearchResult>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          Future<void> runSearch(String query) async {
            final mySeq = ++reqSeq;
            setDlgState(() => loading = true);
            final list = await InvestmentQuoteService.searchMarketAssets(
              query,
              assetClass: _assetClass,
              limit: 25,
            );
            if (mySeq != reqSeq || !ctx.mounted) return;
            setDlgState(() {
              results = list;
              loading = false;
            });
          }

          void onQueryChanged(String val) {
            debounce?.cancel();
            if (_assetClass != InvestAssetClass.crypto &&
                val.trim().length < 2) {
              reqSeq++;
              setDlgState(() {
                results = const [];
                loading = false;
              });
              return;
            }
            debounce = Timer(
              const Duration(milliseconds: 350),
              () => runSearch(val),
            );
          }

          return AlertDialog(
            title: Text('Buscar ${_assetClass.label}'),
            content: SizedBox(
              width: 520,
              height: 440,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: searchCtrl,
                    autofocus: true,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      labelText: _assetClass == InvestAssetClass.crypto
                          ? 'Buscar por nome ou sigla (ex: BTC, Solana)'
                          : 'Buscar por nome ou ticker (mín. 2 letras)',
                      border: const OutlineInputBorder(),
                      isDense: true,
                      suffixIcon: loading
                          ? const Padding(
                              padding: EdgeInsets.all(10),
                              child: SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                            )
                          : null,
                    ),
                    onChanged: onQueryChanged,
                  ),
                  const SizedBox(height: 8),
                  if (searchCtrl.text.trim().isEmpty) ...[
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: suggestionsForClass()
                          .map(
                            (s) => ActionChip(
                              label: Text(s, style: const TextStyle(fontSize: 11.5)),
                              visualDensity: VisualDensity.compact,
                              onPressed: () {
                                searchCtrl.text = s;
                                runSearch(s);
                              },
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Expanded(
                    child: results.isEmpty
                        ? Center(
                            child: Text(
                              loading
                                  ? 'Consultando ativos...'
                                  : (searchCtrl.text.trim().length < 2 &&
                                          _assetClass != InvestAssetClass.crypto
                                      ? 'Digite pelo menos 2 caracteres ou toque em uma sugestão acima.'
                                      : 'Nenhum ativo encontrado para essa busca.'),
                              textAlign: TextAlign.center,
                            ),
                          )
                        : ListView.separated(
                            itemCount: results.length,
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1),
                            itemBuilder: (ctx, i) {
                              final item = results[i];
                              return ListTile(
                                dense: true,
                                title: Row(
                                  children: [
                                    Text(
                                      item.ticker,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 1,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(4),
                                        color: Theme.of(ctx)
                                            .colorScheme
                                            .primaryContainer,
                                      ),
                                      child: Text(
                                        '${item.exchange} · ${item.currency}',
                                        style: const TextStyle(fontSize: 10),
                                      ),
                                    ),
                                  ],
                                ),
                                subtitle: Text(
                                  item.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                onTap: () => Navigator.of(ctx).pop(item),
                              );
                            },
                          ),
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
          );
        },
      ),
    );
    debounce?.cancel();
    searchCtrl.dispose();
    if (selected != null && mounted) {
      setState(() {
        _tickerCtrl.text = selected.ticker;
        _nameCtrl.text = selected.name;
        if (selected.currency == 'USD' || selected.currency == 'EUR') {
          _currency = selected.currency;
        } else {
          _currency = 'BRL';
        }
        _manualPrice = false;
        _pickedPriceSource = null;
      });
      _lookupAndFillCnpj(silent: true);
    }
  }

  Future<void> _openFixedIncomeTemplatePicker() async {
    const templates = [
      (
        label: 'CDB % CDI',
        subType: 'CDB',
        indexer: InvestFixedIncomeIndexer.cdi,
        exempt: false,
        defaultRate: '100',
      ),
      (
        label: 'LCI % CDI (Isento)',
        subType: 'LCI',
        indexer: InvestFixedIncomeIndexer.cdi,
        exempt: true,
        defaultRate: '90',
      ),
      (
        label: 'LCA % CDI (Isento)',
        subType: 'LCA',
        indexer: InvestFixedIncomeIndexer.cdi,
        exempt: true,
        defaultRate: '90',
      ),
      (
        label: 'CDB IPCA+',
        subType: 'CDB',
        indexer: InvestFixedIncomeIndexer.ipca,
        exempt: false,
        defaultRate: '6,5',
      ),
      (
        label: 'CDB Prefixado',
        subType: 'CDB',
        indexer: InvestFixedIncomeIndexer.prefixado,
        exempt: false,
        defaultRate: '12,5',
      ),
      (
        label: 'Debênture Incentivada',
        subType: 'Debênture',
        indexer: InvestFixedIncomeIndexer.ipca,
        exempt: true,
        defaultRate: '7,0',
      ),
    ];
    const issuers = [
      'Nubank',
      'Banco Inter',
      'Itaú Unibanco',
      'Bradesco',
      'Santander',
      'Banco do Brasil',
      'Caixa Econômica',
      'BTG Pactual',
      'XP Investimentos',
      'C6 Bank',
      'Banco Sofisa Direto',
      'Banco Daycoval',
      'Banco Pine',
      'Banco Master',
      'Banco BMG',
      'Banco Bari',
      'Banco Mercantil',
      'PagBank',
      'Mercado Pago',
      'PicPay',
      'Sicredi',
      'Sicoob',
      'Banco Pan',
      'Neon',
    ];

    int selectedTpl = 0;
    final searchCtrl = TextEditingController();
    final res = await showDialog<({int tplIndex, String? issuer})>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final q = searchCtrl.text.trim().toLowerCase();
          final filteredIssuers = q.isEmpty
              ? issuers
              : issuers.where((i) => i.toLowerCase().contains(q)).toList();
          return AlertDialog(
            title: const Text('Modelos de Renda Fixa e Emissores'),
            content: SizedBox(
              width: 500,
              height: 430,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '1. Escolha o modelo do título:',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: List.generate(templates.length, (i) {
                      return ChoiceChip(
                        label: Text(
                          templates[i].label,
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        selected: selectedTpl == i,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) => setDlgState(() => selectedTpl = i),
                      );
                    }),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    '2. Escolha o banco emissor (opcional):',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: searchCtrl,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      labelText: 'Filtrar banco / emissor',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (_) => setDlgState(() {}),
                  ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: ListView.separated(
                      itemCount: filteredIssuers.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (ctx, i) {
                        final issuer = filteredIssuers[i];
                        return ListTile(
                          dense: true,
                          title: Text(issuer),
                          trailing: Text(
                            templates[selectedTpl].subType,
                            style: const TextStyle(fontSize: 11),
                          ),
                          onTap: () => Navigator.of(ctx).pop(
                            (tplIndex: selectedTpl, issuer: issuer),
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
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(
                  (tplIndex: selectedTpl, issuer: null),
                ),
                child: const Text('Aplicar só o modelo'),
              ),
            ],
          );
        },
      ),
    );
    searchCtrl.dispose();
    if (res != null && mounted) {
      final tpl = templates[res.tplIndex];
      setState(() {
        _subTypeCtrl.text = tpl.subType;
        _indexer = tpl.indexer;
        _taxExempt = tpl.exempt;
        _currency = 'BRL';
        if (_rateCtrl.text.trim().isEmpty || _rateCtrl.text.trim() == '100') {
          _rateCtrl.text = tpl.defaultRate;
        }
        if (res.issuer != null) {
          _nameCtrl.text = '${tpl.subType} ${res.issuer}';
          if (_tickerCtrl.text.trim().isEmpty) {
            final shortIssuer = res.issuer!
                .toUpperCase()
                .replaceAll(RegExp(r'[^A-Z0-9]+'), ' ')
                .trim()
                .split(' ')
                .take(2)
                .join('-');
            _tickerCtrl.text = '${tpl.subType.toUpperCase()}-$shortIssuer';
          }
        }
      });
    }
  }

  Widget? _buildClassCatalogButton() {
    if (_assetClass.isFund) {
      return OutlinedButton.icon(
        onPressed: () => _openCvmFundPicker(forPension: false),
        icon: const Icon(Icons.search, size: 18),
        label: const Text('Buscar Fundo na Lista CVM (Nome ou CNPJ)'),
      );
    }
    if (_assetClass.isPension) {
      return OutlinedButton.icon(
        onPressed: () => _openCvmFundPicker(forPension: true),
        icon: const Icon(Icons.search, size: 18),
        label: const Text('Buscar Fundo de Previdência na CVM (Opcional)'),
      );
    }
    if (_assetClass == InvestAssetClass.tesouro) {
      return OutlinedButton.icon(
        onPressed: _openTesouroPicker,
        icon: const Icon(Icons.account_balance, size: 18),
        label: const Text('Selecionar Título do Tesouro Direto'),
      );
    }
    if (_assetClass == InvestAssetClass.fixedIncome) {
      return OutlinedButton.icon(
        onPressed: _openFixedIncomeTemplatePicker,
        icon: const Icon(Icons.bolt, size: 18),
        label: const Text('Modelos Rápidos e Bancos Emissores'),
      );
    }
    if (_assetClass.isVariableIncome) {
      return OutlinedButton.icon(
        onPressed: _openMarketAssetPicker,
        icon: const Icon(Icons.search, size: 18),
        label: Text('Buscar ${_assetClass.label} por Nome ou Ticker'),
      );
    }
    return null;
  }

  Future<void> _confirmDeleteAsset() async {
    final existing = widget.existing;
    if (existing == null) return;
    bool deleteTxs = true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: Text('Excluir ${existing.displayCode}?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Isso removerá o ativo e todo o histórico de operações dele na carteira.',
              ),
              const SizedBox(height: 10),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text(
                  'Excluir também os lançamentos vinculados no caixa da conta',
                  style: TextStyle(fontSize: 12.5),
                ),
                value: deleteTxs,
                onChanged: (v) => setSt(() => deleteTxs = v ?? true),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Excluir Ativo'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true && mounted) {
      widget.store.deleteInvestAsset(existing.id, deleteLinkedTxs: deleteTxs);
      Navigator.of(context).pop();
    }
  }

  Future<void> _openMergeAssetsDialog() async {
    final existing = widget.existing;
    if (existing == null) return;

    final targetTesouroKey = existing.assetClass == InvestAssetClass.tesouro
        ? InvestmentQuoteService.tesouroBondKeyForAsset(existing)
        : null;

    final candidates = widget.store.db.investAssets
        .where((a) =>
            a.id != existing.id &&
            !a.inactive &&
            a.assetClass == existing.assetClass)
        .toList();
    if (candidates.isEmpty) return;

    bool isSameTesouro(InvestAsset a) =>
        targetTesouroKey != null &&
        InvestmentQuoteService.tesouroBondKeyForAsset(a) == targetTesouroKey;

    candidates.sort((a, b) {
      final sa = isSameTesouro(a) ? 1 : 0;
      final sb = isSameTesouro(b) ? 1 : 0;
      if (sa != sb) return sb.compareTo(sa);
      return a.displayCode.compareTo(b.displayCode);
    });

    final selectedIds = <String>{
      for (final c in candidates)
        if (isSameTesouro(c)) c.id,
    };
    bool preserveSourceRate = true;
    bool preserveTargetRate = existing.name.contains('/');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Consolidar Ativos neste Cadastro'),
          content: SizedBox(
            width: 520,
            height: 430,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'As compras, posições iniciais e proventos dos ativos marcados serão movidos para "${existing.name}" sem alterar o caixa das contas.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(ctx).textTheme.bodySmall?.color,
                  ),
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text(
                    'Guardar taxa/nome original na observação de cada operação',
                    style: TextStyle(fontSize: 12.5),
                  ),
                  value: preserveSourceRate,
                  onChanged: (v) =>
                      setDlgState(() => preserveSourceRate = v ?? true),
                ),
                if (existing.name.contains('/'))
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text(
                      'Também guardar a taxa atual deste ativo nas compras dele',
                      style: TextStyle(fontSize: 12.5),
                    ),
                    value: preserveTargetRate,
                    onChanged: (v) =>
                        setDlgState(() => preserveTargetRate = v ?? true),
                  ),
                const SizedBox(height: 6),
                Expanded(
                  child: ListView.separated(
                    itemCount: candidates.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (ctx, i) {
                      final c = candidates[i];
                      final checked = selectedIds.contains(c.id);
                      final same = isSameTesouro(c);
                      final opsCount = widget.store.db.investOps
                          .where((o) => o.assetId == c.id)
                          .length;
                      return CheckboxListTile(
                        dense: true,
                        value: checked,
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                c.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (same) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(4),
                                  color: Theme.of(ctx)
                                      .colorScheme
                                      .primaryContainer,
                                ),
                                child: const Text(
                                  'Mesmo título',
                                  style: TextStyle(fontSize: 10),
                                ),
                              ),
                            ],
                          ],
                        ),
                        subtitle: Text(
                          '${c.displayCode} · $opsCount operação(ões)',
                          style: const TextStyle(fontSize: 11),
                        ),
                        onChanged: (v) {
                          setDlgState(() {
                            if (v == true) {
                              selectedIds.add(c.id);
                            } else {
                              selectedIds.remove(c.id);
                            }
                          });
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: selectedIds.isEmpty
                  ? null
                  : () => Navigator.of(ctx).pop(true),
              child: Text('Consolidar ${selectedIds.length} ativo(s)'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && selectedIds.isNotEmpty && mounted) {
      final movedOps = widget.store.mergeInvestAssets(
        targetAssetId: existing.id,
        sourceAssetIds: selectedIds.toList(),
        preserveSourceRateInMemo: preserveSourceRate,
        preserveTargetRateInMemo: preserveTargetRate,
      );
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${selectedIds.length} ativo(s) consolidado(s) ($movedOps operação(ões) movida(s)) em ${existing.displayCode}.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = OpenMoneyColors(isDark);
    final accounts = widget.store.db.accounts.where((a) => a.isActive).toList();
    final investFirst = [
      ...accounts.where((a) => a.type == 'Investimento'),
      ...accounts.where((a) => a.type != 'Investimento'),
    ];

    return AlertDialog(
      backgroundColor: colors.bgSecondary,
      title: Text(
        widget.existing == null ? 'Novo Ativo' : 'Editar Ativo',
        style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w800),
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DropdownButtonFormField<InvestAssetClass>(
                initialValue: _assetClass,
                decoration: const InputDecoration(
                  labelText: 'Classe do Ativo',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: InvestAssetClass.values
                    .map((c) => DropdownMenuItem(value: c, child: Text(c.label)))
                    .toList(),
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    _assetClass = v;
                    if (v == InvestAssetClass.tesouro) {
                      _subTypeCtrl.text = 'Tesouro Direto';
                    } else if (v == InvestAssetClass.pension) {
                      _manualPrice = true;
                    } else if (v == InvestAssetClass.fund) {
                      _manualPrice = false;
                    }
                  });
                },
              ),
              if (_buildClassCatalogButton() case final catalogBtn?) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: catalogBtn,
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _tickerCtrl,
                      textCapitalization: TextCapitalization.characters,
                      decoration: InputDecoration(
                        labelText: _assetClass.isPension
                            ? 'Código / Apelido (ex: PGBL-ITAU)'
                            : (_assetClass.isFund
                                ? 'Apelido / Sigla (ex: VERDE FIC)'
                                : (_assetClass.isFixedIncome
                                    ? 'Código / Apelido'
                                    : 'Ticker (ex: PETR4, HGLG11, BTC)')),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _currency,
                      decoration: const InputDecoration(
                        labelText: 'Moeda',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: const [
                        DropdownMenuItem(value: 'BRL', child: Text('BRL')),
                        DropdownMenuItem(value: 'USD', child: Text('USD')),
                        DropdownMenuItem(value: 'EUR', child: Text('EUR')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _currency = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nome / Emissor (ex: Petrobras, CDB Banco Inter)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: investFirst.any((a) => a.id == _accountId)
                    ? _accountId
                    : (investFirst.isNotEmpty ? investFirst.first.id : null),
                decoration: const InputDecoration(
                  labelText: 'Conta / Corretora de Custódia',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: investFirst
                    .map((a) => DropdownMenuItem(
                          value: a.id,
                          child: Text('${a.name} (${a.type})'),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _accountId = v);
                },
              ),
              if (_assetClass.isFixedIncome) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _subTypeCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Tipo (CDB, LCI, LCA, Selic...)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        onChanged: (v) {
                          final u = v.toUpperCase();
                          if (u.contains('LCI') ||
                              u.contains('LCA') ||
                              u.contains('CRI') ||
                              u.contains('CRA')) {
                            setState(() => _taxExempt = true);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<InvestFixedIncomeIndexer>(
                        initialValue: _indexer,
                        decoration: const InputDecoration(
                          labelText: 'Indexador',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: InvestFixedIncomeIndexer.values
                            .map((i) =>
                                DropdownMenuItem(value: i, child: Text(i.label)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _indexer = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _rateCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: _indexer == InvestFixedIncomeIndexer.cdi
                              ? 'Percentual (% do CDI)'
                              : 'Taxa (% a.a.)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _maturityCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [DateInputFormatter()],
                        decoration: const InputDecoration(
                          labelText: 'Vencimento (DD/MM/AAAA)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('Isento de IR (LCI, LCA, CRI, CRA)'),
                  value: _taxExempt,
                  onChanged: (v) => setState(() => _taxExempt = v),
                ),
              ],
              if (_assetClass.isPension) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: _pensionType,
                        decoration: const InputDecoration(
                          labelText: 'Modalidade',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: const [
                          DropdownMenuItem(value: 'VGBL', child: Text('VGBL')),
                          DropdownMenuItem(value: 'PGBL', child: Text('PGBL')),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _pensionType = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: _pensionTaxRegime,
                        decoration: const InputDecoration(
                          labelText: 'Regime Tributário',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'regressivo',
                            child: Text(
                              'Regressivo (35% → 10%)',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'progressivo',
                            child: Text(
                              'Progressivo (15% fonte)',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _pensionTaxRegime = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _subTypeCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Perfil / Subtipo (ex: Renda Fixa, Multimercado)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _cnpjCtrl,
                        decoration: const InputDecoration(
                          labelText: 'CNPJ do fundo (opcional)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text(
                    'Previdência corporativa (contrapartida da empresa)',
                    style: TextStyle(fontSize: 13),
                  ),
                  subtitle: Text(
                    _pensionType == 'PGBL'
                        ? 'PGBL: IR incide sobre o valor total · dedutível até 12% no IRPF'
                        : 'VGBL: IR incide somente sobre os rendimentos',
                    style: TextStyle(fontSize: 11, color: colors.textSecondary),
                  ),
                  value: _isCorporatePension,
                  onChanged: (v) => setState(() => _isCorporatePension = v),
                ),
              ],
              if (_assetClass.isFund) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _cnpjCtrl,
                  decoration: const InputDecoration(
                    labelText: 'CNPJ do Fundo (para atualizar cota na CVM)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: const [
                          'Renda Fixa',
                          'Multimercado',
                          'Ações',
                          'Cambial',
                          'Outros',
                        ].contains(_fundClassification)
                            ? _fundClassification
                            : 'Multimercado',
                        decoration: const InputDecoration(
                          labelText: 'Classificação CVM',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: const [
                          DropdownMenuItem(
                              value: 'Renda Fixa',
                              child: Text('Renda Fixa',
                                  overflow: TextOverflow.ellipsis)),
                          DropdownMenuItem(
                              value: 'Multimercado',
                              child: Text('Multimercado',
                                  overflow: TextOverflow.ellipsis)),
                          DropdownMenuItem(
                              value: 'Ações',
                              child: Text('Ações',
                                  overflow: TextOverflow.ellipsis)),
                          DropdownMenuItem(
                              value: 'Cambial',
                              child: Text('Cambial',
                                  overflow: TextOverflow.ellipsis)),
                          DropdownMenuItem(
                              value: 'Outros',
                              child: Text('Outros',
                                  overflow: TextOverflow.ellipsis)),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            setState(() => _fundClassification = v);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 3,
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: _fundTaxRegime,
                        decoration: const InputDecoration(
                          labelText: 'Regime Tributário',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'longoPrazo',
                            child: Text(
                              'Longo Prazo (22,5%→15%)',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'curtoPrazo',
                            child: Text(
                              'Curto Prazo (22,5%→20%)',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'acoes',
                            child: Text(
                              'Ações (15% fixo)',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'isento',
                            child: Text(
                              'Isento',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _fundTaxRegime = v);
                        },
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _priceCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: _assetClass.isPension
                            ? 'Saldo Bruto Atual (opcional)'
                            : (_assetClass.isFund
                                ? 'Valor da Cota Atual (até 8 casas)'
                                : 'Preço Atualizado (opcional)'),
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Checkbox(
                        value: _manualPrice,
                        onChanged: (v) =>
                            setState(() => _manualPrice = v ?? false),
                      ),
                      const Text('Manual', style: TextStyle(fontSize: 12)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _memoCtrl,
                decoration: const InputDecoration(
                  labelText: 'Observação (opcional)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              if (widget.existing != null) ...[
                if (widget.store.db.investAssets.any((a) =>
                    a.id != widget.existing!.id &&
                    !a.inactive &&
                    a.assetClass == _assetClass)) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _openMergeAssetsDialog,
                      icon: const Icon(Icons.merge_type, size: 18),
                      label: const Text(
                        'Consolidar / Mesclar outros ativos neste...',
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                if (!_assetClass.isPension && !_assetClass.isFund) ...[
                  const SizedBox(height: 6),
                  TextField(
                    controller: _cnpjCtrl,
                    decoration: InputDecoration(
                      labelText: _cnpjLabelForClass(_assetClass),
                      hintText: '00.000.000/0000-00',
                      border: const OutlineInputBorder(),
                      isDense: true,
                      suffixIcon: _supportsAutoCnpjLookup
                          ? (_lookingUpCnpj
                              ? const Padding(
                                  padding: EdgeInsets.all(10),
                                  child: SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                )
                              : IconButton(
                                  tooltip: 'Buscar CNPJ automaticamente',
                                  icon: const Icon(Icons.search_rounded, size: 18),
                                  onPressed: () =>
                                      _lookupAndFillCnpj(silent: false),
                                ))
                          : null,
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('Custódia no Exterior (Lei 14.754)'),
                  subtitle: const Text(
                    'Marque para corretoras ou exchanges fora do Brasil',
                    style: TextStyle(fontSize: 11),
                  ),
                  value: _isForeignCustody,
                  onChanged: (v) => setState(() => _isForeignCustody = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('Ativo inativo (arquivado)'),
                  subtitle: const Text(
                    'Oculta da lista principal e de novos lançamentos',
                    style: TextStyle(fontSize: 11),
                  ),
                  value: _inactive,
                  onChanged: (v) => setState(() => _inactive = v),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (widget.existing != null)
          TextButton(
            onPressed: _confirmDeleteAsset,
            style: TextButton.styleFrom(foregroundColor: colors.expense),
            child: const Text('Excluir Ativo'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text('Salvar Ativo'),
        ),
      ],
    );
  }
}

/// Modal de lançamento de Operação na Carteira (Compra, Venda, Provento, Posição Inicial, etc.).
Future<bool?> showInvestmentOperationModal(
  BuildContext context,
  MoneyStore store, {
  InvestAsset? initialAsset,
  InvestOpType initialType = InvestOpType.buy,
  InvestOperation? existingOp,
  String? initialDateIso,
  int? initialGrossCents,
}) async {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => _InvestOperationDialog(
      store: store,
      initialAsset: initialAsset,
      initialType: initialType,
      existingOp: existingOp,
      initialDateIso: initialDateIso,
      initialGrossCents: initialGrossCents,
    ),
  );
}

class _InvestOperationDialog extends StatefulWidget {
  final MoneyStore store;
  final InvestAsset? initialAsset;
  final InvestOpType initialType;
  final InvestOperation? existingOp;
  final String? initialDateIso;
  final int? initialGrossCents;

  const _InvestOperationDialog({
    required this.store,
    this.initialAsset,
    required this.initialType,
    this.existingOp,
    this.initialDateIso,
    this.initialGrossCents,
  });

  @override
  State<_InvestOperationDialog> createState() => _InvestOperationDialogState();
}

class _InvestOperationDialogState extends State<_InvestOperationDialog> {
  late InvestOpType _opType;
  String? _assetId;
  late String _accountId;
  late bool _affectCash;
  late String _dividendCat;
  late String _irCat;
  bool _syncingFields = false;
  bool _taxEditedManually = false;
  bool _isDayTrade = false;

  final _dateCtrl = TextEditingController(text: fmtDate(todayISO()));
  final _qtyCtrl = TextEditingController();
  final _unitPriceCtrl = TextEditingController();
  final _feesCtrl = TextEditingController(text: '0,00');
  final _totalCtrl = TextEditingController();
  final _taxCtrl = TextEditingController(text: '0,00');
  final _irrfCtrl = TextEditingController(text: '0,00');
  final _memoCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final ex = widget.existingOp;
    _opType = ex?.type ?? widget.initialType;
    _affectCash = ex != null
        ? (ex.linkedTxId != null)
        : (widget.initialType != InvestOpType.initialPosition &&
            widget.initialType != InvestOpType.split &&
            widget.initialType != InvestOpType.inplit &&
            widget.initialType != InvestOpType.bonus);
    _dividendCat = widget.store.investDividendCategory;
    _irCat = widget.store.investIrCategory;
    widget.store.ensureCategoryPath(_irCat, type: 'Despesa');

    if (ex != null) {
      _assetId = ex.assetId;
      _accountId = ex.accountId;
      _dateCtrl.text = fmtDate(ex.date);
      final asset = widget.store.investAssetById(ex.assetId);
      _qtyCtrl.text = formatInvestQty(
        ex.quantity,
        asset?.assetClass ?? InvestAssetClass.stock,
      );
      _feesCtrl.text = formatInputCents(ex.feesCents);
      _totalCtrl.text = formatInputCents(ex.totalCents);
      _taxCtrl.text = formatInputCents(ex.taxCents);
      _irrfCtrl.text = formatInputCents(ex.irrfCents);
      _isDayTrade = ex.isDayTrade;
      _taxEditedManually = true;
      if (ex.quantity > 0 && ex.totalCents > 0) {
        final grossCents = ex.type == InvestOpType.sell
            ? (ex.totalCents + ex.feesCents)
            : (ex.totalCents - ex.feesCents);
        final unitVal = (grossCents / 100.0) / ex.quantity;
        _unitPriceCtrl.text = _formatUnitDouble(unitVal);
      } else {
        _unitPriceCtrl.text = formatInputCents(ex.unitPriceCents);
      }
      _memoCtrl.text = ex.memo;
      if (ex.linkedTxId != null && ex.type.isIncome) {
        final linkedTx = widget.store.db.txs
            .where((t) => t.id == ex.linkedTxId)
            .firstOrNull;
        if (linkedTx != null && linkedTx.cat.isNotEmpty) {
          _dividendCat = linkedTx.cat;
        }
      }
      if (ex.linkedTaxTxId != null) {
        final linkedTax = widget.store.db.txs
            .where((t) => t.id == ex.linkedTaxTxId)
            .firstOrNull;
        if (linkedTax != null && linkedTax.cat.isNotEmpty) {
          _irCat = linkedTax.cat;
        }
      }
    } else if (widget.initialAsset != null) {
      _assetId = widget.initialAsset!.id;
      _accountId = widget.initialAsset!.accountId;
    } else if (widget.store.db.investAssets.isNotEmpty) {
      _assetId = widget.store.db.investAssets.first.id;
      _accountId = widget.store.db.investAssets.first.accountId;
    } else {
      final invAcc = widget.store.db.accounts
          .where((a) => a.isActive && a.type == 'Investimento')
          .toList();
      _accountId = invAcc.isNotEmpty
          ? invAcc.first.id
          : (widget.store.db.accounts.isNotEmpty
              ? widget.store.db.accounts.first.id
              : 'a1');
    }

    _dateCtrl.addListener(_onDateOrIrInputsChanged);
    _qtyCtrl.addListener(_onQtyOrUnitChanged);
    _unitPriceCtrl.addListener(_onQtyOrUnitChanged);
    _feesCtrl.addListener(_onQtyOrUnitChanged);
    _totalCtrl.addListener(_onTotalChanged);

    if (ex == null) {
      if (widget.initialDateIso != null &&
          widget.initialDateIso!.trim().length >= 10) {
        _dateCtrl.text = fmtDate(widget.initialDateIso!.trim());
      }
      if (_opType == InvestOpType.sell) {
        _prefillAvailableQtyForSell();
        if (widget.initialGrossCents != null && widget.initialGrossCents! > 0) {
          _totalCtrl.text = formatInputCents(widget.initialGrossCents!);
          _onTotalChanged();
        }
      }
    }
  }

  void _prefillAvailableQtyForSell() {
    if (widget.existingOp != null || _opType != InvestOpType.sell) return;
    final asset = widget.store.investAssetById(_assetId);
    if (asset == null) return;
    final ops = widget.store.db.investOps
        .where((o) => o.assetId == asset.id)
        .toList();
    final pos = InvestmentEngine.computeAssetPosition(asset, ops);
    if (pos.currentQty > 1e-8) {
      _qtyCtrl.text = formatInvestQty(pos.currentQty, asset.assetClass);
    }
  }

  @override
  void dispose() {
    _dateCtrl.dispose();
    _qtyCtrl.dispose();
    _unitPriceCtrl.dispose();
    _feesCtrl.dispose();
    _totalCtrl.dispose();
    _taxCtrl.dispose();
    _memoCtrl.dispose();
    super.dispose();
  }

  String _parseDateIso() {
    var dateIso = todayISO();
    final parts = _dateCtrl.text.trim().split('/');
    if (parts.length == 3 &&
        parts[0].length == 2 &&
        parts[1].length == 2 &&
        parts[2].length == 4) {
      dateIso = '${parts[2]}-${parts[1]}-${parts[0]}';
    }
    return dateIso;
  }

  ({int irCents, double effectiveRatePct, int oldestDaysHeld}) _estimateIr() {
    final asset = widget.store.investAssetById(_assetId);
    if (asset == null ||
        _opType != InvestOpType.sell ||
        (!asset.isFixedIncome && !asset.isPension && !asset.isFund) ||
        (asset.isFixedIncome && asset.taxExempt) ||
        (asset.isFund && asset.fundTaxRegime == 'isento')) {
      return (irCents: 0, effectiveRatePct: 0.0, oldestDaysHeld: 0);
    }
    final qty = _parseDoubleBr(_qtyCtrl.text);
    final total = _effectiveTotalCents();
    final fees = parseCents(_feesCtrl.text) ?? 0;
    final priorOps = widget.store.db.investOps
        .where((o) =>
            o.assetId == asset.id && o.id != widget.existingOp?.id)
        .toList();
    return InvestmentEngine.estimateSellIr(
      asset: asset,
      priorOps: priorOps,
      sellDateIso: _parseDateIso(),
      sellQty: qty,
      grossSellCents: total + fees,
      feesCents: fees,
    );
  }

  void _recalcSuggestedIrIfNeeded() {
    if (_taxEditedManually) return;
    final est = _estimateIr();
    _taxCtrl.text = formatInputCents(est.irCents);
  }

  void _onDateOrIrInputsChanged() {
    _recalcSuggestedIrIfNeeded();
    if (mounted) setState(() {});
  }

  double _parseDoubleBr(String raw) {
    var clean = raw.trim().replaceAll(' ', '');
    if (clean.isEmpty) return 0.0;
    if (clean.contains(',')) {
      clean = clean.replaceAll('.', '').replaceAll(',', '.');
    }
    clean = clean.replaceAll(RegExp(r'[^0-9.\-]'), '');
    return double.tryParse(clean) ?? 0.0;
  }

  String _formatUnitDouble(double val) {
    if (val <= 0) return '0,00';
    final s = val.toStringAsFixed(6);
    var trimmed = s.replaceAll(RegExp(r'0+$'), '');
    if (trimmed.endsWith('.')) {
      trimmed = '${trimmed}00';
    } else {
      final dotIdx = trimmed.indexOf('.');
      if (dotIdx >= 0 && trimmed.length - dotIdx - 1 < 2) {
        trimmed = trimmed.padRight(dotIdx + 3, '0');
      }
    }
    return trimmed.replaceAll('.', ',');
  }

  void _onQtyOrUnitChanged() {
    if (_syncingFields) return;
    _syncingFields = true;
    try {
      final qty = _parseDoubleBr(_qtyCtrl.text);
      final unitDouble = _parseDoubleBr(_unitPriceCtrl.text);
      final fees = parseCents(_feesCtrl.text) ?? 0;
      int totalCents;
      if (_opType.isIncome || _opType == InvestOpType.amortization) {
        totalCents = unitDouble > 0 && qty <= 0
            ? (unitDouble * 100.0).round()
            : (qty * unitDouble * 100.0).round();
      } else if (_opType == InvestOpType.sell) {
        final gross = (qty * unitDouble * 100.0).round();
        totalCents = gross > fees ? gross - fees : 0;
      } else {
        totalCents = (qty * unitDouble * 100.0).round() + fees;
      }
      _totalCtrl.text = formatInputCents(totalCents);
      _recalcSuggestedIrIfNeeded();
      setState(() {});
    } finally {
      _syncingFields = false;
    }
  }

  void _onTotalChanged() {
    if (_syncingFields) return;
    _syncingFields = true;
    try {
      final qty = _parseDoubleBr(_qtyCtrl.text);
      final totalCents = parseCents(_totalCtrl.text) ?? 0;
      final fees = parseCents(_feesCtrl.text) ?? 0;
      if (qty > 0 && totalCents >= 0) {
        final grossCents = _opType == InvestOpType.sell
            ? (totalCents + fees)
            : (_opType.isIncome || _opType == InvestOpType.amortization
                ? totalCents
                : (totalCents > fees ? totalCents - fees : 0));
        final unitVal = (grossCents / 100.0) / qty;
        _unitPriceCtrl.text = _formatUnitDouble(unitVal);
      }
      _recalcSuggestedIrIfNeeded();
      setState(() {});
    } finally {
      _syncingFields = false;
    }
  }

  int _effectiveTotalCents() {
    final parsed = parseCents(_totalCtrl.text);
    if (parsed != null && parsed >= 0) return parsed;
    final qty = _parseDoubleBr(_qtyCtrl.text);
    final unitDouble = _parseDoubleBr(_unitPriceCtrl.text);
    final fees = parseCents(_feesCtrl.text) ?? 0;
    if (_opType == InvestOpType.sell) {
      final gross = (qty * unitDouble * 100.0).round();
      return gross > fees ? gross - fees : 0;
    }
    return (qty * unitDouble * 100.0).round() + fees;
  }

  void _save() {
    if (_assetId == null || _assetId!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cadastre ou selecione um ativo primeiro.')),
      );
      return;
    }
    final qty = _parseDoubleBr(_qtyCtrl.text);
    final fees = parseCents(_feesCtrl.text) ?? 0;
    final totalCents = _effectiveTotalCents();

    if (!_opType.isIncome &&
        _opType != InvestOpType.amortization &&
        qty <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Informe uma quantidade válida.')),
      );
      return;
    }

    final effQty = (_opType.isIncome || _opType == InvestOpType.amortization) &&
            qty <= 0
        ? 1.0
        : qty;
    final grossCents = _opType == InvestOpType.sell
        ? (totalCents + fees)
        : (_opType.isIncome || _opType == InvestOpType.amortization
            ? totalCents
            : (totalCents > fees ? totalCents - fees : 0));
    final unitCents = effQty > 0
        ? (grossCents / effQty).round()
        : (parseCents(_unitPriceCtrl.text) ?? 0);

    var dateIso = _parseDateIso();
    final taxCents = _opType == InvestOpType.sell
        ? (parseCents(_taxCtrl.text) ?? 0)
        : 0;

    final op = InvestOperation(
      id: widget.existingOp?.id,
      assetId: _assetId!,
      accountId: _accountId,
      type: _opType,
      date: dateIso,
      quantity: effQty,
      unitPriceCents: unitCents,
      feesCents: fees,
      taxCents: taxCents,
      totalCents: totalCents,
      linkedTxId: widget.existingOp?.linkedTxId,
      linkedTaxTxId: widget.existingOp?.linkedTaxTxId,
      memo: _memoCtrl.text.trim(),
      createdAt: widget.existingOp?.createdAt,
      isDayTrade: _isDayTrade,
      irrfCents: _opType == InvestOpType.sell
          ? (parseCents(_irrfCtrl.text) ?? 0)
          : 0,
    );

    if (_opType.isIncome && _dividendCat.isNotEmpty) {
      widget.store.setInvestDividendCategory(_dividendCat);
    }
    if (_opType == InvestOpType.sell && taxCents > 0 && _irCat.isNotEmpty) {
      widget.store.setInvestIrCategory(_irCat);
    }

    if (widget.existingOp != null) {
      widget.store.updateInvestOperation(
        op,
        affectAccountCash: _affectCash,
        dividendCategory: _dividendCat,
        irCategory: _irCat,
      );
    } else {
      widget.store.addInvestOperation(
        op,
        affectAccountCash: _affectCash,
        dividendCategory: _dividendCat,
        irCategory: _irCat,
      );
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = OpenMoneyColors(isDark);
    final assets = widget.store.db.investAssets;
    final selectedAsset = widget.store.investAssetById(_assetId);
    final cur = selectedAsset?.currency ?? widget.store.baseCurrency;

    final qty = _parseDoubleBr(_qtyCtrl.text);
    final total = _effectiveTotalCents();

    // Preview de impacto no PM / Lucro Realizado
    AssetPositionSummary? currentPos;
    if (selectedAsset != null) {
      final ops = widget.store.db.investOps
          .where((o) =>
              o.assetId == selectedAsset.id && o.id != widget.existingOp?.id)
          .toList();
      currentPos = InvestmentEngine.computeAssetPosition(selectedAsset, ops);
    }

    String? previewText;
    if (currentPos != null && qty > 0 && total > 0) {
      if (_opType == InvestOpType.buy ||
          _opType == InvestOpType.initialPosition) {
        final newQty = currentPos.currentQty + qty;
        final newCost = currentPos.currentCostBasisCents + total;
        final newPm = newQty > 0 ? (newCost / newQty).round() : 0;
        previewText =
            'Novo Preço Médio estimado: ${formatCurrency(newPm, cur)}';
      } else if (_opType == InvestOpType.sell &&
          currentPos.avgBuyPriceCents > 0) {
        final soldQty =
            qty < currentPos.currentQty ? qty : currentPos.currentQty;
        final costSold = currentPos.currentQty > 1e-8
            ? (currentPos.currentCostBasisCents *
                    (soldQty / currentPos.currentQty))
                .round()
            : 0;
        final pnl = total - costSold;
        previewText =
            'Lucro/Prejuízo Realizado estimado: ${formatCurrency(pnl, cur)} (PM mantido em ${formatCurrency(currentPos.avgBuyPriceCents, cur)})';
      }
    }

    return AlertDialog(
      backgroundColor: colors.bgSecondary,
      title: Text(
        widget.existingOp != null
            ? 'Editar Operação na Carteira'
            : 'Nova Operação na Carteira',
        style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w800),
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DropdownButtonFormField<InvestOpType>(
                initialValue: _opType,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Tipo de Operação',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: InvestOpType.values
                    .map((t) => DropdownMenuItem(
                          value: t,
                          child: Text(
                            t.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    _opType = v;
                    if (v == InvestOpType.initialPosition ||
                        v == InvestOpType.split ||
                        v == InvestOpType.inplit ||
                        v == InvestOpType.bonus) {
                      _affectCash = false;
                    } else {
                      _affectCash = true;
                    }
                  });
                  if (v == InvestOpType.sell) {
                    _prefillAvailableQtyForSell();
                  }
                  _onQtyOrUnitChanged();
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: assets.any((a) => a.id == _assetId)
                          ? _assetId
                          : null,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Ativo',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: assets
                          .where((a) => !a.inactive || a.id == _assetId)
                          .map((a) => DropdownMenuItem(
                                value: a.id,
                                child: Text(
                                  '${a.displayCode} · ${a.assetClass.shortLabel}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v == null) return;
                        final a = widget.store.investAssetById(v);
                        setState(() {
                          _assetId = v;
                          if (a != null) _accountId = a.accountId;
                        });
                        _prefillAvailableQtyForSell();
                        _onQtyOrUnitChanged();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final created =
                          await showInvestmentAssetModal(context, widget.store);
                      if (created != null && mounted) {
                        setState(() {
                          _assetId = created.id;
                          _accountId = created.accountId;
                        });
                      }
                    },
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Ativo'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _dateCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [DateInputFormatter()],
                      decoration: const InputDecoration(
                        labelText: 'Data (DD/MM/AAAA)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _qtyCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: _opType == InvestOpType.split ||
                                _opType == InvestOpType.inplit
                            ? 'Fator (ex: 10)'
                            : (_opType == InvestOpType.comeCotas
                                ? 'Cotas abatidas (Come-cotas)'
                                : 'Quantidade'),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _unitPriceCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: _opType.isIncome ||
                                _opType == InvestOpType.amortization
                            ? 'Valor / Unitário'
                            : 'Preço Unitário',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _feesCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Taxas / Corretagem',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _totalCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: _opType == InvestOpType.sell &&
                          selectedAsset != null &&
                          ((selectedAsset.isFixedIncome &&
                                  !selectedAsset.taxExempt) ||
                              selectedAsset.isPension ||
                              (selectedAsset.isFund &&
                                  selectedAsset.fundTaxRegime != 'isento'))
                      ? 'Valor Bruto do Resgate / Venda ($cur) — editável'
                      : 'Total da Operação ($cur) — editável',
                  helperText:
                      'Altere o total para recalcular o preço unitário automaticamente',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              if (_opType == InvestOpType.sell &&
                  selectedAsset != null &&
                  selectedAsset.assetClass.isVariableIncome) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: _isDayTrade,
                        title: const Text('Day Trade',
                            style: TextStyle(fontSize: 12.5)),
                        onChanged: (v) =>
                            setState(() => _isDayTrade = v ?? false),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _irrfCtrl,
                        decoration: InputDecoration(
                          labelText: 'IRRF na nota ($cur)',
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (_opType == InvestOpType.sell &&
                  selectedAsset != null &&
                  ((selectedAsset.isFixedIncome && !selectedAsset.taxExempt) ||
                      selectedAsset.isPension ||
                      (selectedAsset.isFund &&
                          selectedAsset.fundTaxRegime != 'isento'))) ...[
                const SizedBox(height: 12),
                Builder(builder: (context) {
                  final est = _estimateIr();
                  final taxCents = parseCents(_taxCtrl.text) ?? 0;
                  final netCents = total > taxCents ? total - taxCents : 0;
                  final isProgressivo = selectedAsset.isPension &&
                      (selectedAsset.pensionTaxRegime ?? 'regressivo')
                              .toLowerCase() ==
                          'progressivo';
                  final taxDesc = selectedAsset.isPension
                      ? (isProgressivo
                          ? '${selectedAsset.pensionType ?? "VGBL"} Progressivo: 15% fonte (ajuste IRPF)'
                          : '${selectedAsset.pensionType ?? "VGBL"} Regressivo est.: ${est.effectiveRatePct.toStringAsFixed(1)}% (${est.oldestDaysHeld} dias)')
                      : (selectedAsset.isFund
                          ? 'IOF + IR Fundo est.: ${est.effectiveRatePct.toStringAsFixed(1)}% (${est.oldestDaysHeld} dias)'
                          : 'Tabela regressiva est.: ${est.effectiveRatePct.toStringAsFixed(1)}% (${est.oldestDaysHeld} dias)');
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _taxCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        onChanged: (_) {
                          _taxEditedManually = true;
                          setState(() {});
                        },
                        decoration: InputDecoration(
                          labelText: 'IR Retido na Fonte ($cur)',
                          helperText: est.oldestDaysHeld > 0
                              ? '$taxDesc · Líquido: ${formatCurrency(netCents, cur)}'
                              : 'Valor líquido estimado: ${formatCurrency(netCents, cur)}',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      if (_affectCash && taxCents > 0) ...[
                        const SizedBox(height: 10),
                        CategorySelectFormField(
                          store: widget.store,
                          categoryType: 'Despesa',
                          currentSelection: _irCat,
                          allowTransfers: false,
                          labelText: 'Categoria do lançamento de IR',
                          onChanged: (v) => setState(() => _irCat = v),
                        ),
                      ],
                    ],
                  );
                }),
              ],
              if (previewText != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.surfaceGlass,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: colors.borderGlass),
                  ),
                  child: Text(
                    previewText,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: colors.accent,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Builder(builder: (context) {
                final activeAccs = widget.store.db.accounts
                    .where((a) => a.isActive)
                    .toList();
                final orderedAccs = [
                  ...activeAccs.where((a) => a.type == 'Investimento'),
                  ...activeAccs.where((a) => a.type != 'Investimento'),
                ];
                final validAccId =
                    orderedAccs.any((a) => a.id == _accountId)
                        ? _accountId
                        : (orderedAccs.isNotEmpty
                            ? orderedAccs.first.id
                            : null);
                return DropdownButtonFormField<String>(
                  initialValue: validAccId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Conta / Corretora de Custódia',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: orderedAccs
                      .map((a) => DropdownMenuItem(
                            value: a.id,
                            child: Text(
                              '${a.name} (${a.type})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _accountId = v);
                  },
                );
              }),
              const SizedBox(height: 8),
              TextField(
                controller: _memoCtrl,
                decoration: InputDecoration(
                  labelText: selectedAsset != null && selectedAsset.isFixedIncome
                      ? 'Observação (ex: taxa contratada IPCA + 7,25%)'
                      : 'Observação (opcional)',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 6),
              if (_opType != InvestOpType.split &&
                  _opType != InvestOpType.inplit &&
                  _opType != InvestOpType.bonus)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(
                    _opType == InvestOpType.initialPosition
                        ? 'Converter saldo da conta Investimento (Transferência -)'
                        : 'Movimentar caixa da conta selecionada',
                    style: const TextStyle(fontSize: 13),
                  ),
                  subtitle: Text(
                    _opType.isIncome
                        ? 'Categoria: $_dividendCat'
                        : (_opType == InvestOpType.sell
                            ? 'Gera lançamento Transferência (+) na conta'
                            : 'Gera lançamento Transferência (-) sem afetar gastos/relatórios'),
                    style: TextStyle(fontSize: 11, color: colors.textSecondary),
                  ),
                  value: _affectCash,
                  onChanged: (v) => setState(() => _affectCash = v),
                ),
              if (selectedAsset != null &&
                  selectedAsset.isPension &&
                  (_opType == InvestOpType.buy ||
                      _opType == InvestOpType.initialPosition))
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text(
                    'Aporte da empresa (contrapartida corporativa — não debita minha conta)',
                    style: TextStyle(fontSize: 12.5),
                  ),
                  value: !_affectCash,
                  onChanged: (v) {
                    final isCorp = v ?? false;
                    setState(() {
                      _affectCash = !isCorp;
                      if (isCorp && _memoCtrl.text.trim().isEmpty) {
                        _memoCtrl.text = 'Contrapartida da empresa';
                      }
                    });
                  },
                ),
              if (_opType.isIncome && _affectCash) ...[
                const SizedBox(height: 6),
                TextFormField(
                  initialValue: _dividendCat,
                  decoration: const InputDecoration(
                    labelText: 'Categoria para Proventos',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) => _dividendCat = v,
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(
            widget.existingOp != null
                ? 'Salvar Alterações'
                : 'Registrar Operação',
          ),
        ),
      ],
    );
  }
}

/// Modal de Importação de Planilha B3 (.xlsx / .csv).
Future<int?> showB3ImportModal(BuildContext context, MoneyStore store) async {
  return showDialog<int>(
    context: context,
    builder: (ctx) => _B3ImportDialog(store: store),
  );
}

class _B3ImportDialog extends StatefulWidget {
  final MoneyStore store;
  const _B3ImportDialog({required this.store});

  @override
  State<_B3ImportDialog> createState() => _B3ImportDialogState();
}

class _B3ImportDialogState extends State<_B3ImportDialog> {
  B3ParseResult? _result;
  String? _fileName;
  late String _accountId;
  bool _convertCashBalance = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    final invAcc = widget.store.db.accounts
        .where((a) => a.isActive && a.type == 'Investimento')
        .toList();
    _accountId = invAcc.isNotEmpty
        ? invAcc.first.id
        : (widget.store.db.accounts.isNotEmpty
            ? widget.store.db.accounts.first.id
            : 'a1');
  }

  Future<void> _pickFile() async {
    setState(() => _loading = true);
    try {
      final selected = await NativeFilePicker.pickFile(
        title: 'Selecionar Planilha B3 (.xlsx ou .csv)',
        allowedExtensions: ['xlsx', 'csv'],
      );
      if (selected != null && selected.isNotEmpty && mounted) {
        final bytes = File(selected).readAsBytesSync();
        final name = selected.split(RegExp(r'[/\\]')).last;
        final parsed = B3ImportService.parseBytes(
          bytes,
          name,
          existingOps: widget.store.db.investOps,
          existingAssets: widget.store.db.investAssets,
        );
        setState(() {
          _fileName = name;
          _result = parsed;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = OpenMoneyColors(isDark);
    final accounts = widget.store.db.accounts.where((a) => a.isActive).toList();

    return AlertDialog(
      backgroundColor: colors.bgSecondary,
      title: Text(
        'Importar Planilha B3 (.xlsx / .csv)',
        style: TextStyle(color: colors.textPrimary, fontWeight: FontWeight.w800),
      ),
      content: SizedBox(
        width: 580,
        height: 440,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: accounts.any((a) => a.id == _accountId)
                        ? _accountId
                        : null,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Conta de Destino (Corretora)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: accounts
                        .map((a) => DropdownMenuItem(
                              value: a.id,
                              child: Text(
                                '${a.name} (${a.type})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _accountId = v);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton.icon(
                  onPressed: _loading ? null : _pickFile,
                  icon: const Icon(Icons.upload_file, size: 18),
                  label: Text(_fileName == null ? 'Escolher Arquivo' : 'Trocar'),
                ),
              ],
            ),
            if (_fileName != null) ...[
              const SizedBox(height: 8),
              Text(
                'Arquivo: $_fileName · Modo detectado: ${_result?.mode == "operations" ? "Negociação/Movimentação" : "Posição Inicial"}',
                style: TextStyle(fontSize: 12, color: colors.textSecondary),
              ),
            ],
            if (_result?.warning != null) ...[
              const SizedBox(height: 8),
              Text(
                _result!.warning!,
                style: TextStyle(fontSize: 12, color: colors.warning),
              ),
            ],
            const SizedBox(height: 10),
            Expanded(
              child: _result == null
                  ? Center(
                      child: Text(
                        'Exporte a planilha de "Posição" ou "Movimentação" na Área do Investidor B3 (.xlsx ou .csv) e selecione acima.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colors.textSecondary),
                      ),
                    )
                  : ListView.builder(
                      itemCount: _result!.items.length,
                      itemBuilder: (ctx, i) {
                        final item = _result!.items[i];
                        return CheckboxListTile(
                          dense: true,
                          value: item.selected,
                          onChanged: (v) =>
                              setState(() => item.selected = v ?? false),
                          title: Text(
                            '${item.ticker} · ${item.assetClass.shortLabel} (${item.opType.label})',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            'Qtde: ${formatInvestQty(item.quantity, item.assetClass)} · Unit: ${formatCurrency(item.unitPriceCents, "BRL")} · Total: ${formatCurrency(item.totalCents, "BRL")}${item.isDuplicate ? " [Duplicado]" : ""}',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: item.isDuplicate
                                  ? colors.warning
                                  : colors.textSecondary,
                            ),
                          ),
                        );
                      },
                    ),
            ),
            if (_result != null && _result!.items.isNotEmpty)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text(
                  'Converter saldo atual da conta em Posição Inicial (Transferência -)',
                  style: TextStyle(fontSize: 12.5),
                ),
                value: _convertCashBalance,
                onChanged: (v) => setState(() => _convertCashBalance = v),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _result == null ||
                  !_result!.items.any((i) => i.selected)
              ? null
              : () {
                  final count = widget.store.importB3Items(
                    _result!.items,
                    accountId: _accountId,
                    convertCashBalance: _convertCashBalance,
                  );
                  Navigator.of(context).pop(count);
                },
          child: const Text('Importar Selecionados'),
        ),
      ],
    );
  }
}

/// Modal de Detalhe de Operações / Movimentações de um Ativo específico.
Future<void> showAssetOperationsModal(
  BuildContext context,
  MoneyStore store,
  InvestAsset asset,
) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) => _AssetOperationsDialog(store: store, assetId: asset.id),
  );
}

class _AssetOperationsDialog extends StatelessWidget {
  final MoneyStore store;
  final String assetId;

  const _AssetOperationsDialog({
    required this.store,
    required this.assetId,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = OpenMoneyColors(isDark);

    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final asset = store.investAssetById(assetId);
        if (asset == null) {
          return AlertDialog(
            backgroundColor: colors.bgSecondary,
            content: const Text('Ativo não encontrado.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Fechar'),
              ),
            ],
          );
        }

        final ops = store.db.investOps
            .where((o) => o.assetId == asset.id)
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
        final pos = InvestmentEngine.computeAssetPosition(
          asset,
          ops,
          indicators: store.db.investIndicators,
        );
        final cur = asset.currency;
        final pnlColor =
            pos.unrealizedPnlCents >= 0 ? colors.income : colors.expense;
        final screenSize = MediaQuery.sizeOf(context);
        final isMobile = screenSize.width < 720;

        Widget buildActionButtons({bool compact = false}) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              OutlinedButton.icon(
                style: compact
                    ? OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        minimumSize: const Size(0, 32),
                      )
                    : null,
                onPressed: () => showInvestmentAssetModal(
                  context,
                  store,
                  existing: asset,
                ),
                icon: Icon(Icons.edit_outlined, size: compact ? 15 : 16),
                label: Text(
                  'Ativo',
                  style: TextStyle(fontSize: compact ? 12.5 : null),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                style: compact
                    ? FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        minimumSize: const Size(0, 32),
                      )
                    : null,
                onPressed: () => showInvestmentOperationModal(
                  context,
                  store,
                  initialAsset: asset,
                ),
                icon: Icon(Icons.add, size: compact ? 15 : 16),
                label: Text(
                  'Operação',
                  style: TextStyle(fontSize: compact ? 12.5 : null),
                ),
              ),
            ],
          );
        }

        return AlertDialog(
          backgroundColor: colors.bgSecondary,
          insetPadding: EdgeInsets.symmetric(
            horizontal: isMobile ? 12 : 24,
            vertical: isMobile ? 16 : 24,
          ),
          titlePadding: EdgeInsets.fromLTRB(
            isMobile ? 16 : 24,
            isMobile ? 14 : 20,
            isMobile ? 16 : 24,
            0,
          ),
          contentPadding: EdgeInsets.fromLTRB(
            isMobile ? 16 : 24,
            12,
            isMobile ? 16 : 24,
            8,
          ),
          actionsPadding: EdgeInsets.fromLTRB(
            isMobile ? 12 : 20,
            0,
            isMobile ? 12 : 20,
            isMobile ? 8 : 12,
          ),
          title: isMobile
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${asset.displayCode} · ${asset.assetClass.label}',
                                style: TextStyle(
                                  color: colors.textPrimary,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15.5,
                                ),
                              ),
                              if (asset.name.isNotEmpty &&
                                  asset.name != asset.displayCode) ...[
                                const SizedBox(height: 2),
                                Text(
                                  asset.name,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: colors.textSecondary,
                                    fontWeight: FontWeight.normal,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          tooltip: 'Fechar',
                          icon: Icon(
                            Icons.close,
                            size: 20,
                            color: colors.textSecondary,
                          ),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    buildActionButtons(compact: true),
                  ],
                )
              : Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${asset.displayCode} · ${asset.assetClass.label}',
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontWeight: FontWeight.w800,
                              fontSize: 17,
                            ),
                          ),
                          Text(
                            asset.name,
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.textSecondary,
                              fontWeight: FontWeight.normal,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    buildActionButtons(),
                  ],
                ),
          content: SizedBox(
            width: isMobile ? screenSize.width : 660,
            height: isMobile
                ? (screenSize.height * 0.62).clamp(320.0, 480.0)
                : 440,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(isMobile ? 10 : 12),
                  decoration: BoxDecoration(
                    color: colors.surfaceGlass,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colors.borderGlass),
                  ),
                  child: Wrap(
                    spacing: isMobile ? 14 : 18,
                    runSpacing: isMobile ? 6 : 8,
                    children: [
                      _DetailStat(
                        label: 'Qtde',
                        value: formatInvestQty(pos.currentQty, asset.assetClass),
                      ),
                      _DetailStat(
                        label: 'PM Compra',
                        value: formatCurrency(pos.avgBuyPriceCents, cur),
                      ),
                      if (pos.avgSellPriceCents > 0)
                        _DetailStat(
                          label: 'PM Venda',
                          value: formatCurrency(pos.avgSellPriceCents, cur),
                        ),
                      _DetailStat(
                        label: 'Preço Atual',
                        value: formatCurrency(pos.currentUnitPriceCents, cur),
                      ),
                      _DetailStat(
                        label: pos.estimatedTaxCents > 0
                            ? 'Valor Atual (Bruto)'
                            : 'Valor Atual',
                        value: formatCurrency(pos.currentGrossValueCents, cur),
                      ),
                      if (pos.estimatedTaxCents > 0)
                        _DetailStat(
                          label: 'Líquido Est. (IR ${formatCurrency(pos.estimatedTaxCents, cur)})',
                          value: formatCurrency(pos.currentNetValueCents, cur),
                        ),
                      _DetailStat(
                        label: 'Rentabilidade',
                        value:
                            '${formatCurrency(pos.unrealizedPnlCents, cur)} (${pos.unrealizedPnlPct.toStringAsFixed(2)}%)',
                        valueColor: pnlColor,
                      ),
                      if (pos.realizedPnlCents != 0)
                        _DetailStat(
                          label: 'Realizado',
                          value: formatCurrency(pos.realizedPnlCents, cur),
                          valueColor: pos.realizedPnlCents >= 0
                              ? colors.income
                              : colors.expense,
                        ),
                      if (pos.totalDividendsCents > 0)
                        _DetailStat(
                          label: 'Proventos',
                          value: formatCurrency(pos.totalDividendsCents, cur),
                          valueColor: colors.income,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Movimentações (${ops.length})',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: ops.isEmpty
                      ? Center(
                          child: Text(
                            'Nenhuma movimentação registrada para este ativo.',
                            style: TextStyle(color: colors.textSecondary),
                          ),
                        )
                      : ListView.builder(
                          itemCount: ops.length,
                          itemBuilder: (ctx, i) {
                            final op = ops[i];
                            final accName =
                                store.accById(op.accountId)?.name ?? '';
                            return Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: EdgeInsets.symmetric(
                                horizontal: isMobile ? 10 : 12,
                                vertical: isMobile ? 8 : 10,
                              ),
                              decoration: BoxDecoration(
                                color: colors.surfaceCard,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: colors.borderGlass),
                              ),
                              child: isMobile
                                  ? Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.center,
                                          children: [
                                            Expanded(
                                              child: Text(
                                                '${op.type.label} · ${fmtDate(op.date)}',
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 13,
                                                  color: colors.textPrimary,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              formatCurrency(op.totalCents, cur),
                                              style: TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 13.5,
                                                color: op.type.isCashIn
                                                    ? colors.income
                                                    : colors.textPrimary,
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures()
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (accName.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            accName,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: colors.accent,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                        const SizedBox(height: 4),
                                        Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          children: [
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    'Qtde: ${formatInvestQty(op.quantity, asset.assetClass)} · Unit: ${formatCurrency(op.unitPriceCents, cur)}'
                                                    '${op.feesCents > 0 ? " · Taxas: ${formatCurrency(op.feesCents, cur)}" : ""}'
                                                    '${op.taxCents > 0 ? " · IR: ${formatCurrency(op.taxCents, cur)}" : ""}',
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      color:
                                                          colors.textSecondary,
                                                    ),
                                                  ),
                                                  if (op.memo.isNotEmpty) ...[
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      op.memo,
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        color: colors.textMuted,
                                                      ),
                                                      maxLines: 2,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            IconButton(
                                              tooltip: 'Editar operação',
                                              visualDensity:
                                                  VisualDensity.compact,
                                              padding: const EdgeInsets.all(4),
                                              constraints:
                                                  const BoxConstraints(),
                                              icon: const Icon(
                                                  Icons.edit_outlined,
                                                  size: 17),
                                              onPressed: () =>
                                                  showInvestmentOperationModal(
                                                context,
                                                store,
                                                existingOp: op,
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            IconButton(
                                              tooltip: 'Excluir operação',
                                              visualDensity:
                                                  VisualDensity.compact,
                                              padding: const EdgeInsets.all(4),
                                              constraints:
                                                  const BoxConstraints(),
                                              icon: Icon(Icons.delete_outline,
                                                  size: 17,
                                                  color: colors.expense),
                                              onPressed: () =>
                                                  confirmDeleteInvestOperation(
                                                context,
                                                store,
                                                op,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    )
                                  : Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${op.type.label} · ${fmtDate(op.date)}${accName.isNotEmpty ? " · $accName" : ""}',
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 13,
                                                  color: colors.textPrimary,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                'Qtde: ${formatInvestQty(op.quantity, asset.assetClass)} · '
                                                'Unit: ${formatCurrency(op.unitPriceCents, cur)}'
                                                '${op.feesCents > 0 ? " · Taxas: ${formatCurrency(op.feesCents, cur)}" : ""}'
                                                '${op.taxCents > 0 ? " · IR: ${formatCurrency(op.taxCents, cur)}" : ""}'
                                                '${op.memo.isNotEmpty ? " · ${op.memo}" : ""}',
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  color: colors.textSecondary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Text(
                                          formatCurrency(op.totalCents, cur),
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13,
                                            color: op.type.isCashIn
                                                ? colors.income
                                                : colors.textPrimary,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures()
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        IconButton(
                                          tooltip: 'Editar operação',
                                          visualDensity: VisualDensity.compact,
                                          icon: const Icon(Icons.edit_outlined,
                                              size: 17),
                                          onPressed: () =>
                                              showInvestmentOperationModal(
                                            context,
                                            store,
                                            existingOp: op,
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'Excluir operação',
                                          visualDensity: VisualDensity.compact,
                                          icon: Icon(Icons.delete_outline,
                                              size: 17, color: colors.expense),
                                          onPressed: () =>
                                              confirmDeleteInvestOperation(
                                            context,
                                            store,
                                            op,
                                          ),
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
              child: const Text('Fechar'),
            ),
          ],
        );
      },
    );
  }
}

class _DetailStat extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _DetailStat({
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label,
            style: const TextStyle(fontSize: 10.5, color: Colors.grey)),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: valueColor,
          ),
        ),
      ],
    );
  }
}

/// Diálogo de confirmação antes de excluir qualquer operação da carteira.
Future<bool> confirmDeleteInvestOperation(
  BuildContext context,
  MoneyStore store,
  InvestOperation op,
) async {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final colors = OpenMoneyColors(isDark);
  final asset = store.investAssetById(op.assetId);
  final cur = asset?.currency ?? store.baseCurrency;
  final hasLinked = op.linkedTxId != null || op.linkedTaxTxId != null;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: colors.surfaceCard,
      title: Text(
        'Excluir Operação?',
        style: TextStyle(
          color: colors.textPrimary,
          fontWeight: FontWeight.w800,
        ),
      ),
      content: Text(
        'Tem certeza que deseja excluir ${op.type.label} de ${asset?.displayCode ?? "Ativo"} '
        'em ${fmtDate(op.date)} no valor de ${formatCurrency(op.totalCents, cur)}?'
        '${hasLinked ? "\n\nOs lançamentos vinculados no caixa da conta também serão removidos." : ""}',
        style: TextStyle(color: colors.textSecondary, fontSize: 13),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          style: ElevatedButton.styleFrom(
            backgroundColor: colors.expense,
            foregroundColor: Colors.white,
          ),
          child: const Text('Excluir'),
        ),
      ],
    ),
  );

  if (confirmed == true) {
    store.deleteInvestOperation(op.id);
    return true;
  }
  return false;
}

Future<void> showFiiDividendScheduleModal(
  BuildContext context,
  MoneyStore store,
) async {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final colors = OpenMoneyColors(isDark);
  final fiiCount = store.db.investAssets
      .where((a) => !a.inactive && a.assetClass == InvestAssetClass.fii)
      .length;
  final stockCount = store.db.investAssets
      .where((a) =>
          !a.inactive &&
          a.assetClass == InvestAssetClass.stock &&
          a.currency.toUpperCase() == 'BRL')
      .length;
  final totalEligible = fiiCount + stockCount;
  var selectedCat = store.investDividendCategory;
  var provisionForecasts = true;
  var includeStocksInForecast = false;
  var loading = false;
  ({
    int scheduledCount,
    int promotedCount,
    int forecastedCount,
    int skippedCount,
    int queriedAssetsCount,
    int assetsWithB3DataCount,
    int fallbackAssetsCount,
    int noQtyOnComDateCount,
    List<String> details,
  })? result;
  String? errorMsg;
  String? clearedMsg;
  final now = DateTime.now();
  final defaultEndIso = '${now.year}-12-31';
  final forecastEndCtrl = TextEditingController(text: fmtDate(defaultEndIso));
  var lastUsedEndIso = defaultEndIso;

  String? parseBrDateToIso(String raw) {
    final parts = raw.trim().split('/');
    if (parts.length != 3) return null;
    final d = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final y = int.tryParse(parts[2]);
    if (d == null || m == null || y == null || y < 2000 || y > 2100) {
      return null;
    }
    final dt = DateTime(y, m, d);
    if (dt.year != y || dt.month != m || dt.day != d) return null;
    return '${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
  }

  try {
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDlgState) => AlertDialog(
        backgroundColor: colors.surfaceCard,
        title: Row(
          children: [
            Icon(Icons.event_repeat_rounded, color: colors.income, size: 22),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Agendar Proventos B3 (FIIs e Ações)',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  totalEligible == 0
                      ? 'Nenhum FII ou Ação B3 ativo cadastrado na carteira.'
                      : 'Consulta dividendos, JCP e rendimentos anunciados na B3 para $fiiCount FII(s) e $stockCount Ação(ões) ativa(s), multiplica pela custódia na Data-Com e agenda na conta da corretora (JCP já com desconto automático de 15% de IR).',
                  style: TextStyle(fontSize: 12.5, color: colors.textSecondary),
                ),
                const SizedBox(height: 12),
                CategorySelectFormField(
                  store: store,
                  categoryType: 'Receita',
                  currentSelection: selectedCat,
                  labelText: 'Categoria dos Proventos',
                  allowTransfers: false,
                  onChanged: (v) {
                    if (v.trim().isNotEmpty) {
                      setDlgState(() => selectedCat = v.trim());
                    }
                  },
                ),
                const SizedBox(height: 8),
                Text(
                  'Os lançamentos entram como pendentes na Agenda até a data do pagamento, sem duplicar proventos já registrados.',
                  style: TextStyle(fontSize: 11, color: colors.textMuted),
                ),
                const SizedBox(height: 10),
                CheckboxListTile(
                  value: provisionForecasts,
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(
                    'Provisionar previsão mensal de proventos',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    'Projeta os próximos meses (FIIs) com base no último provento oficial até a data final abaixo e atualiza automaticamente em compras, vendas e novas divulgações.',
                    style: TextStyle(fontSize: 11, color: colors.textMuted),
                  ),
                  onChanged: loading
                      ? null
                      : (v) => setDlgState(() {
                            provisionForecasts = v ?? true;
                            if (!provisionForecasts) {
                              includeStocksInForecast = false;
                            }
                          }),
                ),
                if (provisionForecasts) ...[
                  const SizedBox(height: 6),
                  TextField(
                    controller: forecastEndCtrl,
                    enabled: !loading,
                    keyboardType: TextInputType.number,
                    inputFormatters: [DateInputFormatter()],
                    decoration: InputDecoration(
                      labelText: 'Provisionar previsões até',
                      hintText: 'DD/MM/AAAA',
                      isDense: true,
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        tooltip: 'Selecionar data final',
                        icon: const Icon(Icons.calendar_today_outlined, size: 17),
                        onPressed: loading
                            ? null
                            : () async {
                                final parsed =
                                    parseBrDateToIso(forecastEndCtrl.text);
                                final initialDt = parsed != null
                                    ? DateTime.parse(parsed)
                                    : DateTime(now.year, 12, 31);
                                final firstDt =
                                    DateTime(now.year, now.month, now.day);
                                final lastDt = DateTime(now.year + 10, 12, 31);
                                final safeInitial = initialDt.isBefore(firstDt)
                                    ? firstDt
                                    : (initialDt.isAfter(lastDt)
                                        ? lastDt
                                        : initialDt);
                                final picked = await showDatePicker(
                                  context: ctx,
                                  initialDate: safeInitial,
                                  firstDate: firstDt,
                                  lastDate: lastDt,
                                );
                                if (picked != null) {
                                  final iso =
                                      '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
                                  setDlgState(() {
                                    forecastEndCtrl.text = fmtDate(iso);
                                    errorMsg = null;
                                  });
                                }
                              },
                      ),
                    ),
                  ),
                ],
                if (provisionForecasts && stockCount > 0)
                  Padding(
                    padding: const EdgeInsets.only(left: 18),
                    child: CheckboxListTile(
                      value: includeStocksInForecast,
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(
                        'Incluir Ações na previsão mensal',
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.textSecondary,
                        ),
                      ),
                      subtitle: Text(
                        'Útil apenas para ações pagadoras mensais; ações trimestrais/semestrais podem superestimar o previsto.',
                        style: TextStyle(fontSize: 10.5, color: colors.textMuted),
                      ),
                      onChanged: loading
                          ? null
                          : (v) => setDlgState(
                                () => includeStocksInForecast = v ?? false,
                              ),
                    ),
                  ),
                if (clearedMsg != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    clearedMsg!,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
                if (result != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colors.income.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: colors.borderGlass),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          (result!.scheduledCount > 0 ||
                                  result!.promotedCount > 0 ||
                                  result!.forecastedCount > 0)
                              ? '✓ ${result!.scheduledCount} oficial(is) · ${result!.promotedCount} previsão(ões) promovida(s) · ${result!.forecastedCount} mês(es) provisionado(s) até ${fmtDate(lastUsedEndIso)} (${result!.skippedCount} já existente(s)).'
                              : 'Nenhum novo provento pendente encontrado (${result!.skippedCount} já existente(s)).',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: (result!.scheduledCount > 0 ||
                                    result!.promotedCount > 0 ||
                                    result!.forecastedCount > 0)
                                ? colors.income
                                : colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          result!.assetsWithB3DataCount == 0 &&
                                  result!.queriedAssetsCount > 0
                              ? 'B3 e fallback indisponíveis: 0/${result!.queriedAssetsCount} ativo(s) responderam (tente novamente em instantes).'
                              : result!.fallbackAssetsCount > 0
                                  ? 'Fontes: ${result!.assetsWithB3DataCount - result!.fallbackAssetsCount} via B3 · ${result!.fallbackAssetsCount} via Fundamentus (fallback por instabilidade na B3) — ${result!.assetsWithB3DataCount}/${result!.queriedAssetsCount} ativo(s).'
                                  : 'API B3: ${result!.assetsWithB3DataCount}/${result!.queriedAssetsCount} ativo(s) responderam com histórico.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: result!.assetsWithB3DataCount == 0 &&
                                    result!.queriedAssetsCount > 0
                                ? colors.expense
                                : colors.textSecondary,
                          ),
                        ),
                        if (result!.noQtyOnComDateCount > 0) ...[
                          const SizedBox(height: 4),
                          Text(
                            '${result!.noQtyOnComDateCount} evento(s) recente(s) ignorado(s) por posição zerada na Data-Com (verifique a data da Posição Inicial/Compra).',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: colors.textMuted,
                            ),
                          ),
                        ],
                        if (result!.details.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          for (final d in result!.details.take(8))
                            Text(
                              '• $d',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: colors.textSecondary,
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ],
                if (errorMsg != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colors.expense.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: colors.expense.withValues(alpha: 0.3)),
                    ),
                    child: Text(
                      errorMsg!,
                      style: TextStyle(fontSize: 12, color: colors.expense),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          if (store.pendingEstimatedDividendsCount > 0)
            TextButton(
              onPressed: loading
                  ? null
                  : () {
                      final removed = store.clearEstimatedDividends();
                      setDlgState(() {
                        clearedMsg =
                            '$removed previsão(ões) futura(s) removida(s).';
                      });
                    },
              child: Text(
                'Limpar previsões (${store.pendingEstimatedDividendsCount})',
                style: TextStyle(color: colors.expense),
              ),
            ),
          TextButton(
            onPressed: loading ? null : () => Navigator.of(ctx).pop(),
            child: const Text('Fechar'),
          ),
          ElevatedButton.icon(
            onPressed: (loading || totalEligible == 0)
                ? null
                : () async {
                    String? parsedEndIso;
                    if (provisionForecasts) {
                      parsedEndIso = parseBrDateToIso(forecastEndCtrl.text);
                      if (parsedEndIso == null) {
                        setDlgState(() {
                          errorMsg =
                              'Data final inválida. Informe uma data no formato DD/MM/AAAA.';
                        });
                        return;
                      }
                    }
                    setDlgState(() {
                      loading = true;
                      errorMsg = null;
                      clearedMsg = null;
                    });
                    try {
                      final res = await store
                          .syncAndScheduleFiiDividends(
                            dividendCategory: selectedCat,
                            provisionForecasts: provisionForecasts,
                            includeStocksInForecast: includeStocksInForecast,
                            forecastEndDateIso: parsedEndIso,
                          )
                          .timeout(const Duration(seconds: 45));
                      if (ctx.mounted) {
                        setDlgState(() {
                          lastUsedEndIso = parsedEndIso ?? defaultEndIso;
                          result = res;
                          loading = false;
                        });
                      }
                    } catch (e) {
                      if (ctx.mounted) {
                        setDlgState(() {
                          errorMsg =
                              'Tempo esgotado ou erro ao consultar proventos (B3/Fundamentus): $e';
                          loading = false;
                        });
                      }
                    }
                  },
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.accent,
              foregroundColor: Colors.white,
            ),
            icon: loading
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.cloud_download_outlined, size: 16),
            label: Text(loading ? 'Buscando...' : 'Buscar na B3 e Agendar'),
          ),
        ],
      ),
    ),
  );
  } finally {
    forecastEndCtrl.dispose();
  }
}
