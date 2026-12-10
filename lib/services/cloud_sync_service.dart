import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'audit_log_manager.dart';
import 'platform_io.dart';

enum CloudSyncState {
  disconnected,
  connecting,
  synced,
  syncing,
  conflict,
  error,
}

class CloudBackupInfo {
  final String id;
  final String backupDate;
  final int revision;
  final String createdAt;
  final int sizeBytes;

  const CloudBackupInfo({
    required this.id,
    required this.backupDate,
    required this.revision,
    required this.createdAt,
    required this.sizeBytes,
  });

  factory CloudBackupInfo.fromJson(Map<String, dynamic> json) {
    return CloudBackupInfo(
      id: (json['id'] ?? '').toString(),
      backupDate: (json['backup_date'] ?? json['backupDate'] ?? '').toString(),
      revision: (json['revision'] as num?)?.toInt() ?? 1,
      createdAt: (json['created_at'] ?? json['createdAt'] ?? '').toString(),
      sizeBytes: (json['size_bytes'] as num?)?.toInt() ?? 0,
    );
  }

  String get formattedSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class CloudDatabaseSnapshot {
  final Map<String, dynamic> payload;
  final Map<String, dynamic> preferences;
  final int revision;
  final int syncSeq;
  final int snapshotSeq;
  final String updatedAt;

  const CloudDatabaseSnapshot({
    required this.payload,
    required this.preferences,
    required this.revision,
    int? syncSeq,
    int? snapshotSeq,
    required this.updatedAt,
  })  : syncSeq = syncSeq ?? revision,
        snapshotSeq = snapshotSeq ?? revision;
}

class SavedCloudAccount {
  final String userId;
  final String email;
  final String name;
  final String authToken;
  final String apiBaseUrl;
  final int revision;
  final String? lastSyncedAt;

  const SavedCloudAccount({
    required this.userId,
    required this.email,
    required this.name,
    required this.authToken,
    required this.apiBaseUrl,
    required this.revision,
    this.lastSyncedAt,
  });

  Map<String, dynamic> toJson() => {
        'userId': userId,
        'email': email,
        'name': name,
        'authToken': authToken,
        'apiBaseUrl': apiBaseUrl,
        'revision': revision,
        if (lastSyncedAt != null) 'lastSyncedAt': lastSyncedAt,
      };

  factory SavedCloudAccount.fromJson(Map<String, dynamic> json) {
    return SavedCloudAccount(
      userId: (json['userId'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      authToken: (json['authToken'] ?? '').toString(),
      apiBaseUrl: (json['apiBaseUrl'] ?? '').toString(),
      revision: (json['revision'] as num?)?.toInt() ?? 1,
      lastSyncedAt: json['lastSyncedAt']?.toString(),
    );
  }
}

class CloudSyncService extends ChangeNotifier {
  CloudSyncService._();
  static final CloudSyncService instance = CloudSyncService._();

  static const String defaultApiBaseUrl = 'https://openmoney.app.br';
  static const String _kWebSessionKey = 'openmoney_cloud_session_v1';
  static const String _kWebSavedAccountsKey =
      'openmoney_cloud_saved_accounts_v1';

  String _apiBaseUrl = '';
  String _authToken = '';
  String _userId = '';
  String _userEmail = '';
  String _userName = '';
  int _revision = 0;
  DateTime? _lastSyncedAt;
  String? _lastError;
  CloudSyncState _state = CloudSyncState.disconnected;
  int _pendingOutboxCount = 0;
  bool _sessionExpired = false;
  bool _isRefreshingSession = false;
  bool _webOfflineGuestMode = false;
  bool _webAuthFlowInProgress = false;
  Future<bool>? _inFlightPush;
  final List<SavedCloudAccount> _savedAccounts = <SavedCloudAccount>[];

  String get apiBaseUrl =>
      _apiBaseUrl.isNotEmpty ? _apiBaseUrl : (kIsWeb ? '' : defaultApiBaseUrl);
  String get authToken => _authToken;
  String get userId => _userId;
  String get userEmail => _userEmail;
  String get userName => _userName;
  int get revision => _revision;
  int get pendingOutboxCount => _pendingOutboxCount;
  bool get isSessionExpired => _sessionExpired;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  String? get lastError => _lastError;
  CloudSyncState get state => _state;
  bool get isAuthenticated => _authToken.isNotEmpty && _userId.isNotEmpty;
  bool get isWebOfflineGuestMode => _webOfflineGuestMode;
  bool get isWebAuthFlowInProgress => _webAuthFlowInProgress;
  List<SavedCloudAccount> get savedAccounts =>
      List.unmodifiable(_savedAccounts);

  void markSessionExpired({String? error}) {
    _sessionExpired = true;
    _state = CloudSyncState.error;
    _lastError = error ?? 'Sessão expirada. Reconecte sua conta Cloud.';
    notifyListeners();
  }

  /// Decodifica a claim `exp` de um token JWT sem dependências externas.
  static DateTime? parseJwtExpiration(String token) {
    final trimmed = token.trim();
    if (trimmed.isEmpty) return null;
    final parts = trimmed.split('.');
    if (parts.length != 3) return null;
    try {
      final normalized = base64Url.normalize(parts[1]);
      final decoded = utf8.decode(base64Url.decode(normalized));
      final json = jsonDecode(decoded);
      if (json is! Map<String, dynamic>) return null;
      final exp = json['exp'];
      if (exp is num && exp > 0) {
        return DateTime.fromMillisecondsSinceEpoch(
          exp.toInt() * 1000,
          isUtc: true,
        );
      }
    } catch (_) {}
    return null;
  }

  /// Renova silenciosamente o JWT quando restarem menos de [renewThreshold] dias.
  Future<bool> refreshSessionIfNeeded({
    Duration renewThreshold = const Duration(days: 60),
    DateTime? now,
  }) async {
    if (!isAuthenticated || _sessionExpired || !webIsOnline()) {
      return false;
    }

    final exp = parseJwtExpiration(_authToken);
    final current = (now ?? DateTime.now()).toUtc();
    if (exp != null) {
      final remaining = exp.difference(current);
      if (remaining <= Duration.zero) {
        markSessionExpired();
        return false;
      }
      if (remaining > renewThreshold) {
        return true;
      }
    }

    if (_isRefreshingSession) return false;
    _isRefreshingSession = true;
    try {
      final reqUserId = _userId;
      final reqToken = _authToken;
      final res = await platformHttpRequest(
        method: 'POST',
        url: _endpoint('/api/auth/refresh'),
        headers: _headers(),
      );

      if (_userId != reqUserId || _authToken != reqToken) {
        return false;
      }

      if (res.statusCode == 401) {
        markSessionExpired();
        return false;
      }

      final decoded = _tryDecodeJson(res.body);
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          decoded != null &&
          decoded['token'] != null &&
          decoded['token'].toString().isNotEmpty) {
        _authToken = decoded['token'].toString();
        final user = decoded['user'];
        if (user is Map<String, dynamic>) {
          final email = (user['email'] ?? '').toString().trim();
          final name = (user['name'] ?? '').toString().trim();
          if (email.isNotEmpty) _userEmail = email;
          if (name.isNotEmpty) _userName = name;
        }
        _sessionExpired = false;
        _lastError = null;
        _upsertCurrentAccountToSavedList();
        if (kIsWeb) {
          exportSessionToConfig({});
        }
        notifyListeners();
        return true;
      }
      return false;
    } catch (_) {
      return false;
    } finally {
      _isRefreshingSession = false;
    }
  }

  void setWebAuthFlowInProgress(bool value) {
    if (_webAuthFlowInProgress == value) return;
    _webAuthFlowInProgress = value;
    notifyListeners();
  }

  void setSyncEngineStatus({
    required CloudSyncState state,
    int? revision,
    int pendingCount = 0,
    String? error,
  }) {
    _state = state;
    _pendingOutboxCount = pendingCount;
    if (revision != null && revision > 0) {
      _revision = revision;
    }
    if (state == CloudSyncState.synced) {
      _lastSyncedAt = DateTime.now();
      _sessionExpired = false;
      _lastError = null;
      _upsertCurrentAccountToSavedList();
    } else if (error != null && error.isNotEmpty) {
      _lastError = error;
    }
    notifyListeners();
  }

  String get resolvedBaseUrl {
    final trimmed = _apiBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (trimmed.isNotEmpty) return trimmed;
    if (kIsWeb) {
      final origin = webWindowOrigin().trim().replaceAll(RegExp(r'/+$'), '');
      return origin;
    }
    return defaultApiBaseUrl;
  }

  String get statusLabel {
    if (!isAuthenticated) {
      return _webOfflineGuestMode ? 'Modo Local (Navegador)' : 'Desconectado';
    }
    if (_sessionExpired) {
      return _pendingOutboxCount > 0
          ? 'Sessão expirada ($_pendingOutboxCount na fila)'
          : 'Sessão expirada · Reconectar';
    }
    switch (_state) {
      case CloudSyncState.disconnected:
        return 'Desconectado';
      case CloudSyncState.connecting:
        return 'Conectando...';
      case CloudSyncState.syncing:
        return _pendingOutboxCount > 0
            ? 'Sincronizando ($_pendingOutboxCount)...'
            : 'Sincronizando...';
      case CloudSyncState.synced:
        return 'Tempo Real (r$_revision)';
      case CloudSyncState.conflict:
        return 'Sincronizando...';
      case CloudSyncState.error:
        return _pendingOutboxCount > 0
            ? 'Offline ($_pendingOutboxCount na fila)'
            : 'Reconectando...';
    }
  }

  /// Inicializa a sessão a partir da configuração salva (Desktop/Mobile ou Web localStorage)
  void loadSessionFromConfig(Map<String, dynamic> cfg) {
    Map<String, dynamic> source = cfg;
    if (kIsWeb) {
      final raw = webLocalStorageGet(_kWebSessionKey);
      if (raw != null && raw.isNotEmpty) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) {
            source = decoded;
          }
        } catch (_) {}
      }
      final rawSaved = webLocalStorageGet(_kWebSavedAccountsKey);
      if (rawSaved != null && rawSaved.isNotEmpty) {
        try {
          final list = jsonDecode(rawSaved);
          if (list is List) {
            _savedAccounts
              ..clear()
              ..addAll(
                list
                    .whereType<Map>()
                    .map((m) =>
                        SavedCloudAccount.fromJson(Map<String, dynamic>.from(m)))
                    .where((a) => a.userId.isNotEmpty && a.authToken.isNotEmpty),
              );
          }
        } catch (_) {}
      }
    } else if (cfg['cloudSavedAccounts'] is List) {
      _savedAccounts
        ..clear()
        ..addAll(
          (cfg['cloudSavedAccounts'] as List)
              .whereType<Map>()
              .map((m) =>
                  SavedCloudAccount.fromJson(Map<String, dynamic>.from(m)))
              .where((a) => a.userId.isNotEmpty && a.authToken.isNotEmpty),
        );
    }

