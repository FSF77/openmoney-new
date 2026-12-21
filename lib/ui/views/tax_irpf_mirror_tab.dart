part of 'tax_irpf_view.dart';

extension _TaxIrpfMirrorTabExt on _TaxIrpfViewState {
  Widget _buildIrpfMirrorTab(
    BuildContext context,
    OpenMoneyColors colors,
    IrpfAnnualReport report,
  ) {
    final isMobile = MediaQuery.of(context).size.width < 760;
    const sections = [
      ('all', 'Tudo'),
      ('accounts', 'Bens: Bancos'),
      ('assets', 'Bens: Investimentos'),
      ('taxable', 'Rend. Tributáveis'),
      ('exempt', 'Rend. Isentos'),
      ('exclusive', 'Trib. Exclusiva'),
      ('payments', 'Pagamentos Dedutíveis'),
      ('donations', 'Doações (Cód. 80)'),
    ];

    bool show(String key) => _mirrorSection == 'all' || _mirrorSection == key;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        isMobile ? 12 : 20,
        4,
        isMobile ? 12 : 20,
        24,
      ),
      children: [
        if (report.warnings.isNotEmpty) ...[
          GlassCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pendências de Cadastro para o IRPF (${report.warnings.length})',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: colors.warning,
                  ),
                ),
                const SizedBox(height: 4),
                ...report.warnings.take(5).map((w) => Text(
                      '• $w',
                      style:
                          TextStyle(fontSize: 11.5, color: colors.textSecondary),
                    )),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: sections
              .map((s) => ChoiceChip(
                    selected: _mirrorSection == s.$1,
                    label: Text(s.$2),
                    onSelected: (_) => _updateState(() => _mirrorSection = s.$1),
                  ))
              .toList(),
        ),
        const SizedBox(height: 12),

        if (show('accounts')) ...[
          _sectionHeader(
            colors,
            title: 'Bens e Direitos — Saldos Bancários (Grupo 06)',
            total: brl(report.totalAccountsYearCents),
          ),
          if (report.accounts.isEmpty)
            _emptySection(colors, 'Nenhuma conta com saldo em 31/12.')
          else
            ...report.accounts.map((a) => _discriminationCard(
                  colors,
                  badge: 'Grupo ${a.rfbGroup} · Cód. ${a.rfbCode}',
                  title: '${a.name} (${a.type})',
                  prevLabel: '31/12/${report.year - 1}: ${brl(a.balancePrevYearCents)}',
                  curLabel: '31/12/${report.year}: ${brl(a.balanceYearCents)}',
                  discrimination: a.discrimination,
                  onCopy: () => _copyText(a.name, a.discrimination),
                )),
          const SizedBox(height: 14),
        ],

        if (show('assets')) ...[
          _sectionHeader(
            colors,
            title: 'Bens e Direitos — Investimentos (Custo de Aquisição)',
            total: brl(report.totalAssetsCostYearCents),
          ),
          if (report.assets.isEmpty)
            _emptySection(colors, 'Nenhum ativo com custódia em 31/12.')
          else
            ...report.assets.map((a) => _discriminationCard(
                  colors,
                  badge:
                      'Grupo ${a.rfbGroup} · Cód. ${a.rfbCode}${a.isForeign ? " · Exterior" : ""}',
                  title: '${a.ticker} — ${a.name}',
                  subtitle: a.cnpj.isNotEmpty ? 'CNPJ: ${a.cnpj}' : null,
                  prevLabel: '31/12/${report.year - 1}: ${brl(a.costPrevYearCents)}',
                  curLabel: '31/12/${report.year}: ${brl(a.costYearCents)}',
                  discrimination: a.discrimination,
                  onCopy: () => _copyText(a.ticker, a.discrimination),
                )),
          const SizedBox(height: 14),
        ],

        if (show('taxable')) ...[
          _sectionHeader(
            colors,
            title: 'Rendimentos Tributáveis (Salário / Pró-labore)',
            total: brl(report.totalTaxableIncomeCents),
          ),
          if (report.taxableIncomes.isEmpty)
            _emptySection(colors,
                'Nenhuma receita classificada como tributável em ${report.year}.')
          else
            ...report.taxableIncomes.map((e) => _simpleIncomeCard(
                  colors,
                  badge: e.categoryLabel,
                  title: e.sourceName,
                  value: brl(e.totalCents),
                  detail: '${e.count} lançamento(s)',
                )),
          const SizedBox(height: 14),
        ],

        if (show('exempt')) ...[
          _sectionHeader(
            colors,
            title: 'Rendimentos Isentos e Não Tributáveis',
            total: brl(report.totalExemptIncomeCents),
          ),
          if (report.exemptIncomes.isEmpty)
            _emptySection(colors, 'Nenhum rendimento isento em ${report.year}.')
          else
            ...report.exemptIncomes.map((e) => _simpleIncomeCard(
                  colors,
                  badge: 'Cód. ${e.rfbCode}',
                  title: '${e.sourceName} · ${e.categoryLabel}',
                  value: brl(e.totalCents),
                  detail: e.cnpj.isNotEmpty ? 'CNPJ: ${e.cnpj}' : null,
                )),
          const SizedBox(height: 14),
        ],

        if (show('exclusive')) ...[
          _sectionHeader(
            colors,
            title: 'Rendimentos Sujeitos à Tributação Exclusiva',
            total: brl(report.totalExclusiveIncomeCents),
          ),
          if (report.exclusiveIncomes.isEmpty)
            _emptySection(
                colors, 'Nenhum rendimento de tributação exclusiva em ${report.year}.')
          else
            ...report.exclusiveIncomes.map((e) => _simpleIncomeCard(
                  colors,
                  badge: 'Cód. ${e.rfbCode}',
                  title: '${e.sourceName} · ${e.categoryLabel}',
                  value: brl(e.totalCents),
                  detail: 'IR na fonte: ${brl(e.taxWithheldCents)}',
                )),
          const SizedBox(height: 14),
        ],

        if (show('payments')) ...[
          _sectionHeader(
            colors,
            title: 'Pagamentos Efetuados (Despesas Dedutíveis & PGBL)',
            total: brl(report.totalDeductiblePaymentsCents),
          ),
          if (report.deductiblePayments.isEmpty)
            _emptySection(
                colors, 'Nenhum pagamento dedutível registrado em ${report.year}.')
          else
            ...report.deductiblePayments.map((p) => _simpleIncomeCard(
                  colors,
                  badge: 'Cód. ${p.rfbCode} · ${p.tag.shortLabel}',
                  title: '${p.payee} (${p.categoryPath})',
                  value: brl(p.totalCents),
                  detail: p.exceedsLimit && p.annualLimitCents != null
                      ? 'Atenção: ultrapassa o teto legal anual de ${brl(p.annualLimitCents!)}'
                      : (p.cnpj.isNotEmpty
                          ? 'CNPJ: ${p.cnpj}'
                          : '${p.count} lançamento(s)'),
                  highlightWarning: p.exceedsLimit,
                )),
          const SizedBox(height: 14),
        ],

        if (show('donations')) ...[
          _sectionHeader(
            colors,
            title: 'Doações Efetuadas (Código 80 — Não dedutível)',
            total: brl(report.totalDonationsCents),
          ),
          if (report.donations.isEmpty)
            _emptySection(
                colors, 'Nenhuma doação em espécie registrada em ${report.year}.')
          else
            ...report.donations.map((d) => _simpleIncomeCard(
                  colors,
                  badge: 'Cód. 80 · Doação em espécie',
                  title: '${d.payee} (${d.categoryPath})',
                  value: brl(d.totalCents),
                  detail: '${d.count} lançamento(s)',
                )),
        ],
      ],
    );
  }

  Widget _sectionHeader(
    OpenMoneyColors colors, {
    required String title,
    required String total,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: colors.textPrimary,
              ),
            ),
          ),
          Text(
            total,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: colors.income,
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptySection(OpenMoneyColors colors, String msg) {
    return GlassCard(
      padding: const EdgeInsets.all(12),
      child: Text(
        msg,
        style: TextStyle(fontSize: 12, color: colors.textSecondary),
      ),
    );
  }

  Widget _discriminationCard(
    OpenMoneyColors colors, {
    required String badge,
    required String title,
    String? subtitle,
    required String prevLabel,
    required String curLabel,
    required String discrimination,
    required VoidCallback onCopy,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      child: GlassCard(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: colors.accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    badge,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: colors.accent,
                    ),
                  ),
                ),
                Wrap(
                  spacing: 12,
                  children: [
                    Text(prevLabel,
                        style: TextStyle(
                            fontSize: 11.5, color: colors.textSecondary)),
                    Text(curLabel,
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: colors.textPrimary)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
              ),
            ),
            if (subtitle != null)
              Text(
                subtitle,
                style: TextStyle(fontSize: 11, color: colors.textSecondary),
              ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: colors.bgSecondary.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      discrimination,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copiar discriminação',
                    icon: Icon(Icons.copy_rounded,
                        size: 16, color: colors.income),
                    onPressed: onCopy,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _simpleIncomeCard(
    OpenMoneyColors colors, {
    required String badge,
    required String title,
    required String value,
    String? detail,
    bool highlightWarning = false,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    badge,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: colors.accent,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                  if (detail != null)
                    Text(
                      detail,
                      style: TextStyle(
                        fontSize: 11,
                        color: highlightWarning
                            ? colors.warning
                            : colors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: colors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
