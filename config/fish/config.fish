# ── config.fish ─────────────────────────────────────────────
# conf.d/ files are auto-sourced; functions/ are auto-loaded.
# This file handles interactive-only startup.

if status is-interactive
    set -g fish_greeting ""

    # Java
    set -gx JAVA_HOME /usr/lib/jvm/java-26-openjdk

    # Helper for note completions (used by n, nv, nd, note)
    function __fish_note_files
        ls -1 ~/Notes 2>/dev/null | string replace -r '\.md$' ''
    end

    source ~/.cache/wal/colors.fish
end


set -gx PATH "/home/daya/.local/bin" $PATH

# Hermes Agent command
fish_add_path "$HOME/.local/bin"
zoxide init fish | source
