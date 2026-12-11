import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/openmoney_models.dart';
import '../../services/cloud_sync_service.dart';
import '../../services/passkey_auth_service.dart';
import '../../services/sync_engine.dart';
import '../../store/money_store.dart';
import '../theme/liquid_glass.dart';

part 'cloud_account_connected_tab.dart';
part 'cloud_account_auth_tab.dart';
part 'cloud_sync_help_dialog.dart';

Future<void> showCloudAccountModal(
  BuildContext context,
  MoneyStore store,
) async {
  await showDialog(
    context: context,
    builder: (ctx) => _CloudAccountDialog(store: store),
  );
}

class _CloudAccountDialog extends StatefulWidget {
  final MoneyStore store;

  const _CloudAccountDialog({required this.store});

  @override
  State<_CloudAccountDialog> createState() => _CloudAccountDialogState();
}

class _CloudAccountDialogState extends State<_CloudAccountDialog> {
  final CloudSyncService _cloud = CloudSyncService.instance;

  bool _isRegisterMode = false;
  bool _registerStep2 = false;
  bool _isForgotMode = false;
  int _forgotStep = 1;
  bool _isBusy = false;
  bool _showPasswordChange = false;
  bool _showEmailChange = false;
  bool _changeEmailStep2 = false;
  bool _addingAnotherAccount = false;
  bool _registerWithBlankBase = true;
  bool _sortAccountsAscending = true;
  String? _statusMsg;
  bool _isError = false;
  List<CloudBackupInfo> _cloudBackups = const [];
  bool _loadingBackups = false;
  bool _showPasskeys = false;
  List<Map<String, dynamic>> _userPasskeys = const [];
  bool _loadingPasskeys = false;

