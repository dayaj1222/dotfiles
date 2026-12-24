# Dotfiles: notes for agents

Arch Linux, Hyprland (Lua config) and Noctalia 5. `README.md` has the layout, `install.sh` the symlinks.

- **This repo is public.** Credentials go in `.env` (ignored; names in `.env.example`). Never commit
  `local/state/noctalia/settings.toml`, it holds an API key. Scan before pushing.
- Files here are live through symlinks: Hyprland, Noctalia and fish pick up edits straight away.
  Avoid checkouts that change many files while the user is working.
- `config/nvim` is a submodule with its own public repo. Push it before committing a new pointer here.
- Goals, tasks and reminders (`SUPER+G`): `local/share/noctalia/plugins/board/AGENTS.md`.
- Laptop fan and thermal setup: `system/thermal/README.md`.
- `config/noctalia/HANDOFF.md` is an older plan for an `alarm-pomodoro` plugin that is not in this repo.
