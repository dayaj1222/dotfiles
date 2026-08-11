function nl -d "List notes, newest first"
    set -l NOTES_DIR $HOME/Notes
    if test (count $argv) -gt 0
        ls -1t "$NOTES_DIR" | grep -i "$argv"
    else
        ls -1t "$NOTES_DIR"
    end
end