  late final TextEditingController _serverCtrl;
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _resetCodeCtrl = TextEditingController();
  final _newForgotPassCtrl = TextEditingController();
  final _inviteCtrl = TextEditingController();
  final _curPassCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();
  final _registerCodeCtrl = TextEditingController();
  final _newEmailCtrl = TextEditingController();
  final _changeEmailPassCtrl = TextEditingController();
  final _changeEmailCodeCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final initialServer = _cloud.apiBaseUrl.isNotEmpty
        ? _cloud.apiBaseUrl
        : CloudSyncService.defaultApiBaseUrl;
    _serverCtrl = TextEditingController(text: initialServer);
    if (_cloud.isAuthenticated) {
      _loadCloudBackups();
      _loadPasskeys();
    }
  }

  @override
  void dispose() {
    _serverCtrl.dispose();
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _resetCodeCtrl.dispose();
    _newForgotPassCtrl.dispose();
    _inviteCtrl.dispose();
    _curPassCtrl.dispose();
    _newPassCtrl.dispose();
    _registerCodeCtrl.dispose();
    _newEmailCtrl.dispose();
    _changeEmailPassCtrl.dispose();
    _changeEmailCodeCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleRequestResetCode() async {
    final cleanEmail = _emailCtrl.text.trim();
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      setState(() {
        _isError = true;
        _statusMsg = 'Informe um e-mail válido para receber o código.';
      });
      return;
    }
    setState(() {
      _isBusy = true;
      _statusMsg = null;
      _isError = false;
    });
    try {
      final res = await _cloud.requestPasswordResetCode(
        email: cleanEmail,
        customApiUrl: _serverCtrl.text.trim().isEmpty ? null : _serverCtrl.text.trim(),
      );
      if (mounted) {
        if (res.ok) {
          setState(() {
            _forgotStep = 2;
            _statusMsg = res.message ?? 'Código enviado para seu e-mail!';
            _isError = false;
          });
        } else {
          setState(() {
            _isError = true;
            _statusMsg = res.error;
          });
        }
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _handleResetPasswordAndLogin() async {
    final cleanEmail = _emailCtrl.text.trim();
    final cleanCode = _resetCodeCtrl.text.trim();
    final newPass = _newForgotPassCtrl.text;

    if (cleanCode.isEmpty) {
      setState(() {
        _isError = true;
        _statusMsg = 'Informe o código de 6 dígitos recebido por e-mail.';
      });
      return;
    }
    if (newPass.length < 8) {
      setState(() {
        _isError = true;
        _statusMsg = 'A nova senha deve ter no mínimo 8 caracteres.';
      });
      return;
    }

    setState(() {
      _isBusy = true;
      _statusMsg = null;
      _isError = false;
    });

    try {
      final res = await _cloud.resetPasswordWithCode(
        email: cleanEmail,
        code: cleanCode,
        newPassword: newPass,
        customApiUrl: _serverCtrl.text.trim().isEmpty ? null : _serverCtrl.text.trim(),
      );
      if (mounted) {
        if (res.ok) {
          TextInput.finishAutofillContext(shouldSave: true);
          widget.store.saveCloudSessionToConfig();
          await widget.store.syncFromCloud();
          await _loadCloudBackups();
          setState(() {
            _isForgotMode = false;
            _forgotStep = 1;
            _addingAnotherAccount = false;
            _isError = false;
            _statusMsg = res.message ?? '✓ Senha redefinida e sincronizado!';
          });
        } else {
          setState(() {
            _isError = true;
            _statusMsg = res.error;
          });
        }
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _loadCloudBackups() async {
    setState(() => _loadingBackups = true);
    final list = await _cloud.listCloudBackups();
    if (mounted) {
      setState(() {
        _cloudBackups = list;
        _loadingBackups = false;
      });
    }
  }

  Future<void> _loadPasskeys() async {
    if (!_cloud.isAuthenticated) return;
    setState(() => _loadingPasskeys = true);
    final list = await _cloud.fetchPasskeys(
      customApiUrl:
          _serverCtrl.text.trim().isEmpty ? null : _serverCtrl.text.trim(),
    );
    if (mounted) {
      setState(() {
        _userPasskeys = list;
        _loadingPasskeys = false;
      });
    }
  }

  Future<void> _registerNewPasskey() async {
    final devName = kIsWeb
        ? 'Navegador Web'
        : 'Dispositivo';
    setState(() {
      _isBusy = true;
      _statusMsg = 'Aguardando validação biométrica no dispositivo...';
      _isError = false;
    });

    final res = await PasskeyAuthService.instance.registerPasskey(
      deviceName: devName,
      customApiUrl:
          _serverCtrl.text.trim().isEmpty ? null : _serverCtrl.text.trim(),
    );

    if (mounted) {
      setState(() {
        _isBusy = false;
        if (res.ok) {
          _statusMsg = res.message ?? '✓ Chave-senha cadastrada com sucesso!';
          _isError = false;
        } else {
          _statusMsg = res.error ?? 'Falha ao cadastrar Chave-senha.';
          _isError = true;
        }
      });
      await _loadPasskeys();
    }
  }

  Future<void> _deletePasskey(String id) async {
    final ok = await _cloud.deletePasskey(
      id,
      customApiUrl:
          _serverCtrl.text.trim().isEmpty ? null : _serverCtrl.text.trim(),
    );
    if (ok) {
      await _loadPasskeys();
    }
  }

  Future<void> _handlePasskeyLogin() async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _statusMsg = 'Aguardando validação por Chave-senha...';
      _isError = false;
    });

    final email = _emailCtrl.text.trim();
    final customUrl = _serverCtrl.text.trim();

    final res = await PasskeyAuthService.instance.loginWithPasskey(
      email: email.isNotEmpty ? email : null,
      customApiUrl: customUrl.isEmpty ? null : customUrl,
    );

    if (!mounted) return;
    setState(() => _isBusy = false);

    if (res.ok) {
      final wasWelcomeScreen = widget.store.showWelcomeScreen;
      widget.store.saveCloudSessionToConfig();
      await widget.store.syncFromCloud();
      await _loadCloudBackups();
      await _loadPasskeys();
      if (wasWelcomeScreen || widget.store.showWelcomeScreen) {
        widget.store.showWelcomeScreen = false;
        if (mounted) Navigator.of(context).pop();
        return;
      }
      if (mounted) {
        setState(() {
          _addingAnotherAccount = false;
          _statusMsg = '✓ Conectado com sucesso via Chave-senha!';
          _isError = false;
        });
      }
    } else if (res.error != null) {
      setState(() {
        _statusMsg = res.error;
        _isError = true;
      });
    }
  }

  Future<void> _handleRequestRegister() async {
    final name = _nameCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;
    if (email.isEmpty || !email.contains('@')) {
      setState(() {
        _isError = true;
        _statusMsg = 'Informe um endereço de e-mail válido.';
      });
      return;
    }
    if (password.length < 8) {
      setState(() {
        _isError = true;
        _statusMsg = 'A senha deve ter pelo menos 8 caracteres.';
      });
      return;
    }

    setState(() {
      _isBusy = true;
      _statusMsg = null;
      _isError = false;
    });

    final serverUrl = _serverCtrl.text.trim();
    final initialDb = _registerWithBlankBase
        ? Database(
            accounts: [
              Account(
                id: 'a1',
                name: 'Conta Corrente',
                type: 'Corrente',
                opening: 0,
              ),
            ],
            cats: List<CategoryItem>.from(kDefaultCats),
            txs: [],
            recs: [],
            budgets: {},
            v: 7,
          )
        : widget.store.db;

    final res = await _cloud.requestRegister(
      name: name,
      email: email,
      password: password,
      inviteCode: _inviteCtrl.text.trim(),
      customApiUrl: serverUrl.isEmpty ? null : serverUrl,
      initialPayload: initialDb.toJson(),
    );

    if (!mounted) return;
    setState(() {
      _isBusy = false;
      if (res.ok) {
        _registerStep2 = true;
        _isError = false;
        _statusMsg = res.message ?? 'Código de verificação enviado para o seu e-mail!';
      } else {
        _isError = true;
        _statusMsg = res.error;
      }
    });
  }

  Future<void> _handleConfirmRegister() async {
    final code = _registerCodeCtrl.text.trim();
    if (code.isEmpty || code.length < 6) {
      setState(() {
        _isError = true;
        _statusMsg = 'Informe o código de 6 dígitos enviado para o seu e-mail.';
      });
      return;
    }

    setState(() {
      _isBusy = true;
      _statusMsg = null;
      _isError = false;
    });

    final serverUrl = _serverCtrl.text.trim();
    final res = await _cloud.confirmRegister(
      email: _emailCtrl.text.trim(),
      code: code,
      customApiUrl: serverUrl.isEmpty ? null : serverUrl,
    );

    if (!mounted) return;
    if (res.ok) {
      TextInput.finishAutofillContext(shouldSave: true);
      final wasWelcomeScreen = widget.store.showWelcomeScreen;
      widget.store.saveCloudSessionToConfig();
      await widget.store.switchToCloudMode(
        preserveMemoryIfNoCache: !_registerWithBlankBase,
      );
      if (_registerWithBlankBase) {
        await widget.store.resetToBlankDatabaseAndSync(pushToCloud: true);
      } else {
        await widget.store.pushLocalToCloud(force: true);
      }
      await _loadCloudBackups();
      if (wasWelcomeScreen || widget.store.showWelcomeScreen) {
        widget.store.showWelcomeScreen = false;
        if (mounted) {
          Navigator.of(context).pop();
        }
        return;
      }
      if (mounted) {
        setState(() {
          _isBusy = false;
          _addingAnotherAccount = false;
          _registerStep2 = false;
          _isError = false;
          _statusMsg = _registerWithBlankBase
              ? '✓ Conta criada com sucesso e base em branco pronta para uso!'
              : '✓ Conta criada com sucesso e base sincronizada na nuvem!';
        });
      }
    } else {
      if (mounted) {
        setState(() {
          _isBusy = false;
          _isError = true;
          _statusMsg = res.error;
        });
      }
    }
  }

  Future<void> _handleRequestChangeEmail() async {
    final newEmail = _newEmailCtrl.text.trim();
    final password = _changeEmailPassCtrl.text;
    if (newEmail.isEmpty || !newEmail.contains('@')) {
      setState(() {
        _isError = true;
        _statusMsg = 'Informe um novo endereço de e-mail válido.';
      });
      return;
    }
    if (password.isEmpty) {
      setState(() {
        _isError = true;
        _statusMsg = 'Informe sua senha atual para autorizar a alteração.';
      });
      return;
    }

    setState(() {
      _isBusy = true;
      _statusMsg = null;
      _isError = false;
    });

    final res = await _cloud.requestChangeEmail(
      newEmail: newEmail,
      password: password,
    );

    if (!mounted) return;
    setState(() {
      _isBusy = false;
      if (res.ok) {
        _changeEmailStep2 = true;
        _isError = false;
        _statusMsg = res.message ?? 'Código enviado para o novo e-mail!';
      } else {
        _isError = true;
        _statusMsg = res.error;
      }
    });
  }

  Future<void> _handleConfirmChangeEmail() async {
    final code = _changeEmailCodeCtrl.text.trim();
    if (code.isEmpty || code.length < 6) {
      setState(() {
        _isError = true;
        _statusMsg = 'Informe o código de 6 dígitos recebido no novo e-mail.';
      });
      return;
    }

    setState(() {
      _isBusy = true;
      _statusMsg = null;
      _isError = false;
    });

    final newEmail = _newEmailCtrl.text.trim();
    final res = await _cloud.confirmChangeEmail(
      newEmail: newEmail,
      code: code,
    );

    if (!mounted) return;
    setState(() {
      _isBusy = false;
      if (res.ok) {
        widget.store.dbPath = 'cloud://${_cloud.userEmail}';
        widget.store.saveCloudSessionToConfig();
        _showEmailChange = false;
        _changeEmailStep2 = false;
        _newEmailCtrl.clear();
        _changeEmailPassCtrl.clear();
        _changeEmailCodeCtrl.clear();
        _isError = false;
        _statusMsg = '✓ E-mail da conta alterado com sucesso para ${_cloud.userEmail}!';
      } else {
        _isError = true;
        _statusMsg = res.error;
      }
    });
  }

  Future<void> _handleAuth() async {
    if (_isRegisterMode) {
      if (!_registerStep2) {
        await _handleRequestRegister();
      } else {
        await _handleConfirmRegister();
      }
      return;
    }

    setState(() {
      _isBusy = true;
      _statusMsg = null;
      _isError = false;
    });

    final serverUrl = _serverCtrl.text.trim();
    final res = await _cloud.login(
      email: _emailCtrl.text,
      password: _passwordCtrl.text,
      customApiUrl: serverUrl,
    );
    if (!mounted) return;
    if (res.ok) {
      TextInput.finishAutofillContext(shouldSave: true);
      final wasWelcomeScreen = widget.store.showWelcomeScreen;
      widget.store.saveCloudSessionToConfig();
      final synced = await widget.store.syncFromCloud();
      await _loadCloudBackups();
      if (wasWelcomeScreen || widget.store.showWelcomeScreen) {
        widget.store.showWelcomeScreen = false;
        if (mounted) {
          Navigator.of(context).pop();
        }
        return;
      }
      if (mounted) {
        setState(() {
          _addingAnotherAccount = false;
          _isError = !synced;
          _statusMsg = synced
              ? '✓ Conectado em ${_cloud.userEmail} e sincronizado!'
              : (_cloud.lastError ??
                  'Conectado, mas falhou ao baixar a base da nuvem.');
        });
      }
    } else {
      if (mounted) {
        setState(() {
          _isError = true;
          _statusMsg = res.error;
        });
      }
    }

    if (mounted) {
      setState(() => _isBusy = false);
    }
  }

  Future<void> _handleSwitchAccount(SavedCloudAccount acc) async {
    if (acc.userId == _cloud.userId &&
        _cloud.isAuthenticated &&
        _cloud.state == CloudSyncState.synced &&
        SyncEngine.instance.hasLoadedRemoteState &&
        widget.store.db.txs.isNotEmpty) {
      return;
    }

    widget.store.cancelPendingSave();

    final prevAccount = _cloud.isAuthenticated
        ? SavedCloudAccount(
            userId: _cloud.userId,
            email: _cloud.userEmail,
            name: _cloud.userName,
            authToken: _cloud.authToken,
            apiBaseUrl: _cloud.apiBaseUrl,
            revision: _cloud.revision,
            lastSyncedAt: _cloud.lastSyncedAt?.toIso8601String(),
          )
        : null;

    setState(() {
      _isBusy = true;
      _statusMsg = 'Alternando para ${acc.email} e carregando base...';
      _isError = false;
    });

    _cloud.switchToSavedAccount(acc);
    if (!mounted) return;
    final synced = await widget.store.syncFromCloud();
    final errMsg = _cloud.lastError;

    if (!synced) {
      // Se falhar ao carregar a nova conta, restaura a conta anterior para manter consistência com a base em tela
      if (prevAccount != null && prevAccount.userId != acc.userId) {
        _cloud.switchToSavedAccount(prevAccount);
        widget.store.saveCloudSessionToConfig();
      }
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _isError = true;
        _statusMsg = errMsg ??
            'Não foi possível carregar a base de ${acc.email}. Tente novamente ou reconecte com sua senha.';
      });
      return;
    }

    widget.store.saveCloudSessionToConfig();
    await _loadCloudBackups();
    if (!mounted) return;
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _confirmCreateNewBlankDatabase(OpenMoneyColors colors) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.bgSecondary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.borderGlass),
        ),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 24),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Atenção: Criar Nova Base em Branco',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: colors.textPrimary,
                ),
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '⚠️ CUIDADO: Ao criar uma nova base em branco nesta conta (${_cloud.userEmail.isNotEmpty ? _cloud.userEmail : "atual"}), os lançamentos, contas e cartões atuais serão substituídos por uma estrutura limpa (Schema v7).',
                style: TextStyle(
                  fontSize: 13,
                  color: colors.textPrimary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '💡 Dica: Se você deseja manter sua base atual intacta e criar uma segunda base separada, use o botão "+ Criar Nova Conta / Base" com outro e-mail ou exporte um backup .json antes de prosseguir.',
                style: TextStyle(
                  fontSize: 12,
                  color: colors.textSecondary,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: () async {
                  await widget.store.exportDatabaseFileWithPicker();
                },
                icon: const Icon(Icons.download_outlined, size: 16),
                label: const Text('Exportar Backup .json Antes de Continuar'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              'Cancelar',
              style: TextStyle(color: colors.textSecondary),
            ),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange.shade800,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: const Icon(Icons.note_add_outlined, size: 16),
            label: const Text('Sim, Criar Base em Branco'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() {
      _isBusy = true;
      _isError = false;
      _statusMsg = 'Criando nova base em branco e sincronizando...';
    });

    await widget.store.resetToBlankDatabaseAndSync(pushToCloud: true);
    await _loadCloudBackups();
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      _isError = false;
      _statusMsg =
          '✓ Nova base em branco criada e sincronizada com sucesso!';
    });
  }

  Future<void> _confirmDeleteExistingDatabase(OpenMoneyColors colors) async {
    final confirmCtrl = TextEditingController();
    bool deleteFullAccount = false;

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isTypedValid =
              confirmCtrl.text.trim().toUpperCase() == 'EXCLUIR';
          return AlertDialog(
            backgroundColor: colors.bgSecondary,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: colors.accentRed.withValues(alpha: 0.6),
                width: 1.4,
              ),
            ),
            title: Row(
              children: [
                Icon(
                  Icons.dangerous_rounded,
                  color: colors.accentRed,
                  size: 26,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Atenção Crítica: Excluir Base Existente',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: colors.accentRed,
                    ),
                  ),
                ),
              ],
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colors.accentRed.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: colors.accentRed.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      '🚨 AVISO IRREVERSÍVEL: Esta ação apagará permanentemente os dados financeiros e os backups na nuvem da conta ${_cloud.userEmail}.\n\n'
                      '📧 Por segurança e para não perder seu histórico financeiro, enviaremos um e-mail de confirmação para ${_cloud.userEmail} com uma cópia compactada openmoney-backup-pre-exclusao.zip contendo sua base completa em .json antes da exclusão.',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                        height: 1.38,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await widget.store.exportDatabaseFileWithPicker();
                    },
                    icon: const Icon(Icons.download_outlined, size: 16),
                    label: const Text('Fazer Backup (.json) Agora por Segurança'),
                  ),
                  const SizedBox(height: 12),
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: deleteFullAccount,
                    activeColor: colors.accentRed,
                    onChanged: (val) =>
                        setDialogState(() => deleteFullAccount = val ?? false),
                    title: Text(
                      'Excluir também o meu login/conta de usuário da nuvem',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      deleteFullAccount
                          ? 'Sua conta e base serão removidas por completo do servidor.'
                          : 'Apenas a base e os backups serão apagados; seu login continuará ativo com uma base zerada.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Para confirmar, digite EXCLUIR no campo abaixo:',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: confirmCtrl,
                    onChanged: (_) => setDialogState(() {}),
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Digite EXCLUIR',
                      isDense: true,
                      filled: true,
                      fillColor: colors.bgPrimary.withValues(alpha: 0.65),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(null),
                child: Text(
                  'Cancelar',
                  style: TextStyle(color: colors.textSecondary),
                ),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.accentRed,
                  foregroundColor: Colors.white,
                ),
                onPressed: isTypedValid
                    ? () => Navigator.of(ctx).pop({
                          'confirm': confirmCtrl.text.trim(),
                          'deleteFullAccount': deleteFullAccount,
                        })
                    : null,
                icon: const Icon(Icons.delete_forever_rounded, size: 17),
                label: Text(
                  deleteFullAccount
                      ? 'Excluir Conta e Base'
                      : 'Excluir Base da Nuvem',
                ),
              ),
            ],
          );
        },
      ),
    );

    confirmCtrl.dispose();
    if (result == null || !mounted) return;

    setState(() {
      _isBusy = true;
      _isError = false;
      _statusMsg = 'Excluindo base na nuvem...';
    });

    final fullAcc = result['deleteFullAccount'] == true;
    final res = await _cloud.deleteCloudDatabase(
      confirmText: result['confirm'] as String,
      deleteFullAccount: fullAcc,
    );

    if (!mounted) return;
    if (res.ok) {
      if (fullAcc) {
        _cloud.logout();
        await widget.store.resetToBlankDatabaseAndSync(pushToCloud: false);
        widget.store.saveCloudSessionToConfig();
      } else {
        await widget.store.resetToBlankDatabaseAndSync(pushToCloud: false);
        widget.store.saveCloudSessionToConfig();
        await _loadCloudBackups();
      }
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _isError = false;
        _statusMsg = fullAcc
            ? (res.backupEmailed
                ? '✓ Conta e base excluídas permanentemente.\n📧 Cópia de segurança .zip enviada por e-mail.'
                : '✓ Conta e base excluídas permanentemente.')
            : (res.backupEmailed
                ? '✓ Base na nuvem excluída e reiniciada.\n📧 Cópia de segurança .zip enviada por e-mail.'
                : '✓ Base existente e backups excluídos! Conta reiniciada com base limpa.');
      });
      if (fullAcc && kIsWeb) {
        Navigator.of(context).pop();
      }
    } else {
      setState(() {
        _isBusy = false;
        _isError = true;
        _statusMsg = res.error ?? 'Falha ao excluir base.';
      });
    }
  }

  Future<void> _handleChangePassword() async {
    setState(() {
      _isBusy = true;
      _statusMsg = null;
    });
    final res = await _cloud.changePassword(
      currentPassword: _curPassCtrl.text,
      newPassword: _newPassCtrl.text,
    );
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      _isError = !res.ok;
      _statusMsg = res.ok ? '✓ Senha alterada com sucesso!' : res.error;
      if (res.ok) {
        _showPasswordChange = false;
        _curPassCtrl.clear();
        _newPassCtrl.clear();
      }
    });
  }

  Future<void> _handleRestoreBackup(CloudBackupInfo b) async {
    setState(() {
      _isBusy = true;
      _statusMsg = null;
    });
    final snap = await _cloud.restoreCloudBackup(b.id);
    if (snap != null && snap.payload.isNotEmpty) {
      widget.store.applyCloudSnapshot(snap);
      await _loadCloudBackups();
      if (mounted) {
        setState(() {
          _isBusy = false;
          _isError = false;
          _statusMsg =
              '✓ Backup (${b.backupDate}) restaurado com sucesso!';
        });
      }
    } else if (mounted) {
      setState(() {
        _isBusy = false;
        _isError = true;
        _statusMsg = _cloud.lastError ??
            'Não foi possível restaurar o backup selecionado.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = OpenMoneyColors(widget.store.isDarkMode);
    final isSmallScreen = MediaQuery.of(context).size.width < 640;

    return AnimatedBuilder(
      animation: _cloud,
      builder: (context, _) {
        final headerRow = Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(11),
              child: Image.asset(
                'logo/openmoney_app_icon.png',
                width: isSmallScreen ? 34 : 40,
                height: isSmallScreen ? 34 : 40,
                filterQuality: FilterQuality.medium,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'OpenMoney Cloud & Sincronização',
                    style: TextStyle(
                      fontSize: isSmallScreen ? 15 : 17,
                      fontWeight: FontWeight.w800,
                      color: colors.textPrimary,
                    ),
                  ),
                  if (!_cloud.isAuthenticated)
                    Text(
                      'Sincronize e alterne entre múltiplas contas e bases openmoney.json',
                      style: TextStyle(
                        fontSize: isSmallScreen ? 11.5 : 12,
                        color: colors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: Icon(
                Icons.help_outline_rounded,
                color: colors.accentBlue,
                size: 20,
              ),
              tooltip: 'Guia de Ajuda da Sincronização',
              onPressed: () => showCloudSyncHelpModal(context, colors),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.close, color: colors.textSecondary),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        );

        final bodyContent = _isForgotMode
            ? _buildDisconnectedBody(colors)
            : (_cloud.isAuthenticated && !_addingAnotherAccount)
                ? _buildConnectedBody(colors)
                : _buildDisconnectedBody(colors);

        final statusBanner = _statusMsg != null
            ? Container(
                margin: const EdgeInsets.only(top: 12),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (_isError ? colors.accentRed : colors.accentGreen)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: (_isError ? colors.accentRed : colors.accentGreen)
                        .withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _statusMsg!,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color:
                            _isError ? colors.accentRed : colors.accentGreen,
                      ),
                    ),
                    if (_statusMsg!.contains('Sessão expirada') ||
                        _statusMsg!.contains('não autenticada')) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () {
                              final currentEmail = _cloud.userEmail;
                              _cloud.logout();
                              setState(() {
                                _emailCtrl.text = currentEmail;
                                _passwordCtrl.clear();
                                _isRegisterMode = false;
                                _isForgotMode = false;
                                _addingAnotherAccount = false;
                                _statusMsg =
                                    'Digite sua nova senha para reconectar em $currentEmail';
                                _isError = false;
                              });
                            },
                            icon: const Icon(Icons.login, size: 14),
                            label: const Text(
                              'Reconectar com Senha',
                              style: TextStyle(fontSize: 11.5),
                            ),
                          ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () {
                              final currentEmail = _cloud.userEmail;
                              setState(() {
                                _emailCtrl.text = currentEmail;
                                _isForgotMode = true;
                                _forgotStep = 1;
                                _statusMsg = null;
                                _isError = false;
                                _resetCodeCtrl.clear();
                                _newForgotPassCtrl.clear();
                              });
                            },
                            icon: const Icon(Icons.mail_outline, size: 14),
                            label: const Text(
                              'Recuperar Senha por E-mail',
                              style: TextStyle(fontSize: 11.5),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              )
            : null;

        if (isSmallScreen) {
          return Dialog.fullscreen(
            backgroundColor: colors.bgSecondary,
            child: Scaffold(
              backgroundColor: colors.bgSecondary,
              resizeToAvoidBottomInset: true,
              body: SafeArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                      child: headerRow,
                    ),
                    Divider(color: colors.borderGlass, height: 1),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            bodyContent,
                            if (statusBanner != null) statusBanner,
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return Dialog(
          backgroundColor: colors.bgSecondary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: colors.borderGlass),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 580, maxHeight: 740),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  headerRow,
                  const SizedBox(height: 16),
                  Divider(color: colors.borderGlass, height: 1),
                  const SizedBox(height: 16),
                  Flexible(
                    child: SingleChildScrollView(
                      child: bodyContent,
                    ),
                  ),
                  if (statusBanner != null) statusBanner,
                ],
              ),
            ),
          ),
        );
      },
    );
  }
  void _updateState(VoidCallback fn) => setState(fn);
}
