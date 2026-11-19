#!/usr/bin/env bash
# Reload every running kitty instance whenever noctalia rewrites its kitty theme.
#
# noctalia regenerates ~/.config/kitty/themes/noctalia.conf on theme/wallpaper
# change, but kitty only reads `include`d files at startup and its config
# autoreload does not reliably watch includes. This watcher closes that gap by
# sending SIGUSR1 (kitty's documented "reload config" signal) to all instances.
#
# Fish uses ANSI color names, so once kitty reloads, the prompt recolors itself.

set -euo pipefail

THEME_FILE="$HOME/.config/kitty/themes/noctalia.conf"

# Wait for the file to exist (e.g. before noctalia's first write).
while [ ! -e "$THEME_FILE" ]; do sleep 2; done

reload() {
    # SIGUSR1 makes kitty re-read kitty.conf and its includes.
    pkill -USR1 -x kitty 2>/dev/null || true
}

# `close_write` catches noctalia's rewrite; the loop keeps the watcher alive
# across the brief unlink/recreate some theme engines do.
while inotifywait -q -e close_write -e moved_to --format '' "$THEME_FILE" >/dev/null 2>&1; do
    reload
    sleep 0.3
    # Second signal: kitty occasionally misses the first if it is mid-read.
    reload
    sleep 1
    # Re-resolve the path in case the file was replaced and inotify lost it.
    [ -e "$THEME_FILE" ] || while [ ! -e "$THEME_FILE" ]; do sleep 1; done
 done
