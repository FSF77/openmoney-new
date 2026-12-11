part of 'transaction_modal.dart';

class _CrossCurrencyTransferBox extends StatefulWidget {
  final MoneyStore store;
  final String sourceCurrency;
  final String destCurrency;
  final String dateIso;
  final TextEditingController rateCtrl;
  final TextEditingController destAmtCtrl;
  final OpenMoneyColors colors;
  final VoidCallback onRateChanged;
  final VoidCallback onDestAmtChanged;

  const _CrossCurrencyTransferBox({
    required this.store,
    required this.sourceCurrency,
    required this.destCurrency,
    required this.dateIso,
    required this.rateCtrl,
    required this.destAmtCtrl,
    required this.colors,
    required this.onRateChanged,
    required this.onDestAmtChanged,
  });

  @override
  State<_CrossCurrencyTransferBox> createState() =>
      _CrossCurrencyTransferBoxState();
}

class _CrossCurrencyTransferBoxState extends State<_CrossCurrencyTransferBox> {
  bool _isLoadingHist = false;

  Future<void> _applyHistoricalTransferRate() async {
    if (_isLoadingHist) return;
    setState(() => _isLoadingHist = true);
    try {
      final srcBrl = widget.sourceCurrency == 'BRL'
          ? 1.0
          : (await CurrencyRateService.fetchHistoricalRateToBrl(
                widget.sourceCurrency,
                widget.dateIso,
              ))
                  ?.rateToBrl;
      final destBrl = widget.destCurrency == 'BRL'
          ? 1.0
          : (await CurrencyRateService.fetchHistoricalRateToBrl(
                widget.destCurrency,
                widget.dateIso,
              ))
                  ?.rateToBrl;
      if (!mounted) return;
      if (srcBrl != null && srcBrl > 0 && destBrl != null && destBrl > 0) {
        final pairRate = srcBrl / destBrl;
        widget.rateCtrl.text = pairRate.toStringAsFixed(4).replaceAll('.', ',');
        widget.onRateChanged();
      }
    } finally {
      if (mounted) setState(() => _isLoadingHist = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final destMeta = currencyMetaFor(widget.destCurrency);
    final info = widget.sourceCurrency != 'BRL'
        ? widget.store.rateInfoFor(widget.sourceCurrency)
        : widget.store.rateInfoFor(widget.destCurrency);
    final dateLabel = info != null && info.updatedAt.isNotEmpty
        ? ' · Atualizado ${formatRateDate(info.updatedAt)}'
        : '';
    final isPast = widget.dateIso.compareTo(todayISO()) < 0;

    return Container(
      padding: const EdgeInsets.all(10),
      margin: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        color: widget.colors.accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: widget.colors.accent.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.currency_exchange, size: 14, color: widget.colors.accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Conversão Cambial (${widget.sourceCurrency} → ${widget.destCurrency})$dateLabel',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: widget.colors.accent,
                  ),
                ),
              ),
              if (isPast)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: _isLoadingHist
                      ? const SizedBox(
                          width: 11,
                          height: 11,
                          child: CircularProgressIndicator(strokeWidth: 1.5),
                        )
                      : const Icon(Icons.history, size: 13),
                  label: Text(
                    'BCB ${fmtDate(widget.dateIso)}',
                    style: const TextStyle(fontSize: 11),
                  ),
                  onPressed: _isLoadingHist ? null : _applyHistoricalTransferRate,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: widget.rateCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: const TextStyle(fontSize: 13),
                  onChanged: (_) => widget.onRateChanged(),
                  decoration: InputDecoration(
                    labelText:
                        'Cotação (1 ${widget.sourceCurrency} = ? ${widget.destCurrency})',
                    labelStyle: const TextStyle(fontSize: 12),
                    isDense: true,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: widget.destAmtCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: const TextStyle(fontSize: 13),
                  onChanged: (_) => widget.onDestAmtChanged(),
                  decoration: InputDecoration(
                    labelText: 'Valor na Conta Destino (${destMeta.symbol})',
                    labelStyle: const TextStyle(fontSize: 12),
                    prefixText: '${destMeta.symbol} ',
                    prefixStyle: const TextStyle(fontSize: 13),
                    isDense: true,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            'Você pode ajustar a cotação ou diretamente o valor creditado no destino para incluir taxas/IOF.',
            style: TextStyle(fontSize: 10.5, color: widget.colors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _ForeignTransactionRateBox extends StatefulWidget {
  final MoneyStore store;
  final String accountId;
  final String sourceCurrency;
  final String dateIso;
  final TextEditingController amtCtrl;
  final TextEditingController rateCtrl;
  final OpenMoneyColors colors;
  final bool preserveInitialValue;

  const _ForeignTransactionRateBox({
    required this.store,
    required this.accountId,
    required this.sourceCurrency,
    required this.dateIso,
    required this.amtCtrl,
    required this.rateCtrl,
    required this.colors,
    required this.preserveInitialValue,
  });

  @override
  State<_ForeignTransactionRateBox> createState() =>
      _ForeignTransactionRateBoxState();
}

class _ForeignTransactionRateBoxState
    extends State<_ForeignTransactionRateBox> {
  bool _editedManually = false;
  bool _isLoadingApi = false;
  String _sourceLabel = '';
  HistoricalRateResult? _apiResult;

  @override
  void initState() {
    super.initState();
    _initRateBox();
  }

  @override
  void didUpdateWidget(covariant _ForeignTransactionRateBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.accountId != widget.accountId ||
        oldWidget.sourceCurrency != widget.sourceCurrency ||
        oldWidget.dateIso != widget.dateIso) {
      if (oldWidget.accountId != widget.accountId ||
          oldWidget.sourceCurrency != widget.sourceCurrency) {
        _editedManually = false;
      }
      _apiResult = CurrencyRateService.cachedHistoricalRate(
        widget.sourceCurrency,
        widget.dateIso,
      );
      if (!widget.preserveInitialValue && !_editedManually) {
        _applyAutoSuggestion();
      } else {
        _prefetchHistoricalChipIfNeeded();
      }
    }
  }

  double _toDisplayRate(double rateToBrl) {
    final baseCur = widget.store.baseCurrency;
    if (baseCur == 'BRL') return rateToBrl;
    final baseBrl = widget.store.rateToBrl(baseCur);
    return baseBrl > 0 ? (rateToBrl / baseBrl) : rateToBrl;
  }

  void _setRateToBrl(double rateToBrl, String label, {bool manual = false}) {
    final disp = _toDisplayRate(rateToBrl);
    widget.rateCtrl.text = disp.toStringAsFixed(4).replaceAll('.', ',');
    setState(() {
      _sourceLabel = label;
      if (manual) _editedManually = true;
    });
  }

  void _initRateBox() {
    final isPast = widget.dateIso.compareTo(todayISO()) < 0;
    _apiResult = isPast
        ? CurrencyRateService.cachedHistoricalRate(
            widget.sourceCurrency,
            widget.dateIso,
          )
        : null;
    if (widget.preserveInitialValue) {
      _sourceLabel = 'Salva no lançamento';
      _prefetchHistoricalChipIfNeeded();
    } else {
      _applyAutoSuggestion();
    }
  }

  void _applyAutoSuggestion() {
    final isPast = widget.dateIso.compareTo(todayISO()) < 0;
    if (isPast) {
      final xfer = widget.store.lastTransferRateForAccount(
        widget.accountId,
        onOrBeforeDate: widget.dateIso,
      );
      if (xfer != null && xfer.rateToBrl > 0) {
        _setRateToBrl(xfer.rateToBrl, 'Transf. ${fmtDate(xfer.date)}');
        _prefetchHistoricalChipIfNeeded();
        return;
      }
      final cached = CurrencyRateService.cachedHistoricalRate(
        widget.sourceCurrency,
        widget.dateIso,
      );
      if (cached != null && cached.rateToBrl > 0) {
        _apiResult = cached;
        _setRateToBrl(
          cached.rateToBrl,
          '${cached.source} ${fmtDate(cached.quoteDateIso)}',
        );
        return;
      }
      _setRateToBrl(
        widget.store.rateToBrl(widget.sourceCurrency),
        'Cotação atual',
      );
      _fetchHistoricalRate(applyIfUnedited: true);
    } else {
      _setRateToBrl(
        widget.store.rateToBrl(widget.sourceCurrency),
        'Cotação atual',
      );
    }
  }

  void _prefetchHistoricalChipIfNeeded() {
    if (widget.dateIso.compareTo(todayISO()) >= 0) return;
    if (_apiResult == null) {
      _fetchHistoricalRate(applyIfUnedited: false);
    }
  }

  Future<void> _fetchHistoricalRate({required bool applyIfUnedited}) async {
    if (widget.dateIso.compareTo(todayISO()) >= 0) return;
    final reqCur = widget.sourceCurrency;
    final reqDate = widget.dateIso;
    if (mounted) setState(() => _isLoadingApi = true);
    try {
      final res =
          await CurrencyRateService.fetchHistoricalRateToBrl(reqCur, reqDate);
      if (!mounted) return;
      if (reqCur != widget.sourceCurrency || reqDate != widget.dateIso) return;
      setState(() {
        _apiResult = res;
        _isLoadingApi = false;
      });
      if (res != null &&
          res.rateToBrl > 0 &&
          applyIfUnedited &&
          !_editedManually) {
        _setRateToBrl(
          res.rateToBrl,
          '${res.source} ${fmtDate(res.quoteDateIso)}',
        );
      }
    } finally {
      if (mounted && _isLoadingApi) {
        setState(() => _isLoadingApi = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final baseCur = widget.store.baseCurrency;
    final isPast = widget.dateIso.compareTo(todayISO()) < 0;
    final xfer = widget.store.lastTransferRateForAccount(
      widget.accountId,
      onOrBeforeDate: widget.dateIso,
    );
    final currentBrl = widget.store.rateToBrl(widget.sourceCurrency);

    return Container(
      padding: const EdgeInsets.all(10),
      margin: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        color: widget.colors.accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: widget.colors.accent.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.currency_exchange, size: 14, color: widget.colors.accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Taxa de Câmbio (${widget.sourceCurrency} → $baseCur)'
                  '${_sourceLabel.isNotEmpty ? " · $_sourceLabel" : ""}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: widget.colors.accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: widget.rateCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: const TextStyle(fontSize: 13),
                  onChanged: (_) {
                    if (!_editedManually || _sourceLabel != 'Manual') {
                      setState(() {
                        _editedManually = true;
                        _sourceLabel = 'Manual';
                      });
                    }
                  },
                  decoration: InputDecoration(
                    labelText: '1 ${widget.sourceCurrency} em $baseCur',
                    labelStyle: const TextStyle(fontSize: 12),
                    isDense: true,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: widget.amtCtrl,
                builder: (context, amtVal, _) {
                  return ValueListenableBuilder<TextEditingValue>(
                    valueListenable: widget.rateCtrl,
                    builder: (context, rateVal, _) {
                      final absCents = (parseCents(amtVal.text) ?? 0).abs();
                      final r = _parseRateInput(rateVal.text);
                      final conv = (absCents > 0 && r != null)
                          ? (absCents * r).round()
                          : 0;
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: widget.colors.surfaceGlass,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: widget.colors.borderGlass),
                        ),
                        child: Text(
                          '≈ ${formatCurrency(conv, baseCur)}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: widget.colors.textPrimary,
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (xfer != null)
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.swap_horiz, size: 14),
                  label: Text(
                    'Última transf. (${fmtDate(xfer.date)}): '
                    '${_toDisplayRate(xfer.rateToBrl).toStringAsFixed(4).replaceAll('.', ',')}',
                    style: const TextStyle(fontSize: 11),
                  ),
                  onPressed: () => _setRateToBrl(
                    xfer.rateToBrl,
                    'Transf. ${fmtDate(xfer.date)}',
                    manual: true,
                  ),
                ),
              if (isPast)
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  avatar: _isLoadingApi
                      ? const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(strokeWidth: 1.5),
                        )
                      : const Icon(Icons.history, size: 14),
                  label: Text(
                    _apiResult != null
                        ? '${_apiResult!.source} (${fmtDate(_apiResult!.quoteDateIso)}): '
                            '${_toDisplayRate(_apiResult!.rateToBrl).toStringAsFixed(4).replaceAll('.', ',')}'
                        : (_isLoadingApi
                            ? 'Buscando ${fmtDate(widget.dateIso)}...'
                            : 'Buscar BCB (${fmtDate(widget.dateIso)})'),
                    style: const TextStyle(fontSize: 11),
                  ),
                  onPressed: _isLoadingApi
                      ? null
                      : () async {
                          if (_apiResult != null) {
                            _setRateToBrl(
                              _apiResult!.rateToBrl,
                              '${_apiResult!.source} ${fmtDate(_apiResult!.quoteDateIso)}',
                              manual: true,
                            );
                          } else {
                            await _fetchHistoricalRate(applyIfUnedited: false);
                            if (mounted && _apiResult != null) {
                              _setRateToBrl(
                                _apiResult!.rateToBrl,
                                '${_apiResult!.source} ${fmtDate(_apiResult!.quoteDateIso)}',
                                manual: true,
                              );
                            }
                          }
                        },
                ),
              ActionChip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.today, size: 14),
                label: Text(
                  'Atual: ${_toDisplayRate(currentBrl).toStringAsFixed(4).replaceAll('.', ',')}',
                  style: const TextStyle(fontSize: 11),
                ),
                onPressed: () =>
                    _setRateToBrl(currentBrl, 'Cotação atual', manual: true),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
