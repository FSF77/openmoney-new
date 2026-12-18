# Memória do Projeto e Arquitetura Unificada (OpenMoney Flutter)

Este documento registra as diretrizes, repositório oficial, versionamento e fluxos de build do ecossistema **OpenMoney**.

## Estrutura de Diretórios e Repositórios

| Plataforma / Stack | Caminho Local | Repositório | Finalidade / Observações |
| :--- | :--- | :--- | :--- |
| **Aplicação Oficial Multiplataforma (Flutter / Dart — macOS, Windows e Web PWA)** | `/Users/fabiano/Developer/OpenMoneyFlutter` | [FSF77/openmoney-new](https://github.com/FSF77/openmoney-new) *(Público)* | Fonte única da verdade para todas as regras de negócio, modelos, telas, sincronização Cloud Sync v2 (Cloudflare D1 / Durable Objects) e distribuição oficial. |
| **Documentação Oficial do Ecossistema (Arquitetura, ADRs, Manuais)** | `/Users/fabiano/Developer/OpenMoneyFlutter/docs` | [FSF77/openmoney-new/docs](https://github.com/FSF77/openmoney-new/tree/main/docs) | Raiz única oficial de documentação, ADRs, diagramas de arquitetura, dicionário de dados e manuais do usuário. |
| **Legado Arquivado (Swift — Descontinuado na v2.5.0)** | `/Users/fabiano/Developer/OpenMoneySwift` | [FSF77/openmoney-swift](https://github.com/FSF77/openmoney-swift) / [FSF77/openmoney-swift-releases](https://github.com/FSF77/openmoney-swift-releases) | Congelado e descontinuado na `v2.5.0` (ADR 029). Não recebe novas alterações. |

> [!NOTE]
> O nome do repositório oficial no GitHub (`FSF77/openmoney-new`) é mantido intencionalmente para preservar a retrocompatibilidade integral do auto-update Desktop (`raw.githubusercontent.com/FSF77/openmoney-new/...`), dos instaladores rápidos via terminal e da integração contínua com Cloudflare Pages (`openmoney.app.br`).

---

## Diretrizes de Desenvolvimento

1. **Fonte Única da Verdade (Single-Stack Flutter):**
   - Toda evolução funcional, ajuste ou correção é implementada exclusivamente no projeto **Flutter / Dart** (`/Users/fabiano/Developer/OpenMoneyFlutter`), garantindo suporte coeso e comportamento consistente para **Desktop (macOS e Windows)** e **Web PWA (`openmoney.app.br`)** — cujo layout responsivo atende também dispositivos móveis (iOS/iPadOS e Android) via navegador/PWA, sem apps mobile nativos dedicados no momento (`coletor/` permanece no repositório apenas como PWA legado de uso residual).
   - Toda mudança deve contemplar todas as plataformas atendidas pelo código Flutter (Desktop, Web e Mobile responsivos); se alguma plataforma exigir tratamento específico ou tiver limitação nativa (ex.: OCR local Desktop vs. Web), documentar e tratar explicitamente.
   - **Operação Híbrida Unificada (Modo Local ↔ Online com Cloud Sync v2):** O aplicativo suporta nativamente operação híbrida completa: uso 100% offline local sobre arquivo `openmoney.json` e sincronização em tempo real (Sync v2) via Cloudflare Pages Functions, D1 e Durable Objects com resolução granular por registro, WebSocket, snapshot binário Gzip, autenticação em duas etapas, backups de segurança locais/nuvem e Anti-Wipe Guard.
   - **Organização Modular do `MoneyStore` (`lib/store/`):** O estado global (`ChangeNotifier`) é mantido em `lib/store/money_store.dart` (núcleo, campos, construtor, `boot()`, `save()`, `rebuildIndexes()`, `_notify()`, `dispose()` e membros `static`) e dividido por domínio em arquivos `part` + `extension` (`money_store_accounts.dart`, `money_store_cloud_backup.dart`, `money_store_investments.dart`, `money_store_planning.dart`, `money_store_preferences.dart`, `money_store_reports_io.dart`, `money_store_taxonomy.dart`, `money_store_transactions.dart`). Novos métodos devem ser adicionados ao `part` do domínio correspondente (ou a um novo `part` de domínio), mantendo campos/construtores/`@override`/`static` em `money_store.dart` e utilizando `_notify()` em vez de `notifyListeners()` dentro das `extension`s.
   - **Paridade Obrigatória com o Servidor MCP (`cloudflare/api/`):** Toda nova funcionalidade, classe ou campo de modelo, regra contábil/tributária ou alteração relevante de negócio implementada no app Flutter DEVE ser avaliada quanto ao impacto no **Servidor MCP / OpenAPI** (`cloudflare/api/finance.js`, `cloudflare/api/mcp.js`, `cloudflare/api/storage.js` e `cloudflare/api/routes/`). Sempre que aplicável, atualizar os cálculos em JS, os schemas e respostas das ferramentas MCP e os respectivos testes de paridade (`node --test cloudflare/tests/*.test.js`).

2. **Compatibilidade da Base de Dados (`openmoney.json`) e Regras de Persistência / Anti-Wipe:**
   - **Schema unificado `v: 7`**: regras estritas de leitura/escrita, campos em centavos inteiros (`amt`, `opening`), debounce de 350ms, migração de chaves de faturas para a competência de vencimento (`dueDay <= closeDay`) e backup atômico diário (até 4 snapshots `.zip` diários e retenção mínima de 7+ dias).
   - **Cache Cloud Isolado e Escrita Atômica (`Sync v2`):** Snapshots em cache offline no Desktop/Mobile são gravados em arquivos individuais por conta (`cloud_cache/<key>.json`), separados do arquivo leve de metadados (`sync_kv_store.json`), sempre via escrita atômica (`.tmp.<pid>` + `rename`) para prevenir corrupção pós-atualizações. Na Web, utilizam `window.localStorage`.
   - **Validação de Cache e Inicialização Segura:** O `boot()` executa sincronamente antes do primeiro frame; enquanto `!hasLoadedRemoteState` no modo Online, a interface exibe a tela de carregamento Cloud (nunca tela zerada). Caches locais vazios (`txs.isEmpty` e conta `'a1'` padrão zerada) para contas com `revision > 1` são descartados automaticamente, forçando `forceFullPull: true` com até 3 retentativas.
   - **Bloqueio Anti-Wipe em 3 Camadas:** Deltas pré-carga (`_applyIncomingDelta`) e gravações/compactações vazias não forçadas (`_isSuspiciousEmptyDb` no `SyncEngine` e `CloudSyncService`) são bloqueados no cliente; `disconnectLocalDatabase()` interrompe obrigatoriamente o `SyncEngine`; e o backend Cloudflare (`PUT /api/db`) bloqueia com `HTTP 409` qualquer payload `< 50 KB` sobre bases `chunked:*` sem `force=true` explícito (incluindo requisições `compactSeq`).
   - **Isolamento Absoluto de Testes Automatizados (Zero-Impact Guard):** O `MoneyStore` e a camada de I/O nativo (`platform_io_native`) detectam automaticamente `Platform.environment['FLUTTER_TEST']` e redirecionam o `Application Support` para diretórios temporários (`OpenMoney_Test_Support`). Testes automatizados (`flutter test`) nunca acessam ou gravam no `config.json` real da máquina de desenvolvimento nem alteram referências de bases ou contas locais/nuvem.
   - **Atualização Compulsória do Dicionário de Dados (`docs/architecture/dicionario-de-dados.md`):** Toda e qualquer adição, alteração ou remoção de campos em modelos locais (`openmoney.json`), tabelas relacionais no Cloudflare D1, estruturas em memória (DTOs) ou chaves de persistência/sincronização DEVE ser documentada e sincronizada imediatamente no Dicionário de Dados oficial, mantendo descrições, tipos, valores padrão, chaves primárias/estrangeiras e regras de validação rigorosamente atualizadas em todo desenvolvimento.

3. **Política de Versionamento (CalVer + Build Sequencial):**
   - **Versão por Data (`CalVer — YYYY.M.D`):** Controlada em `pubspec.yaml` no formato `YYYY.M.D+BUILD` (ex: `2026.11.24+170`), sem zeros à esquerda nos segmentos de mês/dia para compatibilidade estrita com a especificação do `pubspec.yaml` do Dart/Flutter.
   - **Build Number (`+BUILD`):** Incrementado automaticamente (`+1`) a cada compilação de release no `pubspec.yaml` e sincronizado em `lib/services/update_service.dart` e `version.json` (servindo também como critério de desempate para múltiplos builds publicados no mesmo dia).

4. **Diretriz de Documentação e Manuais (User-First Always):**
   - **Atualização Compulsória de ADRs, Guias de Uso e FAQ:** A cada nova funcionalidade, decisão arquitetural ou alteração relevante de comportamento, é obrigatório **criar ou atualizar**:
     - O respectivo **ADR** em `docs/adr/` (registrando contexto, decisão, regras e impacto).
     - O **Guia de Uso** correspondente em `docs/manual/` (seguindo a ordem centrada no usuário abaixo).
     - O **FAQ oficial** em `docs/manual/faq.md` (adicionando ou atualizando perguntas, respostas e links).
     - O índice de documentação no `README.md` da raiz sempre que novos arquivos forem criados.
   - Todo manual e guia de uso (`docs/manual/`) deve seguir estritamente a ordem centrada no usuário:
     1. Passo a passo prático de configuração e uso na perspectiva do usuário final (telas, botões, fluxo de 1 clique, interfaces suportadas).
     2. Exemplos práticos de comandos, prompts e casos reais de uso do dia a dia.
     3. Gestão prática de acessos, segurança na visão do usuário e FAQ de dúvidas comuns.
     4. Detalhamento técnico, arquitetura, fluxos RFCs, APIs e especificações internas apenas nas seções finais, servindo como complemento para desenvolvedores e administradores.
   - **Regras de Padronização de Arquivos, Títulos e Links (`docs/` e `README.md`):**
     - **ADRs (`docs/adr/`):** nome no padrão `NNN-slug-em-ingles-kebab-case.md` (numeração sequencial estrita sem duplicações — sempre verificar o último `NNN` existente antes de criar um novo ADR); título `H1` obrigatório `# ADR NNN: <Título em Português>` (sempre dois-pontos `:`, nunca travessão `—`).
     - **Granularidade de ADRs (1 Decisão Arquitetural = 1 ADR):** criar um novo ADR apenas para decisões arquiteturais relevantes (novo módulo, mudança de schema/D1, segurança/autenticação, regra contábil ou escolha de biblioteca/protocolo com trade-offs), sem misturar múltiplos assuntos não relacionados no mesmo ADR. Para ajustes pontuais de UI/UX, ergonomia ou correções de bugs, atualizar apenas o `CHANGELOG.md`, o guia do usuário correspondente, o `faq.md`, o `README.md` / notas de release (ou acrescentar uma seção curta no ADR do módulo já existente).
     - **`CHANGELOG.md` (Raiz):** registrar refinamentos de UI/UX, correções de bugs e pequenos ajustes de regras sob `## [Não Publicado]` (*Adicionado / Alterado / Corrigido / Documentação*), promovendo para `## [YYYY.M.D]` a cada release.
     - **Testes como Documentação Viva:** pequenos ajustes de regras de negócio e correções de bugs devem ser acompanhados de teste unitário ou de regressão em `test/` com nome descritivo.
     - **Comentários no Código:** comentar o *porquê* (restrições não óbvias, regras contábeis sutis ou armadilhas de plataforma), evitando comentários redundantes sobre *o quê* o código faz.
     - **Commits Semânticos:** utilizar prefixos claros (`feat:`, `fix:`, `refactor:`, `docs:`, `test:`) para manter o histórico do Git legível.
     - **Manuais (`docs/manual/`):** nome no padrão `guia-<tema-em-portugues-kebab-case>.md` (exceto `faq.md`); título `H1` obrigatório `# Guia do Usuário: <Tema>` (sem emojis soltos no `H1`).
     - **Arquitetura (`docs/architecture/`):** nome em `kebab-case` em português (`dicionario-de-dados.md`, `compilado-do-sistema.md`, `diagrama-arquitetura-flutter.md`, etc.).
     - **Links Obrigatórios (GitHub-Safe):** nunca usar caminhos absolutos `file:///Users/...` dentro de arquivos `.md`; utilizar sempre **caminhos relativos** (`../../lib/...`, `../adr/...`, `docs/manual/...`) para funcionar tanto no GitHub quanto no IDE. Referências à antiga stack Swift descontinuada na `v2.5.0` devem ser apenas textuais em código (ex.: `` `OpenMoneySwift/...` *(legado arquivado)* ``), nunca links quebrados.
     - **Checklist Compulsório de Índice:** todo arquivo criado ou renomeado em `docs/` deve ser imediatamente indexado no `README.md` (seção *Documentação Oficial do Ecossistema*), com `0` links quebrados.

---

## Fluxo Automatizado de Releases (OpenMoney Flutter)

### 1. macOS & Web (Cloudflare Pages)
- **Comando único de compilação e publicação:**
  ```bash
  cd /Users/fabiano/Developer/OpenMoneyFlutter
  ./scripts/publish_release_macos.sh ["Notas da Versão"]
  ```
  *(Exemplo: `./scripts/publish_release_macos.sh "Notas da versão..."` — a versão assume automaticamente a data do dia `YYYY.M.D`, ou pode ser informada opcionalmente como `./scripts/publish_release_macos.sh 2026.11.24 "Notas da versão..."`)*
- **Comportamento automatizado:**
  1. Promove automaticamente `## [Não Publicado]` do `CHANGELOG.md` para `## [YYYY.M.D]` (via `scripts/promote_changelog.py`) e usa seus itens como `"notes"` no `version.json` caso nenhum comentário manual seja informado; incrementa o build no `pubspec.yaml` (`+1`), sincroniza `lib/services/update_service.dart`, `version.json` e atualiza a seção de downloads no `README.md` com a nova versão compilada para macOS e Web.
  2. Compila o binário macOS release (`flutter build macos --release`) e a versão Web (`web-dist/`).
  3. No repositório ([`FSF77/openmoney-new`](https://github.com/FSF77/openmoney-new)): commita os arquivos (incluindo `README.md` e `docs/`), gera o pacote `.zip`, atualiza a tag `v${VERSION}` e faz `git push origin main`.

### 2. Windows
- **Fluxo encadeado após o macOS:**
  1. O release deve ser publicado **primeiro no macOS** (que define versão, notas e build).
  2. No Windows, execute:
     ```cmd
     scripts\publish_release_windows.bat
     ```
  3. Ao confirmar com `S`, o script executa `git pull origin main` (puxando a versão, build e notas exatas do Mac), compila o binário Windows, atualiza a chave `"windows"` no `version.json`, atualiza a seção de downloads no `README.md` com os links e hashes do pacote Windows compilado e faz push (incluindo `README.md`) com a tag `v${VERSION}-windows`.
