function nd -d "Delete a note (asks confirmation)"
    set -l NOTES_DIR $HOME/Notes
    if test (count $argv) -eq 0
        echo "Usage: nd <name>" >&2
        return 1
    end
    set -l file "$argv[1]"
    if not string match -q "*.md" "$file"
        set file "$file.md"
    end
    if not test -f "$NOTES_DIR/$file"
        echo "Note not found: $file" >&2
        return 1
    end
    read -P "Delete $file? [y/N] " -l confirm
    if test "$confirm" = y -o "$confirm" = Y
        rm "$NOTES_DIR/$file"
        echo "Deleted: $file"
    else
        echo "Cancelled"
    end
end
