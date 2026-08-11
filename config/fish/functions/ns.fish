function ns -d "Search notes with ripgrep + fzf"
    set -l NOTES_DIR $HOME/Notes
    if not command -q fzf
        echo "fzf is required for ns" >&2
        return 1
    end
    if test (count $argv) -gt 0
        set -l selected (rg --line-number --no-heading "$argv" "$NOTES_DIR" | \
            fzf --delimiter : \
                --preview "cat {1}" \
                --preview-window=right:50%:wrap \
                --bind "enter:become(echo {1})")
        if test -n "$selected"
            nvim "$selected"
        end
    else
        set -l selected (ls -1t "$NOTES_DIR" | \
            awk -v d="$NOTES_DIR" '{print d"/"$0}' | \
            fzf --preview "cat {}" \
                --preview-window=right:50%:wrap \
                --bind "enter:become(echo {})")
        if test -n "$selected"
            nvim "$selected"
        end
    end
end
