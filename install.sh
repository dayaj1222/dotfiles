#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# Dotfiles Setup: Install packages and symlink configurations
# Symlinks only the ESSENTIAL_APPS listed below; everything else regenerates
# its own config on first run.
# -----------------------------------------------------------------------------
set -euo pipefail

# ----- Configuration -----
DOTFILES_DIR="$HOME/.dotfiles"
DOTFILES_CONFIG="$DOTFILES_DIR/config"
DOTFILES_SCRIPTS="$DOTFILES_DIR/scripts"
DOTFILES_WALLPAPER="$DOTFILES_DIR/wallpapers"

CONFIG_DIR="$HOME/.config"
WALLPAPER_TARGET="$HOME/Pictures/wallpapers"

# Packages to install with paru (edit as needed)
apps=(
rclone btop cava imv zen-browser-bin kitty nvim ripgrep p7zip hyprland hypridle hyprlock hyprpwcenter hyprsunset hyprqt6engine xdg-desktop-portal-hyprland python uv mpv swappy xdg-desktop-portal xdg-desktop-portal-wlr xdg-desktop-portal-gtk slurp imagemagick grim ttf-jetbrains-mono-nerd power-profiles-daemon brightnessctl pipewire pipewire-pulse wireplumber pavucontrol noto-fonts noto-fonts-emoji fish starship libnotify yazi unzip lazygit fd fzf wl-clipboard cliphist papirus-icon-theme kvantummanager fwupd ly)

# Packages to install with uv (edit as needed)
uv_apps=(
  pywal16 pywalfox httpie yt-dlp
)

# ----- Setup -----
timestamp=$(date +"%Y%m%d_%H%M%S")
backup_dir="$HOME/Backups/dotfiles-links/$timestamp"

# Create symlink with backup of existing target
link_safe() {
  local src="$1"
  local tgt="$2"

  # Verify source exists
  if [[ ! -e "$src" ]]; then
    echo "WARNING: Source missing: $src (skipping)"
    return 0
  fi

  # Check if symlink already points to correct location
  if [[ -L "$tgt" ]]; then
    local current=$(readlink -f "$tgt" 2>/dev/null || echo "")
    local desired=$(readlink -f "$src")
    if [[ "$current" == "$desired" ]]; then
      echo "Already linked: $tgt"
      return 0
    fi
  fi

  # Backup existing target
  if [[ -e "$tgt" || -L "$tgt" ]]; then
    mkdir -p "$backup_dir"
    echo "Backing up: $tgt"
    mv "$tgt" "$backup_dir/" || { echo "ERROR: Failed to backup $tgt"; exit 1; }
  fi

  # Create symlink
  mkdir -p "$(dirname "$tgt")"
  ln -s "$src" "$tgt"
  echo "Linked: $tgt → $src"
}

# ----- Install packages with paru -----
if command -v paru &>/dev/null; then
  echo "Installing packages with paru..."
  paru -S --needed --noconfirm "${apps[@]}"
else
  echo "WARNING: paru not found (skipping package installation)"
fi

# ----- Install packages with uv -----
if command -v uv &>/dev/null; then
  echo ""
  echo "Installing packages with uv..."
  for pkg in "${uv_apps[@]}"; do
    echo "Installing $pkg..."
    uv tool install "$pkg" || echo "WARNING: Failed to install $pkg"
  done
else
  echo ""
  echo "WARNING: uv not found (skipping uv package installation)"
fi

# ----- Symlink all config directories automatically -----
echo ""
echo "Setting up config directories..."
mkdir -p "$CONFIG_DIR"

# ly login manager config lives in /etc (root-owned). Run with --system to copy it.
# Enabling the ly service is left manual; check the unit name with: systemctl list-unit-files | grep ly
if [[ "${1:-}" == "--system" ]]; then
  echo ""
  echo "Installing ly config to /etc/ly (needs sudo)..."
  sudo install -m 644 "$DOTFILES_DIR/system/ly/config.ini" /etc/ly/config.ini
  echo "Done. Enable ly manually after verifying the service name."
fi

# Thermal setup (Dell Inspiron 15 3511 gaming shutdowns): thermald with Dell rules,
# TLP profile, GPU thermal guard. Needs sudo. See system/thermal/README.md.
if [[ " $* " == *" --thermal "* ]]; then
  echo ""
  "$DOTFILES_DIR/system/thermal/install.sh"
fi

# Exact-location links, as "<path in repo>|<target>".
# Whole folders are linked so each app keeps regenerating its own files inside them.
# GTK 3/4 folders are mostly written by noctalia, so only settings.ini is linked there.
# Add a line here to manage another config.
LINKS=(
  "config/noctalia|$CONFIG_DIR/noctalia"
  "config/hypr|$CONFIG_DIR/hypr"
  "config/fish|$CONFIG_DIR/fish"
  "config/kitty|$CONFIG_DIR/kitty"
  "config/nvim|$CONFIG_DIR/nvim"
  "config/yazi|$CONFIG_DIR/yazi"
  "config/mpv|$CONFIG_DIR/mpv"
  "config/zathura|$CONFIG_DIR/zathura"
  "config/swappy|$CONFIG_DIR/swappy"
  "config/git|$CONFIG_DIR/git"
  "config/cava|$CONFIG_DIR/cava"
  "config/MangoHud|$CONFIG_DIR/MangoHud"
  "config/gtk-3.0/settings.ini|$CONFIG_DIR/gtk-3.0/settings.ini"
  "config/gtk-4.0/settings.ini|$CONFIG_DIR/gtk-4.0/settings.ini"
  "local/state/noctalia/settings.toml|$HOME/.local/state/noctalia/settings.toml"
  "local/share/noctalia/plugins|$HOME/.local/share/noctalia/plugins"
)

for entry in "${LINKS[@]}"; do
  link_safe "$DOTFILES_DIR/${entry%%|*}" "${entry#*|}"
done

# ----- Scripts already on PATH via fish conf.d/paths.fish -----
# $DOTFILES_SCRIPTS is added to PATH directly — no symlink needed

# ----- Symlink wallpapers -----
echo ""
echo "Setting up wallpapers..."
mkdir -p "$(dirname "$WALLPAPER_TARGET")"
link_safe "$DOTFILES_WALLPAPER" "$WALLPAPER_TARGET"

# ----- Completion -----
echo ""
echo "Setup complete!"
if [[ -d "$backup_dir" ]]; then
  echo "Backups saved to: $backup_dir"
  echo "   Remove after verification: rm -rf $backup_dir"
fi
