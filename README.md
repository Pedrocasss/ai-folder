# AI Folder

**Each folder opens the right AI coding agent — Claude Code, Codex, Gemini CLI, Grok Build, Muse Code or any terminal agent you add — with the right account and the right model.**

[Português](README.pt.md)

<img src="docs/en/menu.png" width="360" alt="AI Folder menu bar panel">

You have a work account and a personal one. You use Claude Code in one project, Codex in another and Gemini CLI for data stuff. AI Folder is a small native macOS app (menu bar + window) where you map folders to agents, accounts and models. Then, in a terminal, you just type your shortcut (`ai` by default, or `code`, or anything you like) and the folder's agent starts — already signed in with the right account and using the right model.

## Features

- **Agents**: Claude Code, Codex (OpenAI), Gemini CLI, Grok Build (xAI) and Muse Code (Meta) — each one with its own accounts and its own models.
- **Add your own agent** in **Settings → Agents**: its command, the variable that points to its config folder (for separate accounts) and how it takes a model (a variable or an option such as `--model`). No code needed.
- **Profiles (accounts)** per agent. Each profile keeps its own config folder and session, so a work and a personal account never mix.
- **Per folder**: which agent the shortcut opens, and for each agent which profile and which model. Subfolders inherit; a subfolder can override only the model.
- **Your own shortcut**: pick a command name (`ai`, `code`, …) that opens the folder's agent. Each agent's own command (`claude`, `codex`, `grok`, …) also picks the folder's profile and model.
- **Login per profile in its own browser** (Chrome for one, Safari for another, or just copy the link) so you never sign in with the wrong account.
- Rules, settings and extensions of the main setup (`~/.claude`, `~/.codex`, `~/.gemini`, `~/.grok`) are shared with new profiles (symlinks); history and sessions stay separate.
- Folder browser with the agent, profile and model of each folder at a glance.
- Portuguese or English, following the Mac's language.

## On your phone

Every account and agent, in one dashboard on your phone. **On phone** (on a folder, or on one agent of a folder) opens that agent in a background `tmux` session, with the folder's account and model. A phone dashboard such as [Collie](https://github.com/AltanS/collie) shows those sessions over your private [Tailscale](https://tailscale.com) network: read, reply and approve from the phone. **Settings → Phone** shows whether tmux, Collie and Tailscale are ready, and the menu bar lists the open sessions, each with a stop button.

AI Folder never reads or passes on any login or token: the official CLIs run unmodified on your Mac, and the phone only sees their terminal. Setup and design: [docs/remote](docs/remote/README.md).

## Screenshots

| A folder: agent, account and model | Settings: agents |
|---|---|
| <img src="docs/en/pasta.png" alt="Folder rules"> | <img src="docs/en/definicoes.png" alt="Settings with the agents"> |

<img src="docs/en/agente.png" width="420" alt="Add your own agent">

## How it works

The installer puts small launchers first in your `PATH` (`~/.ai-folder/bin`): one per agent (`claude`, `codex`, `gemini`, `grok`, `muse` and the ones you add) and your shortcut. Each one finds the most specific folder rule for the current directory and sets, only for that run:

| Agent | Account (profile) | Model |
|---|---|---|
| Claude Code | `CLAUDE_CONFIG_DIR` | `ANTHROPIC_MODEL` |
| Codex | `CODEX_HOME` | `-c model="…"` (unless you pass `-m`) |
| Gemini CLI | `GEMINI_CLI_HOME` | `GEMINI_MODEL` |
| Grok Build | `GROK_HOME` | `GROK_DEFAULT_MODEL` |
| Muse Code | — (single account for now) | `--model …` (unless you pass one) |
| Your agent | the variable you choose | a variable or an option you choose |

The main profile of each agent uses its usual folder (nothing is set). Then it runs the real CLI with your arguments. Variables you set yourself win; `AI_FOLDER_OFF=1` skips everything.

## Install

Requirements: macOS 14+, Xcode Command Line Tools (`xcode-select --install`) and at least one terminal agent, such as [Claude Code](https://docs.claude.com/en/docs/claude-code), [Codex](https://developers.openai.com/codex/cli), [Gemini CLI](https://geminicli.com), [Grok Build](https://docs.x.ai/build/overview) or [Muse Code](https://dev.meta.ai/docs/muse-code/).

```sh
git clone https://github.com/Pedrocasss/ai-folder.git
cd ai-folder
./install.sh
```

Open a new terminal afterwards. The app starts at login; the icon lives in the menu bar. Choose your shortcut in **Settings**.

Uninstall: `./uninstall.sh` (keeps profile folders) or `./uninstall.sh --tudo` (removes everything).

## Notes

- Only the terminal (and editors that run these commands from your shell) is affected. Desktop apps and websites keep their own login.
- Muse Code keeps a single account for now: its docs don't say where the login is stored, so it can't be split per folder yet. Model per folder works.
- Agents that are not terminal programs (desktop apps, or features inside another agent) can't be launched per folder.

## Development

- `AI_FOLDER_HOME=<folder>` runs the app against another home folder, so tests never touch your real `~/.ai-folder` (it also skips the start-at-login registration).
- `AI_FOLDER_ECRA=definicoes|novo-agente|pasta:<path>|perfil:<id>` opens the app on that screen.
- `./scripts/imagens.sh` regenerates the screenshots in `docs/en` and `docs/pt` from made-up demo data, drawn off-screen.

## License

MIT
