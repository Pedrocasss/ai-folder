# AI Folder Remote — guia

**O que é:** ver e comandar, a partir do telemóvel, todas as sessões de agentes que correm no Mac (várias contas do Claude, Codex, Grok…, e outros terminais dos projetos), num só painel.

**Regra que não se negoceia:** nunca ler, guardar nem passar logins ou tokens dos agentes, nem modificar o binário do Claude Code. Os termos da Anthropic proíbem intermediar credenciais e sessões de claude.ai, e permitem que o utilizador entre com a sua subscrição no binário do Claude Code sem modificações ([legal-and-compliance](https://code.claude.com/docs/en/legal-and-compliance)). Por isso o desenho é o de um **terminal remoto**: os CLIs oficiais, sem alterações, correm dentro do `tmux` no Mac, e o telemóvel só vê o ecrã e envia teclas.

## O que já existe (pesquisa em `pesquisa/`)

**Oficial: [Claude Code Remote Control](https://code.claude.com/docs/en/remote-control).** `claude --rc` (ou `claude remote-control` para várias sessões) liga a app Claude no telemóvel ao terminal do Mac, com QR e push para aprovações. Não tem risco de termos, mas **só serve o Claude**, e cada sessão só aparece na conta a que pertence. Na prática, a app móvel não deixa ter duas contas abertas ao mesmo tempo, por isso não resolve o caso de várias contas juntas. Fica como opção de base para quem só tem uma conta.

| | Collie | claude-remote | Happy |
|---|---|---|---|
| Licença | MIT | MIT | MIT |
| Modelo | PWA + bridge local + `tailscale serve` | PWA + Node + `tailscale serve` | apps nativas + relay (deles ou próprio) |
| Várias contas por agente | **Sim** (`CLAUDE_CONFIG_DIR`, `CODEX_HOME`, `GROK_HOME`; até 12) | Sim (só Claude) | Ainda não (PR #2192 aberto a 11/12/2026 acrescenta-o) |
| Agentes | Claude, Codex, OpenCode, Grok, Muse, Cursor, … (Gemini não). **Em tmux, só Claude e Codex** têm estado e alertas (hooks «beacon»); os outros aparecem como shell | Só Claude | Claude, Codex, Grok, OpenCode, ACP |
| macOS | Sim | **Não** (só Linux) | Sim |
| Toca em logins | Não (ADR 0191) | Não | Não encontrado, mas envolve o Claude (SDK no modo remoto) |
| Tamanho / manutenção | enorme, Bun + Herdr (tmux «experimental»), ~8,5 mil commits, ~91 % de um autor, muito ativo; **telemetria ligada por omissão** (`COLLIE_TELEMETRY=0` desliga) | pequeno (~6,8 mil linhas), um autor, recente | grande, muito usado (~25 mil estrelas) |

Detalhe: [`pesquisa/collie.md`](pesquisa/collie.md), [`pesquisa/claude-remote.md`](pesquisa/claude-remote.md), [`pesquisa/happy.md`](pesquisa/happy.md), [`pesquisa/pecas-base.md`](pesquisa/pecas-base.md).

## Decisão

1. **Não fazer uma app de telemóvel de raiz agora.** O Collie já resolve o essencial (várias contas e agentes num painel, emparelhamento por QR, Web Push, nenhum login tocado), e é MIT.
2. **Fase 0, sem código:** experimentar o Collie (versão **≥ 1.31.0**, a primeira que deixou de ler o login do Claude, e com `COLLIE_TELEMETRY=0`) com as contas reais, num Mac com Tailscale. Testar em **tmux e em Herdr**, porque em tmux só o Claude e o Codex têm estado. Responder às perguntas de [Por validar](#por-validar). Se servir, o AI Folder **integra-se** em vez de competir.
3. **Fase 1, integração (no AI Folder):**
   - exportar os perfis do AI Folder para os perfis do Collie (mesmas pastas e variáveis) ou para linhas `[[launchers]]`. **O caminho de `CLAUDE_CONFIG_DIR` tem de ser exatamente o mesmo texto** que o `ai-folder-run` usa: no macOS, o Keychain do Claude identifica a conta por esse texto, e um caminho diferente aparece sem sessão;
   - «Abrir no telemóvel» por pasta: lançar o agente da pasta numa sessão `tmux` (com o perfil e o modelo certos, via `ai-folder-run`) que o Collie vê;
   - mostrar na barra de menu se o Collie e o Tailscale estão ativos.
4. **Fase 2, só se o Collie falhar** (peso do Bun/Herdr, tmux instável, projeto abandonado): um **AI Folder Remote próprio e pequeno**:
   - servidor em Swift dentro da app, a escutar só em `127.0.0.1` e exposto com `tailscale serve`;
   - ponte para `tmux -C` e `capture-pane`, com xterm.js numa PWA;
   - estado pelos hooks `PermissionRequest`, `Notification` e `Stop` do Claude Code (o `permission_prompt` do `Notification` só dispara ao fim de ~6 s; o `PermissionRequest` é imediato);
   - emparelhamento por QR com um token por dispositivo, só de leitura por omissão.

   O desenho de segurança copia o do Collie e o do claude-remote. App nativa iOS (99 USD/ano) só se a PWA não chegar.

## Por validar (Fase 0)

- O Collie com **tmux** (e não Herdr) num Mac, com duas contas Claude ao mesmo tempo (hooks em cada `CLAUDE_CONFIG_DIR`).
- **Web Push no iPhone** (iOS 16.4+, PWA no ecrã principal) e se funciona na UE.
- O teclado do telemóvel no terminal (xterm.js é fraco em toque).
- O `tailscale serve` com a variante do Tailscale instalada no Mac (app da App Store, standalone ou CLI).
- O consumo de bateria e de rede com várias sessões abertas.

## Segurança (vale para qualquer fase)

- Só a rede privada do Tailscale. Nada de `tailscale funnel`, portas abertas ou túneis públicos.
- Emparelhamento por QR, com um token por dispositivo e revogação.
- Só as sessões marcadas pelo AI Folder ficam visíveis. Modo só de leitura por omissão.
- O Mac tem de estar acordado (fica para a Fase 1: ativar o `caffeinate` enquanto houver sessões remotas).

## Estado

- 14/12/2026: pesquisa feita (4 análises), guia escrito e refutado nas fontes primárias (Collie 1.32.4). Próximo passo: Fase 0.
