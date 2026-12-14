# AI Folder Remote — peças de base (pesquisa)

Data: 2026-12-14. Legenda: **[V]** verificado numa fonte listada no fim; **[NV]** não verificado (conhecimento geral ou fonte indireta, confirmar antes de decidir).

## 1. Integração com o tmux

**Modo de controlo (`tmux -C` / `-CC`)** [V]
- Arranca-se com `-C` em `attach-session`/`new-session`. `-CC` desativa o modo canónico e emite sequências DCS; para um servidor (sem terminal real) basta `-C`.
- O cliente recebe `%output %<id-do-painel> <dados>`: o painel é identificado pelo ID (`%3`), não pelo número, e os dados podem não ser UTF-8 válido. Bytes < 32 e `\` vêm escapados em octal de 3 dígitos (`\134`), pelo que o servidor tem de os descodificar antes de os enviar ao xterm.js.
- Respostas a comandos vêm entre `%begin` e `%end` (ou `%error`).
- **Redimensionar:** `refresh-client -C <largura>x<altura>` faz o cliente de controlo contar como um cliente normal e pode mudar o tamanho da janela. Por omissão não afeta.
- **Controlo de fluxo:** `refresh-client -f pause-after=N` pausa o painel se o cliente atrasar N segundos (evento `%pause`); retoma-se com `refresh-client -A '%ID:continue'`. Com isto ativo, o tmux envia `%extended-output` (inclui o atraso em ms). Importante para telemóveis com rede lenta.
- Para o ecrã atual ao ligar: `capture-pane -p -e -J -t <painel>` (com `-e` mantém as cores) e depois seguir o `%output`. [NV: flags exatas, conhecimento geral do tmux; confirmar no `man tmux`.]

**Alternativas** [NV, conhecimento geral]
- *capture-pane em polling*: simples e robusto, mas gasta CPU e perde fluidez/cursor; serve para a **lista de sessões com pré-visualização** (últimas N linhas), não para o terminal ao vivo.
- *pipe-pane*: envia o output bruto de um painel para um comando/ficheiro; só captura saída (não há resize nem eventos), e é preciso configurá-lo por painel. Útil para registos, não como canal principal.
- Teclas para o painel: `send-keys -t <painel> -l '<texto>'` (literal) e `send-keys <nome-da-tecla>` para Enter/Esc/setas/Ctrl-C.

**Conclusão tmux:** modo de controlo (`-C`) como canal ao vivo + `capture-pane` para o instantâneo inicial e para a lista.

**Detetar «à espera de input»**
- **Claude Code** [V]: existem hooks `Notification` (com *matchers* `permission_prompt`, `idle_prompt`, `agent_needs_input`, `agent_completed`, entre outros), `Stop`, `PermissionRequest`, etc. Um hook pode ser do tipo `command` (JSON no stdin) ou **`http`** (faz POST do JSON para um URL), o que serve para chamar um endpoint local da app sem scripts. Os campos comuns incluem `session_id`, `cwd`, `hook_event_name`; `Stop` traz `last_assistant_message`. O `Notification` não bloqueia e ignora o código de saída. Ficou por ler o esquema completo por evento (a página é longa) [NV nos campos exatos do `Notification`].
- **Codex** [V]: `notify = ["programa", "args"]` em `config.toml` corre um programa com **um argumento JSON** (`type`, `thread-id`, `turn-id`, `cwd`, `input-messages`, `last-assistant-message`), mas hoje só suporta o evento `agent-turn-complete`. Os pedidos de aprovação (`approval-requested`) só existem em `tui.notifications` (notificação do próprio terminal por OSC 9 ou BEL; `tui.notification_method` = `auto|osc9|bel`). Logo, para «à espera de aprovação» no Codex não há hook externo documentado; alternativa: detetar BEL/OSC 9 no fluxo do tmux (`%output`) ou o *alert-bell* do tmux [NV, a validar] ou heurística sobre o texto do ecrã.
- **Genérico:** heurística (saída parada há X s + última linha com padrão de prompt) como último recurso.

## 2. Terminal no browser

**xterm.js** [V quanto a licença/addons]
- Licença **MIT** (copyright 2017–2026, atividade contínua). Addons oficiais úteis: `fit` (ajusta ao contentor), `attach` (WebSocket), `web-links`, `serialize`, `webgl`. Navegadores oficiais: Chrome, Edge, Firefox, Safari recentes.
- **Telemóvel:** o suporte upstream a toque/teclado virtual é básico (issue #5377 referida em resultados de pesquisa; fonte indireta). Problemas relatados: composição IME no Android/Chrome com texto duplicado (corrigido em versões ≥5.3 segundo um projeto terceiro), auto-correção do Gboard a estragar teclas, `keyCode 229` durante composição, e o teclado virtual a esconder o terminal (soluções de outros projetos: `visualViewport` e `interactive-widget=resizes-content` no meta viewport). [NV: estado atual em 2026 por plataforma; testar em iPhone e Android reais.]
- **Consequência prática:** em qualquer caso é preciso uma **barra de teclas própria** (Esc, Tab, Ctrl, setas, Ctrl-C, `/`, `|`) e um campo de texto nativo para escrever prompts longos (com ditado e autocorreção), enviado ao tmux em bloco com `send-keys -l`. O terminal em si fica sobretudo para ler.

**ttyd** [V]: licença **MIT**; C com libuv e WebGL2 (xterm.js por dentro); corre qualquer comando (`ttyd tmux attach -t sessão`); opções `-c user:pass` (autenticação básica), `-H <cabeçalho>` (autenticação delegada num proxy, por exemplo o cabeçalho do Tailscale), `-i <interface|socket unix>` (ligar só a uma interface), `-W` para permitir escrita (por omissão só leitura), SSL, ZMODEM, sixel. Não tem lista de sessões, push nem barra de teclas móvel. Releases não visíveis na página consultada [NV: versão/data].

**gotty** [V parcial]: licença MIT, README antigo (go1.9, `go-bindata`), sem sinais de manutenção ativa visíveis; o ttyd descreve-se como porte em C do GoTTY. Não recomendado como base.

**Embutir o ttyd ou fazer ponte própria?**
- ttyd: arranque rápido, mas **um processo por sessão/porta**, sem noção de lista de sessões, sem eventos «à espera», UI não pensada para telemóvel, e seria mais um binário a distribuir (via Homebrew) dentro de uma app que se quer autónoma.
- Ponte própria: ~200–400 linhas (WebSocket + tmux `-C` + descodificar `%output` + `send-keys`/`refresh-client -C`), controlo total (lista, estados, push, modo só leitura, teclas móveis, uma única porta). **Recomendado.** O ttyd serve como protótipo descartável para validar o xterm.js no telemóvel.

## 3. Tailscale

- **`tailscale serve`** [V]: faz de *reverse proxy* HTTPS dentro da tailnet com certificado válido provisionado automaticamente; o alvo só pode ser `http://127.0.0.1` (ex.: `tailscale serve localhost:3000`); `--bg` mantém ao reiniciar e após `tailscale down/up`; `tailscale serve reset` limpa. Desligar: repetir o comando com `off`.
- **Pré-requisitos dos certificados** [V]: MagicDNS e «HTTPS Certificates» ativos na consola de administração; o nome da máquina e da tailnet fica publicado nos registos de Certificate Transparency (não pôr dados sensíveis no nome da máquina). Certificados Let's Encrypt de 90 dias (o serve trata disto).
- **Cabeçalhos de identidade** [V]: o serve acrescenta `Tailscale-User-Login`, `Tailscale-User-Name` e `Tailscale-User-Profile-Pic` aos pedidos vindos da tailnet; não os acrescenta em Funnel nem a dispositivos com etiquetas (*tags*); remove-os se já vierem no pedido (anti-falsificação). Boa prática oficial: o serviço só escuta em `localhost`.
- **App ou CLI?** [V parcial]: as três variantes macOS (standalone, App Store, `tailscaled` de código aberto) têm CLI. A página das variantes não menciona `serve`/`cert` [NV: confirmar que a variante da App Store e a standalone suportam `tailscale serve` — na prática exige o daemon a correr; testar]. A app tem de poder invocar a CLI (caminho da variante varia) ou o utilizador corre o comando uma vez.
- **Plano gratuito** [V, fonte secundária]: o artigo de preços de abril de 2026 refere que o plano Personal passou a suportar até **6 utilizadores** com dispositivos ilimitados, não comercial. Os números antigos (3 utilizadores/100 dispositivos) são de planos anteriores. [NV: confirmar na página de preços atual.]
- **Alternativas**
  - *WireGuard à mão*: sem dependência de terceiros, mas é preciso gerir chaves, endereço público/NAT, DNS e certificados HTTPS (o PWA e as notificações push exigem HTTPS). Mais trabalho e pior experiência para quem não é técnico. [NV: avaliação própria]
  - *Cloudflare Tunnel + Access*: acesso por URL público com login (gratuito até 50 utilizadores segundo fontes do fabricante, algumas antigas [NV: limite atual]), HTTPS fácil. Contra: o tráfego do terminal passa por infraestrutura de terceiros e o serviço fica exposto na Internet, atrás só do login; para um terminal remoto o risco é maior do que numa rede privada. Só justificável se não for possível instalar Tailscale no telemóvel.
