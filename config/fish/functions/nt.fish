function nt -d "Todo board: open board or quickly capture a task"
    set -l TODO_BOARD "$TODO_BOARD"
    if test -z "$TODO_BOARD"
        set TODO_BOARD $HOME/Notes/Board.md
    end

    # Tell Neovim to use the todo board template (not the generic note template)
    set -x NOTE_KIND todo

    # Help
    if contains -- -h $argv; or contains -- --help $argv
        echo "nt — todo board (Daily / Today / Next / Later)"
        echo ""
        echo "  nt              Open the todo board in Neovim"
        echo "  nt <task>       Add a task to Today (default)"
        echo "  nt -d <task>    Add a task to Daily"
        echo "  nt -n <task>    Add a task to Next"
        echo "  nt -l <task>    Add a task to Later"
        echo "  nt -t           Open the todo board in Neovim"
        return
    end

    set -l section Today
    set -l task_args
    set -l open_board 0

    for arg in $argv
        switch $arg
            case -t
                set open_board 1
            case -d --daily
                set section Daily
            case -n --next
                set section Next
            case -l --later
                set section Later
            case '*'
                set task_args $task_args $arg
        end
    end

    if test $open_board -eq 1
        nvim "$TODO_BOARD"
        return
    end

    if test -z "$task_args"
        nvim "$TODO_BOARD"
        return
    end

    set -l task (string join -- " " $task_args)

    mkdir -p (dirname "$TODO_BOARD")
    if not test -f "$TODO_BOARD"
        set -l board_date (date +%F)
        set -l tmp (mktemp)
        printf "%s\n" --- "title: Board" "date: $board_date" "tags:" --- "" "# Board" "" "## Daily" "" "## Today" "" "## Next" "" "## Later" "" > "$tmp"
        mv "$tmp" "$TODO_BOARD"
    end

    # Append task under its section header; fall back to end of file
    awk -v section="$section" -v task="$task" '
BEGIN { inserted = 0 }
/^## / {
    if (!inserted && $0 ~ "^## " section) {
        print
        print "- [ ] " task
        inserted = 1
        next
    }
    print
    next
}
{ print }
END { if (!inserted) print "- [ ] " task }
' "$TODO_BOARD" > "$TODO_BOARD.tmp" && mv "$TODO_BOARD.tmp" "$TODO_BOARD"

    echo "Added to $section: $task"
end
