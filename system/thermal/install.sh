#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# Thermal setup for the Dell Inspiron 15 3511 (i5-1135G7 + MX350) on Arch.
# Stops the gaming hard power-offs. See README.md in this folder for the why.
# Run as your user (asks for sudo):  ~/.dotfiles/install.sh --thermal
#                               or:  ~/.dotfiles/system/thermal/install.sh
# Safe to run again.
# -----------------------------------------------------------------------------
set -euo pipefail
T="$(cd "$(dirname "$0")" && pwd)"
LOGS=/var/log/thermal
GUARD=/usr/local/lib/gpu-thermal-guard

sudo -v

echo "== Packages"
if command -v paru &>/dev/null; then
  paru -S --needed --noconfirm thermald tlp acpica acpi_call dptfxtract-bin glmark2 lm_sensors python
else
  echo "WARNING: paru not found; install manually: thermald tlp acpica acpi_call dptfxtract-bin glmark2 lm_sensors python"
fi

echo "== TLP: platform profile + battery charge limits"
sudo install -Dm644 "$T/tlp/50-thermal.conf" /etc/tlp.d/50-thermal.conf
sudo systemctl enable --now tlp
sudo tlp start >/dev/null

echo "== thermald: Dell's own thermal rules (from the BIOS DPTF tables)"
tmp=$(mktemp -d)
( cd "$tmp" && sudo dptfxtract >/dev/null 2>&1 ) || true
rm -rf "$tmp"
if [[ ! -f /etc/thermald/thermal-conf.xml.auto ]]; then
  echo "   dptfxtract produced nothing; using the saved copy for the Inspiron 15 3511"
  sudo install -Dm644 "$T/thermald/thermal-conf.xml.auto" /etc/thermald/thermal-conf.xml.auto
fi
sudo systemctl enable thermald
sudo systemctl restart thermald

echo "== GPU thermal guard (sends the MX350 the D1-D5 power signals the EC never sends)"
# Copied to a system path so moving/deleting the dotfiles can't take the guard down.
sudo install -Dm755 "$T/dnotify/gpu-thermal-guard.sh" "$GUARD/gpu-thermal-guard.sh"
sudo install -Dm644 "$T/dnotify/dnotify.aml" "$GUARD/dnotify.aml"
sudo install -Dm644 "$T/dnotify/gpu-thermal-guard.service" /etc/systemd/system/gpu-thermal-guard.service
sudo systemctl daemon-reload
sudo systemctl enable gpu-thermal-guard
sudo systemctl restart gpu-thermal-guard

echo "== Log folder $LOGS (owned by $USER so the logger runs without root)"
sudo install -d -o "$USER" -g "$(id -gn)" -m755 "$LOGS"

echo "== Checks"
if grep -q 'systemd-resume' /etc/mkinitcpio.conf; then
  echo "WARNING: remove 'systemd-resume' from HOOKS in /etc/mkinitcpio.conf (no such hook), then: sudo mkinitcpio -P"
fi
systemctl is-active --quiet gpu-thermal-guard && echo "gpu-thermal-guard: running" || echo "WARNING: gpu-thermal-guard not running (journalctl -u gpu-thermal-guard)"
journalctl -u thermald -b --no-pager | grep -q 'thermal-conf.xml.auto' && echo "thermald: using Dell rules" || echo "WARNING: thermald did not load thermal-conf.xml.auto"
echo "Done. Platform profile now: $(cat /sys/firmware/acpi/platform_profile)"
