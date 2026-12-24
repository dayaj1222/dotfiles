# Dotfiles (Arch Linux + Hyprland + Noctalia)

Only essential apps are managed here. Everything else regenerates its own config.

## Layout
- `config/` — configs for essential apps, linked into `~/.config` by `install.sh`
  - `hypr`, `noctalia`, `fish`, `kitty`, `nvim` (submodule), `yazi`, `mpv`, `zathura`, `swappy`, `git`
- `scripts/` — helper scripts, added to `PATH` via fish `paths.fish`
- `install.sh` — installs packages and links the `ESSENTIAL_APPS` list
- `system/thermal/` — Dell Inspiron 15 3511 thermal fix (thermald Dell rules, TLP profile, GPU thermal guard). Install with `./install.sh --thermal`; notes in its `README.md`

## Adding an app
Put its config under `config/<app>/` and add the name to `ESSENTIAL_APPS` in `install.sh`.
