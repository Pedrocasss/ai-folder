# Pesquisa: Collie (AltanS/collie)

Data da análise: 2026-12-14, sobre a versão 1.32.4 (clone em área temporária, nada alterado no repo). Tudo o que está abaixo vem da documentação e do código do repositório; o que não foi encontrado diz-se "não encontrado".

## Resumo

Collie é uma PWA «mobile-first» auto-alojada que espelha, no telemóvel, os painéis de um multiplexador de terminal (Herdr por omissão; tmux, zellij, tuios, Tern e Rex são suportados em graus diferentes) onde correm agentes (Claude Code, Codex, OpenCode, pi, OMP, Grok, Muse, Cursor, Kiro...). Acede-se por HTTPS via `tailscale serve`. Lê o ecrã e a transcrição, mostra quais as sessões à espera de resposta, deixa responder por texto/voz/teclas e envia notificações Web Push. É o projeto mais próximo do que queremos construir, de longe.

Pontos fortes: a mesma arquitetura que pretendemos (CLIs oficiais não modificadas dentro do multiplexador, nenhum token tocado), emparelhamento por dispositivo, política escrita de «não ler o login do agente», suporte a várias contas por `CLAUDE_CONFIG_DIR`/`CODEX_HOME`, MIT. Pontos fracos: dimensão enorme (centenas de milhares de linhas, praticamente um só autor), escrito em Bun/TypeScript (dependência de runtime que não queremos num app Swift), centrado em Herdr, e a deteção em tmux exige instalar hooks nas definições do Claude.

## Licença

MIT (campo `license` da API do GitHub, `LICENSE` e `package.json`). Há um `TRADEMARKS.md` (o nome/marca Collie não vem coberto pela licença; não lido em detalhe) e código de terceiros embutido (motor de voz Whistle, baseado em `needle`, Apache-2.0). Reutilizar código é permitido com a nota de copyright; a marca não.

## Arquitetura

- Servidor («bridge»): TypeScript a correr em Bun, processo local de longa duração que escuta só em loopback. Um binário `collie` (CLI em `cli/`, com Ink/React para TUI) compila-se com Bun; instala-se por script (`curl | sh`, com verificação de checksums), com systemd/launchd ou `nohup`.
- Frontend: React 19, React Router 7 (modo biblioteca), Tailwind 4, Vite, Playwright para testes e2e; PWA instalável. O estado vem por polling HTTP de `/api/snapshot`, acelerado por eventos do multiplexador (não é WebSocket de terminal).
- Exposição: `tailscale serve` (HTTPS na tailnet, MagicDNS) ou um proxy inverso conforme. O browser nunca fala com o multiplexador; só o bridge.
- Camada «mux port» (`bridge/mux/`, contrato em `MUX_CONTRACT.md`): cada multiplexador é um adaptador com capacidades declaradas e provadas por sondas. Herdr: API por socket Unix (`$HERDR_SOCKET_PATH`). tmux: processo `tmux` (`list-panes -a -F`, `capture-pane -p -e`, `send-keys`, `load-buffer`/`paste-buffer`, e `tmux -C` em modo de controlo para eventos), com `-S` caminho de socket ou `-L` nome. zellij: `list-panes --json`/`subscribe`. Cada adaptador verificado contra versões concretas (tmux 3.6b, zellij 0.44.2...).
- Extras: «crew» (várias máquinas atrás de um «lead», com mTLS fixado e segredo), voz (Whistle local ou STT compatível OpenAI), «asks» (perguntas de agentes servidas como dados), ficheiros/alterações git, worktrees, servidor MCP, SDK para agentes duráveis sem ecrã.

## Sessões e estado

- Descoberta: lê os painéis ao multiplexador (snapshot). Em Herdr, é o próprio Herdr que diz que programa corre no painel. Em tmux, zellij e Tern os painéis são shells genéricos, por isso os agentes têm de se anunciar: `collie hooks install claude` escreve 7 entradas «beacon» (marcadas `# collie-beacon v1`) em `$CLAUDE_CONFIG_DIR/settings.json` (ou `~/.claude/settings.json`): `SessionStart`, `UserPromptSubmit`, `Stop`, `SessionEnd`, `Notification` (emitem o estado) e duas que entregam «asks» ao agente. Preserva hooks existentes; `uninstall` remove só as suas.
- Também embrulha o `statusLine` do Claude (se existir) com `collie beacon statusline`, para obter percentagem de contexto e limites de 5 h/7 d que o próprio Claude Code fornece (`rate_limits`). Sem isto não mostra limites.
- Estado (a trabalhar, à espera de ti, terminou, não visto): combina hooks, leitura do ecrã (heurísticas por agente: caixa de entrada, escolhas de diálogos, linha de rodapé) e, quando existe, o registo próprio do agente. Chat/History lêem a transcrição do agente (Claude: `.claude/projects` ou `COLLIE_TRANSCRIPT_ROOT`; OpenCode: tabelas da sua base de dados; ver `docs/sessions.md`).
- Envio: verifica que a caixa de entrada está livre (sonda: escreve um carácter, confirma, apaga), recusa escrever quando não sabe que agente corre no painel, e volta a verificar antes do Enter. O envio longo verifica-se pelo marcador de colagem. Diálogos de permissão tornam-se botões tocáveis (leitura do que o ecrã imprimiu).
- Marca «visto» partilhada entre dispositivos.

