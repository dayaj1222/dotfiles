function nv -d "View a note without editing"
    set -l NOTES_DIR $HOME/Notes
    if test (count $argv) -eq 0
        echo "Usage: nv <name>" >&2
        return 1
    end
    set -l file "$argv[1]"
    if not string match -q "*.md" "$file"
        set file "$file.md"
    end
    if test -f "$NOTES_DIR/$file"
        cat "$NOTES_DIR/$file"
    else
        echo "Note not found: $file" >&2
        return 1
    end
end
