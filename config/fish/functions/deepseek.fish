# ── deepseek.fish ───────────────────────────────────────────
# Thin wrapper around the Rust DeepSeek OpenAI proxy (`deepseek-rs`).
#
# The binary owns the whole lifecycle (pidfile, detached start, health gate,
# logs), so this function only resolves the repo, maps the old Python-era
# flags onto the Rust CLI, and passes through. The Python implementation it
# replaced is archived on the `python-archive` branch of the same repo.
#
# Usage:
#   deepseek start [--bg] [-p PORT] [-H HOST] [-e K=V ...] [--db PATH]
#   deepseek serve                     # alias for foreground start
#   deepseek stop | restart | status | health | url
#   deepseek logs [-f] [-n N] [--path P]
#   deepseek stats [--json]
#   deepseek accounts ... | keys ...
#   deepseek -- <raw rust cli args>    # escape hatch
#
# Flags:
#   -b, --bg            run detached in the background (default: foreground)
#   -f, --foreground    force foreground (default when no --bg)
#   -p, --port PORT     override PROXY_PORT (default from config.toml, 9174)
#   -H, --host HOST     override PROXY_HOST
#   -e, --env K=V       extra env var (repeatable) for the server process
#   --db PATH           override DB_PATH (lets a 2nd instance run its own DB)
#   --state PATH        override DEEPSEEK_RUNTIME_DIR (pidfile + logs)
#   -h, --help          help

function deepseek --description "Manage the Rust DeepSeek OpenAI proxy (start/stop/restart/status/logs)"

    set -l repo "$HOME/Development/deepseek-rs"
    set -l bin "$repo/target/release/deepseek-rs"

    if not test -x $bin
        echo "deepseek: binary not built: $bin" >&2
        echo "          run: cd $repo && cargo build --release" >&2
        return 1
    end

    set -l cmd $argv[1]
    set -l rest $argv[2..-1]

    switch "$cmd"
        case "" -h --help help
            echo "deepseek — manage the DeepSeek OpenAI proxy (Rust)"
            echo
            echo "Usage:"
            echo "  deepseek start [--bg] [-p PORT] [-H HOST] [-e K=V ...] [--db PATH] [--state PATH]"
            echo "  deepseek serve                    # foreground (alias for start)"
            echo "  deepseek stop | restart | status | health | url"
            echo "  deepseek logs [-f] [-n N] [--path P]"
            echo "  deepseek stats [--json]"
            echo "  deepseek accounts | keys ..."
            echo "  deepseek -- <raw args>            # pass straight to the binary"
            echo
            echo "Binary: $bin"
            echo "Config: $repo/config.toml (override with CONFIG_PATH)"
            return 0

        # pass-through commands: the Rust CLI already implements them
        case status stop restart health url stats logs log accounts keys check version
            command $bin $cmd $rest
            return $status

        case serve
            command $bin serve $rest
            return $status

        case --
            command $bin $rest
            return $status

        case start run
            set -l bg 0
            set -l envargs
            set -l i 1
            while test $i -le (count $rest)
                switch "$rest[$i]"
                    case -b --bg --background
                        set bg 1
                    case -f --foreground
                        set bg 0
                    case -r --reload
                        echo "deepseek: --reload is not supported by the Rust proxy (no hot reload)." >&2
                        echo "          rebuild and restart instead: cargo build --release && deepseek restart" >&2
                        return 2
                    case -p --port
                        set i (math $i + 1)
                        test $i -le (count $rest); and set -a envargs "PROXY_PORT=$rest[$i]"
                    case -H --host
                        set i (math $i + 1)
                        test $i -le (count $rest); and set -a envargs "PROXY_HOST=$rest[$i]"
                    case -e --env
                        set i (math $i + 1)
                        test $i -le (count $rest); and set -a envargs $rest[$i]
                    case --db
                        set i (math $i + 1)
                        test $i -le (count $rest); and set -a envargs "DB_PATH=$rest[$i]"
                    case --state
                        set i (math $i + 1)
                        test $i -le (count $rest); and set -a envargs "DEEPSEEK_RUNTIME_DIR=$rest[$i]"
                    case '*=*'
                        set -a envargs $rest[$i]
                    case '*'
                        echo "unknown start flag: $rest[$i]" >&2
                        return 2
                end
                set i (math $i + 1)
            end

            if test $bg -eq 1
                command env $envargs $bin start
            else
                echo "running deepseek in foreground (Ctrl-C to stop)..."
                command env $envargs $bin serve
            end
            return $status

        case '*'
            echo "unknown command: $cmd" >&2
            echo "try: deepseek --help" >&2
            return 2
    end
end