## Notificações

Web Push opcional com chaves VAPID (`collie push-keys`, `collie push-test`; biblioteca `web-push`, dependência opcional). Exige contexto seguro (HTTPS, dado pelo `tailscale serve`). No iOS exige iOS/iPadOS 16.4+, a PWA adicionada ao ecrã principal e permissões dadas; as definições de push e o emparelhamento ficam no armazenamento da app do ecrã principal, separado do Safari. A documentação diz que os mantenedores não verificaram as respostas sobre as regras da Apple (nota na própria doc). Não encontrado: dados sobre fiabilidade real das entregas em iOS.

## Segurança

- Postura declarada: «acesso remoto a shell por desenho». Sem sandbox nem lista de comandos permitidos; cada dispositivo emparelhado = login de root do utilizador.
- Emparelhamento (desde 1.18.0 obrigatório em todas as rotas `/api`, leituras incluídas, exceto `/api/health`, `/api/pair`, `/api/pair/request`): `collie pair` imprime um código de 8 caracteres + QR válido 10 minutos; o telemóvel recebe um token que se vê uma só vez e o servidor guarda só o hash; revogação imediata (`collie devices revoke`). 5 tentativas falhadas invalidam o código; limite de 10 tentativas/minuto por origem (429). `collie pair` recusa-se a correr dentro de um painel com um agente (travão contra o agente se emparelhar a si próprio; admite que não é parede).
- Portas opcionais: cabeçalho de identidade injetado por proxy com lista de dispositivos; JWT de Cloudflare Access; auditoria com redação; socket local sem token para programas do mesmo utilizador (`collie door`).
- Bridge só em loopback; recomenda tailnet privada, nunca internet pública. Há um documento de ameaças longo (`docs/security.md`, ~950 linhas), com secção do que um programa a correr como o utilizador ainda pode fazer.
- Credenciais: política explícita «Collie não lê nenhum login» (ADR 0191): nunca abre/copia/escreve `~/.claude/.credentials.json`, o Keychain do macOS, `~/.codex/auth.json` nem outros; nunca chama endpoints de conta de fornecedores com eles; cita que usar o login Claude num programa de terceiros viola os termos da Anthropic. Até à 1.31.0 lia o login Claude para pedir limites; esse código foi removido. Os limites vêm agora só do statusLine embrulhado e dos ficheiros de sessão do Codex. O início de sessão faz-se no ecrã do próprio agente.
- Ressalva a verificar do nosso lado: a escrita de hooks e o embrulho do statusLine modificam definições do Claude em cada perfil; não toca em tokens, mas é alteração de configuração do utilizador.

## Agentes e contas

- Agentes com suporte de envio/estado documentado: Claude Code, Codex, OpenCode (1.18.33), pi, OMP, Grok (1.0.41), Antigravity, Muse (1.4.7), Hermes, Cursor CLI, Kiro; a tabela de comportamento «Enter durante um turno» por agente está em `docs/multiplexers.md`. Nota do próprio repo: Grok, Antigravity e Muse não estão instalados na máquina de build (portanto parte do suporte baseia-se em ecrãs capturados). Gemini CLI: aparece apenas como cliente MCP e como `gemini-cli` lido como shell no tuios; suporte como agente não encontrado.
- Várias contas: sim, desde que cada conta tenha a sua pasta. Definições, «Profiles» (`bridge/accounts-store.ts`, máx. 12 por máquina, `accounts.json` em ficheiro de estado): perfil «Partilhado» (só Claude: nova pasta `~/.claude-<nome>` com ligações à pasta por omissão para sessões/skills/settings) ou «Próprio» (pasta existente). Variáveis: `CLAUDE_CONFIG_DIR`, `CODEX_HOME`, `PI_CODING_AGENT_DIR`, `GROK_HOME`. Alternativa manual: linhas `[[launchers]]` com `CLAUDE_CONFIG_DIR=~/.claude-work claude`. O Collie não troca de conta; o agente guarda o login na pasta. Escolhe-se o perfil ao iniciar a sessão; todas as sessões de todos os perfis aparecem no mesmo painel (dependendo de os hooks estarem instalados em cada pasta de config). Este desenho coincide com o conceito de «perfil» do AI Folder.

## Atividade

