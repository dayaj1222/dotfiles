# ── secrets.fish ────────────────────────────────────────────
# Export KEY=VALUE pairs from ~/.dotfiles/.env (untracked) into the environment.

set -l __env_file $HOME/.dotfiles/.env
if test -r $__env_file
    for line in (string match -rv '^\s*(#|$)' < $__env_file)
        set -l kv (string split -m 1 = $line)
        set -gx $kv[1] $kv[2]
    end
end
set -e __env_file
