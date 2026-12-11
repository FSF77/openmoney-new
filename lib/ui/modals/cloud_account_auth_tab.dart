part of 'cloud_account_modal.dart';

extension _CloudAccountAuthTab on _CloudAccountDialogState {
  Widget _buildDisconnectedBody(OpenMoneyColors colors) {
    final rawAccounts = _cloud.savedAccounts;
    final savedAccounts = List<SavedCloudAccount>.from(rawAccounts)
      ..sort((a, b) {
        final nameA = a.name.isNotEmpty ? a.name.toLowerCase() : a.email.toLowerCase();
        final nameB = b.name.isNotEmpty ? b.name.toLowerCase() : b.email.toLowerCase();
        final cmp = nameA.compareTo(nameB);
        return _sortAccountsAscending ? cmp : -cmp;
      });
    if (_isForgotMode) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () {
                _updateState(() {
                  _isForgotMode = false;
                  _forgotStep = 1;
                  _statusMsg = null;
                  _isError = false;
                });
              },
              icon: const Icon(Icons.arrow_back, size: 16),
              label: const Text('Voltar ao Login', style: TextStyle(fontSize: 12.5)),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _forgotStep == 1
                ? 'Recuperar Senha por E-mail (Etapa 1 de 2)'
                : 'Definir Nova Senha (Etapa 2 de 2)',
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _forgotStep == 1
                ? 'Digite seu e-mail cadastrado. Um código de 6 dígitos será enviado via Resend.'
                : 'Digite o código de 6 dígitos recebido por e-mail e sua nova senha.',
            style: TextStyle(fontSize: 12, color: colors.textSecondary),
          ),
          const SizedBox(height: 12),
          if (!kIsWeb) ...[
            _buildInput(
              colors: colors,
              controller: _serverCtrl,
              label: 'URL do Servidor Cloud',
            ),
            const SizedBox(height: 10),
          ],
          if (_forgotStep == 1) ...[
            AutofillGroup(
              child: _buildInput(
                colors: colors,
                controller: _emailCtrl,
                label: 'E-mail Cadastrado',
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.done,
                autofillHints: const [
                  AutofillHints.email,
                  AutofillHints.username,
                ],
                onSubmitted: (_) => _handleRequestResetCode(),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 42,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.accentBlue,
                  foregroundColor: Colors.white,
                ),
                onPressed: _isBusy ? null : _handleRequestResetCode,
                icon: const Icon(Icons.send_rounded, size: 18),
                label: Text(
                  _isBusy ? 'Enviando código...' : 'Enviar Código de Recuperação',
                ),
              ),
            ),
          ] else ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: colors.bgPrimary.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colors.borderGlass),
              ),
              child: Row(
                children: [
                  Icon(Icons.email_outlined, size: 16, color: colors.accentBlue),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _emailCtrl.text.trim(),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      _updateState(() {
                        _forgotStep = 1;
                        _resetCodeCtrl.clear();
                        _newForgotPassCtrl.clear();
                        _statusMsg = null;
                        _isError = false;
                      });
                    },
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      'Alterar',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: colors.accentBlue,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            _buildInput(
              colors: colors,
              controller: _resetCodeCtrl,
              label: 'Código de Verificação (6 dígitos)',
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.oneTimeCode],
            ),
            const SizedBox(height: 10),
            AutofillGroup(
              child: _buildInput(
                colors: colors,
                controller: _newForgotPassCtrl,
                label: 'Nova Senha (mín. 8 caracteres)',
                obscure: true,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.newPassword],
                onSubmitted: (_) => _handleResetPasswordAndLogin(),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 42,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.accentBlue,
                  foregroundColor: Colors.white,
                ),
                onPressed: _isBusy ? null : _handleResetPasswordAndLogin,
                icon: const Icon(Icons.check_circle_outline, size: 18),
                label: Text(
                  _isBusy ? 'Redefinindo senha...' : 'Redefinir Senha e Conectar',
                ),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: TextButton(
                onPressed: _isBusy ? null : _handleRequestResetCode,
                child: Text(
                  'Não recebeu o código? Reenviar',
                  style: TextStyle(fontSize: 12, color: colors.accentBlue),
                ),
              ),
            ),
          ],
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_addingAnotherAccount && _cloud.isAuthenticated) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _updateState(() => _addingAnotherAccount = false),
              icon: const Icon(Icons.arrow_back, size: 16),
              label: Text(
                'Voltar para a conta ativa (${_cloud.userEmail})',
                style: const TextStyle(fontSize: 12.5),
              ),
            ),
          ),
          const SizedBox(height: 6),
        ],
        if (savedAccounts.isNotEmpty && !_cloud.isAuthenticated) ...[
          Container(
            padding: const EdgeInsets.all(10),
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: colors.bgPrimary.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colors.borderGlass),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Contas Salvas neste Dispositivo (Acesso Rápido)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: colors.textPrimary,
                      ),
                    ),
                    if (savedAccounts.length > 1) ...[
                      IconButton(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        constraints: const BoxConstraints(),
                        icon: Icon(
                          _sortAccountsAscending
                              ? Icons.sort_by_alpha_rounded
                              : Icons.arrow_downward_rounded,
                          size: 15,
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
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: colors.accentRed,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: _isBusy
                            ? null
                            : () async {
                                widget.store.removeAllSavedCloudAccounts();
                                if (mounted) _updateState(() {});
                              },
                        icon: const Icon(Icons.delete_sweep_outlined, size: 14),
                        label: const Text(
                          'Desconectar Todas',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                ...savedAccounts.map(
                  (acc) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      Icons.account_circle_outlined,
                      color: colors.accentBlue,
                      size: 20,
                    ),
                    title: Text(
                      acc.name.isNotEmpty
                          ? '${acc.name} (${acc.email})'
                          : acc.email,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed:
                              _isBusy ? null : () => _handleSwitchAccount(acc),
                          child: const Text(
                            'Conectar',
                            style: TextStyle(fontSize: 11.5),
                          ),
                        ),
                        const SizedBox(width: 6),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: colors.accentRed,
                            side: BorderSide(
                              color: colors.accentRed.withValues(alpha: 0.35),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: _isBusy
                              ? null
                              : () {
                                  widget.store.removeSavedCloudAccount(acc.userId);
                                  if (mounted) _updateState(() {});
                                },
                          icon: const Icon(Icons.close, size: 12),
                          label: const Text(
                            'Desconectar',
                            style: TextStyle(fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (!kIsWeb) ...[
          _buildInput(
            colors: colors,
            controller: _serverCtrl,
            label: 'URL do Servidor Cloud',
          ),
          const SizedBox(height: 12),
        ],
        if (_isRegisterMode && _registerStep2) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.accentBlue.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: colors.accentBlue.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.mark_email_unread_outlined,
                  color: colors.accentBlue,
                  size: 24,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Enviamos um código de confirmação de 6 dígitos para:\n${_emailCtrl.text.trim()}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _buildInput(
            colors: colors,
            controller: _registerCodeCtrl,
            label: 'Código de Confirmação (6 dígitos)',
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.oneTimeCode],
            onSubmitted: (_) => _handleConfirmRegister(),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 42,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.accentGreen,
                foregroundColor: Colors.white,
              ),
              onPressed: _isBusy ? null : _handleConfirmRegister,
              icon: const Icon(Icons.check_circle_outline, size: 18),
              label: Text(
                _isBusy ? 'Ativando Conta...' : 'Confirmar e Ativar Conta',
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton.icon(
                onPressed: _isBusy ? null : _handleRequestRegister,
                icon: const Icon(Icons.refresh, size: 14),
                label: const Text(
                  'Reenviar Código',
                  style: TextStyle(fontSize: 12),
                ),
              ),
              TextButton(
                onPressed: () => _updateState(() => _registerStep2 = false),
                child: const Text(
                  'Voltar / Corrigir Dados',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
        ] else ...[
          Row(
            children: [
              ChoiceChip(
                label: const Text('Já tenho conta'),
                selected: !_isRegisterMode,
                onSelected: (_) => _updateState(() {
                  _isRegisterMode = false;
                  _registerStep2 = false;
                }),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('Criar nova conta / base'),
                selected: _isRegisterMode,
                onSelected: (_) => _updateState(() {
                  _isRegisterMode = true;
                  _registerStep2 = false;
                }),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (!_isRegisterMode) ...[
            SizedBox(
              height: 40,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  backgroundColor: colors.accent.withValues(alpha: 0.08),
                  foregroundColor: colors.accent,
                  side: BorderSide(
                    color: colors.accent.withValues(alpha: 0.45),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Icons.fingerprint, size: 18),
                label: const Text(
                  'Entrar com Chave-senha (Passkey)',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                onPressed: _isBusy ? null : _handlePasskeyLogin,
              ),
            ),
            const SizedBox(height: 12),
          ],
          AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_isRegisterMode) ...[
                  _buildInput(
                    colors: colors,
                    controller: _nameCtrl,
                    label: 'Nome',
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.name],
                  ),
                  const SizedBox(height: 10),
                ],
                _buildInput(
                  colors: colors,
                  controller: _emailCtrl,
                  label: 'E-mail',
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [
                    AutofillHints.email,
                    AutofillHints.username,
                  ],
                ),
                const SizedBox(height: 10),
                _buildInput(
                  colors: colors,
                  controller: _passwordCtrl,
                  label: 'Senha',
                  obscure: true,
                  textInputAction: TextInputAction.done,
                  autofillHints: [
                    _isRegisterMode
                        ? AutofillHints.newPassword
                        : AutofillHints.password,
                  ],
                  onSubmitted: (_) => _handleAuth(),
                ),
              ],
            ),
          ),
          if (!_isRegisterMode) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () {
                  _updateState(() {
                    _isForgotMode = true;
                    _forgotStep = 1;
                    _statusMsg = null;
                    _isError = false;
                    _resetCodeCtrl.clear();
                    _newForgotPassCtrl.clear();
                  });
                },
                style: TextButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  'Esqueci minha senha',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: colors.accentBlue,
                  ),
                ),
              ),
            ),
          ],
          if (_isRegisterMode) ...[
            const SizedBox(height: 10),
            _buildInput(
              colors: colors,
              controller: _inviteCtrl,
              label: 'Código de Convite (se configurado)',
            ),
            const SizedBox(height: 10),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: colors.bgPrimary.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.borderGlass),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Dados iniciais para esta nova conta:',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ChoiceChip(
                        label: const Text(
                          'Criar Nova Base em Branco (Limpa)',
                          style: TextStyle(fontSize: 11.5),
                        ),
                        selected: _registerWithBlankBase,
                        onSelected: (_) =>
                            _updateState(() => _registerWithBlankBase = true),
                      ),
                      ChoiceChip(
                        label: const Text(
                          'Copiar Dados Atualmente na Tela',
                          style: TextStyle(fontSize: 11.5),
                        ),
                        selected: !_registerWithBlankBase,
                        onSelected: (_) =>
                            _updateState(() => _registerWithBlankBase = false),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            height: 42,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.accentBlue,
                foregroundColor: Colors.white,
              ),
              onPressed: _isBusy ? null : _handleAuth,
              icon: Icon(_isRegisterMode ? Icons.mail_outline : Icons.login),
              label: Text(
                _isBusy
                    ? 'Processando...'
                    : (_isRegisterMode
                        ? 'Continuar (Enviar Código por E-mail)'
                        : 'Conectar e Sincronizar'),
              ),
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

  Widget _buildInput({
    required OpenMoneyColors colors,
    required TextEditingController controller,
    required String label,
    bool obscure = false,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
    Iterable<String>? autofillHints,
    ValueChanged<String>? onSubmitted,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      autofillHints: autofillHints,
      onSubmitted: onSubmitted,
      style: TextStyle(fontSize: 13, color: colors.textPrimary),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(fontSize: 12, color: colors.textSecondary),
        isDense: true,
        filled: true,
        fillColor: colors.bgPrimary.withValues(alpha: 0.55),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: colors.borderGlass),
        ),
      ),
    );
  }

  Widget _buildLocalDatabaseSection(OpenMoneyColors colors) {
    if (kIsWeb) return const SizedBox.shrink();

    final localPath = widget.store.dbPath.isEmpty
        ? 'Base Padrão (openmoney.json)'
        : widget.store.dbPath;
    final isUsingLocal = widget.store.storageMode == 'local';
    final recentFiles = widget.store.recentFiles;

    return Container(
      margin: const EdgeInsets.only(top: 14),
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
            children: [
              Icon(
                Icons.storage_rounded,
                size: 16,
                color: isUsingLocal ? colors.accentBlue : colors.textSecondary,
              ),
              const SizedBox(width: 8),
              Text(
                'Base de Dados Local',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: colors.textPrimary,
                ),
              ),
              const Spacer(),
              if (isUsingLocal)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.accentBlue.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'EM USO',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      color: colors.accentBlue,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            localPath,
            style: TextStyle(
              fontSize: 11,
              fontFamily: 'monospace',
              color: colors.textSecondary,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (widget.store.hasConfiguredLocalDatabase)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.accentRed,
                    side: BorderSide(
                      color: colors.accentRed.withValues(alpha: 0.5),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () {
                    widget.store.disconnectLocalDatabase();
                    Navigator.of(context).pop();
                  },
                  icon: const Icon(Icons.link_off, size: 14),
                  label: const Text(
                    'Desconectar Base Local',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              if (recentFiles.isNotEmpty)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.textSecondary,
                    side: BorderSide(color: colors.borderGlass),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () {
                    _updateState(() {
                      widget.store.clearRecentFiles();
                    });
                  },
                  icon: const Icon(Icons.delete_sweep_outlined, size: 14),
                  label: const Text(
                    'Limpar Recentes',
                    style: TextStyle(fontSize: 11.5),
                  ),
                ),
            ],
          ),
          if (recentFiles.isNotEmpty) ...[
            const SizedBox(height: 12),
            Divider(color: colors.borderGlass, height: 1),
            const SizedBox(height: 8),
            Text(
              'Outras Bases Locais Conectadas (${recentFiles.length})',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 140),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: recentFiles.length,
                separatorBuilder: (_, _) =>
                    Divider(color: colors.borderGlass, height: 1),
                itemBuilder: (ctx, idx) {
                  final rf = recentFiles[idx];
                  final isCur = rf.path == widget.store.dbPath;
                  return ListTile(
                    dense: true,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 4),
                    leading: Icon(
                      isCur
                          ? Icons.check_circle
                          : Icons.description_outlined,
                      size: 16,
                      color:
                          isCur ? colors.accentGreen : colors.textSecondary,
                    ),
                    title: Text(
                      rf.displayName,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight:
                            isCur ? FontWeight.w700 : FontWeight.w500,
                        color: colors.textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      rf.path,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: colors.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!isCur)
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () {
                              widget.store.openDatabaseFromPath(rf.path);
                              Navigator.of(context).pop();
                            },
                            child: const Text(
                              'Abrir',
                              style: TextStyle(fontSize: 11),
                            ),
                          ),
                        const SizedBox(width: 4),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: colors.accentRed,
                            side: BorderSide(
                              color: colors.accentRed
                                  .withValues(alpha: 0.35),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () {
                            _updateState(() {
                              widget.store.removeRecentFile(rf.path);
                            });
                          },
                          icon: const Icon(Icons.close, size: 12),
                          label: const Text(
                            'Desconectar',
                            style: TextStyle(fontSize: 10.5),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}
