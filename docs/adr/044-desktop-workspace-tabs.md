# ADR 044: Abas de Múltiplas Bases e Contas no Desktop

## Contexto

Usuários do **OpenMoney** no Desktop (macOS e Windows) frequentemente gerenciam mais de uma base financeira (ex.: finanças pessoais e empresa, ou conta Cloud principal e base local de arquivo). Até então, a aplicação mantinha apenas um `MoneyStore` ativo na árvore de interface e trocava de contexto por meio de `switchToCloudMode` / `switchToLocalMode`, exigindo recarga manual e perda do contexto visual anterior.

Havia duas opções arquiteturais:
1. **Multi-instância completa de `CloudSyncService` e `SyncEngine`:** refatorar ~60 pontos de acoplamento aos singletons para manter múltiplas sessões e conexões WebSocket simultâneas em tempo real.
2. **Hot-swap de um único `SyncEngine` ativo com múltiplos `MoneyStore` em memória:** manter um `MoneyStore` por aba (até 5 abas) e pausar a sincronização das abas em segundo plano, reaproveitando o ciclo `stop()` / `switchToSavedAccount()` / `start()` e a persistência isolada por `userId` (`openmoney_sync_seq_v2_<userId>`, `openmoney_sync_outbox_v2_<userId>`, `cloud_cache/<userId>`).

## Decisão

Adotamos a arquitetura **Hot-swap Desktop-only (`WorkspaceManager` + `WorkspaceDescriptor`)**, controlada pela flag local do dispositivo `enableWorkspaceTabs` (desligada por padrão):

1. **Escopo restrito ao Desktop (macOS e Windows):** na Web/PWA (`kIsWeb`), `WorkspaceManager` e `WorkspaceTabBar` não são instanciados, preservando integralmente o fluxo atual de autenticação e cota de `localStorage`.
2. **Limite de 5 abas simultâneas (`WorkspaceManager.maxTabs = 5`):** mantém o consumo de memória previsível e evita proliferação de conexões.
3. **Reordenação por arrastar e soltar (*drag-and-drop*):** `WorkspaceTabBar` usa `ReorderableListView` horizontal conectado a `WorkspaceManager.reorder()`, persistindo imediatamente a ordem em `workspaceTabs`.
3. **Um `MoneyStore` por aba, um `SyncEngine` ativo por vez:**
   - Trocar de aba executa `flushPendingSave()`, faz sync *best-effort* (timeout de 3 s) na aba Cloud que está saindo, salva a sessão, executa `SyncEngine.stop()`, troca a conta ativa no `CloudSyncService` e inicia o `SyncEngine` na nova aba com `hasValidLocalCache: true` (fazendo *catch-up* imediato do `outbox` local e dos deltas desde `lastSeq`).
   - Abas locais em segundo plano mantêm seu `FileSystemWatcher` e timer de backup local de 30 minutos normalmente, pois operam sobre o `dbPath` da própria instância.
4. **Proteções contra condições de corrida e vazamento (R1–R5):**
   - **R1 (respostas atrasadas):** `SyncEngine` mantém `_generation` incrementado em `stop()`/`resetForAccountSwitch()`, descartando qualquer resposta HTTP/WebSocket ou timer de compactação de gerações anteriores.
   - **R2 (store em segundo plano):** `onLocalSave` exige `from == _store`, impedindo que um timer de debounce tardio escreva na conta ativa.
   - **R3 (identidade única):** `WorkspaceDescriptor.identityKey` canonicaliza caminhos locais (`resolveSymbolicLinksSync`, caixa-insensível no Windows) e `cloud:<userId>`, focando a aba já aberta em vez de duplicar.
   - **R4 (mudança de identidade e remoção de conta):** se a aba ativa trocar de arquivo/conta ou uma conta salva for removida, o `WorkspaceManager` atualiza o descritor e fecha eventuais abas duplicadas ou órfãs.
   - **R5 (modais):** atalhos `⌘/Ctrl+T`, `⌘/Ctrl+W` e `⌘/Ctrl+1..5` são ignorados quando `Navigator.canPop()` é verdadeiro.
5. **Restauração preguiçosa (*lazy*):** ao reabrir o app com a flag ativa, apenas a aba ativa é carregada no `boot()`; as demais abas salvas em `workspaceTabs` são restauradas apenas como descritores e instanciadas no primeiro clique.
6. **Temas visuais por conta (R10):** `OpenMoneyApp` lê `isDarkMode`, `fontScale`, `accentColorKey` e `isFlatClean` do `activeStore`, preservando a identificação visual por conta sem copiar preferências entre abas.

## Consequências

- **Positivas:** refatoração cirúrgica sem quebrar `boot()`, Anti-Wipe, formato `v: 7` do `openmoney.json`, backend Cloudflare ou servidor MCP; troca instantânea entre bases em memória; flag desligada por padrão garante zero regressão para quem não habilitar.
- **Limitações aceitas:** abas Cloud em segundo plano não recebem atualizações via WebSocket enquanto inativas (sincronizam imediatamente ao voltar para a aba); duas bases locais continuam compartilhando as preferências visuais do `config.json`.
