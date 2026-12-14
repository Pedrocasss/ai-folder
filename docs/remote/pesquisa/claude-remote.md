# Análise: egoan82/claude-remote

Data da análise: 2026-12-14. Código lido a partir de um clone superficial (50 commits) e da API do GitHub.

## Resumo

PWA mais servidor Node que lista, mostra e controla sessões do Claude Code a correr em tmux, a partir do telemóvel, através de `tailscale serve`. É o projeto mais próximo da ideia do AI Folder Remote. Tem uma vista terminal (xterm.js), uma vista chat (lê o transcript `.jsonl`), push, uma vista "Office" e vários extras de UX. Limitações que contam para nós: **só Linux** (lê `/proc`), **só Claude**, sem testes, sem releases, um único autor e um mês e meio de vida. Serve como referência de desenho e de heurísticas, não como base de código para macOS.

## Licença

MIT, copyright 2026 do autor do repositório (ficheiro `LICENSE`). Compatível com o nosso MIT: podemos adaptar código mantendo o aviso de copyright.

## Arquitetura

- Servidor: Node >= 20, ES modules, **um único `server.js` (586 linhas)** com `http` nativo (sem Express) mais módulos em `lib/` (`tmux.js` 468, `transcript.js` 393, `office.js` 277, `push.js`, `skills.js`, `snippets.js`, `favorites.js`).
- Dependências (6): `node-pty` 1.0.0, `ws` 8.21.3, `web-push` 3.6.7, `@xterm/xterm` 5.5.0, `@xterm/addon-fit`, `@highlightjs/cdn-assets`. Nenhuma framework.
- Frontend: JavaScript puro, sem build. `public/app.js` (2475 linhas), `office.js` (1031), `style.css` (792), `office.css`, `sw.js` (77), `manifest.webmanifest`. Total aprox. 6760 linhas de código próprio.
- tmux:
  - Lê com `tmux list-panes -a -F ...` (campos como `pane_pid`, `pane_current_path`, `window_activity`, `pane_start_command` e uma opção própria `@cr_term`) e `tmux list-clients`.
  - Lê o ecrã com `capture-pane -p -J -t <pane>` (e `-S -N` para histórico).
  - Escreve com `send-keys -l` (texto), `send-keys -H` (bytes em hexadecimal), `send-keys Enter/Tab`, e `send-keys -X scroll-up/down` no modo cópia.
  - **Não usa control mode (`tmux -C`)** nem `pipe-pane`. A vista terminal é um **`tmux attach-session` dentro de um pty (`node-pty`)** ligado por WebSocket ao xterm.js: o telemóvel é mais um cliente tmux real (opção `-f ignore-size` para não redimensionar a janela).
  - Cada chamada é um `execFile('tmux', ...)` com timeout de 5 s; sem ligação persistente.
- Chat: encontra o transcript da sessão via `/proc/<pid>/environ` (`CLAUDE_CONFIG_DIR`) e `<config>/sessions/<pid>.json`, faz parse dos últimos 8 MB do `.jsonl` e avisa a página por Server-Sent Events (`/api/panes/:pane/watch`) quando o ficheiro muda.
- Sessões novas: `POST /api/sessions`, comandos permitidos por `CLAUDE_CMDS` (validados por regex `^[\w.-]+$`), lançados com `$SHELL -ilc "claude...; exec $SHELL -il"`.

## Sessões e estado

- Deteção: `tmux list-panes -a`, depois percorre a árvore de processos em `/proc` (profundidade até 4) à procura de um processo cujo `comm` seja `claude`. Também deteta shells "sobras" depois de o Claude sair (sessão terminada) e se há terminal real ligado (clientes tmux que não sejam filhos do próprio servidor).
- Estado: **heurística sobre o texto do ecrã** (`guessState` em `lib/tmux.js`), com quatro valores:
  - `waiting`: aparecem padrões como "Do you want to", "Would you like to", `❯ 1.`, `(y/n)`, "Enter to confirm", e não há a caixa de input à vista (duas linhas `────` com `❯` por baixo);
  - `working`: "esc to interrupt" ou linha de spinner (`✻ Levitating… (3m 24s ...)`);
  - `agents`: agentes em segundo plano ("Waiting for N background agent");
  - `idle`: o resto.
  Também extrai pré-visualização, contagem de tokens e nomes de agentes a partir do ecrã.
- Frágil por natureza: depende do texto exato da TUI do Claude Code; qualquer mudança de versão pode partir as expressões regulares (os comentários no código citam vários casos já corrigidos).
- Notificações e eventos de fim de turno usam hooks (ver abaixo), que são um sinal mais fiável do que o ecrã.
- Vista "Office": mapa em direto de todas as sessões, mensagens entre sessões (`lib/office.js`).

