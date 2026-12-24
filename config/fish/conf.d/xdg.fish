# ── xdg.fish ────────────────────────────────────────────────
# XDG base dirs and tool-specific homes (moved out of $HOME)

set -gx XDG_CONFIG_HOME $HOME/.config
set -gx XDG_DATA_HOME $HOME/.local/share
set -gx XDG_STATE_HOME $HOME/.local/state
set -gx XDG_CACHE_HOME $HOME/.cache

set -gx ANDROID_HOME $XDG_DATA_HOME/android/sdk
set -gx WINEPREFIX $XDG_DATA_HOME/wine
set -gx NPM_CONFIG_USERCONFIG $XDG_CONFIG_HOME/npm/npmrc
set -gx CARGO_HOME $XDG_DATA_HOME/cargo
set -gx RUSTUP_HOME $XDG_DATA_HOME/rustup
set -gx GOPATH $XDG_DATA_HOME/go
set -gx GRADLE_USER_HOME $XDG_DATA_HOME/gradle
set -gx AWS_SHARED_CREDENTIALS_FILE $XDG_CONFIG_HOME/aws/credentials
set -gx AWS_CONFIG_FILE $XDG_CONFIG_HOME/aws/config
set -gx CUDA_CACHE_PATH $XDG_CACHE_HOME/nv
set -gx DOCKER_CONFIG $XDG_CONFIG_HOME/docker
set -gx CODEX_HOME $XDG_DATA_HOME/codex
set -gx CLAUDE_CONFIG_DIR $XDG_DATA_HOME/claude-config
set -gx PI_CODING_AGENT_DIR $XDG_DATA_HOME/pi/agent
set -gx COPILOT_HOME $XDG_DATA_HOME/copilot
set -gx GEMINI_CLI_HOME $XDG_DATA_HOME/gemini-home
set -gx GNUPGHOME $XDG_DATA_HOME/gnupg
set -gx _JAVA_OPTIONS "-Djava.util.prefs.userRoot=$XDG_CONFIG_HOME/java -Djavafx.cachedir=$XDG_CACHE_HOME/openjfx"

# Added 2026-12-23: remaining dot folders
set -gx ANDROID_USER_HOME $XDG_DATA_HOME/android/.android
set -gx ADB_VENDOR_KEYS $ANDROID_USER_HOME/adbkey-home # second adb key, merged from ~/.android
set -gx ARDUINO_DIRECTORIES_DATA $XDG_DATA_HOME/arduino15
set -gx ARDUINO_DIRECTORIES_DOWNLOADS $XDG_DATA_HOME/arduino15/staging
set -gx ARDUINO_CONFIG_FILE $XDG_CONFIG_HOME/arduino/arduino-cli.yaml
set -gx RENPY_PATH_TO_SAVES $XDG_DATA_HOME/renpy
set -gx TEXMFVAR $XDG_CACHE_HOME/texlive/texmf-var
set -gx PI_MEMORY_DIR $PI_CODING_AGENT_DIR/memory
set -gx PIBOLT_INSTALL $XDG_DATA_HOME/pi-bolt
