part of 'cloud_account_modal.dart';

extension _CloudAccountConnectedTab on _CloudAccountDialogState {
  Widget _buildConnectedBody(OpenMoneyColors colors) {
    final rawAccounts = _cloud.savedAccounts;
    final savedAccounts = List<SavedCloudAccount>.from(rawAccounts)
      ..sort((a, b) {
        final nameA = a.name.isNotEmpty ? a.name.toLowerCase() : a.email.toLowerCase();
        final nameB = b.name.isNotEmpty ? b.name.toLowerCase() : b.email.toLowerCase();
        final cmp = nameA.compareTo(nameB);
        return _sortAccountsAscending ? cmp : -cmp;
      });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Card de Resumo da Conta Ativa
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.bgPrimary.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.borderGlass),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: colors.accentBlue.withValues(alpha: 0.2),
                    child: Text(
                      (_cloud.userName.isNotEmpty
                              ? _cloud.userName[0]
                              : (_cloud.userEmail.isNotEmpty
                                  ? _cloud.userEmail[0]
                                  : 'U'))
                          .toUpperCase(),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: colors.accentBlue,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                _cloud.userName.isNotEmpty
                                    ? _cloud.userName
                                    : _cloud.userEmail,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: colors.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: colors.accentGreen.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'ATIVA',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: colors.accentGreen,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (_cloud.userName.isNotEmpty &&
                            _cloud.userEmail.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            _cloud.userEmail,
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.textSecondary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                        const SizedBox(height: 2),
                        Text(
                          'Revisão na nuvem: r${_cloud.revision}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Divider(height: 1, color: colors.borderGlass),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () {
                    widget.store.stopPeriodicCloudSync();
                    _cloud.logout();
                    widget.store.saveCloudSessionToConfig();
                    if (widget.store.hasConfiguredLocalDatabase) {
                      widget.store.switchToLocalMode();
                    } else {
                      widget.store.disconnectLocalDatabase();
                    }
                    Navigator.of(context).pop();
                  },
                  icon: Icon(
                    Icons.logout,
                    size: 16,
                    color: colors.accentRed,
                  ),
                  label: Text(
                    'Desconectar Conta (Logout)',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: colors.accentRed,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Seção: Alternar entre Contas / Bases Salvas
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colors.bgPrimary.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.borderGlass),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Icon(
                          Icons.switch_account_rounded,
                          size: 16,
                          color: colors.accentBlue,
                        ),
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            'Alternar entre Contas e Bases (${savedAccounts.length})',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: colors.textPrimary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (savedAccounts.length > 1) ...[
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.all(6),
                          constraints: const BoxConstraints(),
                          icon: Icon(
                            _sortAccountsAscending
                                ? Icons.sort_by_alpha_rounded
                                : Icons.arrow_downward_rounded,
                            size: 17,
                            color: colors.accentBlue,
                          ),
                          tooltip: _sortAccountsAscending
                              ? 'Ordenado de A a Z (clique para Z a A)'
                              : 'Ordenado de Z a A (clique para A a Z)',
                          onPressed: () {
                            _updateState(() {
                              _sortAccountsAscending = !_sortAccountsAscending;
                            });
                          },
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.all(6),
                          constraints: const BoxConstraints(),
                          icon: Icon(
                            Icons.delete_sweep_outlined,
                            size: 18,
                            color: colors.accentRed,
                          ),
                          tooltip: 'Desconectar Todas as Contas Salvas',
                          onPressed: _isBusy
                              ? null
                              : () async {
                                  widget.store.removeAllSavedCloudAccounts();
                                  if (mounted) _updateState(() {});
                                },
                        ),
                        const SizedBox(width: 4),
                      ],
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.all(6),
                        constraints: const BoxConstraints(),
                        icon: Icon(
                          Icons.login_rounded,
                          size: 18,
                          color: colors.accentBlue,
                        ),
                        tooltip: 'Conectar Outra Conta Existente',
                        onPressed: _isBusy
                            ? null
                            : () {
                                _updateState(() {
                                  _emailCtrl.clear();
                                  _passwordCtrl.clear();
                                  _isRegisterMode = false;
                                  _addingAnotherAccount = true;
                                  _statusMsg = null;
                                });
                              },
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.all(6),
                        constraints: const BoxConstraints(),
                        icon: Icon(
                          Icons.person_add_alt_1_rounded,
                          size: 18,
                          color: colors.accentBlue,
                        ),
                        tooltip: '+ Criar Nova Conta / Base na Nuvem',
                        onPressed: _isBusy
                            ? null
                            : () {
                                _updateState(() {
                                  _nameCtrl.clear();
                                  _emailCtrl.clear();
                                  _passwordCtrl.clear();
                                  _registerWithBlankBase = true;
                                  _isRegisterMode = true;
                                  _addingAnotherAccount = true;
                                  _statusMsg = null;
                                });
                              },
                      ),
                    ],
                  ),
                ],
              ),
              if (savedAccounts.length > 1) ...[
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 165),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: savedAccounts.length,
                    separatorBuilder: (_, _) =>
                        Divider(color: colors.borderGlass, height: 1),
                    itemBuilder: (ctx, idx) {
                      final acc = savedAccounts[idx];
                      final isCurrent = acc.userId == _cloud.userId ||
                          acc.email.toLowerCase() ==
                              _cloud.userEmail.toLowerCase();
                      return ListTile(
                        dense: true,
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        leading: Icon(
                          isCurrent
                              ? Icons.radio_button_checked
                              : Icons.radio_button_unchecked,
                          size: 17,
                          color: isCurrent
                              ? colors.accentGreen
                              : colors.textSecondary,
                        ),
                        title: Text(
                          acc.name.isNotEmpty ? acc.name : acc.email,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: isCurrent
                                ? FontWeight.w700
                                : FontWeight.w600,
                            color: colors.textPrimary,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (acc.name.isNotEmpty)
                              Text(
                                acc.email,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: colors.textSecondary,
                                ),
                              ),
                            Text(
                              'Revisão r${acc.revision}',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: colors.textMuted,
                              ),
                            ),
                          ],
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!isCurrent)
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                onPressed: _isBusy
                                    ? null
                                    : () => _handleSwitchAccount(acc),
                                child: const Text(
                                  'Alternar',
                                  style: TextStyle(fontSize: 11.5),
                                ),
                              )
                            else
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 6),
                                child: Text(
                                  'Em uso',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: colors.accentGreen,
                                  ),
                                ),
                              ),
                            if (!isCurrent) ...[
                              const SizedBox(width: 4),
                              Tooltip(
                                message: 'Desconectar esta conta',
                                child: OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: colors.accentRed,
                                    side: BorderSide(
                                      color: colors.accentRed.withValues(alpha: 0.35),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 4,
                                    ),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  onPressed: _isBusy
                                      ? null
                                      : () {
                                          widget.store.removeSavedCloudAccount(
                                            acc.userId,
                                          );
                                          if (mounted) _updateState(() {});
                                        },
                                  child: const Icon(Icons.close, size: 14),
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ] else ...[
                const SizedBox(height: 4),
                Text(
                  'Use os ícones acima (Conectar Outra Conta ou Criar Nova Conta/Base) para conectar múltiplos e-mails e alternar entre suas bases com 1 clique.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Status de Sincronismo Automático em Tempo Real (Sync v2) e Import/Export
        Builder(
          builder: (context) {
            final bool expired = _cloud.isSessionExpired;
            final bool isErr = _cloud.state == CloudSyncState.error;
            final Color bannerColor = expired
                ? colors.expense
                : (isErr ? Colors.orange : colors.accentGreen);
            final String statusText = expired
                ? (_cloud.pendingOutboxCount > 0
                    ? 'Sessão expirada — ${_cloud.pendingOutboxCount} alteração(ões) protegidas na fila'
                    : 'Sessão expirada — reconecte sua conta para sincronizar')
                : (_cloud.state == CloudSyncState.syncing
                    ? 'Sincronizando alterações automaticamente...'
                    : (isErr
                        ? (_cloud.pendingOutboxCount > 0
                            ? 'Modo Offline • ${_cloud.pendingOutboxCount} alteração(ões) na fila segura'
                            : 'Reconectando ao canal em tempo real...')
                        : 'Sincronização Automática em Tempo Real Ativa (r${_cloud.revision})'));

            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: bannerColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: bannerColor.withValues(alpha: 0.38),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    expired
                        ? Icons.lock_clock_rounded
                        : (_cloud.state == CloudSyncState.syncing
                            ? Icons.sync_rounded
                            : (isErr
                                ? Icons.cloud_queue_rounded
                                : Icons.verified_rounded)),
                    size: 18,
                    color: bannerColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      statusText,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  if (expired) ...[
                    const SizedBox(width: 8),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: colors.expense,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () {
                        _updateState(() {
                          _addingAnotherAccount = true;
                          _isRegisterMode = false;
                          _registerStep2 = false;
                          _isForgotMode = false;
                          _emailCtrl.text = _cloud.userEmail;
                          _passwordCtrl.clear();
                          _statusMsg =
                              'Sua sessão expirou. Digite sua senha ou use sua Chave-senha para reconectar sem perder seus dados.';
                          _isError = false;
                        });
                      },
                      child: const Text(
                        'Reconectar',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 10,
                  ),
                ),
                onPressed: _isBusy
                    ? null
                    : () async {
                        final path = await widget.store
                            .exportDatabaseFileWithPicker();
                        if (path != null && mounted) {
                          _updateState(() {
                            _isError = false;
                            _statusMsg =
                                '✓ Arquivo openmoney.json exportado com sucesso!';
                          });
                        }
                      },
                icon: const Icon(Icons.download_outlined, size: 17),
                label: const Text(
                  'Exportar',
                  textAlign: TextAlign.center,
                  style: TextStyle(height: 1.15),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 10,
                  ),
                ),
                onPressed: _isBusy
                    ? null
                    : () async {
                        _updateState(() {
                          _isBusy = true;
                          _statusMsg =
                              'Importando e sincronizando base com a nuvem...';
                          _isError = false;
                        });
                        final ok = await widget.store
                            .importDatabaseFileWithPicker();
                        await _loadCloudBackups();
                        if (mounted) {
                          final syncOk =
                              ok && _cloud.state == CloudSyncState.synced;
                          _updateState(() {
                            _isBusy = false;
                            _isError = !syncOk;
                            _statusMsg = syncOk
                                ? '✓ Base openmoney.json importada e sincronizada na nuvem (r${_cloud.revision})!'
                                : (ok
                                    ? (_cloud.lastError ??
                                        'Base carregada localmente, mas falhou ao enviar para nuvem.')
                                    : 'Importação cancelada ou arquivo inválido.');
                          });
                        }
                      },
                icon: const Icon(Icons.upload_file_outlined, size: 17),
                label: const Text(
                  'Importar',
                  textAlign: TextAlign.center,
                  style: TextStyle(height: 1.15),
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 14),



        // Seção de Backups Automáticos na Nuvem
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Backups na Nuvem (3 a 4x ao dia • Isolados por Usuário)',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
              ),
            ),
            IconButton(
              icon: Icon(
                Icons.refresh,
                size: 16,
                color: colors.textSecondary,
              ),
              tooltip: 'Atualizar lista de backups',
              onPressed: _loadingBackups ? null : _loadCloudBackups,
            ),
          ],
        ),
        Container(
          constraints: const BoxConstraints(maxHeight: 150),
          decoration: BoxDecoration(
            color: colors.bgPrimary.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: colors.borderGlass),
          ),
          child: _loadingBackups
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                )
              : _cloudBackups.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        'Snapshots automáticos na nuvem são gerados 3 a 4 vezes ao dia ao abrir o app/site e ao salvar sua base.',
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.textSecondary,
                        ),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: _cloudBackups.length,
                      separatorBuilder: (_, __) =>
                          Divider(color: colors.borderGlass, height: 1),
                      itemBuilder: (ctx, i) {
                        final b = _cloudBackups[i];
                        return ListTile(
                          dense: true,
                          leading: Icon(
                            Icons.history_rounded,
                            size: 18,
                            color: colors.accentBlue,
                          ),
                          title: Text(
                            'Snapshot ${b.backupDate} (r${b.revision})',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: colors.textPrimary,
                            ),
                          ),
                          subtitle: Text(
                            b.formattedSize,
                            style: TextStyle(
                              fontSize: 11,
                              color: colors.textSecondary,
                            ),
                          ),
                          trailing: TextButton(
                            onPressed: _isBusy
                                ? null
                                : () => _handleRestoreBackup(b),
                            child: const Text('Restaurar'),
                          ),
                        );
                      },
                    ),
        ),

        const SizedBox(height: 10),

        // Alteração de E-mail da Conta
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => _updateState(() {
              _showEmailChange = !_showEmailChange;
              _changeEmailStep2 = false;
              _changeEmailCodeCtrl.clear();
              _newEmailCtrl.clear();
              _changeEmailPassCtrl.clear();
            }),
            icon: Icon(
              Icons.alternate_email_rounded,
              size: 16,
              color: colors.textSecondary,
            ),
            label: Text(
              _showEmailChange
                  ? 'Cancelar alteração de e-mail'
                  : 'Alterar meu e-mail de acesso',
              style: TextStyle(fontSize: 12, color: colors.textSecondary),
            ),
          ),
        ),
        if (_showEmailChange) ...[
          const SizedBox(height: 8),
          if (!_changeEmailStep2) ...[
            _buildInput(
              colors: colors,
              controller: _newEmailCtrl,
              label: 'Novo E-mail',
            ),
            const SizedBox(height: 8),
            _buildInput(
              colors: colors,
              controller: _changeEmailPassCtrl,
              label: 'Sua Senha Atual',
              obscure: true,
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: ElevatedButton.icon(
                onPressed: _isBusy ? null : _handleRequestChangeEmail,
                icon: const Icon(Icons.send_rounded, size: 15),
                label: Text(
                  _isBusy
                      ? 'Enviando...'
                      : 'Enviar Código para o Novo E-mail',
                ),
              ),
            ),
          ] else ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.accentBlue.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: colors.accentBlue.withValues(alpha: 0.3),
                ),
              ),
              child: Text(
                'Enviamos um código de 6 dígitos para o novo e-mail:\n${_newEmailCtrl.text.trim()}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: 8),
            _buildInput(
              colors: colors,
              controller: _changeEmailCodeCtrl,
              label: 'Código de Confirmação (6 dígitos)',
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.accentGreen,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _isBusy ? null : _handleConfirmChangeEmail,
                  icon: const Icon(Icons.check, size: 16),
                  label: Text(
                    _isBusy ? 'Confirmando...' : 'Confirmar Alteração de E-mail',
                  ),
                ),
                TextButton(
                  onPressed: () => _updateState(() => _changeEmailStep2 = false),
                  child: const Text(
                    'Voltar / Corrigir E-mail',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ],
        ],

        const SizedBox(height: 4),

        // Alteração de Senha
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () =>
                _updateState(() => _showPasswordChange = !_showPasswordChange),
            icon: Icon(
              Icons.password_outlined,
              size: 16,
              color: colors.textSecondary,
            ),
            label: Text(
              _showPasswordChange
                  ? 'Cancelar alteração de senha'
                  : 'Alterar minha senha de acesso',
              style: TextStyle(fontSize: 12, color: colors.textSecondary),
            ),
          ),
        ),
        if (_showPasswordChange) ...[
          const SizedBox(height: 8),
          _buildInput(
            colors: colors,
            controller: _curPassCtrl,
            label: 'Senha Atual',
            obscure: true,
          ),
          const SizedBox(height: 8),
          _buildInput(
            colors: colors,
            controller: _newPassCtrl,
            label: 'Nova Senha (mín. 8 caracteres)',
            obscure: true,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ElevatedButton(
                onPressed: _isBusy ? null : _handleChangePassword,
                child: const Text('Confirmar Nova Senha'),
              ),
              TextButton(
                onPressed: () {
                  _updateState(() {
                    _emailCtrl.text = _cloud.userEmail;
                    _isForgotMode = true;
                    _forgotStep = 1;
                    _statusMsg = null;
                    _isError = false;
                    _resetCodeCtrl.clear();
                    _newForgotPassCtrl.clear();
                  });
                },
                child: Text(
                  'Esqueci minha senha atual',
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.accentBlue,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],

        // Gerenciamento de Chaves-senha (Passkeys)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => _updateState(() => _showPasskeys = !_showPasskeys),
            icon: Icon(
              Icons.fingerprint_rounded,
              size: 16,
              color: colors.accentBlue,
            ),
            label: Text(
              _showPasskeys
                  ? 'Ocultar Chaves-senha (Passkeys)'
                  : 'Gerenciar Chaves-senha (Passkeys)',
              style: TextStyle(
                fontSize: 12,
                color: colors.accentBlue,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        if (_showPasskeys) ...[
          Container(
            margin: const EdgeInsets.only(top: 6, bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.bgPrimary.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colors.borderGlass),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.key_rounded, size: 16, color: colors.accentBlue),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Chaves-senha vinculadas à conta',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.refresh, size: 16),
                      onPressed: _loadingPasskeys ? null : _loadPasskeys,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Permite fazer login sem senha usando Touch ID, Face ID ou Windows Hello.',
                  style: TextStyle(fontSize: 11.5, color: colors.textSecondary),
                ),
                const SizedBox(height: 10),
                if (_loadingPasskeys) ...[
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(8.0),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ),
                ] else if (_userPasskeys.isEmpty) ...[
                  Text(
                    'Nenhuma Chave-senha cadastrada ainda.',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontStyle: FontStyle.italic,
                      color: colors.textSecondary.withValues(alpha: 0.7),
                    ),
                  ),
                ] else ...[
                  ..._userPasskeys.map((pk) {
                    final dName =
                        pk['device_name']?.toString() ?? 'Chave-senha';
                    final created = pk['created_at']?.toString() ?? '';
                    final pkId = pk['id']?.toString() ?? '';
                    return Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: colors.bgSecondary.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.shield_outlined,
                            size: 15,
                            color: colors.accentGreen,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  dName,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: colors.textPrimary,
                                  ),
                                ),
                                if (created.isNotEmpty)
                                  Text(
                                    'Criada em ${created.split("T").first}',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: colors.textSecondary,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              Icons.delete_outline,
                              size: 16,
                              color: colors.accentRed,
                            ),
                            tooltip: 'Excluir Chave-senha',
                            onPressed: () => _deletePasskey(pkId),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
                const SizedBox(height: 8),
                if (kIsWeb) ...[
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    icon: const Icon(Icons.add_moderator_outlined, size: 16),
                    label: const Text(
                      'Cadastrar Chave-senha neste Dispositivo',
                      style: TextStyle(fontSize: 12),
                    ),
                    onPressed: _isBusy ? null : _registerNewPasskey,
                  ),
                ] else ...[
                  Text(
                    '💡 Para cadastrar uma nova Chave-senha com Touch ID ou Windows Hello, acesse openmoney.app.br no seu navegador e vincule seu dispositivo.',
                    style: TextStyle(fontSize: 11, color: colors.textSecondary),
                  ),
                ],
              ],
            ),
          ),
        ],
        _buildLocalDatabaseSection(colors),
        const SizedBox(height: 14),
        // Seção: Gerenciar Base (Criar Nova Base em Branco / Excluir Base Existente com Avisos de Cuidado)
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colors.accentRed.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: colors.accentRed.withValues(alpha: 0.28),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 16,
                    color: Colors.orange.shade400,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Gerenciamento da Base Atual (Operações com Aviso de Segurança)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.orange.shade400,
                        side: BorderSide(
                          color: Colors.orange.withValues(alpha: 0.5),
                        ),
                      ),
                      onPressed: _isBusy
                          ? null
                          : () => _confirmCreateNewBlankDatabase(colors),
                      icon: const Icon(Icons.note_add_outlined, size: 16),
                      label: const Text(
                        'Criar nova',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.accentRed,
                        side: BorderSide(
                          color: colors.accentRed.withValues(alpha: 0.55),
                        ),
                      ),
                      onPressed: _isBusy
                          ? null
                          : () => _confirmDeleteExistingDatabase(colors),
                      icon: const Icon(Icons.delete_forever_outlined, size: 16),
                      label: const Text(
                        'Excluir',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        
      ],
    );
  }

}
