# Pesquisa: Happy (Happy Coder)

Data da pesquisa: 2026-12-14. Fontes públicas (GitHub e documentação do próprio repositório). Onde não se encontrou, diz-se «não encontrado».

## Resumo
Happy é um cliente móvel/web/desktop para controlar agentes de código (Claude Code, Codex, Grok, Antigravity, OpenCode, qualquer agente ACP) a partir do telemóvel. É um monorepo MIT, muito ativo, com apps nativas iOS/Android, CLI (`happy`, npm), daemon, servidor de relay com sincronização cifrada ponta a ponta e servidor push próprio. O modelo difere do nosso: o Happy **envolve** o agente (o CLI lança o Claude Code, local ou remoto via Agent SDK) e passa o tráfego por um relay (alojado por eles ou self-host). Nós queremos o contrário: tmux com as CLIs oficiais intactas, rede privada Tailscale, sem relay de terceiros. É excelente referência de produto e de protocolo, mas não é reutilizável como base direta.

## Licença
MIT (ficheiro LICENSE na raiz; confirmado pela API do GitHub). O pacote `happy` no npm também declara MIT. Reutilização de código permitida com aviso de licença.

## Arquitetura
- Monorepo pnpm `slopus/happy` com `packages/`: `happy-ios` (Swift/UIKit nativo), `happy-android` (Kotlin/Jetpack Compose), `happy-cli` (TypeScript, npm `happy` v1.2.8, antes `happy-coder`), `happy-server` (Fastify + Socket.IO + Postgres/Prisma + Redis + S3), `happy-server-self-host`, `happy-server-rs` (existe; estado não verificado), `happy-push-server` (Cloudflare Worker), `happy-wire`, `happy-i18n`. Outros repos: app desktop (macOS/Windows/Linux) e `happy-agent`.
- Fluxo: o CLI/daemon na máquina liga-se por Socket.IO (`/v1/updates`) ao servidor; o telemóvel liga-se ao mesmo servidor. **Todo o tráfego passa pelo relay** (hospedado por eles por omissão ou o teu, em self-host).
- Cifragem: ponta a ponta no cliente; o servidor guarda blobs opacos. Duas variantes documentadas: legado NaCl (XSalsa20-Poly1305, segredo partilhado de 32 bytes) e «DataKey» AES-256-GCM com chave por sessão/máquina. O emparelhamento é por QR code que transporta as chaves entre dispositivos.
- Metadados NÃO cifrados (política de privacidade): IDs de mensagem, timestamps, IDs de dispositivo e de sessão, tokens push. Analítica PostHog nas apps (desligável nas definições); o agente na máquina não envia analítica.
- Modos de execução do Claude: local (processo `claude` lançado com cross-spawn; o CLI lê o JSONL de transcrição em `~/.claude` por um scanner e envia-o) e remoto (Claude Agent SDK, `@anthropic-ai/claude-agent-sdk`, função `query()`, com fila de mensagens de saída). Daemon em segundo plano lança sessões a pedido do telemóvel; há suporte tmux no daemon, com histórico de bugs (issues sobre spawn por tmux a falhar e o daemon a matar sessões tmux externas).

## Termos da Anthropic
- Não se encontrou no código lido nenhum tratamento explícito de tokens OAuth do Claude: o CLI lança o `claude` oficial (local) ou usa o Agent SDK (remoto), e este usa as credenciais que o próprio Claude Code já guarda. O README diz que «reutiliza as subscrições que já pagas». Não foi feita auditoria completa do código; «não encontrado» não equivale a «provado que não toca».
- Ponto sensível: o modo remoto usa o Agent SDK com a subscrição pessoal (login do Claude Code), e as mensagens passam por um relay de terceiros. Se isso cabe nos termos é questão jurídica que esta pesquisa não resolve (não encontrada declaração oficial a validar o Happy). O nosso desenho (tmux + CLIs intactas, sem SDK, sem relay) evita o problema por construção.
- No repo existe `docs/competition/` com análise de protocolos do Claude, Codex, OpenCode e Superset (útil para nós).

## Agentes e contas
- Agentes: `happy claude` (por omissão), `happy codex`, `happy agy` (Antigravity; `happy gemini` está deprecated), `happy openclaw`, `happy acp <cli>` para qualquer agente ACP (OpenCode incluído). Grok e Codex com login de subscrição. Muse Code: não encontrado.
- Várias máquinas: sim, cada máquina corre o seu daemon e regista-se na conta; a app lista máquinas e sessões. Colaboração: convidar outra pessoa para uma sessão.
- Várias contas por agente: **não suportado de origem**. O PR #2192 «Agent accounts: several Claude and Codex logins per machine, picked from the app», aberto a 11/12/2026 e sem conflitos, acrescenta-o (`CLAUDE_CONFIG_DIR`/`CODEX_HOME`); ainda não está integrado. Não se encontrou suporte a perfis por pasta com `CLAUDE_CONFIG_DIR`/`CODEX_HOME`.

## Notificações
Sim. `happy-push-server` (Cloudflare Worker) envia por APNs e FCM, a substituir o serviço push da Expo. A política de privacidade ainda menciona tokens push via Expo (documento a ficar desatualizado). Notificações de PWA/Web Push: não encontrado.

