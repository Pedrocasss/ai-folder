# AI Folder

**Cada pasta abre o agente de IA certo — Claude Code, Codex, Gemini CLI, Grok Build, Muse Code ou qualquer agente de terminal que acrescentes — com a conta certa e o modelo certo.**

[English](README.md)

<img src="docs/pt/menu.png" width="360" alt="Painel do AI Folder na barra de menu">

Tens uma conta do trabalho e uma pessoal. Usas o Claude Code num projeto, o Codex noutro e o Gemini CLI para dados. O AI Folder é uma pequena app nativa de macOS (barra de menu + janela) onde associas pastas a agentes, contas e modelos. Depois, no terminal, escreves o teu atalho (`ai` por omissão, ou `code`, ou o que quiseres) e abre o agente da pasta — já com a conta certa e o modelo certo.

## O que faz

- **Agentes**: Claude Code, Codex (OpenAI), Gemini CLI, Grok Build (xAI) e Muse Code (Meta) — cada um com as suas contas e os seus modelos.
- **Acrescenta o teu agente** em **Definições → Agentes**: o comando, a variável que aponta para a pasta de configuração (para separar contas) e como recebe o modelo (uma variável ou uma opção como `--model`). Sem mexer em código.
- **Perfis (contas)** por agente. Cada perfil tem a sua pasta de configuração e a sua sessão: a conta do trabalho e a pessoal nunca se misturam.
- **Por pasta**: que agente o atalho abre e, para cada agente, que perfil e que modelo. As subpastas herdam; uma subpasta pode mudar só o modelo.
- **O teu atalho**: escolhes o nome do comando (`ai`, `code`…) que abre o agente da pasta. O comando de cada agente (`claude`, `codex`, `grok`…) também passa a usar o perfil e o modelo da pasta.
- **Login de cada perfil no seu navegador** (Chrome para um, Safari para outro, ou só copiar o link) para nunca entrares com a conta errada.
- As regras, definições e extensões da configuração principal (`~/.claude`, `~/.codex`, `~/.gemini`, `~/.grok`) são partilhadas com os perfis novos (ligações simbólicas); o histórico e as sessões ficam separados.
- Navegador de pastas com o agente, o perfil e o modelo de cada pasta à vista.
- Em português ou inglês, conforme a língua do Mac.

## No telemóvel

Todas as contas e todos os agentes, num só painel no telemóvel. **No telemóvel** (numa pasta, ou num agente de uma pasta) abre esse agente numa sessão `tmux` em segundo plano, com a conta e o modelo da pasta. Um painel como o [Collie](https://github.com/AltanS/collie) mostra essas sessões pela tua rede privada [Tailscale](https://tailscale.com): lês, respondes e aprovas a partir do telemóvel. Em **Definições → Telemóvel** vês se o tmux, o Collie e o Tailscale estão prontos, e a barra de menu mostra as sessões abertas, cada uma com um botão para parar.

O AI Folder nunca lê nem passa logins ou tokens: os CLIs oficiais correm sem alterações no Mac e o telemóvel só vê o terminal deles. Instalação e desenho: [docs/remote](docs/remote/README.md).

## Imagens

| Uma pasta: agente, conta e modelo | Definições: agentes |
|---|---|
| <img src="docs/pt/pasta.png" alt="Regras de uma pasta"> | <img src="docs/pt/definicoes.png" alt="Definições com os agentes"> |

<img src="docs/pt/agente.png" width="420" alt="Acrescentar o teu agente">

## Como funciona

O instalador põe pequenos lançadores à frente no `PATH` (`~/.ai-folder/bin`): um por agente (`claude`, `codex`, `gemini`, `grok`, `muse` e os que acrescentares) e o teu atalho. Cada um procura a regra mais específica para a pasta atual e define, só para essa execução:

| Agente | Conta (perfil) | Modelo |
|---|---|---|
| Claude Code | `CLAUDE_CONFIG_DIR` | `ANTHROPIC_MODEL` |
| Codex | `CODEX_HOME` | `-c model="…"` (a não ser que passes `-m`) |
| Gemini CLI | `GEMINI_CLI_HOME` | `GEMINI_MODEL` |
| Grok Build | `GROK_HOME` | `GROK_DEFAULT_MODEL` |
| Muse Code | — (uma só conta, por agora) | `--model …` (a não ser que passes um) |
| O teu agente | a variável que escolheres | uma variável ou uma opção que escolheres |

O perfil principal de cada agente usa a pasta de sempre (não se define nada). Depois corre a ferramenta verdadeira com os teus argumentos. As variáveis que definires à mão ganham; `AI_FOLDER_OFF=1` passa ao lado de tudo.

## Instalar

Precisas de macOS 14+, das Command Line Tools do Xcode (`xcode-select --install`) e de pelo menos um agente de terminal, como o [Claude Code](https://docs.claude.com/en/docs/claude-code), o [Codex](https://developers.openai.com/codex/cli), o [Gemini CLI](https://geminicli.com), o [Grok Build](https://docs.x.ai/build/overview) ou o [Muse Code](https://dev.meta.ai/docs/muse-code/).

```sh
git clone https://github.com/Pedrocasss/ai-folder.git
cd ai-folder
./install.sh
```

Abre um terminal novo a seguir. A app arranca com o Mac; o ícone fica na barra de menu. Escolhe o teu atalho nas **Definições**.

Desinstalar: `./uninstall.sh` (mantém as pastas dos perfis) ou `./uninstall.sh --tudo` (apaga tudo).

## Notas

- Só muda o terminal (e os editores que correm estes comandos a partir da tua shell). As apps de desktop e os sites têm o seu próprio login.
- O Muse Code fica com uma só conta, por agora: a documentação dele não diz onde guarda o login, por isso ainda não se separa por pasta. O modelo por pasta funciona.
- Os agentes que não são programas de terminal (apps de desktop, ou funções dentro de outro agente) não se abrem por pasta.

## Desenvolvimento

- `AI_FOLDER_HOME=<pasta>` corre a app com outra pasta pessoal, para os testes nunca tocarem na tua `~/.ai-folder` (e não regista o arranque automático).
- `AI_FOLDER_ECRA=definicoes|novo-agente|pasta:<caminho>|perfil:<id>` abre a app nesse ecrã.
- `./scripts/imagens.sh` volta a gerar as imagens de `docs/en` e `docs/pt` com dados inventados, desenhadas fora do ecrã.

## Licença

MIT