## Notificações

- Web Push com VAPID (`web-push`). Chaves e subscrições em `data/` (`vapid.json`, `subscriptions.json`, modo 0600, pasta 0700). Subscrições mortas (404/410) são removidas. TTL 300 s, urgência alta.
- Origem dos eventos: **hooks `Notification` e `Stop` do Claude Code** (`hooks/notify.sh`) que fazem `curl` a `127.0.0.1:7690/api/hook` com o `TMUX_PANE`; o script nunca bloqueia (timeout 3 s, `exit 0`). `scripts/install-hooks.js` acrescenta os hooks a um ou vários `settings.json`, é idempotente e faz cópia de segurança.
- Não notifica sessões que estejam a ser vistas na app. O aviso "terminou" é opcional por dispositivo (`NOTIFY_ON_STOP` ou preferência por subscrição).
- iOS: o README indica instalar via Safari, Partilhar, "Adicionar ao ecrã principal", depois ativar o push em Ajustes, e diz que HTTPS é obrigatório (por isso o `tailscale serve`). **Não encontrei** no README nem no código nenhuma confirmação explícita de testes em iPhone com push a funcionar, nem versão mínima de iOS. O próprio texto menciona o ícone na barra de estado do Android (commit `186a8b7`), o que sugere que o foco de testes é Android.

## Segurança

- O servidor escuta **só em `127.0.0.1:7690`** (`HOST` configurável). `tailscale serve --bg --https=443 http://127.0.0.1:7690` (alvo `make serve`) publica-o dentro da tailnet com HTTPS real. Sem Funnel.
- **Não há token, palavra-passe nem emparelhamento.** A autenticação é delegada ao Tailscale:
  - Pedidos vindos do `tailscale serve` trazem `x-forwarded-for` (IP do dispositivo) e `tailscale-user-login`; o servidor compara com `ALLOWED_LOGINS` e/ou `ALLOWED_IPS`.
  - **Por omissão, acesso pela tailnet negado** se ambas as listas estiverem vazias (salvo `ALLOW_ANY_TAILNET=1`).
  - Acesso local (sem esses cabeçalhos) é sempre permitido.
- Contra CSRF e DNS rebinding: só aceita `Host` e `Origin` que sejam `localhost`/`127.0.0.1`/`[::1]` ou `*.ts.net`.
- `/api/hook` só aceita chamadas da própria máquina, sem `Origin` e sem cabeçalhos de tailnet (`isLocalCall`).
- Pontos fracos: um processo local qualquer (ou qualquer página que consiga pedidos sem `Origin` ao `127.0.0.1`) tem acesso total, porque o acesso local é isento; quem chega ao servidor controla a shell (terminal completo), por isso a segurança depende por inteiro da configuração correta das ACL do Tailscale e das listas de permissão. Não há registo de auditoria nem limites de taxa (não encontrados).
- Credenciais: pesquisei `credentials`, `oauth` e `token` no servidor e em `lib/`. Não toca em tokens OAuth do Claude; só lê `CLAUDE_CONFIG_DIR` do ambiente do processo, a pasta `sessions/` e os transcripts. Escreve nos `settings.json` apenas para instalar os hooks. Compatível com a nossa regra de não mexer em credenciais.
- Documentação extra: `docs/tailscale-acl.hujson` (exemplo de ACL) e `docs/two-tailnets.md` (computador em duas tailnets, com serviço `tailscaled-personal` em modo userspace).

## Agentes e contas

- Outros agentes (Codex, Gemini, Grok, aider): **não suportados**. `grep` por codex/gemini/grok/aider no servidor e em `lib/` não devolve nada. A deteção procura literalmente o processo `claude` e o estado vem de padrões do ecrã do Claude.
- Várias contas: **sim, de forma implícita**. Lê `CLAUDE_CONFIG_DIR` de `/proc/<pid>/environ` e mostra a conta (`~/.claude-work` -> "work"; `claude-personal` -> "personal"; sem variável -> "default"); `CLAUDE_CMDS` aceita vários comandos/alias para abrir sessões novas com contas diferentes; `install-hooks.js` aceita vários `settings.json`. Tudo isto é Linux (`/proc`).
- macOS: o README declara **não suportado como anfitrião** ("Not as the host: it reads /proc"), "contributions welcome". Também assume `gnome-terminal` por omissão para abrir a sessão no portátil (`LAPTOP_TERMINAL`).