- **Conclusão:** Tailscale + `tailscale serve` (HTTPS) é o caminho com menos código e menor exposição.

## 4. Web Push

**iOS** [V, WebKit]: push só para apps web **adicionadas ao ecrã principal** (iOS/iPadOS 16.4+), manifesto com `display: standalone|fullscreen`, pedido de permissão **a partir de um gesto do utilizador** (botão), APIs Push + Notifications + Service Worker; entrega via APNs sem necessidade de conta Apple Developer (se houver firewall, permitir `*.push.apple.com`). Integra-se com os modos Focus; há *badge* (`setAppBadge`).
- iOS 26: sites adicionados ao ecrã principal abrem como apps web por omissão [V, fonte secundária]. Sem instalação automática: é preciso guiar o utilizador («Partilhar → Adicionar ao ecrã principal»).
- **UE:** em 2024 a Apple anunciou e depois recuou na remoção das apps web no iOS 17.4 [V, fontes de imprensa]; um guia de 2026 afirma que o push não funcionaria em PWAs na UE, mas **não consegui confirmar** o estado atual [NV]. Como o utilizador está em Portugal (UE), **testar logo num iPhone real**.
- **VAPID** [NV parcial]: a documentação consultada não detalha; o WebKit suporta a Push API padrão com chaves VAPID (conhecimento geral). O servidor precisa de uma biblioteca de Web Push (ex.: implementação própria em Swift com CryptoKit ou binário auxiliar).
- Limitações a ter em conta [NV]: sem push «silencioso»; o *service worker* pode ser terminado; subscrições podem expirar e têm de ser renovadas.

