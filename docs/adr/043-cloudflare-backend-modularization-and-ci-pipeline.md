# ADR 043: Modularização do Backend Cloudflare, Pipeline de CI e Otimização de Rebuilds

- **Status:** Aceito
- **Data:** 10/12/2026
- **Decisores:** Equipe OpenMoney

## Contexto

Com a consolidação da stack única em Flutter e a evolução rápida do OpenMoney Cloud (Sync v2, OAuth 2.1/MCP, Passkeys, Criptografia `AES-256-GCM` e Backups), três gargalos estruturais passaram a limitar a segurança e a velocidade de manutenção do projeto:

1. **Monólito de backend sem testes automatizados:** [functions/api/[[route]].js](../../functions/api/%5B%5Broute%5D%5D.js) concentrava 8.868 linhas em um único arquivo sem suíte de testes de contrato ou de regressão.
2. **Ausência de Integração Contínua (CI):** a execução de `flutter analyze`, `flutter test` e validações do backend dependia exclusivamente de execução manual antes de cada release.
3. **Monólitos de UI e rebuilds globais no `AppShell`:** cinco arquivos principais de interface ultrapassavam 3.000 linhas cada (`transaction_modal.dart`, `cloud_account_modal.dart`, `investments_view.dart`, `account_ledger_view.dart` e `app_shell.dart`), e o `ListenableBuilder` raiz de `OpenMoneyAppShell` escutava `SyncEngine.instance` e `CloudSyncService.instance` diretamente, reconstruindo toda a view ativa a cada evento de status/WebSocket.
4. **Alinhamento de plataformas:** a documentação mencionava aplicativos mobile nativos iOS/Android, embora o atendimento mobile oficial seja feito pelo **Web PWA (`openmoney.app.br`)**, mantendo o `coletor/` apenas como componente legado de uso residual.

## Decisão

1. **Modularização do Backend Cloudflare fora de `functions/`:**
   - No Cloudflare Pages Functions, qualquer arquivo `.js` dentro de `functions/` é exposto automaticamente como rota HTTP. Por isso, todos os módulos extraídos foram posicionados em `cloudflare/api/` (`schema.js`, `http.js`, `crypto.js`, `email.js`, `storage.js`, `sync.js`, `finance.js`, `mcp.js`) e `cloudflare/api/routes/` (`market.js`, `oauth.js`, `auth.js`, `sync.js`, `db.js`, `backups.js`, `audit.js`, `ai.js`, `tokens.js`, `mcp.js`).
   - [functions/api/[[route]].js](../../functions/api/%5B%5Broute%5D%5D.js) passou a atuar como roteador fino (~185 linhas), preservando exatamente as 4 exportações exigidas por [functions/_middleware.js](../../functions/_middleware.js) (`onRequest`, `getOAuthProtectedResourceMetadata`, `getOAuthAuthorizationServerMetadata`, `logMcpDiagnostic`).
   - Adicionamos [cloudflare/package.json](../../cloudflare/package.json) (zero dependências externas) e a suíte em `cloudflare/tests/` usando `node:test` + `MockD1Database`, cobrindo criptografia `AES-256-GCM`, chunks D1, JWT de 90 dias, `POST /api/auth/refresh`, guarda Anti-Wipe `HTTP 409`, deltas Sync v2 e paridade financeira (`invKeyForJs`, IR regressivo e dias úteis ANBIMA).

2. **Pipeline de CI no GitHub Actions:**
   - Criado [.github/workflows/ci.yml](../../.github/workflows/ci.yml) executando em `push` e `pull_request` para `main`:
     - Job `flutter`: `flutter pub get`, `flutter analyze --no-fatal-infos` e `flutter test`.
     - Job `backend`: `node --test cloudflare/tests/*.test.js` em Node 22 LTS.

3. **Modularização dos 5 Monólitos de UI via `part` / `part of`:**
   - Aplicado o mesmo padrão validado no `MoneyStore` ([lib/store/money_store.dart](../../lib/store/money_store.dart)) aos arquivos [lib/ui/modals/transaction_modal.dart](../../lib/ui/modals/transaction_modal.dart), [lib/ui/modals/cloud_account_modal.dart](../../lib/ui/modals/cloud_account_modal.dart), [lib/ui/app_shell.dart](../../lib/ui/app_shell.dart), [lib/ui/views/account_ledger_view.dart](../../lib/ui/views/account_ledger_view.dart) e [lib/ui/views/investments_view.dart](../../lib/ui/views/investments_view.dart), preservando 100% da API pública e comportamento visual.

4. **Otimização de Rebuilds no `AppShell` e `MoneyStore`:**
   - Em [lib/ui/app_shell.dart](../../lib/ui/app_shell.dart), o gate de carregamento Cloud (`isCloudMode && isAuthenticated && !hasLoadedRemoteState`) foi isolado em um `ValueNotifier<bool>` (`_cloudLoadingGate`), desacoplando `SyncEngine.instance` e `CloudSyncService.instance` do `ListenableBuilder` principal da tela ativa e mantendo os listeners de sync restritos à tela de carregamento Cloud e aos indicadores de status.
   - Em [lib/store/money_store.dart](../../lib/store/money_store.dart), foi adicionado `navNotifier` (`ValueNotifier<NavModule>`) e garantido o incremento de `dataRevision` em `rebuildIndexes()`, mantendo `_notify()` retrocompatível.

5. **Estratégia Oficial Mobile via Web PWA:**
   - Formalizado em [AGENTS.md](../../AGENTS.md), [README.md](../../README.md) e [compilado-do-sistema.md](../architecture/compilado-do-sistema.md) que os alvos oficiais são **Desktop nativo (macOS e Windows)** e **Web PWA (`openmoney.app.br`)** (responsivo para iOS/iPadOS e Android, sem apps mobile nativos no momento), mantendo `coletor/` como legado de uso residual.

## Consequências

- **Positivas:** regressões críticas de backend (Anti-Wipe `409`, refresh JWT 90d, criptografia e Sync v2) e de UI passam a ser detectadas automaticamente no CI; arquivos de UI e backend tornam-se significativamente menores e isolados por domínio; eventos frequentes de status do `SyncEngine` deixam de reconstruir a view principal do usuário.
- **Cuidados contínuos:** novos módulos JavaScript do backend devem sempre residir em `cloudflare/api/` (nunca soltos em `functions/`) e usar extensões explícitas `.js` nos imports ESM.
