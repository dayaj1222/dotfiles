function n -d "Open or create notes in Neovim"
    set -l NOTES_DIR $HOME/Notes

    # Handle -h or --help explicitly before string join
    if contains -- -h $argv; or contains -- --help $argv
        echo "n — open or create notes"
        echo ""
        echo "  n               Open notes dir"
        echo "  n <name>        Open/create note"
        echo "  n -d            Daily note (today's date)"
        echo ""
        echo "Companion commands:"
        echo "  nl [filter]     List notes"
        echo "  ns [query]      Search notes"
        echo "  nv <name>       View note"
        echo "  nd <name>       Delete note"
        return
    end

    # -d for daily note
    if contains -- -d $argv
        set -l filename (date +%F)
        mkdir -p "$NOTES_DIR"
        nvim "$NOTES_DIR/$filename.md"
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