**Android** [V parcial]: o Chrome usa o FCM como serviço de entrega por baixo do Web Push com VAPID; o FCM é otimizado para Doze/App Standby. Há relatos antigos (2017) e anedóticos de atrasos com gestão de bateria dos fabricantes [NV: comportamento em 2026]. Firefox Android: não consegui informação [NV].

**Atenção:** o push precisa que o dispositivo alcance o serviço de push da Apple/Google (Internet), e o servidor da Mac também precisa de saída para esses serviços; os dados do conteúdo da notificação passam por eles (usar texto genérico, ex.: «Sessão X precisa de si»).

## 5. Modelo de segurança (recomendações)

Base: esta ferramenta é uma shell remota; tratar como tal. As recomendações abaixo são de desenho próprio [NV como "facto externo"], apoiadas nos factos de §3.
1. **Ligar só ao `127.0.0.1`** e publicar com `tailscale serve`. Nada em `0.0.0.0`. A porta nunca fica acessível na LAN.
2. **Autenticação em duas camadas:** (a) pertença à tailnet + ACL do Tailscale limitada ao telemóvel e à Mac; (b) o servidor valida `Tailscale-User-Login` contra uma lista permitida **e** exige um token de dispositivo (emparelhamento). O cabeçalho só é fiável porque o serviço escuta apenas em localhost e o serve apaga cabeçalhos falsificados [V].
3. **Emparelhamento por QR:** a app da Mac mostra um QR com URL + segredo de uso único (curto prazo, ~2 min); o telemóvel troca-o por um token de longa duração guardado no dispositivo (cookie `HttpOnly; Secure; SameSite=Strict` ou token no IndexedDB), revogável na app. Mostrar lista de dispositivos emparelhados.
4. **Lista de permissões de sessões:** só expor sessões tmux criadas/marcadas pelo AI Folder (prefixo `aif-`), nunca todas as do utilizador. Nenhum comando arbitrário: o servidor só faz as ações `listar`, `ver`, `enviar texto/teclas`, `redimensionar`, `iniciar agente X na pasta Y` (pastas e agentes já configurados na app).
5. **Modo só leitura** por omissão por dispositivo; escrita ativada explicitamente (e com tempo limite). Ações perigosas (Ctrl-C em massa, criar sessões) pedem confirmação.
6. **Nunca tocar em credenciais:** o servidor não lê nem expõe `~/.claude`, `CODEX_HOME`, `GEMINI_CLI_HOME` nem variáveis de ambiente; só fala com o tmux. Nos hooks, receber apenas `session_id`, `cwd`, tipo de evento e uma mensagem curta; não encaminhar `transcript_path` nem conteúdo completo. Alerta: o ecrã do terminal pode mostrar segredos que o agente imprima; o modo só leitura não resolve isso.
7. **Origem e CSRF:** validar `Origin` no WebSocket, tokens por pedido, limites de pedidos e de tamanho de mensagem; registos de auditoria (quem enviou o quê, quando) sem guardar o conteúdo digitado.
8. **Higiene:** sem Funnel (é público e sem cabeçalhos de identidade [V]); botão «desligar remoto» na barra de menu; desligar automático se o Mac estiver bloqueado, se configurado.

