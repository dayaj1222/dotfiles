# Note system completions — shared by n, nv, nd, note, nl

function __fish_note_files
    ls -1 $HOME/Notes 2>/dev/null | string replace -r '\.md$' ''
end

complete -c n -x -a "(__fish_note_files)"
complete -c n -s d -l daily -d "Daily note (today's date)"
complete -c n -s h -l help -d "Show help"
complete -c n -s t -l todo -d "Open the todo board"

complete -c nv -x -a "(__fish_note_files)"
complete -c nd -x -a "(__fish_note_files)"
complete -c note -x -a "(__fish_note_files)"
complete -c nl -x -a "(__fish_note_files)"

complete -c nt -s n -l next -d "Add task to Next"
complete -c nt -s l -l later -d "Add task to Later"
complete -c nt -s t -l todo -d "Open the todo board"
