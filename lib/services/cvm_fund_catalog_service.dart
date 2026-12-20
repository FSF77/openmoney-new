import 'dart:convert';
import 'platform_io.dart';

class CvmFundEntry {
  final String cnpj; // 14 dígitos
  final String name;
  final String classification;
  final String taxRegime; // 'longoPrazo' | 'curtoPrazo' | 'acoes'
  final double quotaValue;
  final String quotaDate; // YYYY-MM-DD

  const CvmFundEntry({
    required this.cnpj,
    required this.name,
    required this.classification,
    required this.taxRegime,
    required this.quotaValue,
    required this.quotaDate,
  });

  String get formattedCnpj => CvmFundCatalogService.formatCnpj(cnpj);

  String get shortAlias {
    final words = name
        .replaceAll(
            RegExp(r'\b(FUNDO DE INVESTIMENTO|FINANCEIRO|RESPONSABILIDADE LIMITADA|CLASSE|FIF|FIC|FI)\b',
                caseSensitive: false),
            '')
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(3)
        .toList();
    if (words.isEmpty) {
      return cnpj.length >= 8 ? 'F-${cnpj.substring(0, 8)}' : 'FUNDO';
    }
    return words.join(' ').toUpperCase();
  }
}

class CvmFundCatalogService {
  CvmFundCatalogService._();
  static final CvmFundCatalogService instance = CvmFundCatalogService._();

  static const String catalogUrl =
      'https://raw.githubusercontent.com/FSF77/openmoney-new/funds-data/funds_cvm.json';

  List<CvmFundEntry>? _cachedFunds;
  String? _cachedUpdatedAt;
  String? _cachedEtag;

  String? get cachedUpdatedAt => _cachedUpdatedAt;

  static String normalizeCnpj(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return '';
    return digits.length >= 14 ? digits.substring(0, 14) : digits.padLeft(14, '0');
  }

  static String formatCnpj(String raw) {
    final d = normalizeCnpj(raw);
    if (d.length != 14) return raw;
    return '${d.substring(0, 2)}.${d.substring(2, 5)}.${d.substring(5, 8)}/${d.substring(8, 12)}-${d.substring(12, 14)}';
  }

  static String _foldAccents(String s) {
    const map = <String, String>{
      'á': 'a', 'à': 'a', 'ã': 'a', 'â': 'a', 'ä': 'a',
      'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
      'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i',
      'ó': 'o', 'ò': 'o', 'õ': 'o', 'ô': 'o', 'ö': 'o',
      'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u',
      'ç': 'c',
    };
    final lower = s.toLowerCase();
    final buf = StringBuffer();
    for (int i = 0; i < lower.length; i++) {
      final ch = lower[i];
      buf.write(map[ch] ?? ch);
    }
    return buf.toString();
  }