    final rawUrl = (source['cloudApiBaseUrl'] as String?)?.trim();
    _apiBaseUrl = (rawUrl != null && rawUrl.isNotEmpty)
        ? rawUrl
        : (kIsWeb ? '' : defaultApiBaseUrl);
    _authToken = (source['cloudAuthToken'] as String?)?.trim() ?? '';
    _userId = (source['cloudUserId'] as String?)?.trim() ?? '';
    _userEmail = (source['cloudUserEmail'] as String?)?.trim() ?? '';
    _userName = (source['cloudUserName'] as String?)?.trim() ?? '';
    _revision = (source['cloudRevision'] as num?)?.toInt() ?? 0;
    final lastSyncStr = source['cloudLastSyncedAt'] as String?;
    if (lastSyncStr != null && lastSyncStr.isNotEmpty) {
      _lastSyncedAt = DateTime.tryParse(lastSyncStr);
    }

    if (isAuthenticated) {
      _sessionExpired = false;
      _state = CloudSyncState.synced;
      _upsertCurrentAccountToSavedList();
    } else {
      _sessionExpired = false;
      _state = CloudSyncState.disconnected;
    }
    notifyListeners();
  }

  void _upsertCurrentAccountToSavedList() {
    if (!isAuthenticated) return;
    final entry = SavedCloudAccount(
      userId: _userId,
      email: _userEmail,
      name: _userName,
      authToken: _authToken,
      apiBaseUrl: _apiBaseUrl,
      revision: _revision,
      lastSyncedAt: _lastSyncedAt?.toIso8601String(),
    );
    final idx = _savedAccounts.indexWhere(
      (a) =>
          a.userId == _userId ||
          (a.email.toLowerCase() == _userEmail.toLowerCase() &&
              a.apiBaseUrl == _apiBaseUrl),
    );
    if (idx >= 0) {
      _savedAccounts[idx] = entry;
    } else {
      _savedAccounts.insert(0, entry);
    }
    if (kIsWeb) {
      webLocalStorageSet(
        _kWebSavedAccountsKey,
        jsonEncode(_savedAccounts.map((e) => e.toJson()).toList()),
      );
    }
  }

  Map<String, dynamic> exportSessionToConfig(Map<String, dynamic> baseCfg) {
    _upsertCurrentAccountToSavedList();
    final cfg = Map<String, dynamic>.from(baseCfg);
    cfg['cloudApiBaseUrl'] = _apiBaseUrl;
    cfg['cloudAuthToken'] = _authToken;
    cfg['cloudUserId'] = _userId;
    cfg['cloudUserEmail'] = _userEmail;
    cfg['cloudUserName'] = _userName;
    cfg['cloudRevision'] = _revision;
    if (_lastSyncedAt != null) {
      cfg['cloudLastSyncedAt'] = _lastSyncedAt!.toIso8601String();
    }
    cfg['cloudSavedAccounts'] = _savedAccounts.map((e) => e.toJson()).toList();
    if (kIsWeb) {
      webLocalStorageSet(_kWebSessionKey, jsonEncode(cfg));
      webLocalStorageSet(
        _kWebSavedAccountsKey,
        jsonEncode(_savedAccounts.map((e) => e.toJson()).toList()),
      );
    }
    return cfg;
  }

  /// Alterna imediatamente para outra conta/base salva
  void switchToSavedAccount(SavedCloudAccount acc) {
    _apiBaseUrl = acc.apiBaseUrl;
    _authToken = acc.authToken;
    _userId = acc.userId;
    _userEmail = acc.email;
    _userName = acc.name;
    _revision = acc.revision;
    _lastSyncedAt =
        acc.lastSyncedAt != null ? DateTime.tryParse(acc.lastSyncedAt!) : null;
    _webOfflineGuestMode = false;
    _sessionExpired = false;
    _state = CloudSyncState.synced;
    _lastError = null;
    exportSessionToConfig({});
    notifyListeners();
  }

  /// Remove uma conta da lista de alternância rápida
  void removeSavedAccount(String userIdToRemove) {
    _savedAccounts.removeWhere((a) => a.userId == userIdToRemove);
    if (kIsWeb) {
      webLocalStorageSet(
        _kWebSavedAccountsKey,
        jsonEncode(_savedAccounts.map((e) => e.toJson()).toList()),
      );
    }
    if (_userId == userIdToRemove) {
      if (_savedAccounts.isNotEmpty) {
        switchToSavedAccount(_savedAccounts.first);
      } else {
        logout();
      }
    } else {
      notifyListeners();
    }
  }

  /// Desconecta e remove todas as contas salvas no dispositivo
  void removeAllSavedAccounts() {
    _savedAccounts.clear();
    if (kIsWeb) {
      webLocalStorageRemove(_kWebSavedAccountsKey);
    }
    logout();
  }

  void enableWebOfflineGuestMode() {
    _webOfflineGuestMode = true;
    notifyListeners();
  }

  void setApiBaseUrl(String url) {
    _apiBaseUrl = url.trim().replaceAll(RegExp(r'/+$'), '');
    notifyListeners();
  }

  Map<String, String> _headers() {
    return <String, String>{
      'Content-Type': 'application/json; charset=utf-8',
      if (_authToken.isNotEmpty) 'Authorization': 'Bearer $_authToken',
    };
  }

  String _endpoint(String path, {String? customBaseUrl}) {
    final base = (customBaseUrl != null && customBaseUrl.trim().isNotEmpty)
        ? customBaseUrl.trim().replaceAll(RegExp(r'/+$'), '')
        : resolvedBaseUrl;
    if (base.isEmpty) return path;
    return '$base$path';
  }

  Future<({bool ok, String? error})> login({
    required String email,
    required String password,
    String? customApiUrl,
  }) async {
    if (customApiUrl != null) {
      _apiBaseUrl = customApiUrl.trim().replaceAll(RegExp(r'/+$'), '');
    }
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty || password.isEmpty) {
      return (ok: false, error: 'Informe seu e-mail e senha.');
    }
    if (!kIsWeb && resolvedBaseUrl.isEmpty) {
      return (
        ok: false,
        error: 'Informe a URL do seu servidor Cloudflare Pages (ex: https://openmoney.seudominio.com.br).',
      );
    }

    _state = CloudSyncState.connecting;
    _lastError = null;
    notifyListeners();

    try {
      final res = await platformHttpRequest(
        method: 'POST',
        url: _endpoint('/api/auth/login'),
        headers: _headers(),
        body: jsonEncode({
          'email': cleanEmail,
          'password': password,
        }),
      );

      final decoded = _tryDecodeJson(res.body);
      if (res.statusCode >= 200 && res.statusCode < 300 && decoded != null) {
        _authToken = (decoded['token'] ?? '').toString();
        final user = decoded['user'] as Map<String, dynamic>? ?? {};
        _userId = (user['id'] ?? '').toString();
        _userEmail = (user['email'] ?? cleanEmail).toString();
        _userName = (user['name'] ?? '').toString();
        _revision = (decoded['revision'] as num?)?.toInt() ?? 0;
        _webOfflineGuestMode = false;
        _sessionExpired = false;
        _state = CloudSyncState.synced;
        _lastError = null;
        _upsertCurrentAccountToSavedList();
        if (kIsWeb) {
          exportSessionToConfig({});
        }
        notifyListeners();
        return (ok: true, error: null);
      }

      final errMsg = (decoded?['error'] ??
              'Falha na autenticação (HTTP ${res.statusCode}).')
          .toString();
      _state = CloudSyncState.disconnected;
      _lastError = errMsg;
      notifyListeners();
      return (ok: false, error: errMsg);
    } catch (e) {
      const msg =
          'Não foi possível conectar ao servidor Cloudflare. Verifique a URL ou sua conexão.';
      _state = CloudSyncState.error;
      _lastError = msg;
      notifyListeners();
      return (ok: false, error: msg);
    }
  }

  /// Etapa 1 do Cadastro: valida dados e solicita envio do token de 6 dígitos para o e-mail
  Future<({bool ok, String? error, String? message})> requestRegister({
    required String name,
    required String email,
    required String password,
    String? inviteCode,
    String? customApiUrl,
    Map<String, dynamic>? initialPayload,
  }) async {
    if (customApiUrl != null) {
      _apiBaseUrl = customApiUrl.trim().replaceAll(RegExp(r'/+$'), '');
    }
    final cleanEmail = email.trim().toLowerCase();
    final cleanName = name.trim();
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      return (
        ok: false,
        error: 'Informe um endereço de e-mail válido.',
        message: null,
      );
    }
    if (password.length < 8) {
      return (
        ok: false,
        error: 'A senha deve ter pelo menos 8 caracteres para sua segurança.',
        message: null,
      );
    }
    if (!kIsWeb && resolvedBaseUrl.isEmpty) {
      return (
        ok: false,
        error: 'Informe a URL do seu servidor Cloudflare Pages.',
        message: null,
      );
    }

    try {
      final res = await platformHttpRequest(
        method: 'POST',
        url: _endpoint('/api/auth/register-request'),
        headers: _headers(),
        body: jsonEncode({
          'name': cleanName,
          'email': cleanEmail,
          'password': password,
          if (inviteCode != null && inviteCode.trim().isNotEmpty)
            'inviteCode': inviteCode.trim(),
          if (initialPayload != null) 'initialPayload': initialPayload,
        }),
      );

      final decoded = _tryDecodeJson(res.body);
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          decoded != null &&
          decoded['ok'] == true) {
        return (
          ok: true,
          error: null,
          message: decoded['message']?.toString() ??
              'Código de confirmação enviado para o seu e-mail!',
        );
      }

      final errMsg = (decoded?['error'] ??
              'Erro ao solicitar cadastro (HTTP ${res.statusCode}).')
          .toString();
      return (ok: false, error: errMsg, message: null);
    } catch (e) {
      return (
        ok: false,
        error: 'Não foi possível conectar ao servidor. Verifique sua conexão.',
        message: null,
      );
    }
  }

  /// Etapa 2 do Cadastro: valida o token de 6 dígitos e ativa a conta com login automático
  Future<({bool ok, String? error})> confirmRegister({
    required String email,
    required String code,
    String? customApiUrl,
  }) async {
    if (customApiUrl != null) {
      _apiBaseUrl = customApiUrl.trim().replaceAll(RegExp(r'/+$'), '');
    }
    final cleanEmail = email.trim().toLowerCase();
    final cleanCode = code.trim();
    if (cleanCode.length != 6) {
      return (
        ok: false,
        error: 'O código de confirmação deve ter exatamente 6 dígitos.',
      );
    }

    _state = CloudSyncState.connecting;
    _lastError = null;
    notifyListeners();

    try {
      final res = await platformHttpRequest(
        method: 'POST',
        url: _endpoint('/api/auth/register-confirm'),
        headers: _headers(),
        body: jsonEncode({
          'email': cleanEmail,
          'code': cleanCode,
        }),
      );

      final decoded = _tryDecodeJson(res.body);
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          decoded != null &&
          decoded['token'] != null) {
        _authToken = (decoded['token'] ?? '').toString();
        final user = decoded['user'] as Map<String, dynamic>? ?? {};
        _userId = (user['id'] ?? '').toString();
        _userEmail = (user['email'] ?? cleanEmail).toString();
        _userName = (user['name'] ?? '').toString();
        _revision = (decoded['revision'] as num?)?.toInt() ?? 1;
        _webOfflineGuestMode = false;
        _sessionExpired = false;
        _state = CloudSyncState.synced;
        _lastError = null;
        _upsertCurrentAccountToSavedList();
        if (kIsWeb) {
          exportSessionToConfig({});
        }
        notifyListeners();
        return (ok: true, error: null);
      }

      final errMsg =
          (decoded?['error'] ?? 'Código inválido ou expirado.').toString();
      _state = CloudSyncState.disconnected;
      _lastError = errMsg;
      notifyListeners();
      return (ok: false, error: errMsg);
    } catch (e) {
      const msg = 'Falha de comunicação com o servidor ao confirmar cadastro.';
      _state = CloudSyncState.error;
      _lastError = msg;
      notifyListeners();
      return (ok: false, error: msg);
    }
  }

  /// Etapa 1 da Troca de E-mail: envia código de 6 dígitos para o novo e-mail
  Future<({bool ok, String? error, String? message})> requestChangeEmail({
    required String newEmail,
    required String password,
  }) async {
    if (!isAuthenticated) {
      return (ok: false, error: 'Sessão não autenticada.', message: null);
    }
    final cleanEmail = newEmail.trim().toLowerCase();
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      return (
        ok: false,
        error: 'Informe um novo endereço de e-mail válido.',
        message: null,
      );
    }

    try {
      final res = await platformHttpRequest(
        method: 'POST',
        url: _endpoint('/api/auth/change-email-request'),
        headers: _headers(),
        body: jsonEncode({
          'newEmail': cleanEmail,
          'password': password,
        }),
      );

      final decoded = _tryDecodeJson(res.body);
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          decoded != null &&
          decoded['ok'] == true) {
        return (
          ok: true,
          error: null,
          message: decoded['message']?.toString() ??
              'Código enviado para o novo e-mail!',
        );
      }

      final errMsg = (decoded?['error'] ??
              'Erro ao solicitar troca de e-mail (${res.statusCode}).')
          .toString();
      return (ok: false, error: errMsg, message: null);
    } catch (e) {
      return (
        ok: false,
        error: 'Falha de comunicação com o servidor.',
        message: null,
      );
    }
  }

  /// Etapa 2 da Troca de E-mail: valida o código e efetiva a alteração do e-mail
  Future<({bool ok, String? error})> confirmChangeEmail({
    required String newEmail,
    required String code,
  }) async {
    if (!isAuthenticated) {
      return (ok: false, error: 'Sessão não autenticada.');
    }
    final cleanEmail = newEmail.trim().toLowerCase();
    final cleanCode = code.trim();
    if (cleanCode.length != 6) {
      return (
        ok: false,
        error: 'O código de confirmação deve ter exatamente 6 dígitos.',
      );
    }

    try {
      final res = await platformHttpRequest(
        method: 'POST',
        url: _endpoint('/api/auth/change-email-confirm'),
        headers: _headers(),
        body: jsonEncode({
          'newEmail': cleanEmail,
          'code': cleanCode,
        }),
      );

      final decoded = _tryDecodeJson(res.body);
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          decoded != null &&
          decoded['ok'] == true) {
        if (decoded['token'] != null) {
          _authToken = decoded['token'].toString();
        }
        _userEmail = cleanEmail;
        _upsertCurrentAccountToSavedList();
        if (kIsWeb) {
          exportSessionToConfig({});
        }
        notifyListeners();
        return (ok: true, error: null);
      }

      final errMsg =
          (decoded?['error'] ?? 'Código inválido ou expirado.').toString();
      return (ok: false, error: errMsg);
    } catch (e) {
      return (
        ok: false,
        error: 'Falha de comunicação ao confirmar alteração de e-mail.',
      );
    }
  }

  Future<({bool ok, String? error})> register({
    required String name,
    required String email,
    required String password,
    String? inviteCode,
    String? customApiUrl,
    Map<String, dynamic>? initialPayload,
  }) async {
    if (customApiUrl != null) {
      _apiBaseUrl = customApiUrl.trim().replaceAll(RegExp(r'/+$'), '');
    }
    final cleanEmail = email.trim().toLowerCase();
    final cleanName = name.trim();
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      return (ok: false, error: 'Informe um endereço de e-mail válido.');
    }
    if (password.length < 8) {
      return (
        ok: false,
        error: 'A senha deve ter pelo menos 8 caracteres para sua segurança.',
      );
    }
    if (!kIsWeb && resolvedBaseUrl.isEmpty) {
      return (
        ok: false,
        error: 'Informe a URL do seu servidor Cloudflare Pages.',
      );
    }

    _state = CloudSyncState.connecting;
    _lastError = null;
    notifyListeners();

    try {
      final res = await platformHttpRequest(
        method: 'POST',
        url: _endpoint('/api/auth/register'),
        headers: _headers(),
        body: jsonEncode({
          'name': cleanName,
          'email': cleanEmail,
          'password': password,
          if (inviteCode != null && inviteCode.trim().isNotEmpty)
            'inviteCode': inviteCode.trim(),
          if (initialPayload != null) 'initialPayload': initialPayload,
        }),
      );

      final decoded = _tryDecodeJson(res.body);
      if (res.statusCode >= 200 && res.statusCode < 300 && decoded != null) {
        _authToken = (decoded['token'] ?? '').toString();
        final user = decoded['user'] as Map<String, dynamic>? ?? {};
        _userId = (user['id'] ?? '').toString();
        _userEmail = (user['email'] ?? cleanEmail).toString();
        _userName = (user['name'] ?? cleanName).toString();
        _revision = (decoded['revision'] as num?)?.toInt() ?? 1;
        _webOfflineGuestMode = false;
        _sessionExpired = false;
        _state = CloudSyncState.synced;
        _lastError = null;
        _upsertCurrentAccountToSavedList();
        if (kIsWeb) {
          exportSessionToConfig({});
        }
        notifyListeners();
        return (ok: true, error: null);
      }

      final errMsg =
          (decoded?['error'] ?? 'Erro ao criar conta (HTTP ${res.statusCode}).')
              .toString();
      _state = CloudSyncState.disconnected;
      _lastError = errMsg;
      notifyListeners();
      return (ok: false, error: errMsg);
    } catch (e) {
      const msg =
          'Não foi possível conectar ao servidor Cloudflare. Verifique a URL ou sua conexão.';
      _state = CloudSyncState.error;
      _lastError = msg;
      notifyListeners();
      return (ok: false, error: msg);
    }
  }

  Future<({bool ok, String? error})> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (!isAuthenticated) {
      return (ok: false, error: 'Sessão não autenticada.');
    }
    if (newPassword.length < 8) {
      return (ok: false, error: 'A nova senha deve ter no mínimo 8 caracteres.');
    }
    try {
      final res = await platformHttpRequest(
        method: 'POST',
        url: _endpoint('/api/auth/change-password'),
        headers: _headers(),
        body: jsonEncode({
          'currentPassword': currentPassword,
          'newPassword': newPassword,
        }),
      );
      final decoded = _tryDecodeJson(res.body);
      if (res.statusCode >= 200 && res.statusCode < 300) {
        return (ok: true, error: null);
      }
      return (
        ok: false,
        error: (decoded?['error'] ?? 'Falha ao alterar senha.').toString(),
      );
    } catch (_) {
      return (ok: false, error: 'Erro de conexão ao alterar senha.');
    }
  }

  Future<({bool ok, String? message, String? error})> requestPasswordResetCode({
    required String email,
    String? customApiUrl,
  }) async {
    if (customApiUrl != null) {
      _apiBaseUrl = customApiUrl.trim().replaceAll(RegExp(r'/+$'), '');
    }
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      return (ok: false, message: null, error: 'Informe um e-mail válido.');
    }
    try {
      final res = await platformHttpRequest(
        method: 'POST',
        url: _endpoint('/api/auth/forgot-password'),
        headers: const <String, String>{
          'Content-Type': 'application/json; charset=utf-8',
        },
        body: jsonEncode({'email': cleanEmail}),
      );
      final decoded = _tryDecodeJson(res.body);
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final msg = decoded?['message']?.toString() ??
            'Código de recuperação enviado para o seu e-mail!';
        return (ok: true, message: msg, error: null);
      }
      final errMsg = (decoded?['error'] ??
              'Falha ao solicitar código de recuperação.')
          .toString();
      return (ok: false, message: null, error: errMsg);
    } catch (e) {
      return (
        ok: false,
        message: null,
        error: 'Erro de conexão com o servidor. Verifique sua internet.',
      );
    }
  }

  Future<({bool ok, String? message, String? error})> resetPasswordWithCode({
    required String email,
    required String code,
    required String newPassword,
    String? customApiUrl,
  }) async {
    if (customApiUrl != null) {
      _apiBaseUrl = customApiUrl.trim().replaceAll(RegExp(r'/+$'), '');
    }
    final cleanEmail = email.trim().toLowerCase();
    final cleanCode = code.trim();
    if (cleanEmail.isEmpty || cleanCode.isEmpty) {
      return (
        ok: false,
        message: null,
        error: 'E-mail e código são obrigatórios.'
      );
    }
    if (newPassword.length < 8) {
      return (
        ok: false,
        message: null,
        error: 'A nova senha deve ter no mínimo 8 caracteres.'
      );
    }
    try {
      final res = await platformHttpRequest(
        method: 'POST',
        url: _endpoint('/api/auth/reset-password'),
        headers: const <String, String>{
          'Content-Type': 'application/json; charset=utf-8',
        },
        body: jsonEncode({
          'email': cleanEmail,
          'code': cleanCode,
          'newPassword': newPassword,
        }),
      );
      final decoded = _tryDecodeJson(res.body);
      if (res.statusCode >= 200 && res.statusCode < 300 && decoded != null) {
        _authToken = (decoded['token'] ?? '').toString();
        final user = decoded['user'] as Map<String, dynamic>? ?? {};
        _userId = (user['id'] ?? '').toString();
        _userEmail = (user['email'] ?? cleanEmail).toString();
        _userName = (user['name'] ?? '').toString();
        _revision = (decoded['revision'] as num?)?.toInt() ?? 0;
        _webOfflineGuestMode = false;
        _sessionExpired = false;
        _state = CloudSyncState.synced;
        _lastError = null;
        _upsertCurrentAccountToSavedList();
        if (kIsWeb) {
          exportSessionToConfig({});
        }
        notifyListeners();
        return (
          ok: true,
          message: decoded['message']?.toString() ??
              'Senha redefinida com sucesso!',
          error: null,
        );
      }
      final errMsg =
          (decoded?['error'] ?? 'Falha ao redefinir senha.').toString();
      return (ok: false, message: null, error: errMsg);
    } catch (_) {
      return (
        ok: false,
        message: null,
        error: 'Erro de conexão ao redefinir senha.'
      );
    }
  }

  void logout() {
    _authToken = '';
    _userId = '';
    _userEmail = '';
    _userName = '';
    _revision = 0;
    _lastSyncedAt = null;
    _lastError = null;
    _sessionExpired = false;
    _webOfflineGuestMode = false;
    _state = CloudSyncState.disconnected;
    if (kIsWeb) {
      webLocalStorageRemove(_kWebSessionKey);
    }
    notifyListeners();
  }

  /// Consulta rápida e leve da revisão remota na nuvem (sem payload de dados)
  Future<int?> checkRemoteRevision() async {
    if (!isAuthenticated) return null;
    try {
      final res = await platformHttpRequest(
        method: 'GET',
        url: _endpoint('/api/db/revision'),
        headers: {
          'Authorization': 'Bearer $_authToken',
          'Accept': 'application/json',
        },
      );
      if (res.statusCode == 401) {
        markSessionExpired();
        return null;
      }
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = _tryDecodeJson(res.body);
        if (decoded != null && decoded['revision'] is num) {
          return (decoded['revision'] as num).toInt();
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Baixa o openmoney.json (Schema v7) exclusivo do usuário autenticado via stream binário Gzip
  Future<CloudDatabaseSnapshot?> fetchDatabase() async {
    if (!isAuthenticated) return null;

    final reqUserId = _userId;
    final reqToken = _authToken;

    _state = CloudSyncState.syncing;
    _lastError = null;
    notifyListeners();

    try {
      final tzOffset = DateTime.now().timeZoneOffset.inMinutes;
      final res = await platformHttpBinaryRequest(
        method: 'GET',
        url: _endpoint('/api/db?format=binary&tzOffset=$tzOffset'),
        headers: {
          'Authorization': 'Bearer $reqToken',
          'Accept': 'application/octet-stream, application/json',
        },
      );

      // Se o usuário alternou de conta enquanto a requisição estava em trânsito, ignora resposta antiga
      if (_userId != reqUserId || _authToken != reqToken) {
        return null;
      }

      if (res.statusCode == 401) {
        markSessionExpired();
        return null;
      }

      final contentType = (res.headers['content-type'] ?? '').toLowerCase();

      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          contentType.contains('application/octet-stream')) {
        // Descomprime Gzip localmente no cliente (suporta bases de 12MB+ sem estourar CPU do Worker)
        final isGzip =
            (res.headers['x-openmoney-compression'] ?? '').toLowerCase() ==
                'gzip' ||
            (res.bodyBytes.length >= 2 &&
                res.bodyBytes[0] == 0x1f &&
                res.bodyBytes[1] == 0x8b);
        final rawBytes = (isGzip &&
                res.bodyBytes.length >= 2 &&
                res.bodyBytes[0] == 0x1f &&
                res.bodyBytes[1] == 0x8b)
            ? await platformGzipDecompress(res.bodyBytes)
            : res.bodyBytes;
        if (_userId != reqUserId || _authToken != reqToken) {
          return null;
        }
        final rawJson = utf8.decode(rawBytes, allowMalformed: true);
        final payloadMap = _tryDecodeJson(rawJson) ?? <String, dynamic>{};

        Map<String, dynamic> prefsMap = {};
        final prefsB64 = res.headers['x-openmoney-prefs'] ?? '';
        if (prefsB64.isNotEmpty) {
          try {
            String normalized = prefsB64.replaceAll('-', '+').replaceAll('_', '/');
            while (normalized.length % 4 != 0) {
              normalized += '=';
            }
            final prefsStr =
                utf8.decode(base64.decode(normalized), allowMalformed: true);
            prefsMap = _tryDecodeJson(prefsStr) ?? {};
          } catch (_) {}
        }

        final rev =
            int.tryParse(res.headers['x-openmoney-revision'] ?? '') ?? 1;
        final syncSeq =
            int.tryParse(res.headers['x-openmoney-sync-seq'] ?? '') ?? rev;
        final snapshotSeq =
            int.tryParse(res.headers['x-openmoney-snapshot-seq'] ?? '') ?? rev;
        final updatedAt = res.headers['x-openmoney-updated-at'] ?? '';

        _revision = syncSeq > rev ? syncSeq : rev;
        _lastSyncedAt = DateTime.now();
        _state = CloudSyncState.synced;
        _lastError = null;

        final payloadIsSuspiciousEmpty =
            (payloadMap['txs'] is! List ||
                (payloadMap['txs'] as List).isEmpty) &&
            _revision > 1;
        if (_userId.isNotEmpty &&
            payloadMap.isNotEmpty &&
            !payloadIsSuspiciousEmpty) {
          if (kIsWeb) {
            if (rawJson.length < 2000000) {
              webLocalStorageSet(
                'openmoney_web_cache_$_userId',
                jsonEncode({
                  'revision': _revision,
                  'payload': payloadMap,
                  'preferences': prefsMap,
                }),
              );
            } else {
              // Bases >2MB excedem a cota de 5MB do localStorage do navegador; mantemos apenas na nuvem/memória
              webLocalStorageRemove('openmoney_web_cache_$_userId');
            }
          } else {
            webLocalStorageSet(
              'openmoney_web_cache_$_userId',
              jsonEncode({
                'revision': _revision,
                'payload': payloadMap,
                'preferences': prefsMap,
              }),
            );
          }
          exportSessionToConfig({});
        } else if (payloadIsSuspiciousEmpty && _userId.isNotEmpty) {
          webLocalStorageRemove('openmoney_web_cache_$_userId');
        }

        notifyListeners();
        return CloudDatabaseSnapshot(
          payload: payloadMap,
          preferences: prefsMap,
          revision: rev,
          syncSeq: syncSeq,
          snapshotSeq: snapshotSeq,
          updatedAt: updatedAt,
        );
      }

      final bodyText = utf8.decode(res.bodyBytes, allowMalformed: true);
      final decoded = _tryDecodeJson(bodyText);
      if (res.statusCode >= 200 && res.statusCode < 300 && decoded != null) {
        final rawPayload = decoded['payload'];
        Map<String, dynamic> payloadMap = {};
        if (rawPayload is Map<String, dynamic>) {
          payloadMap = rawPayload;
        } else if (rawPayload is String && rawPayload.isNotEmpty) {
          final p = _tryDecodeJson(rawPayload);
          if (p != null) payloadMap = p;
        }

        final rawPrefs = decoded['preferences'];
        Map<String, dynamic> prefsMap = {};
        if (rawPrefs is Map<String, dynamic>) {
          prefsMap = rawPrefs;
        } else if (rawPrefs is String && rawPrefs.isNotEmpty) {
          final pr = _tryDecodeJson(rawPrefs);
          if (pr != null) prefsMap = pr;
        }

        final rev = (decoded['revision'] as num?)?.toInt() ?? 1;
        final syncSeq = (decoded['syncSeq'] as num?)?.toInt() ?? rev;
        final snapshotSeq = (decoded['snapshotSeq'] as num?)?.toInt() ?? rev;
        final updatedAt = (decoded['updatedAt'] ?? '').toString();

        _revision = syncSeq > rev ? syncSeq : rev;
        _lastSyncedAt = DateTime.now();
        _state = CloudSyncState.synced;
        _lastError = null;

        if (kIsWeb && _userId.isNotEmpty) {
          exportSessionToConfig({});
        }

        notifyListeners();
        return CloudDatabaseSnapshot(
          payload: payloadMap,
          preferences: prefsMap,
          revision: rev,
          syncSeq: syncSeq,
          snapshotSeq: snapshotSeq,
          updatedAt: updatedAt,
        );
      }

      _state = CloudSyncState.error;
      _lastError =
          (decoded?['error'] ?? 'Erro HTTP ${res.statusCode}').toString();
      notifyListeners();
    } catch (e) {
      if (_userId != reqUserId || _authToken != reqToken) {
        return null;
      }
      _state = CloudSyncState.error;
      _lastError = 'Sem conexão com a nuvem no momento.';
      notifyListeners();
    }

    // Fallback para o cache local do próprio usuário se estiver sem rede
    if (_userId == reqUserId && _userId.isNotEmpty) {
      final cachedRaw = webLocalStorageGet('openmoney_web_cache_$_userId');
      if (cachedRaw != null && cachedRaw.isNotEmpty) {
        final cached = _tryDecodeJson(cachedRaw);
        if (cached != null && cached['payload'] is Map<String, dynamic>) {
          final cachedPayload = cached['payload'] as Map<String, dynamic>;
          final cachedRev = (cached['revision'] as num?)?.toInt() ?? _revision;
          final effectiveRev = cachedRev > _revision ? cachedRev : _revision;
          final isSuspiciousEmpty =
              (cachedPayload['txs'] is! List ||
                  (cachedPayload['txs'] as List).isEmpty) &&
              effectiveRev > 1;
          if (!isSuspiciousEmpty) {
            return CloudDatabaseSnapshot(
              payload: cachedPayload,
              preferences:
                  (cached['preferences'] as Map<String, dynamic>?) ?? const {},
              revision: cachedRev,
              updatedAt: '',
            );
          }
        }
      }
    }

    return null;
  }

  /// Envia o openmoney.json (Schema v7) pré-comprimido em Gzip para a nuvem
  Future<bool> pushDatabase({
    required Map<String, dynamic> payload,
    required Map<String, dynamic> preferences,
    bool force = false,
    int? compactSeq,
  }) async {
    // Aguarda envio anterior caso exista, evitando gravações concorrentes no D1
    if (_inFlightPush != null) {
      try {
        await _inFlightPush;
      } catch (_) {}
    }

    final future = _executePushDatabase(
      payload: payload,
      preferences: preferences,
      force: force,
      compactSeq: compactSeq,
    );
    _inFlightPush = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightPush, future)) {
        _inFlightPush = null;
      }
    }
  }

  Future<bool> _executePushDatabase({
    required Map<String, dynamic> payload,
    required Map<String, dynamic> preferences,
    bool force = false,
    int? compactSeq,
  }) async {
    final reqUserId = _userId;
    final reqToken = _authToken;
    final effectiveRev = compactSeq ?? _revision;
    final txs = payload['txs'];
    final isEmptyTxs = txs is! List || txs.isEmpty;

    if (!force && isEmptyTxs && effectiveRev > 1 && reqUserId.isNotEmpty) {
      debugPrint(
        '[CloudSync] Anti-Wipe: bloqueado pushDatabase vazio não forçado (r$effectiveRev).',
      );
      return false;
    }

    final rawJson = jsonEncode(payload);

    if (reqUserId.isNotEmpty) {
      if (kIsWeb) {
        if (rawJson.length < 2000000) {
          webLocalStorageSet(
            'openmoney_web_cache_$reqUserId',
            jsonEncode({
              'revision': compactSeq ?? _revision,
              'payload': payload,
              'preferences': preferences,
            }),
          );
        } else {
          webLocalStorageRemove('openmoney_web_cache_$reqUserId');
        }
      } else {
        webLocalStorageSet(
          'openmoney_web_cache_$reqUserId',
          jsonEncode({
            'revision': compactSeq ?? _revision,
            'payload': payload,
            'preferences': preferences,
          }),
        );
      }
    } else if (kIsWeb && _webOfflineGuestMode) {
      if (rawJson.length < 2000000) {
        webLocalStorageSet(
          'openmoney_web_guest_db',
          jsonEncode({
            'payload': payload,
            'preferences': preferences,
          }),
        );
      }
      return true;
    }

    if (!isAuthenticated || reqUserId.isEmpty || reqToken.isEmpty) {
      return false;
    }

    if (compactSeq == null) {
      _state = CloudSyncState.syncing;
      notifyListeners();
    }

    try {
      final rawBytes = Uint8List.fromList(utf8.encode(rawJson));
      final compressedBytes = await platformGzipCompress(rawBytes);

      // Se o usuário alternou de conta durante a compressão Gzip, aborta o envio para não misturar bases!
      if (_userId != reqUserId || _authToken != reqToken) {
        return false;
      }

      final prefsB64 = base64Url
          .encode(utf8.encode(jsonEncode(preferences)))
          .replaceAll('=', '');

      final res = await platformHttpBinaryRequest(
        method: 'PUT',
        url: _endpoint('/api/db'),
        headers: {
          'Authorization': 'Bearer $reqToken',
          'Content-Type': 'application/octet-stream',
          'X-OpenMoney-Compression': 'gzip',
          'X-OpenMoney-Raw-Size': '${rawBytes.length}',
          'X-OpenMoney-Prefs': prefsB64,
          'X-OpenMoney-Base-Revision': '$_revision',
          'X-OpenMoney-Tz-Offset': '${DateTime.now().timeZoneOffset.inMinutes}',
          if (force) 'X-OpenMoney-Force': 'true',
          if (compactSeq != null) 'X-OpenMoney-Compact-Seq': '$compactSeq',
        },
        bodyBytes: compressedBytes,
      );

      if (_userId != reqUserId || _authToken != reqToken) {
        return false;
      }

      if (res.statusCode == 401) {
        markSessionExpired();
        return false;
      }

      String bodyText;
      if (res.bodyBytes.length >= 2 &&
          res.bodyBytes[0] == 0x1f &&
          res.bodyBytes[1] == 0x8b) {
        try {
          final decomp = await platformGzipDecompress(res.bodyBytes);
          bodyText = utf8.decode(decomp, allowMalformed: true);
        } catch (_) {
          bodyText = utf8.decode(res.bodyBytes, allowMalformed: true);
        }
      } else {
        bodyText = utf8.decode(res.bodyBytes, allowMalformed: true);
      }
      final decoded = _tryDecodeJson(bodyText);
      if (res.statusCode == 409) {
        _state = CloudSyncState.conflict;
        final sRev = decoded?['currentRevision'] ?? (_revision + 1);
        _lastError =
            decoded?['error']?.toString() ??
            'Existe uma versão mais recente na nuvem (r$sRev). Sincronize antes de sobrescrever.';
        notifyListeners();
        return false;
      }

      if (res.statusCode >= 200 && res.statusCode < 300) {
        final rev = (decoded?['revision'] as num?)?.toInt() ?? (_revision + 1);
        _revision = rev;
        _lastSyncedAt = DateTime.now();
        _state = CloudSyncState.synced;
        _lastError = null;
        if (kIsWeb) {
          exportSessionToConfig({});
        }
        notifyListeners();
        return true;
      }

      _state = CloudSyncState.error;
      _lastError =
          (decoded?['error'] ?? 'Falha ao salvar na nuvem (${res.statusCode})')
              .toString();
      notifyListeners();
      return false;
    } catch (e) {
      if (_userId != reqUserId || _authToken != reqToken) {
        return false;
      }
      _state = CloudSyncState.error;
      _lastError = 'Alterações salvas localmente (aguardando conexão).';
      notifyListeners();
      return false;
    }
  }

  /// Lista os backups automáticos armazenados na nuvem para este usuário
  Future<List<CloudBackupInfo>> listCloudBackups() async {
    if (!isAuthenticated) return const [];
    try {
      final tzOffset = DateTime.now().timeZoneOffset.inMinutes;
      final res = await platformHttpRequest(
        method: 'GET',
        url: _endpoint('/api/backups?tzOffset=$tzOffset'),
        headers: _headers(),
      );
      final decoded = _tryDecodeJson(res.body);
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          decoded != null &&
          decoded['backups'] is List) {
        return (decoded['backups'] as List)
            .whereType<Map>()
            .map((m) => CloudBackupInfo.fromJson(Map<String, dynamic>.from(m)))
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  /// Restaura um backup diário específico da nuvem para a conta do usuário
  Future<CloudDatabaseSnapshot?> restoreCloudBackup(String backupId) async {
    if (!isAuthenticated || backupId.isEmpty) return null;
    try {
      final res = await platformHttpRequest(
        method: 'POST',
        url: _endpoint('/api/backups/restore'),
        headers: _headers(),
        body: jsonEncode({'backupId': backupId}),
      );
      final decoded = _tryDecodeJson(res.body);
      if (res.statusCode >= 200 && res.statusCode < 300 && decoded != null) {
        return await fetchDatabase();
      }
      _lastError =
          (decoded?['error'] ?? 'Falha ao restaurar backup (${res.statusCode}).')
              .toString();
      notifyListeners();
    } catch (_) {
      _lastError = 'Erro de conexão ao restaurar backup.';
      notifyListeners();
    }
    return null;
  }

  /// Envia logs de auditoria e alterações para o banco online D1
  Future<bool> sendAuditLogs(List<AuditLogEntry> entries) async {
    if (!isAuthenticated || entries.isEmpty) return false;
    try {
      final res = await platformHttpRequest(
        method: 'POST',
        url: _endpoint('/api/audit-logs'),
        headers: _headers(),
        body: jsonEncode({
          'logs': entries.map((e) => e.toJson()).toList(),
        }),
      );
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  /// Busca os logs de auditoria gravados no banco online D1
  Future<List<AuditLogEntry>> fetchAuditLogs({int limit = 500}) async {
    if (!isAuthenticated) return const [];
    try {
      final res = await platformHttpRequest(
        method: 'GET',
        url: _endpoint('/api/audit-logs?limit=$limit'),
        headers: _headers(),
      );
      final decoded = _tryDecodeJson(res.body);
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          decoded != null &&
          decoded['logs'] is List) {
        return (decoded['logs'] as List)
            .whereType<Map>()
            .map((m) => AuditLogEntry.fromJson(Map<String, dynamic>.from(m)))
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  /// Exclui os dados da base na nuvem (ou a conta completa + base) após confirmação de segurança
  Future<({bool ok, bool deletedAccount, bool backupEmailed, String? error})>
      deleteCloudDatabase({
    required String confirmText,
    bool deleteFullAccount = false,
  }) async {
    if (!isAuthenticated) {
      return (
        ok: false,
        deletedAccount: false,
        backupEmailed: false,
        error: 'Sessão não autenticada.',
      );
    }
    if (confirmText.trim().toUpperCase() != 'EXCLUIR') {
      return (
        ok: false,
        deletedAccount: false,
        backupEmailed: false,
        error: 'Digite exatamente EXCLUIR para confirmar a exclusão.',
      );
    }

    try {
      final currentId = _userId;
      final res = await platformHttpRequest(
        method: 'POST',
        url: _endpoint('/api/db/delete'),
        headers: _headers(),
        body: jsonEncode({
          'confirm': 'EXCLUIR',
          'mode': deleteFullAccount ? 'full_account' : 'db_only',
        }),
      );
      final decoded = _tryDecodeJson(res.body);
      final backupEmailed = decoded?['backupEmailed'] == true;
      if (res.statusCode >= 200 && res.statusCode < 300 && decoded != null) {
        if (kIsWeb && currentId.isNotEmpty) {
          webLocalStorageRemove('openmoney_web_cache_$currentId');
        }
        if (deleteFullAccount) {
          removeSavedAccount(currentId);
          return (
            ok: true,
            deletedAccount: true,
            backupEmailed: backupEmailed,
            error: null,
          );
        } else {
          _revision = 1;
          _lastSyncedAt = DateTime.now();
          _state = CloudSyncState.synced;
          _lastError = null;
          _upsertCurrentAccountToSavedList();
          if (kIsWeb) {
            exportSessionToConfig({});
          }
          notifyListeners();
          return (
            ok: true,
            deletedAccount: false,
            backupEmailed: backupEmailed,
            error: null,
          );
        }
      }
      final err =
          (decoded?['error'] ?? 'Falha ao excluir base (HTTP ${res.statusCode}).')
              .toString();
      return (
        ok: false,
        deletedAccount: false,
        backupEmailed: false,
        error: err,
      );
    } catch (_) {
      return (
        ok: false,
        deletedAccount: false,
        backupEmailed: false,
        error: 'Erro de conexão com o servidor Cloudflare.',
      );
    }
  }

  Map<String, dynamic>? _tryDecodeJson(String raw) {
    if (raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return null;
  }

  /// Busca os tokens de acesso pessoal (MCP & API) cadastrados
  Future<List<Map<String, dynamic>>> fetchApiTokens() async {
    if (!isAuthenticated) return const [];
    try {
      final res = await platformHttpRequest(
        method: 'GET',
        url: _endpoint('/api/tokens'),
        headers: _headers(),
      );
      final decoded = _tryDecodeJson(res.body);
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          decoded != null &&
          decoded['tokens'] is List) {
        return (decoded['tokens'] as List)
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  /// Cria um novo token de acesso pessoal (MCP & API)
  Future<({bool ok, Map<String, dynamic>? tokenData, String? error})>
      createApiToken({
    required String name,
    String permissions = 'read_write',
  }) async {
    if (!isAuthenticated) {
      return (ok: false, tokenData: null, error: 'Sessão não autenticada.');
    }
    try {
      final res = await platformHttpRequest(
        method: 'POST',
        url: _endpoint('/api/tokens'),
        headers: _headers(),
        body: jsonEncode({
          'name': name.trim().isEmpty ? 'Token MCP' : name.trim(),
          'permissions': permissions,
        }),
      );
      final decoded = _tryDecodeJson(res.body);
      if (res.statusCode >= 200 && res.statusCode < 300 && decoded != null) {
        return (ok: true, tokenData: decoded, error: null);
      }
      return (
        ok: false,
        tokenData: null,
        error: (decoded?['error'] ??
                'Falha ao gerar token (HTTP ${res.statusCode}).')
            .toString(),
      );
    } catch (_) {
      return (
        ok: false,
        tokenData: null,
        error: 'Erro de conexão com o servidor.',
      );
    }
  }

  /// Exclui/revoga um token de acesso pessoal (MCP & API)
  Future<bool> deleteApiToken(String tokenId) async {
    if (!isAuthenticated || tokenId.isEmpty) return false;
    try {
      final res = await platformHttpRequest(
        method: 'DELETE',
        url: _endpoint('/api/tokens/$tokenId'),
        headers: _headers(),
      );
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  // ==========================================================================
  // MARK: - Chave-senha (Passkeys / WebAuthn / FIDO2)
  // ==========================================================================

  /// Busca as opções e desafio para registrar uma nova Chave-senha
  Future<({Map<String, dynamic>? options, String? error})> getPasskeyRegisterOptions({
    String? customApiUrl,
  }) async {
    if (!isAuthenticated) return (options: null, error: 'Sessão não autenticada.');
    try {
      final endpointUrl = _endpoint(
        '/api/auth/passkey/register-options',
        customBaseUrl: customApiUrl,
      );
      final res = await platformHttpRequest(
        method: 'POST',
        url: endpointUrl,
        headers: _headers(),
      );
      final decoded = _tryDecodeJson(res.body);
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          decoded != null &&
          decoded['ok'] == true) {
        return (
          options: Map<String, dynamic>.from(decoded['options'] as Map),
          error: null,
        );
      }
      if (res.statusCode == 404) {
        return (
          options: null,
          error:
              'Endpoint não encontrado no servidor ($endpointUrl - HTTP 404). O backend Cloudflare precisa ser publicado.',
        );
      }
      return (
        options: null,
        error: decoded?['error']?.toString() ??
            'Servidor retornou HTTP ${res.statusCode} ao solicitar opções de registro de Chave-senha.',
      );
    } catch (e) {
      return (options: null, error: 'Erro de conexão com o servidor: $e');
    }
  }

  /// Valida e conclui o registro da nova Chave-senha
  Future<({bool ok, String? message, String? error})> verifyPasskeyRegister({
    required String credentialId,
    required String clientDataJSON,
    required String attestationObject,
    required String publicKeySpki,
    String? deviceName,
    String? customApiUrl,
  }) async {
    if (!isAuthenticated) {
      return (ok: false, message: null, error: 'Sessão não autenticada.');
    }
    try {
      final res = await platformHttpRequest(
        method: 'POST',
        url: _endpoint(
          '/api/auth/passkey/register-verify',
          customBaseUrl: customApiUrl,
        ),
        headers: _headers(),
        body: jsonEncode({
          'credentialId': credentialId,
          'clientDataJSON': clientDataJSON,
          'attestationObject': attestationObject,
          'publicKeySpki': publicKeySpki,
          'deviceName': deviceName ?? 'Chave-senha',
        }),
      );
      final decoded = _tryDecodeJson(res.body);
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          decoded != null &&
          decoded['ok'] == true) {
        return (
          ok: true,
          message: decoded['message']?.toString(),
          error: null,
        );
      }
      return (
        ok: false,
        message: null,
        error: decoded?['error']?.toString() ??
            'Falha ao registrar Chave-senha (HTTP ${res.statusCode}).',
      );
    } catch (e) {
      return (ok: false, message: null, error: 'Erro de conexão: $e');
    }
  }

  /// Busca as opções e desafio para login com Chave-senha
  Future<({Map<String, dynamic>? options, String? error})> getPasskeyLoginOptions({
    String? email,
    String? customApiUrl,
  }) async {
    try {
      final endpointUrl = _endpoint(
        '/api/auth/passkey/login-options',
        customBaseUrl: customApiUrl,
      );
      final res = await platformHttpRequest(
        method: 'POST',
        url: endpointUrl,
        headers: _headers(),
        body: jsonEncode({'email': email?.trim() ?? ''}),
      );
      final decoded = _tryDecodeJson(res.body);
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          decoded != null &&
          decoded['ok'] == true) {
        return (
          options: Map<String, dynamic>.from(decoded['options'] as Map),
          error: null,
        );
      }
      if (res.statusCode == 404) {
        return (
          options: null,
          error:
              'Endpoint não encontrado no servidor ($endpointUrl - HTTP 404). O backend Cloudflare precisa ser publicado.',
        );
      }
      return (
        options: null,
        error: decoded?['error']?.toString() ??
            'Servidor retornou HTTP ${res.statusCode} ao solicitar Chave-senha.',
      );
    } catch (e) {
      return (options: null, error: 'Erro de conexão com o servidor: $e');
    }
  }

  /// Valida o login com Chave-senha e salva a sessão ativa
  Future<({bool ok, String? error})> verifyPasskeyLogin({
    required String credentialId,
    required String clientDataJSON,
    required String authenticatorData,
    required String signature,
    String? userHandle,
    String? sessionId,
    String? customApiUrl,
  }) async {
    try {
      final res = await platformHttpRequest(
        method: 'POST',
        url: _endpoint(
          '/api/auth/passkey/login-verify',
          customBaseUrl: customApiUrl,
        ),
        headers: _headers(),
        body: jsonEncode({
          'credentialId': credentialId,
          'clientDataJSON': clientDataJSON,
          'authenticatorData': authenticatorData,
          'signature': signature,
          'userHandle': userHandle,
          'sessionId': sessionId,
        }),
      );
      final decoded = _tryDecodeJson(res.body);
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          decoded != null &&
          decoded['ok'] == true) {
        final token = decoded['token'] as String;
        final user = decoded['user'] as Map<String, dynamic>;
        _apiBaseUrl = customApiUrl ?? _apiBaseUrl;
        _authToken = token;
        _userId = user['id'] as String;
        _userEmail = user['email'] as String;
        _userName = (user['name'] ?? '') as String;
        _revision = (decoded['revision'] as num?)?.toInt() ?? 1;
        _webOfflineGuestMode = false;
        _sessionExpired = false;
        _state = CloudSyncState.synced;
        _lastError = null;
        exportSessionToConfig({});
        notifyListeners();
        return (ok: true, error: null);
      }
      return (
        ok: false,
        error: decoded?['error']?.toString() ??
            'Chave-senha não autorizada (HTTP ${res.statusCode}).',
      );
    } catch (e) {
      return (ok: false, error: 'Erro de conexão: $e');
    }
  }

  /// Cria uma sessão temporária para login de desktop via navegador
  Future<({String? sessionId, String? error})> createPasskeyDesktopSession({
    String? customApiUrl,
  }) async {
    try {
      final res = await platformHttpRequest(
        method: 'POST',
        url: _endpoint(
          '/api/auth/passkey/desktop-session',
          customBaseUrl: customApiUrl,
        ),
        headers: _headers(),
      );
      final decoded = _tryDecodeJson(res.body);
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          decoded != null &&
          decoded['sessionId'] is String) {
        return (sessionId: decoded['sessionId'] as String, error: null);
      }
      if (res.statusCode == 404) {
        return (
          sessionId: null,
          error:
              'O servidor em $resolvedBaseUrl ainda não possui suporte a Chave-senha (HTTP 404). O backend Cloudflare precisa ser publicado.',
        );
      }
      final msg = decoded?['error']?.toString() ??
          'Falha no servidor ao criar sessão de Chave-senha (HTTP ${res.statusCode}).';
      return (sessionId: null, error: msg);
    } catch (e) {
      return (sessionId: null, error: 'Erro de conexão com o servidor: $e');
    }
  }

  /// Verifica se o login Desktop no navegador foi concluído com sucesso
  Future<({bool ok, String? message, String? error})> checkPasskeyDesktopSession({
    required String sessionId,
    String? customApiUrl,
  }) async {
    try {
      final res = await platformHttpRequest(
        method: 'GET',
        url: _endpoint(
          '/api/auth/passkey/desktop-session?sessionId=$sessionId',
          customBaseUrl: customApiUrl,
        ),
        headers: _headers(),
      );
      final decoded = _tryDecodeJson(res.body);
      if (res.statusCode >= 200 && res.statusCode < 300 && decoded != null) {
        if (decoded['status'] == 'completed' && decoded['token'] is String) {
          final token = decoded['token'] as String;
          final user = (decoded['user'] as Map<String, dynamic>?) ?? {};
          _apiBaseUrl = customApiUrl ?? _apiBaseUrl;
          _authToken = token;
          _userId = (user['id'] ?? '') as String;
          _userEmail = (user['email'] ?? '') as String;
          _userName = (user['name'] ?? '') as String;
          _revision = (decoded['revision'] as num?)?.toInt() ?? 1;
          _webOfflineGuestMode = false;
          _sessionExpired = false;
          _state = CloudSyncState.synced;
          _lastError = null;
          exportSessionToConfig({});
          notifyListeners();
          return (ok: true, message: null, error: null);
        }
        return (ok: false, message: 'pending', error: null);
      }
      return (ok: false, message: null, error: 'Sessão expirada.');
    } catch (e) {
      return (ok: false, message: null, error: 'Erro de conexão: $e');
    }
  }

  /// Lista as chaves-senha registradas do usuário logado
  Future<List<Map<String, dynamic>>> fetchPasskeys({
    String? customApiUrl,
  }) async {
    if (!isAuthenticated) return const [];
    try {
      final res = await platformHttpRequest(
        method: 'GET',
        url: _endpoint(
          '/api/auth/passkey/list',
          customBaseUrl: customApiUrl,
        ),
        headers: _headers(),
      );
      final decoded = _tryDecodeJson(res.body);
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          decoded != null &&
          decoded['passkeys'] is List) {
        return (decoded['passkeys'] as List)
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  /// Exclui uma chave-senha cadastrada
  Future<bool> deletePasskey(String passkeyId, {String? customApiUrl}) async {
    if (!isAuthenticated || passkeyId.isEmpty) return false;
    try {
      final res = await platformHttpRequest(
        method: 'DELETE',
        url: _endpoint(
          '/api/auth/passkey/$passkeyId',
          customBaseUrl: customApiUrl,
        ),
        headers: _headers(),
      );
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (_) {
      return false;
    }
  }
}
