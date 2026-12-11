part of 'app_shell.dart';

extension _AppShellScreensExt on _OpenMoneyAppShellState {
  Widget _buildCloudLoadingScreen(
    BuildContext context,
    OpenMoneyColors colors,
  ) {
    final cloud = CloudSyncService.instance;
    final sync = SyncEngine.instance;
    final isExpired = cloud.isSessionExpired;
    final hasError =
        (cloud.state == CloudSyncState.error && !sync.isSyncing) || isExpired;
    final email = cloud.userEmail.isNotEmpty ? cloud.userEmail : 'sua conta';
    final statusColor = isExpired
        ? colors.expense
        : (hasError ? colors.warning : colors.income);

    return Scaffold(
      backgroundColor: colors.bgPrimary,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: GlassCard(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: hasError
                          ? Icon(
                              isExpired
                                  ? Icons.lock_clock_rounded
                                  : Icons.cloud_off_rounded,
                              size: 32,
                              color: statusColor,
                            )
                          : SizedBox(
                              width: 30,
                              height: 30,
                              child: CircularProgressIndicator(
                                strokeWidth: 3,
                                color: colors.income,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    isExpired
                        ? 'Sessão Cloud expirada'
                        : (hasError
                            ? 'Falha ao carregar dados da nuvem'
                            : 'Carregando seus dados...'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    isExpired
                        ? 'Sua sessão para $email expirou. Reconecte sua conta para continuar sincronizando — nenhuma alteração local foi perdida.'
                        : (hasError
                            ? (cloud.lastError ??
                                'Não foi possível conectar ao servidor no momento. Verifique sua conexão e tente novamente.')
                            : 'Sincronizando e descriptografando a base de $email na nuvem. Isso leva apenas alguns segundos...'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.45,
                      color: colors.textSecondary,
                    ),
                  ),
                  if (hasError) ...[
                    const SizedBox(height: 22),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      alignment: WrapAlignment.center,
                      children: [
                        if (isExpired)
                          FilledButton.icon(
                            icon: const Icon(Icons.login_rounded, size: 18),
                            label: const Text('Reconectar Conta'),
                            onPressed: () {
                              showCloudAccountModal(context, widget.store);
                            },
                          )
                        else ...[
                          FilledButton.icon(
                            icon: const Icon(Icons.refresh, size: 18),
                            label: const Text('Tentar Novamente'),
                            onPressed: () {
                              SyncEngine.instance.syncNow(forceFullPull: true);
                            },
                          ),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.cloud_outlined, size: 18),
                            label: const Text('Conta Cloud'),
                            onPressed: () {
                              showCloudAccountModal(context, widget.store);
                            },
                          ),
                        ],
                        if (!kIsWeb)
                          OutlinedButton.icon(
                            icon: const Icon(Icons.folder_open_outlined, size: 18),
                            label: const Text('Usar Base Local'),
                            onPressed: () {
                              if (widget.store.hasConfiguredLocalDatabase) {
                                widget.store.switchToLocalMode();
                              } else {
                                showDatabaseFileManagerModal(
                                    context, widget.store);
                              }
                            },
                          ),
                      ],
                    ),
                  ] else if (!kIsWeb) ...[
                    const SizedBox(height: 18),
                    TextButton.icon(
                      icon: const Icon(Icons.settings_outlined, size: 16),
                      label: const Text(
                        'Gerenciar Contas Cloud / Modo Local',
                        style: TextStyle(fontSize: 12),
                      ),
                      onPressed: () {
                        showCloudAccountModal(context, widget.store);
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMissingDatabaseRescueScreen(
    BuildContext context,
    OpenMoneyColors colors,
  ) {
    return Scaffold(
      backgroundColor: colors.bgPrimary,
      body: Center(
        child: SizedBox(
          width: 520,
          child: GlassCard(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.folder_off_outlined,
                        color: colors.warning, size: 28),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Proteção contra Perda de Base',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'A base de dados configurada anteriormente não foi localizada no caminho:\n${widget.store.missingDatabasePath}\n\nPor segurança, o OpenMoney não cria um banco vazio silenciosamente.',
                  style: TextStyle(color: colors.textSecondary, fontSize: 13.5),
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton.icon(
                      icon: const Icon(Icons.folder_open),
                      label: const Text('Procurar Base no Finder (.json)'),
                      onPressed: () async {
                        final selected = await NativeFilePicker.pickFile(
                          title: 'Localizar Base de Dados OpenMoney (.json)',
                          allowedExtensions: ['json'],
                        );
                        if (selected != null && selected.isNotEmpty) {
                          widget.store.openDatabaseFromPath(selected);
                        }
                      },
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.add),
                      label: const Text('Criar Nova Base em Outro Local'),
                      onPressed: () async {
                        final savePath = await NativeFilePicker.saveFile(
                          title: 'Escolher Local para Salvar Nova Base',
                          defaultName: 'openmoney.json',
                        );
                        if (savePath != null && savePath.isNotEmpty) {
                          widget.store.createNewDatabaseAtPath(savePath);
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