## 6. iOS nativa (mais tarde)

- **Custo** [V]: Apple Developer Program **99 USD/ano** (isenções para entidades sem fins lucrativos, educação e governo). Necessário para TestFlight e App Store.
- **TestFlight** [NV: limites]: a página consultada não indica limites; conhecimento geral é que as *builds* expiram aos 90 dias e há um limite grande de testadores externos; confirmar na documentação da Apple.
- **Vantagens da app nativa:** push fiável por APNs sem depender de PWA no ecrã principal (o que contorna dúvidas da UE), teclado e teclas melhores, Live Activities [NV].
- **Partilha de código com a app da Mac** [NV, avaliação própria]: SwiftUI permite partilhar modelos, cliente do protocolo e vistas através de um pacote Swift comum (Swift Package) com alvos macOS e iOS; o emulador de terminal teria de ser outro (por exemplo SwiftTerm, de código aberto [NV: licença e estado]). Se o servidor ficar em Swift dentro da app da Mac, o protocolo (JSON sobre WebSocket) fica igual para PWA e nativa.
- **Recomendação:** não avançar para já; só se o PWA falhar no push ou na usabilidade.

## Recomendação

1. **Arquitetura:** servidor em **Swift dentro da app SwiftUI da barra de menu** (Network.framework/SwiftNIO ou, mais simples, um pequeno processo auxiliar), a escutar só em `127.0.0.1`, exposto com **`tailscale serve --bg`** (HTTPS + MagicDNS). Um único WebSocket JSON; uma ponte própria sobre **`tmux -C`** (+ `capture-pane` para o ecrã inicial) em vez de embutir ttyd. Usar o ttyd apenas como protótipo para testar o xterm.js no telemóvel.
2. **Front-end PWA:** xterm.js (MIT) com addons `fit`/`webgl`, **barra de teclas própria** e caixa de texto nativa para prompts; layout validado a 390/768/1280/1440/1536 px, em claro e escuro.
3. **Estado «à espera»:** Claude Code via hook `Notification` (`permission_prompt`, `idle_prompt`) e `Stop` do tipo `http` para um URL local; Codex via `notify` (só fim de turno) + deteção de BEL/OSC 9 ou heurística para aprovações. A app instala/atualiza estes hooks apenas com consentimento, sem tocar em credenciais.
4. **Push:** Web Push com VAPID (iOS 16.4+ com PWA no ecrã principal; Android/Chrome por FCM). **Primeira tarefa:** teste mínimo com um iPhone real em Portugal para confirmar o push na UE antes de investir mais.
5. **Segurança:** emparelhamento por QR + token por dispositivo + lista de utilizadores Tailscale + só sessões marcadas pela app + só leitura por omissão + sem Funnel.
6. **Cloudflare/WireGuard** ficam de fora; **nativa iOS** só se o PWA falhar.