- Criado 2026-06-28; último push e último commit 2026-12-14 (release 1.32.4; 1.32.3 em 2026-12-13): atividade diária.
- 1765 estrelas; 20 issues abertas; ~8,5 mil commits e ~121 contribuidores (API do GitHub, corrigido na refutação), ~91 % dos commits do autor principal. O projeto é essencialmente de um mantenedor. Telemetria ligada por omissão desde a 1.27 (ping diário; `COLLIE_TELEMETRY=0` desliga). Em tmux só Claude e Codex têm hooks «beacon»; os outros agentes aparecem como shell.
- Há `CLAUDE.md` e `AGENTS.md` no repo e um `CHANGELOG.md` muito detalhado, ADRs numerados até 0206+ e issue triage automático.

## Reaproveitar

1. Ideias e contratos, mais do que código: `MUX_CONTRACT.md`, a tabela de comportamento por agente (envio, Enter durante turno) e as sondas de ecrã são conhecimento difícil de obter; úteis para o nosso adaptador tmux. MIT permite adaptar com atribuição.
2. Modelo de segurança: emparelhamento por código curto + QR + token com hash + revogação viva, bridge só em loopback, `tailscale serve`, recusa de emparelhar a partir de painel de agente, política «não ler o login» (ADR 0191). Copiar o desenho.
3. Detalhes do tmux: `capture-pane -p -e`, `paste-buffer -p`, `tmux -C` para eventos, socket `-S`/`-L`, aviso de caminhos de socket longos e do crash do tmux < 3.7 com `window-size manual`.
4. Hooks do Claude (SessionStart/UserPromptSubmit/Stop/SessionEnd/Notification) como fonte fiável de estado por perfil, e o embrulho do statusLine para limites. Alternativa mais leve para nós: o AI Folder já controla o lançador, pode definir o ambiente (nome do perfil, pane id) sem escrever em `settings.json`; usar hooks por `--settings` por invocação, se a CLI o permitir (a verificar; não encontrado no Collie).
5. Notificações: receita VAPID + requisitos de iOS (16.4+, PWA no ecrã principal, armazenamento separado do Safari).
6. Modelo de perfis: pasta por conta, perfil «partilhado» por ligações simbólicas, limite de 12.

## Fraquezas

- Dimensão e complexidade: o repositório tem centenas de milhares de linhas só no bridge e no frontend (contagem aproximada: bridge ~456 mil, web ~645 mil, cli ~123 mil linhas de .ts/.tsx, ~2000 ficheiros de teste, a incluir testes e fixtures), com crew, voz, tricks, temas, SDK durável, MCP. Difícil de auditar e de reaproveitar por partes; demasiado para um app pessoal.
- Dependência do runtime Bun e do ecossistema Herdr (Herdr é o caminho primário; o README chama «experimental» a tmux, zellij e Rex). Instalação separada do Herdr, do Tailscale e do Collie.
- Em tmux, zellij e Tern a deteção de agentes depende de hooks escritos nas definições do Claude de cada perfil, e o `statusLine` é embrulhado (custo ~0,13 s por execução). Fricção e superfície de falha.
- Estado do agente deduzido por heurísticas de ecrã por versão de CLI: frágil a atualizações dos agentes (a muitas issues abertas são «send not landing» ou novos perfis de harness; issue #927 sobre o Claude 2.1.346).
- Modelo de segurança por desenho dá a cada dispositivo emparelhado controlo total do utilizador; revogar o último dispositivo bloqueia tudo até emparelhar de novo no anfitrião.
- Um único mantenedor e ritmo de mudanças muito alto (várias versões por dia/semana): risco de deriva e de mudanças de comportamento.
- Não encontrado: gestão nativa macOS (app de barra de menus), integração com lançadores por pasta, ou suporte do Gemini CLI como agente; essas são lacunas onde o AI Folder acrescenta valor.

## Fontes

- Repositório: https://github.com/AltanS/collie
- Guia principal: https://github.com/AltanS/collie/blob/main/docs/claude-code-on-your-phone.md
- Arquitetura: https://github.com/AltanS/collie/blob/main/ARCHITECTURE.md
- Segurança: https://github.com/AltanS/collie/blob/main/docs/security.md
- tmux: https://github.com/AltanS/collie/blob/main/docs/tmux.md
- Multiplexadores, hooks e agentes: https://github.com/AltanS/collie/blob/main/docs/multiplexers.md
- Contrato do multiplexador: https://github.com/AltanS/collie/blob/main/MUX_CONTRACT.md
- Voz e Web Push: https://github.com/AltanS/collie/blob/main/docs/voice-and-push.md
- Configuração e perfis: https://github.com/AltanS/collie/blob/main/docs/configure.md
- Sessões: https://github.com/AltanS/collie/blob/main/docs/sessions.md
- Licença: https://github.com/AltanS/collie/blob/main/LICENSE
- Ficheiro de contas: https://github.com/AltanS/collie/blob/main/bridge/accounts-store.ts
- Changelog: https://github.com/AltanS/collie/blob/main/CHANGELOG.md
- Metadados (estrelas, issues, datas): https://api.github.com/repos/AltanS/collie
