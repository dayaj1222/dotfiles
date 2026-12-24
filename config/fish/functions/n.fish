function n -d "Open or create notes in Neovim"
    set -l NOTES_DIR $HOME/Notes
    set -l TODO_BOARD "$TODO_BOARD"
    if test -z "$TODO_BOARD"
        set TODO_BOARD $HOME/Notes/Board.md
    end

    # Handle -h or --help explicitly before string join
    if contains -- -h $argv; or contains -- --help $argv
        echo "n — open or create notes"
        echo ""
        echo "  n               Open notes dir"
        echo "  n <name>        Open/create note"
        echo "  n -d            Daily note (today's date)"
        echo "  n -t            Todo board (Today / Next / Later)"
        echo ""
        echo "Companion commands:"
        echo "  nl [filter]     List notes"
        echo "  ns [query]      Search notes"
        echo "  nv <name>       View note"
        echo "  nd <name>       Delete note"
        echo "  nt <task>       Quick-capture a todo"
        return
    end

    # -d for daily note
    if contains -- -d $argv
        set -l filename (date +%F)
        mkdir -p "$NOTES_DIR"
        nvim "$NOTES_DIR/$filename.md"
        return
    end

    # -t for todo board
    if contains -- -t $argv
        nvim "$TODO_BOARD"
        return
    end

    set -l filename (string join -- " " $argv)
    if test -z "$filename"
        nvim "$NOTES_DIR"
        return
    end
    if not string match -q "*.md" "$filename"
        set filename "$filename.md"
    end
    mkdir -p "$NOTES_DIR"
    nvim "$NOTES_DIR/$filename"
end