## Atividade

- Criado a 2026-10-27; último push a 2026-12-10 (50 commits, tudo de um único autor).
- 0 estrelas, 0 forks, 0 issues abertas, sem releases, sem pasta de testes nem CI (`ls .github tests` falha). `package.json` está em versão 0.1.0 e `private: true`.
- Ritmo de desenvolvimento alto nas últimas semanas (quase diário em dezembro), mas sem comunidade nem validação externa.
- Documentação: README em inglês e espanhol (cerca de 49 KB cada), comentários do código em espanhol.

## Reaproveitar

Reutilizável como ideia ou com adaptação, respeitando o MIT:

1. **Modelo de segurança**: servidor em loopback, `tailscale serve` para HTTPS, lista de permissão por `tailscale-user-login` e IP, negação por omissão, validação de `Host` e `Origin`. Podemos adotar o mesmo princípio, ou ir mais longe com emparelhamento por QR e tokens por dispositivo.
2. **Vista terminal**: `node-pty` mais `tmux attach-session -f ignore-size` mais xterm.js sobre WebSocket. Simples e dá o terminal real; alternativa melhor para nós é o control mode, que dá eventos em vez de polling.
3. **Escrita no tmux**: `send-keys -l` para texto, `-H` para bytes e `Enter` à parte com pequena pausa; modo cópia para scroll.
4. **Heurísticas de estado** como ponto de partida para o Claude (`guessState`, `hasInputBox`, contagem de agentes), a copiar para um ficheiro de padrões por agente.
5. **Push**: arquitetura VAPID, limpeza de subscrições 404/410, preferências por dispositivo, não notificar a sessão que está aberta.
6. **Hooks `Notification`/`Stop`** como sinal fiável de "espera por ti" e "terminou", mais o instalador idempotente com cópia de segurança. Para nós seria preciso instalar por perfil (cada `CLAUDE_CONFIG_DIR`).
7. **Lançamento por comando guardado** na opção de painel do tmux (`@cr_term`) para marcar sessões, e o padrão `$SHELL -ilc "cmd; exec $SHELL -il"`.
8. **Vista chat a partir do transcript `.jsonl`** e SSE de alterações, útil para uma vista legível no telemóvel (apenas leitura de ficheiros de sessão, não de credenciais).
9. Ideias de UX: vista Office, snippets, favoritos de pastas, upload de imagens para a sessão, visualizador de markdown.

## Fraquezas

- Só Linux: `/proc` para árvore de processos, `comm`, `environ`. No macOS teria de ser reescrito com `ps`/`lsof`/`proc_pidinfo` ou, melhor, com marcas que o próprio lançador escreve (opções `@...` do tmux ou variáveis de ambiente por sessão), em vez de inspecionar processos.
- Só Claude e sem camada de abstração por agente; o estado vem de expressões regulares sobre o ecrã da TUI, frágeis a cada versão.
- Polling com `execFile` por chamada; sem control mode; não escala bem com muitas sessões.
- Ficheiros grandes e monolíticos (`app.js` com 2475 linhas, `server.js` com 586 sem separação de rotas), JavaScript sem tipos, sem build, sem testes, sem CI.
- Sem emparelhamento nem tokens próprios: tudo depende do Tailscale e da configuração do utilizador; acesso local isento.
- Projeto muito novo, de um só autor, sem utilizadores externos: risco de abandono e de falhas de segurança por descobrir.
- Comentários e textos de código em espanhol; o README exige `make` e systemd (Linux).
- Push em iOS não confirmado (ver Notificações).

## Fontes

- Repositório: https://github.com/egoan82/claude-remote
- Licença: https://github.com/egoan82/claude-remote/blob/main/LICENSE
- Servidor e segurança: https://github.com/egoan82/claude-remote/blob/main/server.js
- tmux e estado: https://github.com/egoan82/claude-remote/blob/main/lib/tmux.js
- Push: https://github.com/egoan82/claude-remote/blob/main/lib/push.js
- Hook: https://github.com/egoan82/claude-remote/blob/main/hooks/notify.sh
- Instalador de hooks: https://github.com/egoan82/claude-remote/blob/main/scripts/install-hooks.js
- Transcript: https://github.com/egoan82/claude-remote/blob/main/lib/transcript.js
- README: https://github.com/egoan82/claude-remote/blob/main/README.md
- Duas tailnets: https://github.com/egoan82/claude-remote/blob/main/docs/two-tailnets.md
- API do GitHub (estrelas, issues, datas): https://api.github.com/repos/egoan82/claude-remote