  static ({String updatedAt, List<CvmFundEntry> funds}) parseCatalogJson(
    String body,
  ) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map) {
        return (updatedAt: '', funds: const <CvmFundEntry>[]);
      }
      final updatedAt = (decoded['updatedAt'] ?? '').toString().trim();
      final rawList = decoded['funds'];
      if (rawList is! List) {
        return (updatedAt: updatedAt, funds: const <CvmFundEntry>[]);
      }
      final out = <CvmFundEntry>[];
      for (final item in rawList) {
        if (item is! List || item.length < 6) continue;
        final cnpj = normalizeCnpj(item[0]?.toString() ?? '');
        final name = (item[1]?.toString() ?? '').trim();
        if (cnpj.length != 14 || name.isEmpty) continue;
        final classification = (item[2]?.toString() ?? '').trim();
        final taxRegime = (item[3]?.toString() ?? 'longoPrazo').trim();
        final quotaValue = (item[4] as num?)?.toDouble() ?? 0.0;
        final quotaDate = (item[5]?.toString() ?? '').trim();
        out.add(CvmFundEntry(
          cnpj: cnpj,
          name: name,
          classification: classification.isNotEmpty ? classification : 'Multimercado',
          taxRegime: taxRegime.isNotEmpty ? taxRegime : 'longoPrazo',
          quotaValue: quotaValue,
          quotaDate: quotaDate,
        ));
      }
      return (updatedAt: updatedAt, funds: out);
    } catch (_) {
      return (updatedAt: '', funds: const <CvmFundEntry>[]);
    }
  }

  Future<List<CvmFundEntry>> getCatalog({bool force = false}) async {
    if (!force && _cachedFunds != null && _cachedFunds!.isNotEmpty) {
      return _cachedFunds!;
    }
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 12);
    try {
      return await () async {
        final req = await client.getUrl(Uri.parse(catalogUrl));
        req.headers.set('User-Agent', 'OpenMoney-App/1.0');
        req.headers.set('Accept', 'application/json');
        if (!force && _cachedEtag != null && _cachedEtag!.isNotEmpty) {
          req.headers.set('If-None-Match', _cachedEtag!);
        }
        final res = await req.close();
        if (res.statusCode == 304 && _cachedFunds != null) {
          return _cachedFunds!;
        }
        if (res.statusCode < 200 || res.statusCode >= 300) {
          return _cachedFunds ?? const <CvmFundEntry>[];
        }
        final etag = res.headers.value('etag');
        final buf = <int>[];
        await for (final chunk in res) {
          buf.addAll(chunk);
        }
        final body = utf8.decode(buf, allowMalformed: true);
        final parsed = parseCatalogJson(body);
        if (parsed.funds.isNotEmpty) {
          _cachedFunds = parsed.funds;
          _cachedUpdatedAt = parsed.updatedAt;
          if (etag != null && etag.isNotEmpty) _cachedEtag = etag;
        }
        return _cachedFunds ?? const <CvmFundEntry>[];
      }().timeout(const Duration(seconds: 15));
    } catch (_) {
      return _cachedFunds ?? const <CvmFundEntry>[];
    } finally {
      client.close(force: true);
    }
  }

  static bool isLikelyPensionFund(CvmFundEntry entry) {
    final norm = _foldAccents(entry.name);
    return RegExp(r'\b(prev|previd|previdenc\w*|pgbl|vgbl|aposent\w*)\b')
            .hasMatch(norm) ||
        norm.contains('previd');
  }

  List<CvmFundEntry> search(
    List<CvmFundEntry> catalog,
    String query, {
    int limit = 40,
    bool preferPension = false,
  }) {
    final q = _foldAccents(query.trim());
    final digits = query.replaceAll(RegExp(r'\D'), '');
    if (q.isEmpty && digits.isEmpty) {
      if (preferPension) {
        final prevOnly =
            catalog.where(isLikelyPensionFund).take(limit).toList();
        if (prevOnly.isNotEmpty) return prevOnly;
      }
      return catalog.take(limit).toList();
    }
    final tokens = q.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    final out = <CvmFundEntry>[];
    final maxScan = preferPension ? limit * 4 : limit;
    for (final entry in catalog) {
      if (digits.isNotEmpty && entry.cnpj.contains(digits)) {
        out.add(entry);
      } else if (tokens.isNotEmpty) {
        final normName = _foldAccents(entry.name);
        final normCls = _foldAccents(entry.classification);
        final matchesAll = tokens.every(
          (t) => normName.contains(t) || normCls.contains(t),
        );
        if (matchesAll) out.add(entry);
      }
      if (out.length >= maxScan) break;
    }
    if (preferPension && out.length > 1) {
      out.sort((a, b) {
        final pa = isLikelyPensionFund(a) ? 1 : 0;
        final pb = isLikelyPensionFund(b) ? 1 : 0;
        return pb.compareTo(pa);
      });
    }
    return out.length > limit ? out.sublist(0, limit) : out;
  }
}