Itens a validar primeiro: push na UE; `tailscale serve` com a variante instalada da app Tailscale na Mac; comportamento do teclado xterm.js em iPhone e Android; hook `Notification` real do Claude Code (campos); deteção de aprovações no Codex.

## Fontes

- tmux, Control Mode: https://github.com/tmux/tmux/wiki/Control-Mode
- Claude Code, hooks: https://code.claude.com/docs/en/hooks
- Codex, configuração avançada (`notify`, `tui.notifications`): https://learn.chatgpt.com/docs/config-file/config-advanced (redireciona de https://developers.openai.com/codex/config-advanced)
- xterm.js: https://github.com/xtermjs/xterm.js
- xterm.js, suporte móvel (issue referida): https://www.goodfirstissue.org/xtermjs/xterm.js/issues/5377
- Correções IME Android (projeto terceiro): https://github.com/urbit/webterm/pull/10
- Teclado virtual / visualViewport (projeto terceiro): https://github.com/coder/ghostty-web/pull/76
- ttyd: https://github.com/tsl0922/ttyd
- GoTTY: https://github.com/yudai/gotty
- Tailscale Serve: https://tailscale.com/kb/1242/tailscale-serve
- Tailscale, cabeçalhos de identidade: https://tailscale.com/kb/1312/serve
- Tailscale, certificados HTTPS: https://tailscale.com/kb/1153/enabling-https
- Tailscale, variantes macOS: https://tailscale.com/kb/1065/macos-variants
- Tailscale, preços (abril de 2026): https://tailscale.com/blog/pricing-v4 e https://tailscale.com/pricing
- Cloudflare Access / Zero Trust (plano gratuito): https://www.cloudflare.com/plans/sase-zero-trust.md e https://blog.cloudflare.com/teams-plans
- WebKit, Web Push no iOS/iPadOS: https://webkit.org/blog/13878/web-push-for-web-apps-on-ios-and-ipados/
- PWAs no iOS em 2026 (secundária): https://webscraft.org/en/blog/pwa-pushspovischennya-na-ios-u-2026-scho-realno-pratsyuye e https://www.magicbell.com/blog/pwa-ios-limitations-safari-support-complete-guide
- UE e apps web (imprensa): https://www.macrumors.com/2024/02/15/ios-17-4-web-apps-removed-apple/ e https://m.gsmarena.com/apple_backtracks_wont_remove_progressive_web_apps_in_the_eu_after_all-news-61836.php
- Android, Doze e FCM: https://developer.android.com/training/monitoring-device-state/doze-standby e https://firebase.blog/posts/2025/04/fcm-on-android
- Apple Developer Program: https://developer.apple.com/programs/whats-included/
