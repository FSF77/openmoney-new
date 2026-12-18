# Guia do Usuário: Abas de Bases e Contas no Desktop

No **OpenMoney Desktop (macOS e Windows)**, você pode manter até **5 bases locais (`.json`) e/ou contas do OpenMoney Cloud abertas ao mesmo tempo** em abas no topo da janela, alternando entre elas como em um navegador.

> [!NOTE]
> Este recurso é exclusivo dos aplicativos **Desktop (macOS e Windows)** e vem **desativado por padrão** (*beta*). Na versão Web/PWA, o comportamento permanece o padrão de uma conta por janela.

---

## 1. Como Ativar e Usar Passo a Passo

### Ativar o recurso
1. No menu lateral, abra **Configurações** (`⌘/Ctrl + ,`).
2. Na seção **Geral & Inicialização**, ative a chave **Abas de bases e contas (beta)**.
3. A barra de abas aparece imediatamente no topo da tela.

### Abrir uma nova aba
1. Clique no botão **`+`** no canto direito da barra de abas (ou pressione **`⌘/Ctrl + T`**).
2. Escolha uma das opções no menu:
   - **Contas Cloud Salvas:** abre diretamente uma conta Cloud já conectada anteriormente neste computador.
   - **Bases Locais Recentes:** abre um arquivo `.json` recente em uma nova aba.
   - **Abrir arquivo local…:** abre o seletor de arquivos do sistema para escolher outro `.json`.
   - **Conectar outra conta Cloud…:** abre o painel para entrar em uma nova conta online.

### Alternar, reordenar e fechar abas
- **Alternar:** clique na aba desejada ou pressione **`⌘/Ctrl + 1`** até **`⌘/Ctrl + 5`**.
- **Reordenar:** clique e **arraste a aba horizontalmente** para a posição desejada; a sequência é salva automaticamente para as próximas aberturas.
- **Fechar:** clique no **`×`** da aba ou pressione **`⌘/Ctrl + W`** (a última aba restante não pode ser fechada).
- **Identificação visual:** cada aba mostra o ícone de nuvem (Cloud) ou arquivo (Local), o título da base/conta e, na aba Cloud ativa, o indicador colorido de sincronização. Além disso, cada conta Cloud mantém seu próprio tema (claro/escuro e cor de destaque).

---

## 2. Exemplos Práticos no Dia a Dia

- **Pessoal + Empresa (MEI/PJ):** mantenha a sua conta pessoal Cloud na Aba 1 (tema azul) e o arquivo local ou conta Cloud da empresa na Aba 2 (tema esmeralda), alternando com `⌘/Ctrl + 1` e `⌘/Ctrl + 2` ao conferir extratos.
- **Base oficial + Base de arquivo histórico/simulação:** abra sua conta principal na Aba 1 e uma base `.json` antiga ou de testes na Aba 2 para consultar lançamentos sem sair da sua conta atual.

---

## 3. Segurança, Sincronização e Dúvidas Comuns

- **O que acontece com o Cloud nas abas em segundo plano?**
  Para economizar rede, bateria e evitar conflitos, a sincronização automática fica **pausada** nas abas que estão em segundo plano. Ao sair de uma aba Cloud, o aplicativo salva e envia imediatamente as alterações pendentes (*best-effort*); ao voltar para ela, baixa na hora todas as novidades ocorridas no servidor (*catch-up*).
- **Posso abrir a mesma base ou conta em duas abas?**
  Não. Se você tentar abrir um arquivo ou conta que já está aberto (mesmo por atalho/symlink), o OpenMoney apenas foca a aba já existente, evitando edição concorrente sobre os mesmos dados.
- **E se eu fechar o aplicativo com várias abas abertas?**
  Na próxima abertura, a última aba usada abre imediatamente e as demais permanecem na barra sem consumir memória até você clicar nelas.
- **E se eu desativar a opção nas Configurações?**
  As abas de fundo são fechadas com segurança (salvando eventuais pendências antes) e o aplicativo volta ao modo tradicional de janela única.

---

## 4. Detalhes Técnicos (Desenvolvedores)

- **Arquitetura:** descrita no [ADR 044: Abas de Múltiplas Bases e Contas no Desktop](../adr/044-desktop-workspace-tabs.md).
- **Persistência:** `config.json` armazena `enableWorkspaceTabs`, `workspaceTabs` e `activeWorkspaceId` (ver [Dicionário de Dados](../architecture/dicionario-de-dados.md)).
- **Isolamento de Sync:** `SyncEngine` utiliza contador de geração (`_generation`) e guarda de instância em `onLocalSave(..., from: store)` para impedir vazamento de deltas ou *outbox* entre contas durante trocas rápidas.
