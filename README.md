# AI Folder

**Each folder opens the right AI coding agent — Claude Code, Codex or Gemini CLI — with the right account and the right model.**

[Português](README.pt.md)

<img src="docs/menu.png" width="360" alt="AI Folder menu bar panel">

You have a work account and a personal one. You use Claude Code in one project, Codex in another and Gemini CLI for data stuff. AI Folder is a small native macOS app (menu bar + window) where you map folders to agents, accounts and models. Then, in a terminal, you just type your shortcut (`ai` by default, or `code`, or anything you like) and the folder's agent starts — already signed in with the right account and using the right model.

## Features

- **Agents**: Claude Code, Codex (OpenAI) and Gemini CLI — each one with its own accounts and its own models.
- **Profiles (accounts)** per agent. Each profile keeps its own config folder and session, so a work and a personal account never mix.
- **Per folder**: which agent the shortcut opens, and for each agent which profile and which model. Subfolders inherit; a subfolder can override only the model.
- **Your own shortcut**: pick a command name (`ai`, `code`, …) that opens the folder's agent. `claude`, `codex` and `gemini` also pick the folder's profile and model.
- **Login per profile in its own browser** (Chrome for one, Safari for another, or just copy the link) so you never sign in with the wrong account.
- Rules, settings and extensions of the main setup (`~/.claude`, `~/.codex`, `~/.gemini`) are shared with new profiles (symlinks); history and sessions stay separate.
- Folder browser with the agent, profile and model of each folder at a glance.
- Portuguese or English, following the Mac's language.

## How it works

The installer puts small launchers first in your `PATH` (`~/.ai-folder/bin`): `claude`, `codex`, `gemini` and your shortcut. Each one finds the most specific folder rule for the current directory and sets, only for that run:

| Agent | Account (profile) | Model |
|---|---|---|
| Claude Code | `CLAUDE_CONFIG_DIR` | `ANTHROPIC_MODEL` |
| Codex | `CODEX_HOME` | `-c model="…"` (unless you pass `-m`) |
| Gemini CLI | `GEMINI_CLI_HOME` | `GEMINI_MODEL` |

The main profile of each agent uses its usual folder (nothing is set). Then it runs the real CLI with your arguments. Variables you set yourself win; `AI_FOLDER_OFF=1` skips everything.

## Install

Requirements: macOS 14+, Xcode Command Line Tools (`xcode-select --install`) and at least one of [Claude Code](https://docs.claude.com/en/docs/claude-code), [Codex](https://developers.openai.com/codex/cli) or [Gemini CLI](https://geminicli.com).

```sh
git clone https://github.com/Pedrocasss/ai-folder.git
cd ai-folder
./install.sh
```

Open a new terminal afterwards. The app starts at login; the icon lives in the menu bar. Choose your shortcut in **Settings**.

Uninstall: `./uninstall.sh` (keeps profile folders) or `./uninstall.sh --tudo` (removes everything).

## Notes

- Only the terminal (and editors that run these commands from your shell) is affected. Desktop apps and websites keep their own login.
- Grok Build support may come later.

## License

MIT