## Self-hosting
Sim. `npm install -g happy happy-server-self-host` e `happy server`: corre com PGlite embebido e uploads em disco local, sem Postgres, Redis nem S3. Existem também Dockerfiles e manifestos k8s do servidor completo (Postgres + Redis + S3/MinIO). A app móvel tem definição de URL do servidor (relay). A documentação de self-host está em `docs/plans/happy-serve-self-host.md`.

## Atividade
- Stars: cerca de 25 100; forks: cerca de 2 200; issues abertas (inclui PRs na contagem da API): 1 142; cerca de 5 700 commits.
- Último commit: 2026-12-14 (hoje); projeto claramente ativo e com vários contribuidores.
- App Store: disponível, «Happy: Codex, Claude Code App», classificação 4,9 com mais de 1 000 avaliações; Google Play 5,0 com mais de 3 100 avaliações. Site happy.engineering, comunidade no Discord.

## Reaproveitar
- Documentação de protocolo (`docs/protocol.md`, `encryption.md`, `session-protocol*.md`, `permission-resolution.md`, `realtime-sync-and-rpc.md`): modelo de eventos de sessão (turnos, permissões, ferramentas) e mapeamento do JSONL do Claude para um protocolo unificado. Muito útil para desenhar o nosso.
- Ideia do mapper `sessionProtocolMapper` e do scanner de JSONL: ler o transcript em `~/.claude/projects/...` (por perfil, com o respetivo config dir) para mostrar mensagens estruturadas no telemóvel, em vez de só terminal. Código MIT, pode ser adaptado.
- Padrão de aprovação de permissões e de notificações push (worker APNs/FCM) se um dia houver app nativa.
- Emparelhamento por QR como UX.
- Não reaproveitar: o relay, o Agent SDK em modo remoto, nem o daemon que lança sessões (não se encaixam no modelo tmux + Tailscale).

## Fraquezas
- Relay obrigatório (tráfego e metadados em terceiros por omissão); self-host exige manter um servidor adicional.
- Envolve o agente em vez de o deixar intacto: o modo remoto troca a experiência da CLI oficial pelo Agent SDK, com divergências (ex.: o agy corre one-shot sem aprovações interativas).
- Sem contas múltiplas por pasta/perfil (PR #2192 por integrar) e sem noção de «pasta com regra».
- Tmux tem suporte frágil (várias issues de spawn e de sessões tmux externas mortas pelo daemon).
- Volume enorme de issues; superfície grande (voz, analítica, subscrições RevenueCat, equipas), mais complexa do que precisamos.
- Analítica PostHog por omissão nas apps e metadados em claro.
- Tamanho e ritmo de alterações dificultam um fork mantido.

## Outros projetos
- CloudCLI UI / claudecodeui: https://github.com/siteboon/claudecodeui (UI web/móvel para Claude Code, Cursor CLI e Codex; descobre sessões em `~/.claude`; licença AGPL-3.0, atenção ao copyleft).
- tuimote: https://codeberg.org/soundworker/tuimote (agentes em tmux servidos ao browser como terminal real, funciona no telemóvel; a abordagem mais próxima da nossa; licença não verificada).
- purplemux: https://github.com/9018/purplemux (self-hosted, multi-sessão, acesso por Tailscale, notificações push, sessões persistentes; licença não verificada).
- claude-deck: https://github.com/jp290/claude-deck (comando remoto de uma sessão Claude Code via tmux + xterm.js + Bun).
- 247-claude-code-remote: https://github.com/QuivrHQ/247-claude-code-remote (cliente web móvel para Claude Code em tmux).
- agentboard: https://github.com/gbasin/agentboard (painel web de sessões tmux de agentes).
- Gate: https://github.com/Marukohe/Gate (liga a servidores remotos por SSH).
- claude-code-remote: https://github.com/buckle42/claude-code-remote; tmuxremote: https://github.com/GagnDeep/tmuxremote; iCode: https://github.com/obekt/iCode; cc-mobile: https://github.com/musingfox/cc-mobile; clawtap: https://github.com/kuan0808/clawtap (pequenos, tmux/mobile; maturidade e licenças não verificadas).
- Omnara e VibeTunnel: não apareceram na pesquisa; falta pesquisa dirigida.

## Fontes
- https://github.com/slopus/happy
- https://happy.engineering
- https://github.com/slopus/happy/blob/main/LICENSE
- https://github.com/slopus/happy/blob/main/PRIVACY.md
- https://github.com/slopus/happy/blob/main/docs/encryption.md
- https://github.com/slopus/happy/blob/main/docs/protocol.md
- https://github.com/slopus/happy/blob/main/docs/cli-architecture.md
- https://github.com/slopus/happy/blob/main/docs/session-protocol-claude.md
- https://github.com/slopus/happy/blob/main/docs/deployment.md
- https://github.com/slopus/happy/blob/main/docs/competition/comparison-matrix.md
- https://github.com/slopus/happy/blob/main/packages/happy-cli/README.md
- https://github.com/slopus/happy/blob/main/packages/happy-server-self-host/README.md
- https://github.com/slopus/happy/pull/2192
- https://github.com/siteboon/claudecodeui
- https://codeberg.org/soundworker/tuimote
- https://github.com/9018/purplemux
