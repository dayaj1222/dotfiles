function wr -d "Run workshop-runner (wr) tests and auto-open the current exercise's src/lib.rs in nvim"
    # Never auto-open nvim for help
    if contains -- --help $argv; or contains -- -h $argv
        command wr $argv
        return
    end

    # Run the real workshop-runner binary (tests, progress tracking, next-exercise prompt)
    command wr $argv

    # Figure out which exercise to open in nvim: the one that is opened
    # but not yet solved, with the highest chapter/exercise number.
    set -l root (git rev-parse --show-toplevel 2>/dev/null)
    if test -z "$root"
        set -l root $PWD
    end
    set -l db "$root/exercises/progress.db"

    if test -f "$db"
        set -l cur (sqlite3 "$db" "SELECT chapter || '/' || exercise FROM open_exercises WHERE solved = 0 ORDER BY chapter DESC, exercise DESC LIMIT 1;" 2>/dev/null)
        if test -n "$cur"
            set -l ex_dir "$root/exercises/$cur"
            # Open src/lib.rs directly if it exists (almost all exercises);
            # fall back to the exercise folder otherwise (e.g. main.rs-only exercises).
            if test -f "$ex_dir/src/lib.rs"
                echo "\n→ Auto-opening $ex_dir/src/lib.rs in nvim"
                nvim "$ex_dir/src/lib.rs"
            else if test -d "$ex_dir"
                echo "\n→ Auto-opening $ex_dir in nvim (no src/lib.rs)"
                nvim "$ex_dir"
            end
        end
    end
end